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
