import Foundation

struct Source: Hashable, Codable, Identifiable {
    let label: String
    let path: String
    let skills: Bool
    var apps: [String]? = nil
    var scope: String? = nil
    var software: [String] { apps ?? ["自定义"] }
    var displayLabel: String { software.count > 1 ? "共享 · " + location : label }
    var location: String { scope ?? "自定义" }
    var id: String { "\(skills)|\(path)" }
    var url: URL { URL(fileURLWithPath: path) }
}

struct Item: Codable, Identifiable {
    let url: URL
    let source: Source
    let id: String
    let name: String
    let exists: Bool
    let skillKey: String
    let linkLabel: String
    let singleFile: Bool
    let resolvedPath: String
    let isSourceManifest: Bool
    var deletesFile: Bool { singleFile || isSourceManifest }
    let searchText: String

    init(url: URL, source: Source, body: String = "", singleFile: Bool = false) {
        resolvedPath = url.resolvingSymlinksInPath().standardizedFileURL.path
        isSourceManifest = source.skills && !singleFile && url.deletingLastPathComponent().standardizedFileURL.path == source.url.standardizedFileURL.path
        self.singleFile = singleFile
        self.url = url
        self.source = source
        id = source.id + "|" + url.path
        name = singleFile ? url.deletingPathExtension().lastPathComponent : source.skills ? url.deletingLastPathComponent().lastPathComponent : url.lastPathComponent
        skillKey = source.skills ? Self.declaredName(body, fallback: name).lowercased() : ""
        let resource = singleFile ? url : url.deletingLastPathComponent()
        if source.skills, (try? FileManager.default.destinationOfSymbolicLink(atPath: resource.path)) != nil {
            linkLabel = singleFile ? "文件软链" : "目录软链"
        } else if source.skills, !singleFile, (try? FileManager.default.destinationOfSymbolicLink(atPath: url.path)) != nil {
            linkLabel = "入口软链"
        } else if source.skills && resource.standardizedFileURL.path != resource.resolvingSymlinksInPath().standardizedFileURL.path {
            linkLabel = "路径含软链"
        } else { linkLabel = "实体" }
        exists = source.skills || FileManager.default.fileExists(atPath: url.path)
        searchText = (name + " " + source.software.joined(separator: " ") + " " + source.label + " " + url.path + "\n" + body).lowercased()
    }

}

enum Library {
    static func sources(home: URL, project: URL?, extras: [Source]) -> [Source] {
        Compatibility.sources(home: home, project: project, extras: extras, environment: ProcessInfo.processInfo.environment)
    }

    static func items(_ source: Source, report: (String) -> Void = { _ in }) throws -> [Item] {
        if !source.skills { return [Item(url: source.url, source: source)] }
        guard FileManager.default.fileExists(atPath: source.path) else { return [] }
        // Category directories may contain skills. Stop at each manifest so bundled
        // examples are not listed as independent skills. Follow linked skills safely.
        let rootManifest = source.url.appendingPathComponent("SKILL.md")
        if (try? rootManifest.resolvingSymlinksInPath().resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true {
            return [Item(url: rootManifest, source: source, body: (try? String(contentsOf: rootManifest, encoding: .utf8)) ?? "")]
        }
        var found = [Item]()
        func scan(_ folder: URL, ancestors: Set<String>) throws {
            try Task.checkCancellation()
            let real = folder.resolvingSymlinksInPath().standardizedFileURL.path
            guard !ancestors.contains(real) else { return }
            let children = try FileManager.default.contentsOfDirectory(at: URL(fileURLWithPath: real, isDirectory: true), includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles])
            if ancestors.isEmpty {
                let owners = source.software.filter { ["Pi", "Kimi Code CLI", "OpenHands CLI"].contains($0) }
                if !owners.isEmpty {
                    let owner = Source(label: owners.joined(separator: " / ") + " · " + source.location, path: source.path, skills: true, apps: owners, scope: source.scope)
                    for file in children where file.pathExtension.lowercased() == "md" && file.lastPathComponent.lowercased() != "skill.md" {
                        guard (try? file.resolvingSymlinksInPath().resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else { continue }
                        let logical = folder.appendingPathComponent(file.lastPathComponent)
                        found.append(Item(url: logical, source: owner, body: (try? String(contentsOf: logical, encoding: .utf8)) ?? "", singleFile: true))
                    }
                }
            }
            for child in children where (try? child.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true || (try? child.resolvingSymlinksInPath().resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
                let location = folder.appendingPathComponent(child.lastPathComponent, isDirectory: true)
                let manifest = location.appendingPathComponent("SKILL.md")
                if (try? manifest.resolvingSymlinksInPath().resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true {
                    let content = (try? String(contentsOf: manifest, encoding: .utf8)) ?? ""
                    found.append(Item(url: manifest, source: source, body: content))
                } else {
                    do { try scan(location, ancestors: ancestors.union([real])) }
                    catch is CancellationError { throw CancellationError() }
                    catch { report(location.path + " — " + error.localizedDescription) }
                }
            }
        }
        try scan(source.url, ancestors: [])
        return found
    }

    struct Failure: LocalizedError {
        var message: String
        var errorDescription: String? { message }
        init(_ text: String) { message = text }
    }

    struct TrashTarget: Equatable {
        let url: URL
        let isLink: Bool
        let inode: UInt64
        let device: UInt64
    }

    static func trashTarget(for item: Item) throws -> TrashTarget {
        let folder = item.deletesFile ? item.url : item.url.deletingLastPathComponent()
        let root = item.source.url.standardizedFileURL.path
        let validManifest = item.singleFile
            ? item.url.pathExtension.lowercased() == "md" && item.url.deletingLastPathComponent().standardizedFileURL.path == root
            : item.url.lastPathComponent == "SKILL.md"
        guard item.source.skills, validManifest,
              folder.standardizedFileURL.path.hasPrefix(root == "/" ? "/" : root + "/"),
              folder.standardizedFileURL.path != root,
              (try item.url.resolvingSymlinksInPath().resourceValues(forKeys: [.isRegularFileKey])).isRegularFile == true else {
            throw Failure("技能位置已变化，请刷新后重试。")
        }
        // Resolve linked category directories, but preserve the final link itself.
        let parent = folder.deletingLastPathComponent().resolvingSymlinksInPath().standardizedFileURL
        let actualRoot = item.source.url.resolvingSymlinksInPath().standardizedFileURL.path
        guard parent.path == actualRoot || parent.path.hasPrefix(actualRoot == "/" ? "/" : actualRoot + "/") else {
            throw Failure("这个技能位于链接指向的外部分类目录。请在 Finder 中确认实际位置，或将实际目录添加为来源后再删除。")
        }
        let target = parent.appendingPathComponent(folder.lastPathComponent, isDirectory: false)
        let attributes = try FileManager.default.attributesOfItem(atPath: target.path)
        let kind = attributes[.type] as? FileAttributeType
        guard kind == (item.deletesFile ? .typeRegular : .typeDirectory) || kind == .typeSymbolicLink,
              let inode = attributes[.systemFileNumber] as? NSNumber,
              let device = attributes[.systemNumber] as? NSNumber else {
            throw Failure("无法识别技能目录，请刷新后重试。")
        }
        return TrashTarget(url: target, isLink: kind == .typeSymbolicLink, inode: inode.uint64Value, device: device.uint64Value)
    }

    static func trash(_ item: Item, confirmed: TrashTarget) throws {
        guard try trashTarget(for: item) == confirmed else {
            throw Failure("技能位置已变化，请重新确认删除位置。")
        }
        try FileManager.default.trashItem(at: confirmed.url, resultingItemURL: nil)
    }

    static func write(_ url: URL, original: String?, content: String) throws {
        let target = url.resolvingSymlinksInPath()
        let bytes = Data(content.utf8)
        if let original {
            guard try Data(contentsOf: target) == Data(original.utf8) else {
                throw Failure("文件已在其他程序中修改。请复制需要保留的编辑，再重新打开文件。")
            }
            try bytes.write(to: target, options: .atomic)
        } else {
            try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            try bytes.write(to: target, options: .withoutOverwriting)
        }
    }

    static func createSkill(_ name: String, in source: Source) throws -> URL {
        guard name.range(of: #"^[a-z0-9]+(-[a-z0-9]+)*$"#, options: .regularExpression) != nil, name.count <= 64 else {
            throw Failure("名称请使用小写字母、数字和单个连字符，最多 64 个字符。")
        }
        let dir = source.url.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: source.url, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
        let file = dir.appendingPathComponent("SKILL.md")
        try write(file, original: nil, content: "---\nname: \(name)\ndescription: 描述技能的用途和适用场景\n---\n\n# \(name)\n\n")
        return file
    }
}

struct LibraryFilter: Equatable {
    var app = ""
    var scope = ""
    var sourceID = ""
    var query = ""
    var onlyExisting = false

    func matches(_ source: Source) -> Bool {
        (app.isEmpty || source.software.contains(app)) && (scope.isEmpty || scope == source.location)
    }

    func apply(_ items: [Item], skills: Bool) -> [Item] {
        let terms = query.lowercased().split(whereSeparator: { $0.isWhitespace })
        return items.filter { item in
            item.source.skills == skills && matches(item.source) &&
            (sourceID.isEmpty || item.source.id == sourceID) &&
            (skills || !onlyExisting || item.exists) && terms.allSatisfy { item.searchText.range(of: $0, options: .literal) != nil }
        }
    }
}

struct Catalog: Codable {
    var sources = [Source]()
    var items = [Item]()
    var errors = [String]()

    static func load(home: URL, project: URL?, extras: [Source], progress: (ScanUpdate) -> Void = { _ in }) throws -> Catalog {
        var index = Catalog()
        index.sources = Library.sources(home: home, project: project, extras: extras)
        for (i, source) in index.sources.enumerated() {
            progress(ScanUpdate(i, index.sources.count, source.displayLabel))
            try Task.checkCancellation()
            do {
                let rows = try Library.items(source) { index.errors.append($0) }
                index.items.append(contentsOf: rows)
            }
            catch is CancellationError { throw CancellationError() }
            catch { index.errors.append(source.path + " — " + error.localizedDescription) }
        }
        index.items.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        progress(ScanUpdate(index.sources.count, index.sources.count, "索引完成"))
        return index
    }

    mutating func update(_ changed: Item) {
        let affected = items.filter { $0.id == changed.id || $0.resolvedPath == changed.resolvedPath }
        let ids = Set(affected.map(\.id))
        items.removeAll { ids.contains($0.id) }
        let candidates = affected.contains { $0.id == changed.id } ? affected : affected + [changed]
        for item in candidates {
            let exists = FileManager.default.fileExists(atPath: item.url.path)
            if item.source.skills && !exists { continue }
            let body = item.source.skills ? (try? String(contentsOf: item.url, encoding: .utf8)) ?? "" : ""
            items.append(Item(url: item.url, source: item.source, body: body, singleFile: item.singleFile))
        }
        items.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    static func preview(_ item: Item) throws -> String {
        guard item.exists else { return "此位置尚无入口文件。" }
        let file = try FileHandle(forReadingFrom: item.url)
        defer { try? file.close() }
        let limit = 24 * 1024
        let data = try file.read(upToCount: limit + 1) ?? Data()
        guard data.count > limit else { return String(decoding: data, as: UTF8.self) }
        var end = limit
        while end > 0 && data[end] & 0xC0 == 0x80 { end -= 1 }
        return String(decoding: data.prefix(end), as: UTF8.self) + "\n\n预览已截取前 24 KB。点击「编辑」可查看全文。"
    }
}
