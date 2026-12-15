import Foundation

struct Source: Hashable, Codable, Identifiable {
    let label: String
    let path: String
    let skills: Bool
    var apps: [String]? = nil
    var scope: String? = nil
    var software: [String] { apps ?? ["自定义"] }
    var location: String { scope ?? "自定义" }
    var id: String { "\(skills)|\(path)" }
    var url: URL { URL(fileURLWithPath: path) }
}

struct Item: Identifiable {
    let url: URL
    let source: Source
    let id: String
    let name: String
    let exists: Bool
    let searchText: String

    init(url: URL, source: Source, body: String = "") {
        self.url = url
        self.source = source
        id = source.id + "|" + url.path
        name = source.skills ? url.deletingLastPathComponent().lastPathComponent : url.lastPathComponent
        exists = source.skills || FileManager.default.fileExists(atPath: url.path)
        searchText = (name + " " + source.label + " " + url.path + "\n" + body).lowercased()
    }

}

enum Library {
    static func sources(home: URL, project: URL?, extras: [Source]) -> [Source] {
        var result = [Source]()
        func add(_ label: String, _ base: URL, _ path: String, _ skills: Bool, apps: [String]? = nil) {
            let parts = label.components(separatedBy: " · ")
            let scope = parts.last == "个人" ? "个人" : (base == project ? "项目" : "工作区")
            result.append(Source(label: label, path: base.appendingPathComponent(path).path, skills: skills,
                                 apps: apps ?? [parts[0]], scope: scope))
        }
        let codex = ProcessInfo.processInfo.environment["CODEX_HOME"].map { URL(fileURLWithPath: $0) } ?? home.appendingPathComponent(".codex")
        add("Claude Code · 个人", home, ".claude/skills", true)
        add("Codex · 个人", codex, "skills", true)
        add("共享 · 个人", home, ".agents/skills", true)
        add("Claude Code · 个人", home, ".claude/CLAUDE.md", false)
        add("Codex · 个人", codex, "AGENTS.md", false)
        func configDir(_ variable: String, _ fallback: String) -> URL {
            if let value = ProcessInfo.processInfo.environment[variable], !value.isEmpty {
                return URL(fileURLWithPath: (value as NSString).expandingTildeInPath)
            }
            return home.appendingPathComponent(fallback)
        }
        let pi = configDir("PI_CODING_AGENT_DIR", ".pi/agent")
        let hermes = configDir("HERMES_HOME", ".hermes")
        let claw = configDir("OPENCLAW_STATE_DIR", ".openclaw")
        let opencode = configDir("XDG_CONFIG_HOME", ".config").appendingPathComponent("opencode")
        for (label, root, entry) in [
            ("Pi", pi, "AGENTS.md"), ("Hermes Agent", hermes, "SOUL.md"),
            ("Gemini CLI", home.appendingPathComponent(".gemini"), "GEMINI.md"),
            ("OpenCode", opencode, "AGENTS.md")
        ] {
            add(label + " · 个人", root, "skills", true)
            add(label + " · 个人", root, entry, false)
        }
        add("Cursor · 个人", home, ".cursor/skills", true)
        add("OpenClaw · 个人", claw, "skills", true)
        let clawDirs = (try? FileManager.default.contentsOfDirectory(at: claw, includingPropertiesForKeys: [.isDirectoryKey])) ?? []
        let workspaces = [claw.appendingPathComponent("workspace")] + clawDirs.filter {
            $0.lastPathComponent.hasPrefix("workspace-") && (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
        }.sorted { $0.path < $1.path }
        for workspace in workspaces {
            let label = "OpenClaw · " + workspace.lastPathComponent
            add(label, workspace, "skills", true)
            for entry in ["AGENTS.md", "SOUL.md", "IDENTITY.md", "USER.md"] {
                add(label, workspace, entry, false)
            }
        }
        if let project {
            add("Claude Code · 项目", project, ".claude/skills", true)
            add("共享 · 项目", project, ".agents/skills", true)
            add("Claude Code · 项目", project, "CLAUDE.md", false)
            add("Codex / Pi / Hermes / OpenCode / Cursor · 项目", project, "AGENTS.md", false, apps: ["Codex", "Pi", "Hermes Agent", "OpenCode", "Cursor"])
            for (label, path) in [("Pi", ".pi/skills"), ("Cursor", ".cursor/skills"), ("OpenCode", ".opencode/skills"), ("Gemini CLI", ".gemini/skills")] {
                add(label + " · 项目", project, path, true)
            }
            add("Gemini CLI · 项目", project, "GEMINI.md", false)
            for path in [".claude/CLAUDE.md", "CLAUDE.local.md", "AGENTS.override.md"] where FileManager.default.fileExists(atPath: project.appendingPathComponent(path).path) {
                add(path == "AGENTS.override.md" ? "Codex · 项目" : "Claude Code · 项目", project, path, false)
            }
        }
        var seen = Set<String>()
        return (result + extras).filter { seen.insert($0.id).inserted }
    }

    static func items(_ source: Source) throws -> [Item] {
        if !source.skills { return [Item(url: source.url, source: source)] }
        guard FileManager.default.fileExists(atPath: source.path) else { return [] }
        // Category directories may contain skills. Stop at each manifest so bundled
        // examples are not listed as independent skills. Follow linked skills safely.
        var found = [Item]()
        func scan(_ folder: URL, ancestors: Set<String>) throws {
            try Task.checkCancellation()
            let real = folder.resolvingSymlinksInPath().standardizedFileURL.path
            guard !ancestors.contains(real) else { return }
            let children = try FileManager.default.contentsOfDirectory(at: URL(fileURLWithPath: real, isDirectory: true), includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles])
            for child in children where (try? child.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true || (try? child.resolvingSymlinksInPath().resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
                let location = folder.appendingPathComponent(child.lastPathComponent, isDirectory: true)
                let manifest = location.appendingPathComponent("SKILL.md")
                if (try? manifest.resolvingSymlinksInPath().resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true {
                    let content = (try? String(contentsOf: manifest, encoding: .utf8)) ?? ""
                    found.append(Item(url: manifest, source: source, body: content))
                } else {
                    try scan(location, ancestors: ancestors.union([real]))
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
        let folder = item.url.deletingLastPathComponent()
        let root = item.source.url.standardizedFileURL.path
        guard item.source.skills, item.url.lastPathComponent == "SKILL.md",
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
        guard kind == .typeDirectory || kind == .typeSymbolicLink,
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

struct Catalog {
    var sources = [Source]()
    var items = [Item]()
    var errors = [String]()

    static func load(home: URL, project: URL?, extras: [Source]) throws -> Catalog {
        var index = Catalog()
        index.sources = Library.sources(home: home, project: project, extras: extras)
        for source in index.sources {
            try Task.checkCancellation()
            do { index.items += try Library.items(source) }
            catch is CancellationError { throw CancellationError() }
            catch { index.errors.append(source.path + " — " + error.localizedDescription) }
        }
        index.items.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        return index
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
