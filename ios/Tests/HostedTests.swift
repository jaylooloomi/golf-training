import SwiftUI
import UIKit
import AVFoundation
import XCTest
@testable import GolfTraining

// Runs inside GolfTraining.app. Only the XCTest bundle contains reference labels.
final class HostedTests: XCTestCase {
    @MainActor
    func testSixFilmsAndHistory() async throws {
        let labels = try XCTUnwrap(Bundle(for: HostedTests.self).url(forResource: "data", withExtension: "js"))
        let clips = try ReferenceClip.load(labels)
        XCTAssertEqual(Demo.allCases.count, clips.count)
        XCTAssertNil(Bundle.main.url(forResource: "data", withExtension: "js"))
        let library = Library()
        XCTAssertNil(library.error)
        let before = Set(library.shots.map(\.id))
        for demo in Demo.allCases {
            let url = try XCTUnwrap(Bundle.main.url(forResource: demo.file, withExtension: "mp4"))
            let reference = try XCTUnwrap(clips.first { $0.video == (demo == .straight ? "straight.mp4" : demo.file + ".mp4") })
            library.detail = nil
            library.analyze(.sandbox, demo: demo) { try PickerMovie.copyMovie(url) }
            // Yield the main actor while the real AVAssetReader works.
            let timeout = Date().addingTimeInterval(45)
            while library.loading && Date() < timeout {
                try await Task.sleep(nanoseconds: 50_000_000)
            }
            XCTAssertFalse(library.loading)
            XCTAssertNil(library.error)
            let shot = try XCTUnwrap(library.detail, library.error ?? demo.rawValue)
            defer {
                if !before.contains(shot.id) && library.shots.contains(where: { $0.id == shot.id }) {
                    library.delete(shot)
                }
            }
            XCTAssertEqual(shot.demo, demo)
            XCTAssertEqual(shot.width, 1080)
            XCTAssertEqual(shot.height, 1920)
            try reference.validate(shot)
            let reopened = Library()
            XCTAssertNil(reopened.error)
            if demo == .empty {
                XCTAssertEqual(Set(reopened.shots.map(\.id)), before)
            } else {
                let saved = try XCTUnwrap(reopened.shots.first { $0.id == shot.id })
                XCTAssertEqual(saved.tracked, shot.tracked)
                XCTAssertEqual(saved.impact, shot.impact)
                XCTAssertTrue(try Data(contentsOf: saved.video) == Data(contentsOf: url))
                library.delete(shot)
                XCTAssertNil(library.error)
                let cleared = Library()
                XCTAssertEqual(Set(cleared.shots.map(\.id)), before)
            }
        }
    }

    func testBundledMusicAndAmbienceDecode() throws {
        XCTAssertEqual(Track.allCases.count, 5)
        for key in Track.allCases.map(\.rawValue) + ["F"] {
            let url = try XCTUnwrap(Bundle.main.url(forResource: key, withExtension: "m4a"))
            let player = try AVAudioPlayer(contentsOf: url)
            XCTAssertGreaterThan(player.duration, 20)
            let source = try AVAudioFile(forReading: url)
            let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: source.processingFormat, frameCapacity: 8192))
            var decoded: AVAudioFramePosition = 0
            var peak: Float = 0
            while decoded < source.length {
                try source.read(into: buffer)
                guard buffer.frameLength > 0 else { break }
                let samples = try XCTUnwrap(buffer.floatChannelData)[0]
                for i in 0..<Int(buffer.frameLength) { peak = max(peak, abs(samples[i])) }
                decoded += AVAudioFramePosition(buffer.frameLength)
            }
            XCTAssertEqual(decoded, source.length, key)
            XCTAssertEqual(Double(decoded) / source.processingFormat.sampleRate,
                           player.duration, accuracy: 0.1, key)
            XCTAssertGreaterThan(peak, 0.01, key)
            XCTAssertLessThan(peak, 1, key)
        }
    }

    @MainActor
    func testInvalidFileLeavesNoRecord() async throws {
        let library = Library()
        let before = Set(library.shots.map(\.id))
        let file = Storage.temporary("mov")
        try Data("invalid".utf8).write(to: file)
        library.analyze(.file) { file }
        let timeout = Date().addingTimeInterval(15)
        while library.loading && Date() < timeout {
            try await Task.sleep(nanoseconds: 50_000_000)
        }
        XCTAssertFalse(library.loading)
        XCTAssertNotNil(library.error)
        XCTAssertNil(library.detail)
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
        let reopened = Library()
        XCTAssertEqual(Set(reopened.shots.map(\.id)), before)
    }

    @MainActor
    func testDeniedAccessDoesNotStartCamera() async {
        let engine = TestRecorder()
        let camera = Camera(engine: engine) { false }
        await camera.start(Library(), limit: 120)
        XCTAssertEqual(camera.failure, .denied)
        XCTAssertNil(engine.send)
    }

    @MainActor
    func testDelayedExportCannotInterruptRestart() async throws {
        let engine = TestRecorder()
        let library = Library()
        let camera = Camera(engine: engine) { true }
        await camera.start(library, limit: 120)
        let old = try XCTUnwrap(engine.send)
        old(.ready(120))
        old(.saving(UUID()))
        camera.interrupt()
        XCTAssertEqual(camera.failure, .interrupted)
        XCTAssertEqual(engine.stops, 1)

        await camera.start(library, limit: 60)
        let current = try XCTUnwrap(engine.send)
        current(.ready(60))
        current(.detected)
        old(.ready(120))
        old(.exportFailed("previous export"))
        old(.failed(.encoding))
        XCTAssertEqual(library.error, "previous export")
        XCTAssertNil(camera.failure)
        XCTAssertEqual(camera.status, "已偵測擊球")
        XCTAssertEqual(camera.rate, 60)
        XCTAssertEqual(engine.stops, 1)

        current(.exportFailed("current export"))
        XCTAssertEqual(library.error, "current export")
        XCTAssertEqual(camera.failure, .interrupted)
        XCTAssertEqual(engine.stops, 2)
    }

    @MainActor
    func testCompletedShotSurvivesCameraClose() async throws {
        let engine = TestRecorder()
        let library = Library()
        let camera = Camera(engine: engine) { true }
        await camera.start(library, limit: 60)
        let send = try XCTUnwrap(engine.send)
        let url = try XCTUnwrap(Bundle.main.url(forResource: "Practice", withExtension: "mp4"))
        let movie = try PickerMovie.copyMovie(url)
        defer { try? FileManager.default.removeItem(at: movie) }
        let shot = try await Analyzer.scan(movie, club: "D", source: .camera)
        let key = UUID()
        send(.saving(key))
        camera.stop()
        send(.exported(key, shot, movie))
        let saved = try XCTUnwrap(library.shots.first { $0.id == shot.id })
        defer { library.delete(saved) }
        XCTAssertTrue(FileManager.default.fileExists(atPath: saved.video.path))
        XCTAssertNil(library.error)
        XCTAssertEqual(camera.count, 0)
    }
}

/// Controls event order without requesting hardware access from the simulator.
private final class TestRecorder: CaptureEngine {
    let session = AVCaptureSession()
    var send: CaptureHandler?
    var stops = 0
    func start(club: String, limit: Int, send: @escaping CaptureHandler) {
        self.send = send
    }
    func stop() {
        stops += 1
        send = nil
    }
}

#if DEBUG
private final class ControlMeasurements {
    var frames: [String: CGRect] = [:]
}

extension HostedTests {
    @MainActor
    func testDashboardLanguageSwitch() async throws {
        try await checkLayout(Dashboard(), ids: [
            "language", "sound", "history", "scene", "play", "sandbox",
            "club", "camera", "photos", "files", "guide", "recent"
        ])
    }

    @MainActor
    func testReplayLanguageSwitch() async throws {
        let url = try XCTUnwrap(Bundle.main.url(forResource: Demo.empty.file, withExtension: "mp4"))
        var shot = try await Analyzer.scan(url, club: "D", source: .sandbox)
        shot.demo = .empty
        try await checkLayout(Replay(shot: shot), ids: [
            "back", "language", "sound", "share", "movie", "timing",
            "scrubber", "trail", "previous", "play", "next", "speed"
        ])
    }

    /// Exercise the live preference on a single view tree per width. Coordinates
    /// are relative to the page, independent of the simulator's safe area.
    @MainActor
    private func checkLayout<Page: View>(_ page: Page, ids: [String]) async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let library = Library()
        let sound = Soundscape()
        let suite = "layout-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        for width in [CGFloat(320), CGFloat(390)] {
            AppLanguage.zhHant.save(to: defaults)
            let reader = ControlMeasurements()
            let root = page
                .environmentObject(library)
                .environmentObject(sound)
                .liveLanguage()
                .defaultAppStorage(defaults)
                .environment(\.measuringControls, true)
                .frame(width: width, height: 720)
                .coordinateSpace(name: "practiceLayout")
                .onPreferenceChange(LayoutProbeKey.self) { reader.frames = $0 }
            let host = UIHostingController(rootView: root)
            let window = UIWindow(windowScene: scene)
            window.rootViewController = host
            window.isHidden = false
            defer {
                window.isHidden = true
                window.rootViewController = nil
            }
            var baseline: [String: CGRect] = [:]
            for language in [AppLanguage.zhHant, .en, .ja, .ko, .zhHant] {
                language.save(to: defaults)
                let prefix = language.rawValue + "/"
                let timeout = Date().addingTimeInterval(8)
                while Date() < timeout {
                    host.view.layoutIfNeeded()
                    if ids.allSatisfy({ reader.frames[prefix + $0] != nil }) { break }
                    try await Task.sleep(nanoseconds: 30_000_000)
                }
                // Allow a deferred layout pass (including menus and PhotosPicker).
                try await Task.sleep(nanoseconds: 80_000_000)
                for id in ids {
                    let key = prefix + id
                    let frame = try XCTUnwrap(reader.frames[key], "Missing " + key)
                    XCTAssertGreaterThan(frame.height, 0, key)
                    XCTAssertGreaterThanOrEqual(frame.minX, -0.5, key)
                    XCTAssertLessThanOrEqual(frame.maxX, width + 0.5, key)
                    let ref = baseline[id] ?? frame
                    baseline[id] = ref
                    XCTAssertEqual(frame.minX, ref.minX, accuracy: 0.5, key)
                    XCTAssertEqual(frame.minY, ref.minY, accuracy: 0.5, key)
                    XCTAssertEqual(frame.width, ref.width, accuracy: 0.5, key)
                    XCTAssertEqual(frame.height, ref.height, accuracy: 0.5, key)
                }
                print("Layout verified", width, language.rawValue, ids.count, "controls")
            }
        }
    }
}
#endif
