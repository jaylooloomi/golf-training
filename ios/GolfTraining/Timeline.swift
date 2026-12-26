import Foundation

enum PracticeError: String, LocalizedError {
    case noVideo = "無法讀取影片。請確認檔案完整並使用原始影片。"
    case portrait = "請選擇直式、未裁切的擊球影片。"
    case length = "請裁剪為 60 秒以內的單次擊球，再重新匯入。"
    case multipleHits = "偵測到多次擊球，請裁成一桿後再匯入。"
    case transform = "影片有傾斜或縮放，請先轉存為直式原尺寸影片再匯入。"
    case noHit = "未偵測到擊球。請保留起球前的靜止畫面，並讓球靠近畫面下方中央。"
    case badFrame = "無法處理影格，請嘗試一般 SDR 高畫質影片。"
    case camera = "找不到支援直式錄影的後置相機。"
    case denied = "請到「設定」允許使用相機。也可以匯入影片或試用沙盒。"
    case disk = "儲存空間不足，請清出空間後再試。"
    case encoding = "影片編碼未完成。請關閉其他程式或降低錄影幀率再試。"
    case hot = "手機溫度過高，已暫停錄影。請降溫後再試，或改用 60 fps。"
    case interrupted = "相機連線中斷。請確認相機可用後再開始。"
    var errorDescription: String? { rawValue }
}

struct Ball: Codable, Equatable {
    let x: Double
    let y: Double
}

/// Imported clips represent one shot. A second launch must not silently
/// become an unrelated trajectory inside the same saved recording.
struct ImportedHit {
    private(set) var time: Double?
    mutating func register(at stamp: Double) throws {
        guard time == nil else { throw PracticeError.multipleHits }
        time = stamp
    }
}

struct Sample: Codable {
    let time: Double
    let ball: Ball?
}

enum Source: String, Codable {
    case camera = "現場練習"
    case sandbox = "沙盒"
    case file = "匯入影片"
}

enum Demo: String, CaseIterable, Codable {
    case straight = "夜間直球"
    case left = "左偏球"
    case right = "右偏球"
    case occlusion = "短暫遮擋"
    case clutter = "白色干擾物"
    case empty = "空揮"

    var file: String {
        switch self {
        case .straight: return "Practice"
        case .left: return "left"
        case .right: return "right"
        case .occlusion: return "occlusion"
        case .clutter: return "clutter"
        case .empty: return "empty"
        }
    }
}

struct Shot: Codable, Identifiable {
    let id: UUID
    let date: Date
    let club: String
    let source: Source
    let filename: String
    let width: Int
    let height: Int
    let frames: [Sample]
    let impact: Double
    var demo: Demo? = nil

    var lastTime: Double { frames.last?.time ?? 0 }
    var tracked: Int { frames.reduce(0) { $0 + ($1.ball == nil ? 0 : 1) } }
    var aspect: CGFloat { CGFloat(width) / CGFloat(height) }
    var endOfTrack: Double { frames.last { $0.ball != nil }?.time ?? impact }

    /// Most recent visible frame at a media timestamp. Never interpolate over dropped frames.
    func index(at seconds: Double) -> Int {
        var low = 0
        var high = frames.count
        while low < high {
            let mid = (high + low) / 2
            if frames[mid].time <= seconds + 0.0001 { low = mid + 1 }
            else { high = mid }
        }
        return max(0, low - 1)
    }
}

/// Convert an orthogonal track matrix into screen coordinates. AVPlayer applies this
/// transform automatically. The tracker must see exactly that same orientation.
struct Rotation {
    let width: Int
    let height: Int
    let a: Int
    let b: Int
    let c: Int
    let d: Int

    init(width w: Int, height h: Int, a: Int = 1, b: Int = 0, c: Int = 0, d: Int = 1) throws {
        guard abs(a) + abs(b) == 1, abs(c) + abs(d) == 1, abs(a * d - b * c) == 1,
              w > 0, h > 0, max(w, h) <= 4096 else { throw PracticeError.badFrame }
        self.a = a
        self.b = b
        self.c = c
        self.d = d
        width = a == 0 ? h : w
        height = a == 0 ? w : h
        guard height > width else { throw PracticeError.portrait }
    }

    // Lossless rotations and reflections are supported. Rounding arbitrary
    // angles or scales would misalign the overlay with AVPlayer's transform.
    static func coefficients(_ values: [CGFloat]) throws -> (Int, Int, Int, Int) {
        guard values.count == 4, values.allSatisfy({
            $0.isFinite && abs($0) <= 1.0001 && abs($0 - $0.rounded()) < 0.0001
        }) else { throw PracticeError.transform }
        let v = values.map { Int($0.rounded()) }
        return (v[0], v[1], v[2], v[3])
    }

    var identity: Bool { a == 1 && d == 1 }

    func copy(_ base: UnsafePointer<UInt8>, stride: Int, into dest: UnsafeMutablePointer<UInt8>) {
        let inputWidth = a == 0 ? height : width
        let inputHeight = a == 0 ? width : height
        let dx = a + b * width
        let dy = c + d * width
        let x0 = a + c < 0 ? width - 1 : 0
        let y0 = b + d < 0 ? height - 1 : 0
        for y in 0..<inputHeight {
            let row = base + stride * y
            var offset = y0 * width + x0 + y * dy
            for x in 0..<inputWidth {
                dest[offset] = row[x]
                offset += dx
            }
        }
    }
}

/// Each clip must start on an independently decodable frame. The previous GOP
/// survives a cut so rapid back-to-back shots never start on a delta frame.
protocol TimedFrame {
    var seconds: Double { get }
    var keyframe: Bool { get }
    func droppingObservation() -> Self
}

struct RollingVideo<F: TimedFrame> {
    private var frames: [F] = []
    private(set) var impact: Double?

    mutating func append(_ frame: F, hit: Bool, fps: Int) throws -> (frames: [F], impact: Double)? {
        let now = frame.seconds
        guard now.isFinite, fps > 0 else { throw PracticeError.encoding }
        if frames.isEmpty && !frame.keyframe { return nil }
        if let last = frames.last, now <= last.seconds { throw PracticeError.encoding }
        frames.append(frame)
        if impact == nil {
            if let key = frames.lastIndex(where: { $0.seconds <= now - 0.6 && $0.keyframe }) {
                frames.removeFirst(key)
            }
            guard frames.count <= 2 * fps else { throw PracticeError.encoding }
            if hit { impact = now }
        }
        guard let trigger = impact, now >= trigger + 1 else { return nil }
        guard let key = frames.lastIndex(where: { $0.keyframe }) else { throw PracticeError.encoding }
        let complete = frames
        frames = complete[key...].map { $0.droppingObservation() }
        impact = nil
        return (complete, trigger)
    }
}
