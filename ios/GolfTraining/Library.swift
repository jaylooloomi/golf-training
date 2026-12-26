import SwiftUI
import AVFoundation
import CoreTransferable
import UniformTypeIdentifiers

enum Storage {
    static var root: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Practice", isDirectory: true)
    }

    static func prepare(extra: Int64 = 0) throws {
        let manager = FileManager.default
        var folder = root
        try manager.createDirectory(at: folder, withIntermediateDirectories: true)
        var options = URLResourceValues()
        options.isExcludedFromBackup = true
        try folder.setResourceValues(options)
        let capacity = try folder.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        if let bytes = capacity.volumeAvailableCapacityForImportantUsage, bytes - extra < 100_000_000 {
            throw PracticeError.disk
        }
    }

    static func temporary(_ ext: String) -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            .appendingPathExtension(ext)
    }
}

extension Shot {
    var directory: URL { Storage.root.appendingPathComponent(id.uuidString, isDirectory: true) }
    var video: URL {
        if demo == .empty, let url = Bundle.main.url(forResource: Demo.empty.file, withExtension: "mp4") {
            return url
        }
        return directory.appendingPathComponent(filename)
    }
}

/// A PhotosPicker URL can expire as soon as its callback returns.
struct PickerMovie: Transferable {
    let url: URL
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .movie) { item in
            PickerMovie(url: try copyMovie(item.file))
        }
    }

    static func copyMovie(_ source: URL) throws -> URL {
        let size = try source.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        try Storage.prepare(extra: Int64(size))
        let destination = Storage.temporary(source.pathExtension.isEmpty ? "mov" : source.pathExtension)
        try FileManager.default.copyItem(at: source, to: destination)
        return destination
    }
}

@MainActor
final class Library: ObservableObject {
    @Published var club = "D"
    @Published var shots: [Shot] = []
    @Published var loading = false
    @Published var error: String?
    @Published var detail: Shot?
    let clubs = ["D", "3W", "5W", "UT", "4I", "5I", "6I", "7I", "8I", "9I", "PW", "SW", "其他"]
    private var task: Task<Void, Never>?

    init() {
        do {
            try Storage.prepare()
            let folders = try FileManager.default.contentsOfDirectory(at: Storage.root,
                includingPropertiesForKeys: nil, options: .skipsHiddenFiles)
            for folder in folders {
                guard let bytes = try? Data(contentsOf: folder.appendingPathComponent("shot.json")),
                      let shot = try? JSONDecoder().decode(Shot.self, from: bytes),
                      !shot.frames.isEmpty, shot.id.uuidString == folder.lastPathComponent,
                      FileManager.default.fileExists(atPath: shot.video.path) else {
                    error = "部分練習紀錄無法讀取，其餘紀錄仍可使用。"
                    continue
                }
                shots.append(shot)
            }
            shots.sort { $0.date > $1.date }
        } catch { self.error = error.localizedDescription }
    }

    func save(_ shot: Shot, movie: URL) throws {
        let manager = FileManager.default
        try manager.createDirectory(at: shot.directory, withIntermediateDirectories: true)
        do {
            let data = try JSONEncoder().encode(shot)
            try manager.moveItem(at: movie, to: shot.video)
            try data.write(to: shot.directory.appendingPathComponent("shot.json"), options: .atomic)
            shots.insert(shot, at: 0)
        } catch {
            try? manager.removeItem(at: shot.directory)
            throw error
        }
    }

    func delete(_ shot: Shot) {
        do {
            try FileManager.default.removeItem(at: shot.directory)
            shots.removeAll { $0.id == shot.id }
            detail = nil
        } catch { self.error = error.localizedDescription }
    }

    func cancel() { task?.cancel() }

    // The loader always returns a private, disposable copy.
    func analyze(_ source: Source, demo: Demo? = nil, load: @escaping () async throws -> URL) {
        guard !loading else { return }
        loading = true
        let selected = club
        task = Task {
            defer { loading = false; task = nil }
            do {
                let movie = try await load()
                defer { try? FileManager.default.removeItem(at: movie) }
                try Task.checkCancellation()
                var shot = try await Analyzer.scan(movie, club: selected, source: source)
                try Task.checkCancellation()
                // Only the completed result is checked against the selected scenario.
                shot.demo = demo
                if demo == .empty {
                    guard shot.tracked == 0 else {
                        error = "空揮測試出現誤報，這段影片不會存為擊球。"
                        return
                    }
                } else {
                    guard shot.tracked > 0 else { throw PracticeError.noHit }
                    try save(shot, movie: movie)
                }
                detail = shot
            } catch {
                if !Task.isCancelled { self.error = error.localizedDescription }
            }
        }
    }
}

extension Tracker {
    func read(_ image: CVPixelBuffer, at time: Double) throws -> (Ball?, Bool) {
        guard CVPixelBufferGetPixelFormatType(image) == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange,
              CVPixelBufferLockBaseAddress(image, .readOnly) == kCVReturnSuccess else {
            throw PracticeError.badFrame
        }
        defer { CVPixelBufferUnlockBaseAddress(image, .readOnly) }
        guard let luma = CVPixelBufferGetBaseAddressOfPlane(image, 0) else { throw PracticeError.badFrame }
        return try step(luma.assumingMemoryBound(to: UInt8.self),
                        stride: CVPixelBufferGetBytesPerRowOfPlane(image, 0), time: time)
    }
}

enum Analyzer {
    static func scan(_ url: URL, club: String, source: Source) async throws -> Shot {
        let asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else {
            throw PracticeError.noVideo
        }
        let duration = try await asset.load(.duration)
        guard duration.seconds.isFinite, duration.seconds <= 60 else { throw PracticeError.length }
        let matrix = try await track.load(.preferredTransform)
        let reader = try AVAssetReader(asset: asset)
        let frames = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
        ])
        frames.alwaysCopiesSampleData = false
        guard reader.canAdd(frames) else { throw PracticeError.noVideo }
        reader.add(frames)
        guard reader.startReading() else { throw reader.error ?? PracticeError.noVideo }
        defer { if reader.status == .reading { reader.cancelReading() } }
        var tracker: Tracker?
        var timeline: [Sample] = []
        var hit: Double?
        while let sample = frames.copyNextSampleBuffer() {
            try Task.checkCancellation()
            try autoreleasepool {
                guard let image = CMSampleBufferGetImageBuffer(sample) else { throw PracticeError.badFrame }
                let orientation = try Rotation(width: CVPixelBufferGetWidth(image),
                    height: CVPixelBufferGetHeight(image), a: Int(matrix.a.rounded()), b: Int(matrix.b.rounded()),
                    c: Int(matrix.c.rounded()), d: Int(matrix.d.rounded()))
                if tracker == nil { tracker = try Tracker(orientation) }
                guard let engine = tracker, engine.rotation.width == orientation.width,
                      engine.rotation.height == orientation.height else { throw PracticeError.badFrame }
                let time = CMSampleBufferGetPresentationTimeStamp(sample).seconds
                guard time.isFinite, time >= 0, time > (timeline.last?.time ?? -1) else { return }
                guard timeline.count < 16_000, time <= 60 else { throw PracticeError.length }
                let (ball, struck) = try engine.read(image, at: time)
                if struck, hit == nil { hit = time }
                timeline.append(Sample(time: time, ball: ball))
            }
        }
        guard reader.status == .completed else { throw reader.error ?? PracticeError.noVideo }
        guard let orientation = tracker?.rotation, !timeline.isEmpty else { throw PracticeError.noVideo }
        return Shot(id: UUID(), date: Date(), club: club, source: source,
                    filename: "clip." + url.pathExtension, width: orientation.width, height: orientation.height,
                    frames: timeline, impact: hit ?? 0)
    }
}
