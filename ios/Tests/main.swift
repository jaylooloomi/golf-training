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

// Low-space write rejection must never prevent reopening or clearing history.
func checkHistory() throws {
    let manager = FileManager.default
    let folder = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? manager.removeItem(at: folder) }
    let firstLaunch = try Storage.history(at: folder)
    precondition(firstLaunch.records.isEmpty && !manager.fileExists(atPath: folder.path))
    let saved = Shot(id: UUID(), date: Date(), club: "D", source: .camera, filename: "clip.mov",
                     width: 1080, height: 1920, frames: samples, impact: pts[1])
    let directory = folder.appendingPathComponent(saved.id.uuidString)
    try manager.createDirectory(at: directory, withIntermediateDirectories: true)
    try JSONEncoder().encode(saved).write(to: directory.appendingPathComponent("shot.json"))
    try Data([1]).write(to: directory.appendingPathComponent(saved.filename))
    try manager.createDirectory(at: folder.appendingPathComponent("incomplete"), withIntermediateDirectories: true)
    for (bytes, extra) in [(99_999_999, 0), (100_000_100, 101)] {
        do {
            try Storage.checkSpace(available: Int64(bytes), extra: Int64(extra))
            fatalError("Insufficient space accepted")
        } catch PracticeError.disk { }
    }
    try Storage.checkSpace(available: 100_000_100, extra: 100)
    let history = try Storage.history(at: folder)
    precondition(history.records.map(\.id) == [saved.id] && history.skipped == 1)
    try manager.removeItem(at: directory)
    let cleared = try Storage.history(at: folder)
    precondition(cleared.records.isEmpty && cleared.skipped == 1)
}
try checkHistory()
print("PASS: low space, incomplete record, read-only startup and history cleanup")

var imported = ImportedHit()
try imported.register(at: 1.25)
do {
    try imported.register(at: 3.25)
    fatalError("Two swings imported as one")
} catch PracticeError.multipleHits { }
precondition(imported.time == 1.25)
let transform = try Rotation.coefficients([0.000001, 1, -1, 0])
precondition(transform == (0, 1, -1, 0))
for matrix: [CGFloat] in [[.nan, 0, 0, 1], [1.25, 0, 0, 1.25], [0.985, 0.174, -0.174, 0.985]] {
    do {
        _ = try Rotation.coefficients(matrix)
        fatalError("Unsupported transform accepted")
    } catch PracticeError.transform { }
}
print("PASS: single-shot import, near-orthogonal, tilted and scaled video transforms")

func checkListeningOptions() {
    let suite = UUID().uuidString
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    var state = ListeningOptions.load(from: defaults)
    precondition(!state.enabled && Track.allCases.count == 5)
    for track in Track.allCases {
        state.enabled = true
        state.track = track
        state.save(to: defaults)
        precondition(ListeningOptions.load(from: defaults) == state)
        for active in [false, true] {
            for filming in [false, true] {
                for interrupted in [false, true] {
                    let plays = state.audible(active: active, filming: filming, interrupted: interrupted)
                    precondition(plays == (active && !filming && !interrupted))
                }
            }
        }
    }
    state.music = 0
    precondition(state.audible(active: true, filming: false, interrupted: false))
    state.air = 0
    precondition(!state.audible(active: true, filming: false, interrupted: false))
    state.music = 0.5
    precondition(state.audible(active: true, filming: false, interrupted: false))
    state.enabled = false
    precondition(!state.audible(active: true, filming: false, interrupted: false))
    state.air = 2
    state.save(to: defaults)
    precondition(ListeningOptions.load(from: defaults) == ListeningOptions())
}
checkListeningOptions()
print("PASS: five soundtrack choices, saved levels, mute, camera and interruption policy")

func checkLanguages() {
    let id = UUID().uuidString
    let defaults = UserDefaults(suiteName: id)!
    defer { defaults.removePersistentDomain(forName: id) }
    defaults.set("unsupported", forKey: AppLanguage.storageKey)
    precondition(AppLanguage.load(from: defaults) == .zhHant)

    let languages = AppLanguage.allCases
    precondition(languages.map(\.nativeName) == ["繁體中文", "English", "日本語", "한국어"])
    precondition(Set(languages.map { $0.text(.appTitle) }).count == 4)
    let errors: [PracticeError] = [.noVideo, .portrait, .length, .multipleHits, .transform, .noHit,
                                   .badFrame, .camera, .denied, .disk, .encoding, .hot, .interrupted]
    let stored = Demo.allCases.map(\.rawValue) + [Source.camera, .sandbox, .file].map(\.rawValue)
    let labels = stored + Track.allCases.flatMap { [$0.title, $0.description] } + errors.map(\.rawValue)
    for key in CopyKey.allCases {
        for language in languages {
            let value = language.text(key)
            precondition(!value.isEmpty && value.filter { $0 == "%" }.count == key.rawValue.filter { $0 == "%" }.count)
        }
    }
    for language in languages {
        language.save(to: defaults)
        precondition(AppLanguage.load(from: defaults) == language)
        for label in labels {
            precondition(CopyKey(rawValue: label) != nil)
            precondition(language == .zhHant || language.display(label) != label)
        }
        precondition(language.display("7I") == "7I")
        precondition(language.format(.frameNumber, 2, 108).contains("108"))
        precondition(language.format(.seconds, -0.126).contains("126"))
        precondition(language.frames(100).contains("100"))
        precondition(language.frames(1, tracked: true).contains("1"))
        precondition(language.shots(0).contains("0"))
    }
}
checkLanguages()
print("PASS: four live languages, display strings, persisted preference, legacy identifiers and errors")
