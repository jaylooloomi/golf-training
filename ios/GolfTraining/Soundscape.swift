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
    @Environment(\.appLanguage) private var lang
    @State private var panel = false
    var body: some View {
        Button { panel = true } label: {
            Image(systemName: sound.options.enabled ? "speaker.wave.2.fill" : "speaker.slash")
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .accessibilityLabel(lang.text(.volume))
        .sheet(isPresented: $panel) { SoundPanel(sound: sound).liveLanguage() }
    }
}

struct SoundPanel: View {
    @ObservedObject var sound: Soundscape
    @Environment(\.appLanguage) private var lang
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle(isOn: $sound.options.enabled) {
                        Text(lang.text(.soundOn)).compactLine()
                    }.frame(height: 44)
                    SliderRow(title: lang.text(.musicLevel), icon: "music.note", level: $sound.options.music)
                    SliderRow(title: lang.text(.airLevel), icon: "wind", level: $sound.options.air)
                } footer: {
                    if sound.problem != nil { StableParagraph(key: .audioError).foregroundStyle(.orange) }
                    else { StableParagraph(key: .audioNote) }
                }
                Section {
                    ForEach(Track.allCases, id: \.self) { track in
                        trackButton(track)
                    }
                } header: {
                    Text(lang.text(.tracks)).compactLine().frame(height: 20)
                }
            }
            .scrollContentBackground(.hidden).background(Ink.base)
            .navigationTitle(lang.text(.music))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { LanguageButton() }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { dismiss() } label: { Text(lang.text(.done)).compactLine().frame(width: 55, height: 44) }
                }
            }
        }.tint(Ink.lime).preferredColorScheme(.dark)
    }

    private func trackButton(_ track: Track) -> some View {
        let selected = track == sound.options.track
        return Button {
            sound.options.track = track
            if sound.options.music == 0 { sound.options.music = 0.32 }
            sound.options.enabled = true
        } label: {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(lang.display(track.title)).foregroundStyle(.primary).compactLine().frame(height: 25)
                    Text(lang.display(track.description)).font(.caption).foregroundStyle(Ink.dim)
                        .lineLimit(2).minimumScaleFactor(0.7).frame(height: 34, alignment: .top)
                }.frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(selected ? Ink.lime : Ink.dim).frame(width: 24)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct SliderRow: View {
    @Environment(\.appLanguage) private var lang
    let title: String
    let icon: String
    @Binding var level: Double
    var body: some View {
        let value = level.formatted(.percent.precision(.fractionLength(0)).locale(lang.locale))
        VStack {
            HStack {
                Label(title, systemImage: icon).compactLine()
                Spacer(minLength: 4)
                Text(value).monospacedDigit().compactLine().frame(width: 62, alignment: .trailing)
            }.frame(height: 26).accessibilityHidden(true)
            Slider(value: $level, in: 0...1, step: 0.01)
                .accessibilityLabel(title).accessibilityValue(value)
        }
    }
}
