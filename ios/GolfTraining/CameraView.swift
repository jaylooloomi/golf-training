import SwiftUI
import AVFoundation

struct CameraView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @Environment(\.openURL) private var openURL
    @EnvironmentObject private var library: Library
    @StateObject private var camera = Camera()
    @State private var attempt = 0
    @State private var limit = 120
    var body: some View {
        VStack(spacing: 16) {
            HStack {
                Button { dismiss() } label: {
                    Image(systemName: "xmark").frame(width: 44, height: 44)
                }.accessibilityLabel("結束練習")
                .disabled(camera.status == "已偵測擊球" && camera.failure == nil)
                Spacer()
                Text("\(library.club)    /    \(camera.count) 桿").font(.headline.monospacedDigit())
                Spacer()
                Text(camera.rate == 0 ? "準備中" : "\(camera.rate) fps")
                    .font(.caption.monospacedDigit()).foregroundStyle(Ink.dim)
            }
            if let failure = camera.failure {
                Spacer()
                Image(systemName: "video.slash").font(.largeTitle).foregroundStyle(Ink.lime)
                Text(library.error ?? failure.localizedDescription)
                    .multilineTextAlignment(.center).padding(.horizontal, 12)
                if failure == .denied, let settings = URL(string: UIApplication.openSettingsURLString) {
                    Button("開啟設定") { openURL(settings) }.buttonStyle(Action(primary: true))
                }
                Button("再試一次") { restart(limit) }.buttonStyle(Action())
                if limit > 60, failure != .denied {
                    Button("改用 60 fps") { restart(60) }.buttonStyle(Action())
                }
                Spacer()
            } else {
                Spacer(minLength: 0)
                Color.black.aspectRatio(9.0 / 16.0, contentMode: .fit)
                    .overlay {
                        Preview(session: camera.session, rate: camera.rate)
                        TargetGuide().allowsHitTesting(false)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 24))
                HStack(spacing: 8) {
                    Circle().fill(camera.status == "已偵測擊球" ? Ink.trace : Ink.lime).frame(width: 9, height: 9)
                    Text(camera.status).font(.headline)
                }
                Text("保持手機直立，將白球對準下方圓圈。\n每次擊球後會自動存檔，請等待提示再繼續。")
                    .multilineTextAlignment(.center).font(.footnote).foregroundStyle(Ink.dim)
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 18)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Ink.base.ignoresSafeArea())
        .task(id: attempt) { await camera.start(library, limit: limit) }
        .onDisappear { camera.stop(); UIApplication.shared.isIdleTimerDisabled = false }
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onChange(of: phase) { _, value in
            if value == .background { camera.interrupt() }
        }
        .onReceive(NotificationCenter.default.publisher(for: AVCaptureSession.wasInterruptedNotification,
                                                        object: camera.session)
            .receive(on: DispatchQueue.main)) { _ in camera.interrupt() }
        .onReceive(NotificationCenter.default.publisher(for: AVCaptureSession.runtimeErrorNotification,
                                                        object: camera.session)
            .receive(on: DispatchQueue.main)) { _ in camera.interrupt() }
    }

    private func restart(_ rate: Int) {
        library.error = nil
        limit = rate
        attempt += 1
    }
}

private struct TargetGuide: View {
    var body: some View {
        GeometryReader { geo in
            let x = geo.size.width / 2
            let y = geo.size.height * 0.73
            Path { path in
                path.move(to: CGPoint(x: x, y: geo.size.height * 0.28))
                path.addLine(to: CGPoint(x: x, y: y - 22))
            }.stroke(.white.opacity(0.72), style: StrokeStyle(lineWidth: 1, dash: [6, 6]))
            Circle().stroke(Ink.lime, lineWidth: 2).frame(width: 42, height: 42).position(x: x, y: y)
            Text("目標線").font(.caption2).padding(6).background(.black.opacity(0.5), in: Capsule())
                .position(x: x, y: geo.size.height * 0.24)
        }
    }
}

private struct Preview: UIViewRepresentable {
    let session: AVCaptureSession
    let rate: Int
    final class Surface: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var preview: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }
    func makeUIView(context: Context) -> Surface {
        let view = Surface()
        view.preview.videoGravity = .resizeAspect
        return view
    }
    func updateUIView(_ view: Surface, context: Context) {
        guard rate > 0 else { return }
        if view.preview.session !== session { view.preview.session = session }
        if let link = view.preview.connection, link.isVideoRotationAngleSupported(90) {
            link.videoRotationAngle = 90
        }
    }
}
