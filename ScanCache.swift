import Foundation
import CryptoKit

struct ScanUpdate {
    let done: Int
    let total: Int
    let label: String
    init(_ done: Int, _ total: Int, _ label: String) {
        self.done = done
        self.total = max(total, 1)
        self.label = label
    }
}

enum ScanPolicy {
    static let day = 86400
    static func due(_ date: Date?, every seconds: Int, now: Date = Date()) -> Bool {
        guard let date else { return true }
        return seconds > 0 && (date > now || now.timeIntervalSince(date) >= Double(seconds))
    }
}

struct ScanSnapshot<Value: Codable>: Codable {
    let scanned: Date
    let value: Value
}

// Serialize writes with reads, and keep the searchable text index private to this user.
final class ScanCache: Sendable {
    static let shared = ScanCache(directory: FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("local.xingyue.AgentManager/scans-v1"))
    let directory: URL
    private let queue = DispatchQueue(label: "AgentManager.scan-cache", qos: .utility)
    init(directory: URL) { self.directory = directory }

    static func libraryKey(project: String, extras: Data) -> String {
        let vars = ["CLAUDE_CONFIG_DIR", "CODEX_HOME", "PI_CODING_AGENT_DIR", "HERMES_HOME", "OPENCLAW_STATE_DIR", "OPENCLAW_CONFIG_PATH", "XDG_CONFIG_HOME"]
        let context = ["library-v3", project, extras.base64EncodedString()] + vars.map { ProcessInfo.processInfo.environment[$0] ?? "" }
        let hash = SHA256.hash(data: Data(context.joined(separator: "\u{0}").utf8))
        return "library-" + hash.map { String(format: "%02x", $0) }.joined()
    }

    func read<T: Codable>(_ key: String, as type: T.Type) async -> ScanSnapshot<T>? {
        await withCheckedContinuation { reply in
            queue.async {
                let snapshot = (try? Data(contentsOf: self.directory.appendingPathComponent(key))).flatMap {
                    try? PropertyListDecoder().decode(ScanSnapshot<T>.self, from: $0)
                }
                reply.resume(returning: snapshot)
            }
        }
    }

    func store<T: Codable>(_ snapshot: ScanSnapshot<T>, key: String, invalidateOtherLibraries: Bool = false) {
        queue.async {
            let fm = FileManager.default
            do {
                try fm.createDirectory(at: self.directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
                if invalidateOtherLibraries {
                    for old in try fm.contentsOfDirectory(atPath: self.directory.path) where old.hasPrefix("library-") && old != key {
                        try? fm.removeItem(at: self.directory.appendingPathComponent(old))
                    }
                }
                let encoder = PropertyListEncoder()
                encoder.outputFormat = .binary
                try encoder.encode(snapshot).write(to: self.directory.appendingPathComponent(key), options: .atomic)
            } catch { NSLog("Agent Manager scan cache write failed: %@", error.localizedDescription) }
        }
    }
}
