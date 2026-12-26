import SwiftUI
import AVFoundation

/// Keep the two loops independent. The camera never receives either player.
@MainActor
final class Soundscape: ObservableObject {
    @Published var options = ListeningOptions.load() {
        didSet {
            options.save()
            refresh()
        }
    }
    @Published private(set) var problem: String?
    private var music: AVAudioPlayer?
    private var air: AVAudioPlayer?
    private var current: Track?
    private var isActive = false
    private var filming = false
    private var interrupted = false
    private var sessionActive = false

    func update(active: Bool) {
        isActive = active
        refresh()
    }

    func camera(_ camera: Bool) {
        filming = camera
        refresh()
    }

    func interruption(_ event: Notification) {
        guard let info = event.userInfo, let type = info[AVAudioSessionInterruptionTypeKey] as? UInt else { return }
        interrupted = type == AVAudioSession.InterruptionType.began.rawValue
        if !interrupted {
            let flags = AVAudioSession.InterruptionOptions(rawValue: info[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0)
            if !flags.contains(.shouldResume) { options.enabled = false }
        }
        refresh()
    }

    private func player(_ key: String) throws -> AVAudioPlayer {
        guard let url = Bundle.main.url(forResource: key, withExtension: "m4a") else {
            throw CocoaError(.fileNoSuchFile)
        }
        let player = try AVAudioPlayer(contentsOf: url)
        player.numberOfLoops = -1
        player.volume = 0
        return player
    }

    private func apply(_ level: Double, to player: AVAudioPlayer?) throws {
        guard let player else { return }
        if level == 0 { player.pause(); return }
        if !player.isPlaying {
            player.volume = 0
            guard player.play() else { throw CocoaError(.fileReadUnknown) }
        }
        player.setVolume(Float(level), fadeDuration: 0.18)
    }

    private func pause() {
        music?.pause()
        air?.pause()
        if sessionActive {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            sessionActive = false
        }
    }

    private func refresh() {
        problem = nil
        guard options.audible(active: isActive, filming: filming, interrupted: interrupted) else {
            pause()
            return
        }
        do {
            if !sessionActive {
                let session = AVAudioSession.sharedInstance()
                try session.setCategory(.ambient, mode: .default)
                try session.setActive(true)
                sessionActive = true
            }
            if current != options.track {
                music?.stop()
                music = nil
                current = options.track
            }
            if options.music > 0 && music == nil { music = try player(options.track.rawValue) }
            if options.air > 0 && air == nil { air = try player("F") }
            try apply(options.music, to: music)
            try apply(options.air, to: air)
        } catch {
            pause()
            problem = "無法播放配樂，請確認音訊裝置後重新開啟聲音。"
        }
    }
}

struct SoundButton: View {
    @EnvironmentObject private var sound: Soundscape
    @State private var panel = false
    var body: some View {
        Button { panel = true } label: {
            Image(systemName: sound.options.enabled ? "speaker.wave.2.fill" : "speaker.slash")
                .frame(width: 40, height: 44)
        }
        .accessibilityLabel("練習配樂與音量")
        .sheet(isPresented: $panel) { SoundPanel(sound: sound) }
    }
}

struct SoundPanel: View {
    @ObservedObject var sound: Soundscape
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("開啟聲音", isOn: $sound.options.enabled)
                    SliderRow(title: "背景音樂", icon: "music.note", level: $sound.options.music)
                    SliderRow(title: "林間微風", icon: "wind", level: $sound.options.air)
                } footer: {
                    if let problem = sound.problem { Text(problem).foregroundStyle(.orange) }
                    else { Text("可單獨播放風聲和鳥鳴。錄影或離開 App 時暫停，聲音不會加入匯出的影片。") }
                }
                Section("情境音樂") {
                    ForEach(Track.allCases, id: \.self) { track in
                        Button {
                            sound.options.track = track
                            if sound.options.music == 0 { sound.options.music = 0.32 }
                            sound.options.enabled = true
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(track.title).foregroundStyle(.primary)
                                    Text(track.description).font(.caption).foregroundStyle(Ink.dim)
                                }
                                Spacer()
                                if track == sound.options.track {
                                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Ink.lime)
                                }
                            }
                        }.buttonStyle(.plain)
                    }
                }
            }
            .scrollContentBackground(.hidden).background(Ink.base)
            .navigationTitle("練習配樂")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("完成") { dismiss() } }
        }.tint(Ink.lime).preferredColorScheme(.dark)
    }
}

private struct SliderRow: View {
    let title: String
    let icon: String
    @Binding var level: Double
    var body: some View {
        VStack {
            HStack {
                Label(title, systemImage: icon)
                Spacer()
                Text(level.formatted(.percent.precision(.fractionLength(0)))).monospacedDigit()
            }
            Slider(value: $level, in: 0...1, step: 0.01).accessibilityLabel(title)
        }
    }
}
