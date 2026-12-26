import Foundation

enum Storage {
    static var root: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Practice", isDirectory: true)
    }

    static func prepare(extra: Int64 = 0) throws {
        let manager = FileManager.default
        var folder = root
        try manager.createDirectory(at: folder, withIntermediateDirectories: true)
        #if canImport(Darwin)
        var options = URLResourceValues()
        options.isExcludedFromBackup = true
        try folder.setResourceValues(options)
        let capacity = try folder.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        try checkSpace(available: capacity.volumeAvailableCapacityForImportantUsage, extra: extra)
        #else
        let info = try manager.attributesOfFileSystem(forPath: folder.path)
        try checkSpace(available: (info[.systemFreeSize] as? NSNumber)?.int64Value, extra: extra)
        #endif
    }

    static func checkSpace(available: Int64?, extra: Int64) throws {
        if let bytes = available, bytes < 100_000_000 || extra > bytes - 100_000_000 {
            throw PracticeError.disk
        }
    }

    // Opening the library is read-only. Users can still delete old recordings
    // when there is not enough space to record or import a new one.
    static func history(at folder: URL) throws -> (records: [Shot], skipped: Int) {
        let manager = FileManager.default
        guard manager.fileExists(atPath: folder.path) else { return ([], 0) }
        let folders = try manager.contentsOfDirectory(at: folder,
            includingPropertiesForKeys: nil, options: .skipsHiddenFiles)
        var records = [Shot]()
        for entry in folders {
            guard let bytes = try? Data(contentsOf: entry.appendingPathComponent("shot.json")),
                  let shot = try? JSONDecoder().decode(Shot.self, from: bytes),
                  shot.id.uuidString == entry.lastPathComponent,
                  shot.demo != .empty, !shot.frames.isEmpty, shot.width > 0, shot.height > 0,
                  shot.filename.hasPrefix("clip."), !shot.filename.contains("/"),
                  manager.fileExists(atPath: entry.appendingPathComponent(shot.filename).path)
            else { continue }
            records.append(shot)
        }
        records.sort { $0.date > $1.date }
        return (records, folders.count - records.count)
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
