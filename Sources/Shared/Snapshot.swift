import Foundation

/// Small summary the app writes for the widget (App Group container).
struct TidySnapshot: Codable {
    var date: Date
    var cpu: Double          // 0...1
    var memory: Double       // 0...1
    var temperature: Double? // °C, hottest CPU sensor
    var battery: Double?     // 0...1
    var charging: Bool
    var diskFree: Double     // bytes
    var diskTotal: Double

    static let placeholder = TidySnapshot(date: Date(), cpu: 0.18, memory: 0.52, temperature: 48,
                                          battery: 0.8, charging: false, diskFree: 210e9, diskTotal: 512e9)
}

enum SnapshotStore {
    static let groupID = "group.com.chxnathanaels.tidy"
    private static let fileName = "snapshot.json"

    static var url: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID)?
            .appendingPathComponent(fileName)
    }

    static func write(_ s: TidySnapshot) {
        guard let url = url, let data = try? JSONEncoder().encode(s) else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
    }

    static func read() -> TidySnapshot? {
        guard let url = url, let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(TidySnapshot.self, from: data)
    }
}
