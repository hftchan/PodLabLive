import SwiftUI
import Combine

@main
struct PodLabLiveApp: App {
    var body: some Scene { WindowGroup { ProfileScreen().tint(.teal) } }
}

struct ProfileScreen: View {
    @StateObject private var io = AudioIO.shared
    private let refresh = Timer.publish(every: 0.3, on: .main, in: .common).autoconnect()
    private let names = ["Flat", "Neutral", "Harman 2025", "Neutral · Off mode"]
    private let notes = ["Volume reduction only", "ANC or Transparency", "ANC preference curve", "Noise control off"]

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Label(io.status, systemImage: io.running ? "waveform" : "headphones")
                    LabeledContent("Output", value: io.route)
                    LabeledContent("Media link", value: io.hasPeer ? "Connected" : "Waiting")
                    if io.hasPeer {
                        LabeledContent("Frames received", value: String(io.received))
                    }
                } footer: {
                    Text("Connect your AirPods first. Play music and select PodLab Live in Control Center’s output picker.")
                }
                Section {
                    ForEach(names.indices, id: \.self) { index in
                        Button {
                            io.profile = index
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(names[index]).font(.headline).foregroundStyle(.primary)
                                    Text(notes[index]).font(.subheadline).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if io.profile == index { Image(systemName: "checkmark.circle.fill") }
                            }
                        }
                        .accessibilityAddTraits(io.profile == index ? .isSelected : [])
                    }
                } header: {
                    Text("AirPods Pro 3")
                } footer: {
                    Text("All profiles keep the same −6 dB preamp. Flat removes the ten filters. Perceived loudness can still vary. Keep AirPods EQ on Recommended.")
                }
            }.navigationTitle("PodLab Live")
        }.onReceive(refresh) { _ in io.tick() }
    }
}
