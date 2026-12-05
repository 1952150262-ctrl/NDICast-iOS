import Foundation

/// 主 App 侧的设置读写（与扩展共用同一个 Documents 路径，若能共享即可生效）
struct Settings: Codable {
    var size: Int = 416
    var fps: Int = 120
    var rotation: Int = 90
}

enum SettingsStore {
    static var url: URL {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return dir.appendingPathComponent("ndicast-settings.json")
    }
    static var probeURL: URL {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return dir.appendingPathComponent("ndicast-probe.json")
    }

    static func load() -> Settings {
        guard let data = try? Data(contentsOf: url),
              let s = try? JSONDecoder().decode(Settings.self, from: data) else {
            return Settings()
        }
        return s
    }

    static func save(_ s: Settings) {
        if let data = try? JSONEncoder().encode(s) { try? data.write(to: url) }
    }

    /// 扩展回报：它读到的设置
    static func probe() -> String {
        guard let data = try? Data(contentsOf: probeURL),
              let s = try? JSONDecoder().decode(Settings.self, from: data) else {
            return "扩展还没回报（或沙盒不通）"
        }
        return "扩展读到：size=\(s.size) fps=\(s.fps) rot=\(s.rotation)"
    }
}
