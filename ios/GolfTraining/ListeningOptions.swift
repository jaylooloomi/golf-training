import Foundation

enum Track: String, CaseIterable, Codable {
    case morning = "A", pulse = "B", evening = "C", slow = "D", terrace = "E"
    var title: String {
        switch self {
        case .morning: return "晨光果嶺"
        case .pulse: return "揮桿節拍"
        case .evening: return "暮色球道"
        case .slow: return "慢鏡之間"
        case .terrace: return "會館午後"
        }
    }
    var description: String {
        switch self {
        case .morning: return "木吉他與柔和低音 · 暖身"
        case .pulse: return "電鋼琴與輕鼓點 · 節奏練習"
        case .evening: return "合成器與細緻脈動 · 彈道分析"
        case .slow: return "弦樂與留白 · 慢動作回放"
        case .terrace: return "輕爵士與吉他 · 練習回顧"
        }
    }
}

struct ListeningOptions: Codable, Equatable {
    var track = Track.morning
    var music = 0.32
    var air = 0.20
    var enabled = false

    func audible(active: Bool, filming: Bool, interrupted: Bool) -> Bool {
        enabled && active && !filming && !interrupted && (music > 0 || air > 0)
    }

    private static let key = "sound.options.v1"
    static func load(from defaults: UserDefaults = .standard) -> ListeningOptions {
        guard let data = defaults.data(forKey: key),
              let value = try? JSONDecoder().decode(Self.self, from: data),
              (0...1).contains(value.music), (0...1).contains(value.air) else { return Self() }
        return value
    }
    func save(to defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: Self.key) }
    }
}
