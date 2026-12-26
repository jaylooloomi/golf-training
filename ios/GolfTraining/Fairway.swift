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
            .frame(maxWidth: .infinity, minHeight: 52)
            .foregroundStyle(primary ? Ink.base : .white)
            .background(primary ? Ink.lime : Ink.panel, in: RoundedRectangle(cornerRadius: 16))
            .opacity(configuration.isPressed ? 0.72 : 1)
    }
}

struct Kicker: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.system(.caption2, design: .monospaced, weight: .semibold))
            .tracking(1.2).foregroundStyle(Ink.dim)
    }
}

@main
struct Fairway: App {
    @StateObject private var library = Library()
    @StateObject private var sound = Soundscape()
    @Environment(\.scenePhase) private var phase
    var body: some Scene {
        WindowGroup {
            Dashboard().environmentObject(library).environmentObject(sound)
                .tint(Ink.lime).preferredColorScheme(.dark)
                .onChange(of: phase, initial: true) { _, phase in
                    sound.update(active: phase == .active)
                }
                .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)
                    .receive(on: DispatchQueue.main)) { sound.interruption($0) }
        }
    }
}

private struct Dashboard: View {
    @EnvironmentObject private var library: Library
    @EnvironmentObject private var sound: Soundscape
    @State private var history = false
    @State private var camera = false
    @State private var files = false
    @State private var selection: PhotosPickerItem?
    @State private var filter = "全部"
    @State private var showGuide = false
    @State private var scene = Demo.straight

    private var visible: [Shot] {
        history ? library.shots.filter { filter == "全部" || $0.club == filter } : Array(library.shots.prefix(3))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack {
                    Image(systemName: "flag.checkered").foregroundStyle(Ink.lime)
                    Text(history ? "練習紀錄" : "球道筆記").font(.title2.bold())
                    Spacer()
                    SoundButton()
                    Button {
                        history.toggle()
                    } label: {
                        Label(history ? "練習" : "紀錄", systemImage: history ? "arrow.left" : "clock.arrow.circlepath")
                            .font(.subheadline.weight(.medium)).padding(.horizontal, 15).padding(.vertical, 10)
                            .background(Ink.panel, in: Capsule())
                    }
                }
                if !history { practice }
                HStack {
                    Text(history ? "共 \(visible.count) 桿" : "最近擊球").font(.headline)
                    Spacer()
                    if history {
                        Menu {
                            Picker("篩選球桿", selection: $filter) {
                                ForEach(["全部"] + library.clubs, id: \.self) { Text($0) }
                            }
                        } label: { Label(filter, systemImage: "line.3.horizontal.decrease.circle") }
                    } else if library.shots.count > 3 {
                        Button("查看全部") { history = true }.font(.subheadline)
                    }
                }
                if visible.isEmpty {
                    Text(history ? "沒有符合條件的紀錄。" : "完成第一桿後，就能在這裡逐格回放。")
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
                        Text("逐格追蹤中").font(.headline)
                        Button("取消") { library.cancel() }
                    }.padding(36).background(Ink.panel, in: RoundedRectangle(cornerRadius: 24))
                }
            }
        }
        .fullScreenCover(isPresented: $camera, onDismiss: { sound.camera(false) }) { CameraView().environmentObject(library) }
        .fullScreenCover(item: $library.detail) { shot in Replay(shot: shot).environmentObject(library) }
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
        .alert("練習提示", isPresented: Binding(get: { !camera && library.error != nil }, set: {
            if !$0 { library.error = nil }
        })) {
            Button("知道了", role: .cancel) { }
        } message: { Text(library.error ?? "") }
    }

    private var practice: some View {
        VStack(alignment: .leading, spacing: 16) {
            ZStack(alignment: .bottomLeading) {
                RangeGraphic().clipShape(RoundedRectangle(cornerRadius: 24))
                VStack(alignment: .leading, spacing: 10) {
                    Kicker("PRACTICE   /   SANDBOX")
                    Menu {
                        Picker("切換模擬場景", selection: $scene) {
                            ForEach(Demo.allCases, id: \.self) { Text($0.rawValue) }
                        }
                    } label: {
                        HStack {
                            Text(scene.rawValue).font(.title.bold())
                            Image(systemName: "chevron.down.circle").font(.headline)
                        }.foregroundStyle(.white)
                    }
                    Text("沙盒 · 點選上方切換六種球況").font(.subheadline).foregroundStyle(Ink.dim)
                    Button {
                        let selected = scene
                        library.analyze(.sandbox, demo: selected) {
                            guard let url = Bundle.main.url(forResource: selected.file, withExtension: "mp4")
                            else { throw PracticeError.noVideo }
                            return try await Task.detached { try PickerMovie.copyMovie(url) }.value
                        }
                    } label: {
                        Label("播放並追蹤", systemImage: "play.fill").font(.subheadline.bold())
                            .foregroundStyle(Ink.lime).padding(.top, 14)
                    }
                }.padding(21)
            }.frame(minHeight: 180)
            HStack {
                Text("本次球桿").font(.headline)
                Spacer()
                Menu {
                    Picker("本次球桿", selection: $library.club) {
                        ForEach(library.clubs, id: \.self) { Text($0) }
                    }
                } label: {
                    HStack {
                        Text(library.club).font(.headline.monospaced())
                        Image(systemName: "chevron.up.chevron.down").font(.caption)
                    }.frame(minWidth: 70, minHeight: 42).padding(.horizontal, 6).background(Ink.panel, in: Capsule())
                }
            }
            Button { sound.camera(true); camera = true } label: {
                Label("開始拍攝", systemImage: "video.fill")
            }.buttonStyle(Action(primary: true))
            HStack(spacing: 10) {
                PhotosPicker(selection: $selection, matching: .videos, preferredItemEncoding: .current) {
                    Label("從相簿", systemImage: "photo.on.rectangle")
                }.buttonStyle(Action())
                Button { files = true } label: { Label("從檔案", systemImage: "folder") }.buttonStyle(Action())
            }
            DisclosureGroup("拍攝與匯入說明", isExpanded: $showGuide) {
                Text("手機直立固定在球的正後方，白球放在畫面下方中央，確認球與揮桿路徑清楚。匯入時選擇 60 秒內、僅一桿的原速直式影片。練習片段保存在此裝置，分享原片時請留意聲音及入鏡人員。")
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 8)
            }.font(.subheadline).foregroundStyle(Ink.dim)
        }
    }
}

private struct ShotCard: View {
    let shot: Shot
    var body: some View {
        HStack(spacing: 14) {
            Text(shot.club).font(.headline.monospaced()).foregroundStyle(Ink.lime)
                .frame(width: 50, height: 50).background(Ink.base, in: Circle())
            VStack(alignment: .leading, spacing: 6) {
                Text(shot.demo?.rawValue ?? shot.source.rawValue).font(.headline)
                Text(shot.date.formatted(date: .numeric, time: .shortened)).font(.caption).foregroundStyle(Ink.dim)
            }
            Spacer()
            Text("\(shot.tracked) 格").font(.caption.monospacedDigit()).foregroundStyle(Ink.dim)
            Image(systemName: "play.circle.fill").font(.title2).foregroundStyle(Ink.lime)
        }
        .padding(14).background(Ink.panel, in: RoundedRectangle(cornerRadius: 18))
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
