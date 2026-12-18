import SwiftUI
import Combine
import UniformTypeIdentifiers

private let amber = Color(red:1,green:0.66,blue:0.26)
private let mint = Color(red:0.6,green:0.93,blue:0.76)
private let panel = Color(white:0.145)
private let paper = Color(red:0.96,green:0.92,blue:0.81)

@main
struct PodLabLiveApp: App {
    var body: some Scene {
        WindowGroup { Console().preferredColorScheme(.dark).tint(amber) }
    }
}

private extension View {
    func plate() -> some View {
        padding(14).background(panel,in:RoundedRectangle(cornerRadius:16))
            .overlay(RoundedRectangle(cornerRadius:16).stroke(.white.opacity(0.11)))
    }
}

struct Scope: View {
    let values: [Double]
    let peaks: [Float]
    let bypass: Bool
    var body: some View {
        VStack(spacing:6) {
            HStack {
                Text(bypass ? "FILTERS OUT" : "EQ RESPONSE")
                Spacer()
                Text("±12 dB")
            }
            Canvas { ctx,size in
                let w=size.width, h=size.height
                for i in 0...12 {
                    var p=Path()
                    let x=w*CGFloat(i)/12
                    p.move(to:CGPoint(x:x,y:0));p.addLine(to:CGPoint(x:x,y:h))
                    ctx.stroke(p,with:.color(mint.opacity(0.15)))
                }
                for i in 0...8 {
                    var p=Path()
                    let y=h*CGFloat(i)/8
                    p.move(to:CGPoint(x:0,y:y));p.addLine(to:CGPoint(x:w,y:y))
                    ctx.stroke(p,with:.color(mint.opacity(i==4 ? 0.55:0.13)))
                }
                var curve=Path()
                for (i,gain) in values.enumerated() {
                    let y=h*CGFloat(0.5-(bypass ? 0 : min(12,max(-12,gain)))/24)
                    let point=CGPoint(x:w*CGFloat(i)/CGFloat(values.count-1),y:y)
                    if i==0 { curve.move(to:point) } else { curve.addLine(to:point) }
                }
                ctx.stroke(curve,with:.color(mint),lineWidth:2.5)
            }.frame(height:100).accessibilityHidden(true)
            HStack { Text("20");Spacer();Text("200");Spacer();Text("2k");Spacer();Text("20k Hz") }
            ForEach(0..<2,id: \.self) { c in
                HStack {
                    Text(c==0 ? "L" : "R")
                    GeometryReader { geo in
                        let fraction = min(1,max(0,1 + log10(max(0.0001,Double(peaks[c])))/2.4))
                        ZStack(alignment:.leading) {
                            Color.white.opacity(0.08)
                            Rectangle().fill(peaks[c]>=1 ? Color.red : mint).frame(width:geo.size.width*CGFloat(fraction))
                        }
                    }.frame(height:6)
                }
            }
        }.foregroundStyle(mint).font(.system(.caption,design:.monospaced).bold())
            .padding(12).background(Color(red:0.034,green:0.075,blue:0.066),in:RoundedRectangle(cornerRadius:9))
    }
}

struct Console: View {
    @StateObject private var deck=Deck()
    @StateObject private var io=AudioIO.shared
    @State private var index=0
    @State private var dragStart: Double?
    @State private var removeName: String?
    @State private var page=0
    @State private var picker=false
    @State private var music=false
    @State private var save=false
    @State private var name=""
    @State private var error=""
    @State private var exporting=false
    @State private var help=false
    private let timer=Timer.publish(every:0.15,on:.main,in:.common).autoconnect()
    private var patch: Patch { deck.library.current }
    private var text: String { patch.text(level:deck.level) }

    var body: some View {
        ScrollView {
            VStack(spacing:14) {
                HStack {
                    VStack(alignment:.leading) {
                        Text("PodLab").font(.system(size:30,weight:.black,design:.rounded)).italic()
                        Text("STEREO  /  PEQ–10").tracking(2).font(.caption2.bold())
                    }
                    Spacer()
                    Button { help=true } label:{ Image(systemName:"questionmark.circle").font(.title2) }
                    Button("Save") { name=patch.name;save=true }.buttonStyle(.bordered)
                }
                VStack(spacing:12) {
                    HStack {
                        Menu {
                            ForEach(Patch.factory,id: \.name) { p in Button(p.name){ deck.load(p) } }
                            Divider()
                            ForEach(deck.library.saved,id: \.name) { p in Button(p.name){ deck.load(p) } }
                        } label: { HStack { Text(patch.name).lineLimit(1);Image(systemName:"chevron.down") }.font(.headline) }
                        Spacer()
                        Button(deck.library.sideB ? "B ⇄ A" : "A ⇄ B"){ deck.swap() }.buttonStyle(.bordered)
                    }
                    Scope(values:deck.curve,peaks:io.peaks,bypass:deck.bypass)
                    HStack {
                        Button(deck.bypass ? "EQ OFF" : "EQ ON") { deck.bypass.toggle() }
                            .buttonStyle(.borderedProminent).tint(deck.bypass ? Color.gray:amber).foregroundStyle(.black)
                        Spacer()
                        Text(String(format:"PRE  %.1f dB",deck.level)).font(.system(.subheadline,design:.monospaced))
                            .foregroundStyle(deck.level>deck.suggested ? Color.red : paper)
                    }
                }.plate()
                source
                Picker("Section",selection:$page) {
                    Text("Bands").tag(0);Text("Tune").tag(1);Text("Library").tag(2)
                }.pickerStyle(.segmented)
                if page==0 { bands } else if page==1 { tune } else { library }
            }.padding(16)
        }
        .foregroundStyle(paper)
        .background(LinearGradient(colors:[Color(white:0.18),Color(white:0.065)],startPoint:.top,endPoint:.bottom).ignoresSafeArea())
        .onReceive(timer) { _ in io.tick() }
        .confirmationDialog("Delete saved preset?",isPresented:Binding(get:{removeName != nil},set:{if !$0 { removeName=nil }}),presenting:removeName) { value in
            Button("Delete " + value,role:.destructive) { deck.library.saved.removeAll { $0.name==value } }
        }
        .alert("Save preset",isPresented:$save) {
            TextField("Name",text:$name)
            Button("Save"){ deck.save(name) }
            Button("Cancel",role:.cancel){}
        } message: { Text("Reusing a saved name updates that copy.") }
        .alert("File error",isPresented:Binding(get:{ !error.isEmpty },set:{ if !$0 { error="" } })) { Button("OK"){} } message:{ Text(error) }
        .alert("PodLab Live",isPresented:$help) { Button("OK"){} } message:{
            Text("Keep AirPods EQ on Recommended. Files loops up to the first minute of your own audio. Live requires an installed, provisioned extension and Bluetooth headphones. Choose PodLab Live in Control Center. LiveContainer supports Files only. A/B swaps two independent settings. EQ Off keeps preamp and balance. Meters show output peaks, not ear volume.")
        }
        .fileImporter(isPresented:$picker,allowedContentTypes:music ? [.audio] : [.plainText,.text]) { result in
            do {
                let url=try result.get()
                if music { io.openFile(url);return }
                let access=url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                guard (try url.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? 0)<131072 else { throw Patch.Invalid.format }
                deck.load(try Patch.parse(String(contentsOf:url,encoding:.utf8),name:url.deletingPathExtension().lastPathComponent))
            } catch { self.error=error.localizedDescription }
        }
        .fileExporter(isPresented:$exporting,document:TextPreset(text:text),contentType:.plainText,defaultFilename:"PodLab-EQ.txt") { result in
            if case .failure(let e)=result { error=e.localizedDescription }
        }
    }

    private var source: some View {
        VStack(alignment:.leading,spacing:10) {
            if AudioIO.hasExtension {
                Picker("Input",selection:Binding(get:{io.local},set:{io.switchMode($0)})){
                    Text("Live route").tag(false);Text("Files").tag(true)
                }.pickerStyle(.segmented).disabled(io.loading)
            }
            HStack {
                Circle().fill(io.running ? mint:amber).frame(width:8,height:8)
                Text(io.loading ? "Decoding…" : io.status).font(.subheadline.bold())
                Spacer()
            }
            if io.local {
                HStack {
                    Button("Open music"){ music=true;picker=true }.disabled(io.loading)
                    Spacer()
                    Button(io.running ? "Stop" : "Loop  ↻") { if io.running { io.stop() } else { io.start() } }
                        .disabled(io.track.isEmpty || io.loading)
                }.buttonStyle(.bordered)
                Text(io.track.isEmpty ? "Choose a song from Files. Preview loops up to 60 seconds." : io.track).lineLimit(2).font(.caption)
            } else {
                Text(io.hasPeer ? "Received \(io.received) frames" : "Choose PodLab Live in Control Center. In LiveContainer use Files instead.").font(.caption)
            }
            Text(io.route).font(.caption).foregroundStyle(.secondary)
        }.plate()
    }

    private var bands: some View {
        VStack(spacing:12) {
            HStack(alignment:.bottom,spacing:2) {
                ForEach(0..<10,id: \.self) { i in
                    Button {index=i} label:{
                        VStack(spacing:5) {
                            Text(String(format:"%+.1f",patch.bands[i].gain)).minimumScaleFactor(0.5).lineLimit(1)
                            ZStack {
                                Capsule().fill(.black).frame(width:5,height:90)
                                Capsule().fill(index==i ? amber:paper).frame(height:10)
                                    .offset(y:CGFloat(-patch.bands[i].gain*3.3))
                            }.frame(height:94)
                            Text(patch.bands[i].label).lineLimit(1).minimumScaleFactor(0.5)
                        }.font(.system(size:11,weight:.bold,design:.monospaced)).frame(maxWidth:.infinity)
                            .foregroundStyle(index==i ? amber:paper).opacity(patch.bands[i].on ? 1:0.4)
                    }
                    .simultaneousGesture(DragGesture(minimumDistance:4).onChanged { value in
                        if dragStart==nil { dragStart=patch.bands[i].gain; index=i }
                        let delta=Double(value.translation.height)/3.3
                        let valueDB=((dragStart ?? 0)-delta)*10
                        deck.library.current.bands[i].gain=min(12,max(-12,valueDB.rounded()/10))
                    }.onEnded { _ in dragStart=nil })
                    .accessibilityLabel("Band \(i+1), \(patch.bands[i].label), \(patch.bands[i].gain) dB")
                }
            }
            Text("Tap a band or drag its fader. Use the controls below for fine adjustments.").font(.caption).foregroundStyle(.secondary)
            BandControls(band:$deck.library.current.bands[index],number:index+1)
                .id(index)
            Button("Reset all bands") { deck.load(.flat) }
        }.plate()
    }
    private var tune: some View {
        VStack(alignment:.leading,spacing:14) {
            Text("Tune by ear").font(.headline)
            Text("Choose what you hear. Each tap adjusts nearby peaks. Your current mix is remembered on this phone.").font(.caption)
            HStack { Button("Too boomy"){deck.tune(90,-1)}; Button("Too thin"){deck.tune(90,1)} }
            HStack { Button("Vocals buried"){deck.tune(1600,1)}; Button("Too forward"){deck.tune(2400,-1)} }
            HStack { Button("Sharp S sounds"){deck.tune(6200,-1)}; Button("Too dull"){deck.tune(6500,0.5)} }
            Button("Undo / redo tuning"){deck.revert()}
            Button("Copy current mix to " + (deck.library.sideB ? "A" : "B")) { deck.library.other=patch }
            Text("Copy before tuning, then use A ⇄ B to compare.").font(.caption)
            Divider()
            Toggle("Auto headroom",isOn:$deck.library.current.auto)
            Text("Red preamp indicates possible clipping. Auto lowers gain when filters overlap.").font(.caption)
            Text(String(format:"Preamp ceiling  %.1f dB",patch.preamp))
            Slider(value:$deck.library.current.preamp,in:min(-24,patch.preamp)...0,step:0.5)
            Text(String(format:"Balance  %+.0f%%",patch.balance*100))
            Slider(value:$deck.library.current.balance,in:-1...1,step:0.01)
            Button("Center balance"){ deck.library.current.balance=0 }
        }.buttonStyle(.bordered).plate()
    }
    private var library: some View {
        VStack(alignment:.leading,spacing:12) {
            Text("My presets").font(.headline)
            if deck.library.saved.isEmpty { Text("Tap Save to keep a copy of your current settings.").font(.caption) }
            ForEach(deck.library.saved,id: \.name) { p in
                HStack {
                    Button(p.name){deck.load(p)}
                    Spacer()
                    Button(role:.destructive) { removeName=p.name } label:{Image(systemName:"trash")}
                }
            }
            Divider()
            Button("Import APO text"){music=false;picker=true}
            Button("Export APO file"){exporting=true}
            ShareLink(item:text){Label("Share filter text",systemImage:"square.and.arrow.up")}
            Text("Exports all ten filters and effective preamp. Balance and bypass stay local.").font(.caption)
        }.buttonStyle(.bordered).plate()
    }
}

struct BandControls: View {
    @Binding var band:Band
    let number:Int
    var body: some View {
        VStack(alignment:.leading,spacing:6) {
            Toggle("Band \(number)",isOn:$band.on)
            Picker("Type",selection:$band.type) {
                Text("Peak").tag(0);Text("Low shelf").tag(1);Text("High shelf").tag(2)
            }.pickerStyle(.segmented)
            Stepper(String(format:"Gain  %+.2f dB",band.gain),value:$band.gain,in:-12...12,step:0.1)
            Slider(value:$band.gain,in:-12...12,step:0.1)
            Stepper(String(format:"Frequency  %.1f Hz",band.hz),value:$band.hz,in:20...20000,step:1)
            Slider(value:Binding(get:{log10(band.hz/20)},set:{band.hz=min(20000,max(20,(20*pow(10,$0)).rounded()))}),in:0...3)
            Stepper(String(format:"Q  %.2f",band.q),value:$band.q,in:0.2...10,step:0.01)
            Slider(value:$band.q,in:0.2...10,step:0.01)
            Button("Zero gain"){band.gain=0}
        }.font(.system(.subheadline,design:.monospaced))
    }
}

struct TextPreset:FileDocument {
    static var readableContentTypes:[UTType] { [.plainText] }
    let text:String
    init(text:String){self.text=text}
    init(configuration:ReadConfiguration) throws {
        text=String(decoding:configuration.file.regularFileContents ?? Data(),as:UTF8.self)
    }
    func fileWrapper(configuration:WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents:Data(text.utf8))
    }
}
