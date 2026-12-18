
import AVFoundation
import Darwin
import os

private final class RenderState {
    let capacity: Int
    let sampleRate: Double

    let interleaved: UnsafeMutablePointer<Float>
    let planar: UnsafeMutablePointer<Float>
    let dsp: OpaquePointer

    init(capacity: Int, sampleRate: Double, profile: Int) {
        self.capacity = capacity
        self.sampleRate = sampleRate
        self.dsp = pod_create(Int32(profile))!
        interleaved = .allocate(capacity: capacity * 2)
        planar = .allocate(capacity: capacity * 2)
        interleaved.initialize(repeating: 0, count: capacity * 2)
        planar.initialize(repeating: 0, count: capacity * 2)
    }

    deinit {
        pod_destroy(dsp)
        interleaved.deallocate()
        planar.deallocate()
    }
}

@MainActor
final class AudioIO: ObservableObject {

    static let shared = AudioIO()

    private let log = Logger(subsystem: "com.hftchan.PodLabLive", category: "audio")

    private var engine = AVAudioEngine()
    private var node: AVAudioSourceNode?
    private var render: RenderState?



    private static let capacity = 4096

    @Published var running = false
    @Published var listening = false
    @Published var hasPeer = false
    @Published var received: UInt64 = 0
    @Published var bufferedFrames: UInt32 = 0
    @Published var sampleRate: Double = 48000
    @Published var status = "Waiting for the extension"
    @Published var route = "—"
    @Published var loopback = false

    @Published var profile = UserDefaults.standard.integer(forKey: "profile") {
        didSet {
            UserDefaults.standard.set(profile, forKey: "profile")
            if let render { pod_select(render.dsp, Int32(profile)) }
        }
    }

    private var interrupted = false
    private var lastStartAttempt: Double = 0
    private var observers: [NSObjectProtocol] = []

    private init() {
        if !MDPLinkReceiver.shared.start() {
            status = "Cannot open the listening socket"
        }

        observeSession()
    }


    private func observeSession() {
        let nc = NotificationCenter.default

        observers.append(nc.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.refreshRoute() }
            })

        observers.append(nc.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: nil, queue: .main) { [weak self] note in
                guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
                else { return }
                let opts = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
                Task { @MainActor in self?.handleInterruption(raw: raw, options: opts) }
            })

        observers.append(nc.addObserver(
            forName: AVAudioSession.mediaServicesWereResetNotification,
            object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.handleMediaServicesReset() }
            })
    }

    private func handleInterruption(raw: UInt, options: UInt) {
        guard let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
        switch type {
        case .began:
            interrupted = true
            if running { stop(keepListening: true) }
            status = "Interrupted"
        case .ended:
            interrupted = false
            let resume = AVAudioSession.InterruptionOptions(rawValue: options).contains(.shouldResume)
            if resume && hasPeer { start() }
        @unknown default:
            interrupted = false
        }
    }

    private func handleMediaServicesReset() {
        log.notice("media services were reset")
        stop(keepListening: true)
        interrupted = false
        engine = AVAudioEngine()
        node = nil
        lastStartAttempt = 0
        followPeer()
    }


    private func followPeer() {
        let alive = running && engine.isRunning

        if hasPeer && !alive {
            guard !interrupted else { return }
            let now = ProcessInfo.processInfo.systemUptime
            guard now - lastStartAttempt >= 1 else { return }
            start()
        } else if !hasPeer && alive {
            stop(keepListening: true)
        }
    }

    func start() {
        lastStartAttempt = ProcessInfo.processInfo.systemUptime
        guard !loopback else { status = "Choose headphones as output"; return }
        stop(keepListening: true)

        if !MDPLinkReceiver.shared.listening {
            guard MDPLinkReceiver.shared.start() else {
                status = "Cannot open the listening socket"
                return
            }
        }

        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playAndRecord, mode: .default,
                                    options: [.defaultToSpeaker, .mixWithOthers,
                                              .allowBluetoothA2DP])
            try session.setPreferredSampleRate(48000)
            try session.setPreferredIOBufferDuration(0.005)
            try session.setActive(true)

            log.notice("session rsp=\(session.routeSharingPolicy.rawValue)")
        } catch {
            let ns = error as NSError
            status = "Audio session failed: \(ns.domain) \(ns.code)"
            log.error("session NG \(ns.domain, privacy: .public) \(ns.code)")
            return
        }

        let sr = session.sampleRate > 0 ? session.sampleRate : 48000
        guard session.currentRoute.outputs.contains(where: { $0.portType == .bluetoothA2DP }) else {
            status = "Select Bluetooth headphones first"
            try? session.setActive(false)
            return
        }

        let state = RenderState(capacity: Self.capacity, sampleRate: 48000, profile: profile)

        render = state

        let fmt = AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 2)!

        let src = AVAudioSourceNode(format: fmt) { _, _, frameCount, ablPtr -> OSStatus in
            let abl = UnsafeMutableAudioBufferListPointer(ablPtr)
            let n = min(Int(frameCount), state.capacity)
            let p = state.planar
            let s = state.interleaved

            _ = MDPLinkReceiver.shared.readInterleaved(s, frames: UInt32(n))

            for i in 0..<n {
                p[i] = s[i * 2]
                p[n + i] = s[i * 2 + 1]
            }

            pod_process(state.dsp, p, Int32(n))

            if abl.count >= 2,
               let l = abl[0].mData?.assumingMemoryBound(to: Float.self),
               let r = abl[1].mData?.assumingMemoryBound(to: Float.self) {
                for i in 0..<n {
                    l[i] = p[i]
                    r[i] = p[n + i]
                }
                for i in n..<Int(frameCount) {
                    l[i] = 0
                    r[i] = 0
                }
            } else if let o = abl[0].mData?.assumingMemoryBound(to: Float.self),
                      abl[0].mNumberChannels == 2 {
                for i in 0..<n {
                    o[i * 2] = p[i]
                    o[i * 2 + 1] = p[n + i]
                }
                for i in n..<Int(frameCount) {
                    o[i * 2] = 0
                    o[i * 2 + 1] = 0
                }
            } else {
                for i in 0..<abl.count {
                    if let d = abl[i].mData { memset(d, 0, Int(abl[i].mDataByteSize)) }
                }
            }
            return noErr
        }

        engine.attach(src)
        engine.connect(src, to: engine.mainMixerNode, format: fmt)
        node = src

        do {
            try engine.start()
        } catch {
            let ns = error as NSError
            status = "Audio engine failed: \(ns.domain) \(ns.code)"
            return
        }

        running = true
        interrupted = false
        sampleRate = sr
        status = "Playing through Bluetooth"
        refreshRoute()
        log.notice("start sr=\(sr) route=\(self.route, privacy: .private)")
    }

    func stop(keepListening: Bool = false) {
        engine.stop()
        if let src = node { engine.detach(src) }
        node = nil
        try? AVAudioSession.sharedInstance().setActive(false)
        if !keepListening { MDPLinkReceiver.shared.stop() }

        render = nil
        if running { running = false }
        let idle = hasPeer ? "Stopped" : "Waiting for the extension"
        if status != idle { status = idle }
    }


    func tick() {
        let link = MDPLinkReceiver.shared

        let nowListening = link.listening
        if listening != nowListening { listening = nowListening }

        let nowPeer = link.hasPeer
        if hasPeer != nowPeer {
            log.notice("peer \(nowPeer ? "up" : "down", privacy: .public) recv=\(link.receivedFrames)")
            hasPeer = nowPeer
        }

        let nowReceived = link.receivedFrames
        if received != nowReceived { received = nowReceived }

        let nowBuffered = link.bufferedFrames
        if bufferedFrames != nowBuffered { bufferedFrames = nowBuffered }

        followPeer()
        refreshRoute()
    }

    private func refreshRoute() {
        let outs = AVAudioSession.sharedInstance().currentRoute.outputs
        let names = outs.map(\.portName).joined(separator: ", ")
        let now = names.isEmpty ? "—" : names
        if route != now { route = now }

        let nowLoop = outs.contains {
            $0.portName.localizedCaseInsensitiveContains("PodLab Live")
        }
        if running && (nowLoop || !outs.contains(where: { $0.portType == .bluetoothA2DP })) {
            stop(keepListening: true)
            status = "Bluetooth output lost"
        }
        if loopback != nowLoop { loopback = nowLoop }
    }
}
