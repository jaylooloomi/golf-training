import AVFoundation
import SwiftUI

struct Replay: View {
    let shot: Shot
    @EnvironmentObject private var library: Library
    @Environment(\.dismiss) private var dismiss
    @StateObject private var playback = Playback()
    @State private var trail = true
    @State private var confirm = false
    private var index: Int { shot.index(at: playback.time) }

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.left").frame(width: 40, height: 40)
                }.accessibilityLabel("返回")
                Text("\(shot.demo?.rawValue ?? shot.source.rawValue)   /   \(shot.club)").font(.headline)
                Spacer()
                SoundButton()
                ShareLink(item: shot.video) {
                    Image(systemName: "square.and.arrow.up").frame(width: 40, height: 40)
                }.accessibilityLabel("分享原始影片")
                if shot.demo != .empty {
                    Button { confirm = true } label: {
                        Image(systemName: "trash").frame(width: 40, height: 40)
                    }.accessibilityLabel("刪除這一桿")
                }
            }
            Color.black.aspectRatio(shot.aspect, contentMode: .fit)
                .overlay {
                    MovieSurface(player: playback.player)
                    if trail { Trail(shot: shot, index: index) }
                }
                .overlay(alignment: .topLeading) {
                    Text(shot.demo == .empty ? "正確排除空揮 · 未存檔" : "追蹤 \(shot.tracked) 格").font(.caption.bold().monospacedDigit())
                        .padding(8).background(.black.opacity(0.64), in: Capsule()).padding(10)
                }
                .clipShape(RoundedRectangle(cornerRadius: 18))
                .onTapGesture { playback.toggle(shot) }
            HStack {
                Text("\(index + 1) / \(shot.frames.count) 格")
                Spacer()
                Text(String(format: "%+.3f 秒", playback.time - shot.impact))
                Spacer()
                Button(shot.demo == .empty ? "回到開頭" : "回到擊球") { playback.seek(shot.impact) }.fontWeight(.bold)
            }.font(.caption.monospacedDigit())
            Slider(value: Binding(get: { min(shot.lastTime, max(0, playback.time)) },
                set: { seconds in playback.seek(shot.frames[shot.index(at: seconds)].time) }),
                in: 0...max(shot.lastTime, 0.001)).accessibilityLabel("逐格回放")
            HStack {
                Button { trail.toggle() } label: {
                    Image(systemName: "point.topleft.down.to.point.bottomright.curvepath")
                        .foregroundStyle(trail ? Ink.trace : Ink.dim).frame(width: 42, height: 44)
                }.accessibilityLabel(trail ? "隱藏紅線" : "顯示紅線")
                Spacer()
                Button { step(-1) } label: {
                    Image(systemName: "backward.frame.fill").frame(width: 42, height: 44)
                }.accessibilityLabel("上一格")
                Button { playback.toggle(shot) } label: {
                    Image(systemName: playback.playing ? "pause.fill" : "play.fill")
                        .frame(width: 52, height: 52).foregroundStyle(Ink.base).background(Ink.lime, in: Circle())
                }.accessibilityLabel(playback.playing ? "暫停" : "播放")
                Button { step(1) } label: {
                    Image(systemName: "forward.frame.fill").frame(width: 42, height: 44)
                }.accessibilityLabel("下一格")
                Spacer()
                Menu {
                    ForEach([0.125, 0.25, 0.5, 1.0], id: \.self) { rate in
                        Button(String(format: "%g×", rate)) { playback.setSpeed(Float(rate)) }
                    }
                } label: {
                    Text(String(format: "%g×", playback.speed)).font(.subheadline.monospacedDigit())
                        .frame(minWidth: 52, minHeight: 44)
                }.accessibilityLabel("播放速度")
            }
            Text("紅線僅標示影像中追蹤到的球。分享會匯出原片。")
                .font(.caption).multilineTextAlignment(.center).foregroundStyle(Ink.dim)
        }
        .padding(.horizontal, 18).padding(.bottom, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Ink.base.ignoresSafeArea())
        .onAppear { playback.open(shot) }
        .onDisappear { playback.close() }
        .onReceive(NotificationCenter.default.publisher(for: AVPlayerItem.didPlayToEndTimeNotification)) { event in
            if let item = event.object as? AVPlayerItem, item === playback.player.currentItem {
                playback.playing = false
                playback.time = shot.lastTime
            }
        }
        .alert("無法播放這段影片", isPresented: $playback.failed) {
            Button("返回") { dismiss() }
        }
        .confirmationDialog("移除此裝置上的影片與追蹤紀錄？", isPresented: $confirm, titleVisibility: .visible) {
            Button("刪除這一桿", role: .destructive) {
                playback.close()
                dismiss()
                library.delete(shot)
            }
            Button("取消", role: .cancel) { }
        }
    }

    private func step(_ amount: Int) {
        let next = min(shot.frames.count - 1, max(0, index + amount))
        playback.seek(shot.frames[next].time)
    }
}

private final class Playback: ObservableObject {
    let player = AVPlayer()
    @Published var time = 0.0
    @Published var playing = false
    @Published var failed = false
    @Published var speed: Float = 0.25
    private var observer: Any?
    private var status: NSKeyValueObservation?

    func open(_ shot: Shot) {
        close()
        let item = AVPlayerItem(url: shot.video)
        player.isMuted = true
        player.replaceCurrentItem(with: item)
        observer = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 120),
                                                   queue: .main) { [weak self] stamp in
            guard let self, self.playing, stamp.seconds.isFinite else { return }
            self.time = min(stamp.seconds, shot.lastTime)
        }
        status = item.observe(\.status, options: [.initial, .new]) { [weak self] item, _ in
            DispatchQueue.main.async {
                guard let self, self.player.currentItem === item else { return }
                if item.status == .failed { self.failed = true }
                if item.status == .readyToPlay {
                    self.seek(max(0, shot.impact - 0.25))
                    self.play()
                }
            }
        }
    }

    func close() {
        player.pause()
        playing = false
        status = nil
        if let observer { player.removeTimeObserver(observer); self.observer = nil }
        player.replaceCurrentItem(with: nil)
    }

    func seek(_ seconds: Double) {
        playing = false
        player.pause()
        time = max(0, seconds)
        // Round toward the frame interior, even when imported PTS use a different scale.
        let stamp = CMTime(seconds: time + 0.00001, preferredTimescale: 1_000_000)
        player.seek(to: stamp, toleranceBefore: .zero, toleranceAfter: .zero)
    }

    func toggle(_ shot: Shot) {
        if playing {
            player.pause()
            playing = false
        } else {
            if time >= shot.lastTime { seek(0) }
            play()
        }
    }

    func setSpeed(_ value: Float) {
        speed = value
        if playing { play() }
    }

    private func play() {
        playing = true
        player.playImmediately(atRate: speed)
    }
}

private struct MovieSurface: UIViewRepresentable {
    let player: AVPlayer
    final class Surface: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
    }
    func makeUIView(context: Context) -> Surface {
        let view = Surface()
        let layer = view.layer as! AVPlayerLayer
        layer.videoGravity = .resizeAspect
        layer.player = player
        return view
    }
    func updateUIView(_ view: Surface, context: Context) {}
}

private struct Trail: View {
    let shot: Shot
    let index: Int
    var body: some View {
        Canvas { context, size in
            var path = Path()
            var prev: Double?
            var current: CGPoint?
            let sx = size.width / CGFloat(shot.width)
            let sy = size.height / CGFloat(shot.height)
            for sample in shot.frames.prefix(index + 1) {
                guard let ball = sample.ball else {
                    prev = nil
                    current = nil
                    continue
                }
                let point = CGPoint(x: (CGFloat(ball.x) + 0.5) * sx, y: (CGFloat(ball.y) + 0.5) * sy)
                if let time = prev, sample.time - time < 0.05 { path.addLine(to: point) }
                else { path.move(to: point) }
                prev = sample.time
                current = point
            }
            context.stroke(path, with: .color(Ink.trace),
                           style: StrokeStyle(lineWidth: 3.3, lineCap: .round, lineJoin: .round))
            if let current {
                let rect = CGRect(x: current.x - 4, y: current.y - 4, width: 8, height: 8)
                context.fill(Path(ellipseIn: rect), with: .color(Ink.trace))
                context.stroke(Path(ellipseIn: rect), with: .color(.white), lineWidth: 1.5)
            }
        }.allowsHitTesting(false)
    }
}
