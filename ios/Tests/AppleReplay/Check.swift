// Run from the repository root on macOS. Use the production video importer
// and compare against the independent in-frame centres of the six demo films.
import Foundation
#if os(iOS)
@testable import GolfTraining
#endif

struct ReferenceClip: Decodable {
    struct Truth: Decodable {
        struct Point: Decodable {
            let t: Double
            let x, y: Double?
            let visible: Bool
        }
        let impact: Double?
        let frames: [Point]
    }
    let video: String
    let truth: Truth

    func validate(_ shot: Shot) throws {
        guard shot.frames.count == truth.frames.count else { throw PracticeError.badFrame }
        var eligible = 0, correct = 0
        for (frame, ref) in zip(shot.frames, truth.frames) {
            guard abs(frame.time - ref.t) < 0.0001 else { throw PracticeError.badFrame }
            guard let t = truth.impact, ref.visible, ref.t >= t, ref.t <= t + 0.5,
                  let x = ref.x, let y = ref.y else { continue }
            eligible += 1
            if let p = frame.ball, hypot(p.x-x, p.y-y) <= 5 { correct += 1 }
        }
        if let impact = truth.impact {
            guard abs(impact-shot.impact) <= 0.1, eligible > 0, correct * 10 >= eligible * 9
            else { throw PracticeError.noHit }
        } else if shot.tracked != 0 {
            throw PracticeError.badFrame
        }
        print("PASS", video, correct, "of", eligible, "visible samples")
    }
}

extension ReferenceClip {
    static func load(_ file: URL) throws -> [Self] {
        let data = try String(contentsOf: file, encoding: .utf8)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let prefix = "window.CASES="
        guard data.hasPrefix(prefix), data.hasSuffix(";") else { throw PracticeError.noVideo }
        let json = Data(data.dropFirst(prefix.count).dropLast().utf8)
        let clips = try JSONDecoder().decode([ReferenceClip].self, from: json)
        guard clips.count == 6 else { throw PracticeError.noVideo }
        return clips
    }
}

#if !os(iOS)
@main
enum AppleReplay {
    static func main() async throws {
        let base = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        let viewer = base.appendingPathComponent("viewer")
        let clips = try ReferenceClip.load(viewer.appendingPathComponent("data.js"))
        for clip in clips {
            #if canImport(AVFoundation)
            let url = clip.video == "straight.mp4" ? base.appendingPathComponent("ios/Resources/Practice.mp4")
                : viewer.appendingPathComponent(clip.video)
            let shot = try await Analyzer.scan(url, club: "D", source: .sandbox)
            #else
            // Linux: compare Swift's pixel-stream replay, without Apple APIs.
            struct Result: Decodable { let samples: [Sample]; let hits: [Double] }
            let path = base.appendingPathComponent(".build/" + clip.video + ".json")
            let result = try JSONDecoder().decode(Result.self, from: Data(contentsOf: path))
            let shot = Shot(id: UUID(), date: Date(), club: "D", source: .sandbox, filename: clip.video,
                            width: 1080, height: 1920, frames: result.samples, impact: result.hits.first ?? 0)
            #endif
            try clip.validate(shot)
        }
    }
}
#endif
