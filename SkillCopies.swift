import Foundation
import CryptoKit
import Darwin

extension Item {
    var resource: URL { singleFile ? url : url.deletingLastPathComponent() }

    static func declaredName(_ body: String, fallback: String) -> String {
        let lines = body.prefix(8192).components(separatedBy: .newlines)
        guard lines.first?.trimmingCharacters(in: .whitespaces) == "---" else { return fallback }
        for line in lines.dropFirst() {
            if line == "---" { break }
            if line.hasPrefix("name:") {
                let value = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
                    .trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
                if !value.isEmpty { return value }
            }
        }
        return fallback
    }

    static func groups(_ items: [Item]) -> [String: [Item]] {
        Dictionary(grouping: items.filter(\.source.skills), by: \.skillKey).compactMapValues { rows in
            var paths = Set<String>()
            let distinct = rows.filter { paths.insert($0.resource.path).inserted }
            return distinct.count > 1 ? distinct : nil
        }
    }
}

struct CopySnapshot: Equatable {
    let slot: FileTarget
    let real: FileTarget
    let hash: Data
    let dependencies: Set<String>

    init(_ url: URL) throws {
        let fm = FileManager.default
        let parent = url.deletingLastPathComponent().resolvingSymlinksInPath()
        let slotPath = parent.appendingPathComponent(url.lastPathComponent, isDirectory: false).path
        let root = url.resolvingSymlinksInPath().standardizedFileURL
        guard let slot = FileTarget.capture(slotPath), let real = FileTarget.capture(root.path) else {
            throw Library.Failure("位置已变化：" + url.path)
        }
        self.slot = slot
        self.real = real
        var digest = SHA256()
        var dependencies = Set<String>()
        func field(_ value: String) {
            digest.update(data: Data(value.utf8))
            digest.update(data: Data([0]))
        }
        func visit(_ file: URL, relative: String) throws {
            try Task.checkCancellation()
            let a = try fm.attributesOfItem(atPath: file.path)
            field(relative)
            field(String((a[.posixPermissions] as? NSNumber)?.intValue ?? -1))
            switch a[.type] as? FileAttributeType {
            case .typeDirectory:
                field("directory")
                for child in try fm.contentsOfDirectory(atPath: file.path).sorted() {
                    try visit(file.appendingPathComponent(child, isDirectory: false), relative: relative + "/" + child)
                }
            case .typeRegular:
                field("file")
                let reader = try FileHandle(forReadingFrom: file)
                defer { try? reader.close() }
                var contents = SHA256()
                while let bytes = try reader.read(upToCount: 256 * 1024), !bytes.isEmpty {
                    try Task.checkCancellation()
                    contents.update(data: bytes)
                }
                digest.update(data: Data(contents.finalize()))
            case .typeSymbolicLink:
                field("link")
                let raw = try fm.destinationOfSymbolicLink(atPath: file.path)
                field(raw)
                let destination = URL(fileURLWithPath: raw, relativeTo: file.deletingLastPathComponent()).standardizedFileURL
                dependencies.insert(destination.path)
                let resolved = file.resolvingSymlinksInPath().standardizedFileURL.path
                dependencies.insert(resolved)
                if !resolved.hasPrefix(root.path + "/") { field(resolved) }
            default: throw Library.Failure("资源中含有特殊文件：" + file.path)
            }
        }
        try visit(root, relative: "")
        self.hash = Data(digest.finalize())
        self.dependencies = dependencies
    }
}

struct CopyPlan {
    struct Entry: Identifiable {
        let item: Item
        let snapshot: CopySnapshot
        let destination: CopySnapshot
        var sharesOriginal: Bool { snapshot.real.path == destination.real.path }
        var sameContents: Bool { snapshot.hash == destination.hash }
        var id: String { item.id }
    }
    let master: Entry
    let entries: [Entry]

    static func prepare(_ group: [Item], master chosen: Item) throws -> Self {
        guard chosen.source.skills, group.contains(where: { $0.id == chosen.id }) else {
            throw Library.Failure("请选择本组中的原件。")
        }
        let original = try CopySnapshot(chosen.resource)
        let primary = Entry(item: chosen, snapshot: original, destination: original)
        let manifest = !chosen.singleFile && group.contains(where: \.singleFile) ? try CopySnapshot(chosen.url) : nil
        var slots = Set<String>()
        var entries = [Entry]()
        for item in group {
            guard item.source.skills, item.skillKey == chosen.skillKey else { throw Library.Failure("技能组已变化。") }
            guard !chosen.singleFile || item.singleFile else { continue }
            let root = item.resource
            let snap = item.id == chosen.id ? primary.snapshot : try CopySnapshot(root)
            guard slots.insert(snap.slot.path).inserted else { continue }
            entries.append(Entry(item: item, snapshot: snap, destination: item.singleFile ? manifest ?? original : original))
        }
        return Self(master: primary, entries: entries)
    }

    func replacements(includeDifferent: Bool) -> [Entry] {
        entries.filter { !$0.sharesOriginal && (includeDifferent || $0.sameContents) }
    }

    func apply(includeDifferent: Bool, discard: (URL) throws -> Void = { try FileManager.default.trashItem(at: $0, resultingItemURL: nil) }) throws {
        let fm = FileManager.default
        let original = master.snapshot
        let changes = replacements(includeDifferent: includeDifferent)
        guard try CopySnapshot(master.item.resource) == original else { throw Library.Failure("原件在确认后发生变化，请重新比较。") }
        func within(_ path: String, _ root: String) -> Bool { path == root || path.hasPrefix(root + "/") }
        // Validate the whole plan before performing the first replacement.
        for entry in changes {
            let slot = entry.snapshot.slot.path
            let parent = entry.item.resource.deletingLastPathComponent().resolvingSymlinksInPath().standardizedFileURL.path
            let allowed = entry.item.source.url.resolvingSymlinksInPath().standardizedFileURL.path
            guard (within(parent, allowed) || (entry.item.isSourceManifest && slot == allowed)), !within(original.real.path, slot), !within(slot, original.real.path),
                  !original.dependencies.contains(where: { within($0, slot) }),
                  !changes.contains(where: { $0.id != entry.id && within(slot, $0.snapshot.slot.path) }) else {
                throw Library.Failure("位置相互包含、原件依赖此副本，或路径超出了来源目录：" + slot)
            }
            guard try CopySnapshot(entry.item.resource) == entry.snapshot else { throw Library.Failure("副本已变化：" + slot) }
        }
        // Redirect links before their old target directories. Each swap is atomic.
        let ordered = changes.sorted { ($0.snapshot.slot.path != $0.snapshot.real.path ? 0 : 1) < ($1.snapshot.slot.path != $1.snapshot.real.path ? 0 : 1) }
        var completed = 0
        do {
            for entry in ordered {
                let slot = entry.snapshot.slot.path
                let chosen = URL(fileURLWithPath: entry.destination.real.path, isDirectory: false)
                let live = try CopySnapshot(entry.item.resource)
                if live.slot == entry.snapshot.slot && live.real == entry.destination.real { continue }
                guard live == entry.snapshot, try CopySnapshot(master.item.resource) == original,
                      FileTarget.capture(chosen.path) == entry.destination.real else { throw Library.Failure("文件在处理期间已变化：" + slot) }
                let target = URL(fileURLWithPath: slot, isDirectory: false)
                let backup = target.deletingLastPathComponent().appendingPathComponent("AgentManager-backup-" + UUID().uuidString + "-" + String(target.lastPathComponent.prefix(32)), isDirectory: false)
                try fm.createSymbolicLink(at: backup, withDestinationURL: chosen)
                guard renamex_np(backup.path, target.path, UInt32(RENAME_SWAP)) == 0 else {
                    let reason = String(cString: strerror(errno))
                    try? fm.removeItem(at: backup)
                    throw Library.Failure("无法原子替换：" + target.path + " (" + reason + ")")
                }
                do {
                    guard FileTarget.capture(backup.path)?.inode == entry.snapshot.slot.inode else {
                        throw Library.Failure("替换时源位置发生变化：" + slot)
                    }
                    try discard(backup)
                }
                catch {
                    if renamex_np(backup.path, target.path, UInt32(RENAME_SWAP)) == 0 {
                        try fm.removeItem(at: backup)
                        throw error
                    }
                    throw Library.Failure("备份仍保存在 " + backup.path)
                }
                completed += 1
            }
        } catch { throw Library.Failure("已统一 " + String(completed) + " 个位置。\n" + error.localizedDescription) }
    }
}
