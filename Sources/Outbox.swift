import Foundation

/// Every photo waits here on disk until it is safely in the photo library, even when the app is closed halfway.
final class Outbox {
    struct Job: Codable {
        var id: String
        var look: String
        var strength: Double
        var dated: Bool
        var taken: Date
        var tries = 0
    }

    private let folder: URL

    init(folder: URL) {
        self.folder = folder
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    static func standard() -> Outbox {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return Outbox(folder: base.appendingPathComponent("Waiting", isDirectory: true))
    }

    private func file(_ id: String, _ end: String) -> URL { folder.appendingPathComponent(id + end) }

    /// False when the phone is full.
    func add(_ photo: Data, _ job: Job) -> Bool {
        guard (try? photo.write(to: file(job.id, ".jpg"), options: .atomic)) != nil else { return false }
        return update(job)
    }

    @discardableResult
    func update(_ job: Job) -> Bool {
        guard let d = try? JSONEncoder().encode(job) else { return false }
        return (try? d.write(to: file(job.id, ".json"), options: .atomic)) != nil
    }

    func original(_ job: Job) -> Data? { try? Data(contentsOf: file(job.id, ".jpg")) }

    /// Oldest first. Files without their other half are cleaned up.
    func waiting() -> [Job] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        var out: [Job] = []
        for n in names where n.hasSuffix(".json") {
            let id = String(n.dropLast(5))
            if let d = try? Data(contentsOf: file(id, ".json")), let j = try? JSONDecoder().decode(Job.self, from: d), names.contains(id + ".jpg") {
                out.append(j)
            } else {
                try? FileManager.default.removeItem(at: file(id, ".json"))
            }
        }
        return out.sorted { $0.taken < $1.taken }
    }

    func remove(_ job: Job) {
        try? FileManager.default.removeItem(at: file(job.id, ".json"))
        try? FileManager.default.removeItem(at: file(job.id, ".jpg"))
    }
}

/// The day this copy of the app stops opening, read from its own signature.
enum Expiry {
    static func date(in profile: Data) -> Date? {
        guard let a = profile.range(of: Data("<?xml".utf8)), let b = profile.range(of: Data("</plist>".utf8), in: a.lowerBound..<profile.endIndex),
              let all = try? PropertyListSerialization.propertyList(from: profile.subdata(in: a.lowerBound..<b.upperBound), options: [], format: nil),
              let list = all as? [String: Any] else { return nil }
        return list["ExpirationDate"] as? Date
    }

    static func date() -> Date? {
        guard let u = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"), let d = try? Data(contentsOf: u) else { return nil }
        return date(in: d)
    }

    /// "Works until 7 January", or nil when it is not known.
    static func text(_ d: Date?) -> String? {
        guard let d = d else { return nil }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_GB")
        f.dateFormat = "d MMMM, HH:mm"
        return "Works until " + f.string(from: d)
    }
}
