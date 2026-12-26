// Run on Linux or macOS. Tests the same pre/post-roll and timeline as the app.
import Foundation

struct Fake: TimedFrame {
    let seconds: Double
    let keyframe: Bool
    var observed = false
    func droppingObservation() -> Fake { Fake(seconds: seconds, keyframe: keyframe) }
}

for fps in [30, 60, 120] {
    var ring = RollingVideo<Fake>()
    var completed = 0
    for i in 0...fps * 5 {
        let time = Double(i) / Double(fps)
        let hit = i == fps + 2 || i == fps * 2 + 6
        let frame = Fake(seconds: time, keyframe: i % (fps / 4) == 0, observed: hit)
        guard let clip = try ring.append(frame, hit: hit, fps: fps) else { continue }
        let start = clip.frames.first!
        precondition(start.keyframe)
        if completed == 0 { precondition(start.seconds <= clip.impact - 0.6) }
        precondition(clip.frames.last!.seconds >= clip.impact + 1)
        precondition(clip.frames.filter { $0.observed }.count == 1)
        precondition(ring.impact == nil)
        completed += 1
    }
    precondition(completed == 2)
}
var broken = RollingVideo<Fake>()
let frame = Fake(seconds: 2, keyframe: true)
_ = try broken.append(frame, hit: false, fps: 120)
do {
    _ = try broken.append(frame, hit: false, fps: 120)
    fatalError("Duplicate PTS accepted")
} catch PracticeError.encoding { }

let pts = [0.0, 0.0083333, 0.033333, 0.041666]
let samples = pts.map { Sample(time: $0, ball: nil) }
let shot = Shot(id: UUID(), date: Date(), club: "D", source: .sandbox, filename: "sample.mp4",
                width: 1080, height: 1920, frames: samples, impact: 0.0083333, demo: .empty)
let copy = try JSONDecoder().decode(Shot.self, from: JSONEncoder().encode(shot))
precondition(copy.demo == .empty && copy.tracked == 0)
precondition(copy.index(at: -1) == 0 && copy.index(at: 0.025) == 1 && copy.index(at: 2) == 3)
for (n, t) in pts.enumerated() { precondition(copy.index(at: t) == n) }

let rotation = try Rotation(width: 3, height: 2, a: 0, b: 1, c: -1, d: 0)
let input: [UInt8] = [1, 2, 3, 255, 4, 5, 6, 255]
var out = [UInt8](repeating: 0, count: 6)
rotation.copy(input, stride: 4, into: &out)
precondition(out == [4, 1, 5, 2, 6, 3])
print("PASS: two-shot recording at 30/60/120 fps, invalid PTS, replay timing, JSON and rotation")
