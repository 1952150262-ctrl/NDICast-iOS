import Foundation

/// 尝试用"普通 Documents 文件"在主 App 与广播扩展之间共享设置。
/// 如果能读通 → 就能像 XiaoP 一样在 App 里手动调；读不通 → iOS 沙盒隔离。
struct Settings: Codable {
    var size: Int = 416
    var fps: Int = 120
    var rotation: Int = 90     // 90 / 180 / 270
}

enum SettingsStore {
    static var url: URL {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return dir.appendingPathComponent("ndicast-settings.json")
    }

    static func load() -> Settings {
        guard let data = try? Data(contentsOf: url),
              let s = try? JSONDecoder().decode(Settings.self, from: data) else {
            return Settings()
        }
        return s
    }

    static func save(_ s: Settings) {
        if let data = try? JSONEncoder().encode(s) {
            try? data.write(to: url)
        }
    }
}
