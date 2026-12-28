import SwiftUI
import PhotosUI
import AVFoundation
import UniformTypeIdentifiers

enum Ink {
    static let base = Color(red: 0.035, green: 0.090, blue: 0.078)
    static let panel = Color(red: 0.079, green: 0.154, blue: 0.130)
    static let lime = Color(red: 0.795, green: 0.986, blue: 0.409)
    static let dim = Color(red: 0.660, green: 0.755, blue: 0.696)
    static let trace = Color(red: 1, green: 0.305, blue: 0.252)
}

struct Action: ButtonStyle {
    var primary = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.headline)
            .lineLimit(1).minimumScaleFactor(0.65)
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity).frame(height: 52)
            .foregroundStyle(primary ? Ink.base : .white)
            .background(primary ? Ink.lime : Ink.panel, in: RoundedRectangle(cornerRadius: 16))
            .opacity(configuration.isPressed ? 0.72 : 1)
    }
}

/// Keep icons anchored independently of the title's glyph width.
private struct ActionLabel: View {
    let title: String
    let symbol: String

    init(_ title: String, systemImage: String) {
        self.title = title
        symbol = systemImage
    }

    var body: some View {
        Text(title).compactLine().frame(maxWidth: .infinity)
            .padding(.horizontal, 25)
            .overlay(alignment: .leading) {
                Image(systemName: symbol).font(.body).frame(width: 24)
                    .accessibilityHidden(true)
            }
    }
}

private struct LanguageKey: EnvironmentKey {
    static let defaultValue = AppLanguage.zhHant
}

extension EnvironmentValues {
    var appLanguage: AppLanguage {
        get { self[LanguageKey.self] }
        set { self[LanguageKey.self] = newValue }
    }
}

/// Keep an existing view tree alive while the text, dates and numbers update.
/// Reading the preference at sheet roots also refreshes already presented sheets.
private struct LiveLanguage: ViewModifier {
    @AppStorage(AppLanguage.storageKey) var language: AppLanguage = .zhHant

    func body(content: Content) -> some View {
        content.environment(\.appLanguage, language).environment(\.locale, language.locale)
    }
}

extension View {
    func liveLanguage() -> some View { modifier(LiveLanguage()) }

    func compactLine() -> some View {
        lineLimit(1).minimumScaleFactor(0.62).allowsTightening(true)
    }
}

struct LanguageButton: View {
    @AppStorage(AppLanguage.storageKey) private var preference: AppLanguage = .zhHant
    @Environment(\.appLanguage) private var language

    var body: some View {
        Menu {
            ForEach(AppLanguage.allCases, id: \.self) { choice in
                Button { preference = choice } label: {
                    if choice == language { Label(choice.nativeName, systemImage: "checkmark") }
                    else { Text(choice.nativeName) }
                }
                .environment(\.locale, choice.locale)
                .accessibilityAddTraits(choice == language ? .isSelected : [])
            }
        } label: {
            Image(systemName: "globe").frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .accessibilityLabel(language.text(.language))
        .accessibilityValue(language.nativeName)
        .accessibilityIdentifier("language")
    }
}

/// Reserve space for the longest translation at this screen width and type size.
/// Only the visible paragraph participates in accessibility.
struct StableParagraph: View {
    @Environment(\.appLanguage) private var language
    let key: CopyKey
    var alignment: Alignment = .leading

    var body: some View {
        ZStack(alignment: alignment) {
            ForEach(AppLanguage.allCases, id: \.self) { choice in
                Text(choice.text(key)).fixedSize(horizontal: false, vertical: true)
                    .environment(\.locale, choice.locale)
                    .hidden().accessibilityHidden(true)
            }
            Text(language.text(key)).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: alignment)
    }
}

@main
struct Fairway: App {
    @StateObject private var library = Library()
    @StateObject private var sound = Soundscape()
    @Environment(\.scenePhase) private var phase
    var body: some Scene {
        WindowGroup {
            Dashboard().environmentObject(library).environmentObject(sound).liveLanguage()
                .tint(Ink.lime).preferredColorScheme(.dark)
                .onChange(of: phase, initial: true) { _, phase in
                    sound.update(active: phase == .active)
                }
                .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)
                    .receive(on: DispatchQueue.main)) { sound.interruption($0) }
        }
    }
}

struct Dashboard: View {
    @Environment(\.appLanguage) private var lang
    @EnvironmentObject private var library: Library
    @EnvironmentObject private var sound: Soundscape
    @State private var history = false
    @State private var camera = false
    @State private var files = false
    @State private var selection: PhotosPickerItem?
    @State private var filter = CopyKey.all.rawValue
    @State private var showGuide = false
    @State private var scene = Demo.straight

    private var visible: [Shot] {
        history ? library.shots.filter { filter == CopyKey.all.rawValue || $0.club == filter } : Array(library.shots.prefix(3))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                header
                if !history { practice }
                recentHeader
                if visible.isEmpty {
                    StableParagraph(key: history ? .none : .emptyLog)
                        .font(.subheadline).foregroundStyle(Ink.dim)
                }
                LazyVStack(spacing: 10) {
                    ForEach(visible) { shot in
                        Button { library.detail = shot } label: { ShotCard(shot: shot) }.buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, 20).padding(.vertical, 16)
        }
        .background(Ink.base.ignoresSafeArea())
        .disabled(library.loading)
        .overlay {
            if library.loading {
                ZStack {
                    Color.black.opacity(0.68).ignoresSafeArea()
                    VStack(spacing: 16) {
                        ProgressView().tint(Ink.lime)
                        Text(lang.text(.analyzing)).font(.headline).compactLine()
                        Button(lang.text(.cancel)) { library.cancel() }
                    }.frame(width: 204, height: 130).padding(16).background(Ink.panel, in: RoundedRectangle(cornerRadius: 24))
                }
            }
        }
        .fullScreenCover(isPresented: $camera, onDismiss: { sound.camera(false) }) { CameraView().environmentObject(library).liveLanguage() }
        .fullScreenCover(item: $library.detail) { shot in Replay(shot: shot).environmentObject(library).liveLanguage() }
        .fileImporter(isPresented: $files, allowedContentTypes: [.movie]) { result in
            switch result {
            case .success(let url):
                library.analyze(.file) {
                    try await Task.detached {
                        let scoped = url.startAccessingSecurityScopedResource()
                        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                        return try PickerMovie.copyMovie(url)
                    }.value
                }
            case .failure(let error): library.error = error.localizedDescription
            }
        }
        .onChange(of: selection) { _, item in
            guard let item else { return }
            selection = nil
            library.analyze(.file) {
                guard let movie = try await item.loadTransferable(type: PickerMovie.self) else {
                    throw PracticeError.noVideo
                }
                return movie.url
            }
        }
        .alert(lang.text(.notice), isPresented: Binding(get: { !camera && library.error != nil }, set: {
            if !$0 { library.error = nil }
        })) {
            Button(lang.text(.ok), role: .cancel) { }
        } message: { Text(lang.message(library.error ?? "")) }
    }

    private var header: some View {
        HStack(spacing: 0) {
            Image(systemName: "flag.checkered").foregroundStyle(Ink.lime)
                .padding(.trailing, 7).accessibilityHidden(true)
            Text(lang.text(history ? .history : .appTitle))
                .font(.title2.bold()).compactLine().frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
            LanguageButton().layoutProbe("language")
            SoundButton().layoutProbe("sound")
            Button { history.toggle() } label: {
                Image(systemName: history ? "arrow.left" : "clock.arrow.circlepath")
                    .font(.headline).frame(width: 44, height: 44)
                    .background(Ink.panel, in: Circle())
            }
            .accessibilityLabel(lang.text(history ? .practice : .history))
            .layoutProbe("history")
        }.frame(height: 44)
    }

    private var recentHeader: some View {
        HStack(spacing: 8) {
            Text(history ? lang.shots(visible.count) : lang.text(.recent))
                .font(.headline).compactLine().frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
            if history {
                Menu {
                    Picker(lang.text(.filter), selection: $filter) {
                        ForEach([CopyKey.all.rawValue] + library.clubs, id: \.self) { Text(lang.display($0)) }
                    }
                } label: {
                    HStack(spacing: 8) {
                        Text(lang.display(filter)).compactLine().frame(maxWidth: .infinity, alignment: .trailing)
                        Image(systemName: "line.3.horizontal.decrease.circle")
                    }.frame(width: 100, height: 44)
                }.accessibilityLabel(lang.text(.filter)).accessibilityValue(lang.display(filter))
            } else if library.shots.count > 3 {
                Button { history = true } label: {
                    Text(lang.text(.showAll)).font(.subheadline).compactLine()
                        .frame(width: 100, height: 44, alignment: .trailing)
                }
            }
        }
        .frame(maxWidth: .infinity).frame(height: 44)
        .layoutProbe("recent")
    }

    private var sandbox: some View {
        GeometryReader { geo in
            RangeGraphic().clipShape(RoundedRectangle(cornerRadius: 24)).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text(lang.text(.kicker)).font(.system(.caption2, design: .monospaced, weight: .semibold))
                    .tracking(1.1).foregroundStyle(Ink.dim).compactLine().frame(height: 22)
                Menu {
                    Picker(lang.text(.switchScene), selection: $scene) {
                        ForEach(Demo.allCases, id: \.self) { Text(lang.display($0.rawValue)) }
                    }
                } label: {
                    HStack(spacing: 8) {
                        Text(lang.display(scene.rawValue)).font(.title.bold()).compactLine()
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Image(systemName: "chevron.down.circle").font(.headline)
                    }
                    .foregroundStyle(.white)
                    .frame(width: geo.size.width * 0.66, height: 48, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .accessibilityLabel(lang.text(.switchScene)).accessibilityValue(lang.display(scene.rawValue))
                .layoutProbe("scene")
                Text(lang.text(.chooseScene)).font(.subheadline).foregroundStyle(Ink.dim)
                    .lineLimit(2).minimumScaleFactor(0.75)
                    .frame(width: geo.size.width * 0.66, height: 40, alignment: .topLeading)
                Button {
                    let selected = scene
                    library.analyze(.sandbox, demo: selected) {
                        guard let url = Bundle.main.url(forResource: selected.file, withExtension: "mp4")
                        else { throw PracticeError.noVideo }
                        return try await Task.detached { try PickerMovie.copyMovie(url) }.value
                    }
                } label: {
                    Label(lang.text(.start), systemImage: "play.fill").font(.subheadline.bold())
                        .compactLine().foregroundStyle(Ink.lime)
                        .frame(width: geo.size.width * 0.57, height: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }.layoutProbe("play")
            }.padding(.leading, 18).padding(.top, 16)
        }.frame(height: 186).layoutProbe("sandbox")
    }

    private var practice: some View {
        VStack(alignment: .leading, spacing: 16) {
            sandbox
            HStack(spacing: 8) {
                Text(lang.text(.club)).font(.headline).compactLine().frame(maxWidth: .infinity, alignment: .leading)
                Menu {
                    Picker(lang.text(.club), selection: $library.club) {
                        ForEach(library.clubs, id: \.self) { Text(lang.display($0)) }
                    }
                } label: {
                    HStack {
                        Text(lang.display(library.club)).font(.headline.monospaced()).compactLine()
                            .frame(maxWidth: .infinity)
                        Image(systemName: "chevron.up.chevron.down").font(.caption)
                    }.padding(.horizontal, 12).frame(width: 98, height: 44).background(Ink.panel, in: Capsule())
                }
                .accessibilityLabel(lang.text(.club)).accessibilityValue(lang.display(library.club))
                .layoutProbe("club")
            }.frame(height: 44)
            Button { sound.camera(true); camera = true } label: {
                ActionLabel(lang.text(.camera), systemImage: "video.fill")
            }.buttonStyle(Action(primary: true)).layoutProbe("camera")
            GeometryReader { geo in
                let half = (geo.size.width - 10) / 2
                HStack(spacing: 10) {
                    PhotosPicker(selection: $selection, matching: .videos, preferredItemEncoding: .current) {
                        ActionLabel(lang.text(.photos), systemImage: "photo.on.rectangle")
                    }.buttonStyle(Action()).frame(width: half, height: 52).layoutProbe("photos")
                    Button { files = true } label: {
                        ActionLabel(lang.text(.files), systemImage: "folder")
                    }.buttonStyle(Action()).frame(width: half, height: 52).layoutProbe("files")
                }
            }.frame(height: 52)
            Button { showGuide.toggle() } label: {
                HStack {
                    Text(lang.text(.guide)).compactLine()
                    Spacer(minLength: 8)
                    Image(systemName: showGuide ? "chevron.up" : "chevron.down")
                }
                .font(.subheadline).foregroundStyle(Ink.dim)
                .frame(maxWidth: .infinity).frame(height: 44).contentShape(Rectangle())
            }
            .accessibilityLabel(lang.text(.guide))
            .accessibilityValue(lang.text(showGuide ? .expanded : .collapsed))
            .layoutProbe("guide")
            if showGuide { StableParagraph(key: .tips).font(.subheadline).foregroundStyle(Ink.dim) }
        }
    }
}

private struct ShotCard: View {
    @Environment(\.appLanguage) private var lang
    let shot: Shot
    var body: some View {
        HStack(spacing: 10) {
            Text(lang.display(shot.club)).font(.subheadline.monospaced()).compactLine()
                .foregroundStyle(Ink.lime).padding(3).frame(width: 50, height: 50)
                .background(Ink.base, in: Circle())
            VStack(alignment: .leading, spacing: 5) {
                Text(lang.display(shot.demo?.rawValue ?? shot.source.rawValue))
                    .font(.headline).compactLine().frame(height: 23)
                Text(shot.date.formatted(Date.FormatStyle(date: .numeric, time: .shortened).locale(lang.locale)))
                    .font(.caption).foregroundStyle(Ink.dim).compactLine().frame(height: 18)
            }.frame(maxWidth: .infinity, alignment: .leading)
            Text(lang.frames(shot.tracked)).font(.caption.monospacedDigit()).foregroundStyle(Ink.dim)
                .compactLine().frame(width: 65, alignment: .trailing)
            Image(systemName: "play.circle.fill").font(.title2).foregroundStyle(Ink.lime).accessibilityHidden(true)
        }
        .padding(12).frame(height: 76).background(Ink.panel, in: RoundedRectangle(cornerRadius: 18))
    }
}

private struct RangeGraphic: View {
    var body: some View {
        Canvas { context, size in
            let w = size.width, h = size.height
            let flag = CGPoint(x: w * 0.83, y: h * 0.53)
            for index in 0..<12 {
                let r = CGFloat(index) * 18 + 26
                let oval = CGRect(x: flag.x - r, y: flag.y - 0.54 * r, width: r * 2, height: 1.08 * r)
                context.stroke(Path(ellipseIn: oval), with: .color(Ink.lime.opacity(0.13)), lineWidth: 1)
            }
            var pole = Path()
            pole.move(to: flag)
            pole.addLine(to: CGPoint(x: flag.x, y: flag.y - 47))
            context.stroke(pole, with: .color(.white), lineWidth: 1.5)
            var pennant = Path()
            pennant.move(to: CGPoint(x: flag.x, y: flag.y - 47))
            pennant.addLine(to: CGPoint(x: flag.x + 26, y: flag.y - 39))
            pennant.addLine(to: CGPoint(x: flag.x, y: flag.y - 31))
            pennant.closeSubpath()
            context.fill(pennant, with: .color(Ink.lime))
            var path = Path()
            path.move(to: CGPoint(x: w * 0.58, y: h + 5))
            path.addQuadCurve(to: CGPoint(x: flag.x - 5, y: flag.y + 10),
                              control: CGPoint(x: w * 0.73, y: h * 0.4))
            context.stroke(path, with: .color(.white), style: StrokeStyle(lineWidth: 2, dash: [4, 5]))
        }
        .background(LinearGradient(colors: [Ink.panel, Color(red: 0.10, green: 0.31, blue: 0.20)],
                                   startPoint: .leading, endPoint: .trailing))
        .overlay(LinearGradient(colors: [Ink.panel, Ink.panel.opacity(0.92), .clear, .clear],
                                startPoint: .leading, endPoint: .trailing))
    }
}

#if DEBUG
/// The hosted test enables this reader only on its own dashboard. The background
/// consumes no layout space; tagging the language proves that a switch took effect.
struct LayoutProbeKey: PreferenceKey {
    static let defaultValue: [String: CGRect] = [:]
    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, next in next })
    }
}

private struct MeasuringControls: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var measuringControls: Bool {
        get { self[MeasuringControls.self] }
        set { self[MeasuringControls.self] = newValue }
    }
}

private struct ControlBounds: View {
    @Environment(\.measuringControls) var enabled
    @Environment(\.appLanguage) var language
    let name: String

    var body: some View {
        if enabled {
            GeometryReader { proxy in
                Color.clear.preference(key: LayoutProbeKey.self, value: [
                    language.rawValue + "/" + name: proxy.frame(in: .named("practiceLayout"))
                ])
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}
#endif

extension View {
    func layoutProbe(_ name: String) -> some View {
        #if DEBUG
        background(ControlBounds(name: name))
        #else
        self
        #endif
    }
}
