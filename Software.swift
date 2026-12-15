import Foundation

enum Channel: Hashable {
    case brew(String, cask: Bool)
    case npm(String)
    case uv(String)
    case vscode(String)

    var package: String {
        switch self {
        case let .brew(p, _), let .npm(p), let .uv(p), let .vscode(p): return p
        }
    }
}

struct AgentSoftware: Identifiable {
    let name: String
    let command: String
    let site: String
    let channels: [Channel]
    let data: [String]
    var id: String { name }
    var app: String? = nil
    var bundleID: String? = nil
    var native: [String] = []
    var legacyNpm: [String] = []

    static let all: [Self] = [
        .init(name: "Claude Code", command: "claude", site: "https://code.claude.com/docs/en/setup", channels: [.brew("claude-code", cask: true), .npm("@anthropic-ai/claude-code")], data: [".claude", ".claude.json", ".cache/claude", ".local/state/claude"], native: [".local/bin/claude", ".local/share/claude/versions"]),
        .init(name: "Codex CLI", command: "codex", site: "https://github.com/openai/codex", channels: [.brew("codex", cask: true), .npm("@openai/codex")], data: [".codex"]),
        .init(name: "Pi", command: "pi", site: "https://pi.dev", channels: [.npm("@earendil-works/pi-coding-agent"), .brew("pi-coding-agent", cask: false)], data: [".pi/agent"], legacyNpm: ["@mariozechner/pi-coding-agent"]),
        .init(name: "OpenClaw", command: "openclaw", site: "https://docs.openclaw.ai", channels: [.npm("openclaw"), .brew("openclaw-cli", cask: false), .brew("openclaw", cask: true)], data: [".openclaw", "Library/Application Support/OpenClaw", "Library/Caches/ai.openclaw.mac", "Library/Preferences/ai.openclaw.mac.plist"], app: "OpenClaw", bundleID: "ai.openclaw.mac"),
        .init(name: "Hermes Agent", command: "hermes", site: "https://github.com/NousResearch/hermes-agent", channels: [.brew("hermes-agent", cask: false)], data: [".hermes"]),
        .init(name: "OpenCode", command: "opencode", site: "https://opencode.ai/docs", channels: [.brew("opencode", cask: false), .npm("opencode-ai")], data: [".opencode", ".config/opencode", ".local/share/opencode", ".local/state/opencode", ".cache/opencode"], native: [".opencode/bin/opencode"]),
        .init(name: "Gemini CLI", command: "gemini", site: "https://github.com/google-gemini/gemini-cli", channels: [.npm("@google/gemini-cli"), .brew("gemini-cli", cask: false)], data: [".gemini/settings.json", ".gemini/oauth_creds.json", ".gemini/google_accounts.json", ".gemini/trustedFolders.json", ".gemini/history", ".gemini/tmp", ".gemini/skills", ".gemini/GEMINI.md"]),
        .init(name: "Cursor", command: "cursor-agent", site: "https://cursor.com/downloads", channels: [.brew("cursor-cli", cask: true)], data: [".cursor", "Library/Application Support/Cursor", "Library/Caches/com.todesktop.230313mzl4w4u92", "Library/Preferences/com.todesktop.230313mzl4w4u92.plist"], app: "Cursor", bundleID: "com.todesktop.230313mzl4w4u92", native: [".local/bin/cursor-agent", ".local/share/cursor-agent/versions"]),
        .init(name: "GitHub Copilot CLI", command: "copilot", site: "https://github.com/github/copilot-cli", channels: [.npm("@github/copilot"), .brew("copilot-cli", cask: true)], data: [".copilot"]),
        .init(name: "Qwen Code", command: "qwen", site: "https://github.com/QwenLM/qwen-code", channels: [.npm("@qwen-code/qwen-code"), .brew("qwen-code", cask: false)], data: [".qwen"]),
        .init(name: "Cline", command: "cline", site: "https://github.com/cline/cline", channels: [.npm("cline"), .vscode("saoudrizwan.claude-dev")], data: [".cline", "Documents/Cline", "Library/Application Support/Code/User/globalStorage/saoudrizwan.claude-dev"]),
        .init(name: "Continue", command: "cn", site: "https://github.com/continuedev/continue", channels: [.npm("@continuedev/cn"), .vscode("continue.continue")], data: [".continue", "Library/Application Support/Code/User/globalStorage/continue.continue"]),
        .init(name: "Kilo Code", command: "kilo", site: "https://github.com/Kilo-Org/kilocode", channels: [.npm("@kilocode/cli"), .vscode("kilocode.kilo-code")], data: [".kilo", ".kilocode", "Library/Application Support/Code/User/globalStorage/kilocode.kilo-code"], native: [".kilo/bin/kilo"]),
        .init(name: "Goose", command: "goose", site: "https://github.com/aaif-goose/goose", channels: [.brew("block-goose-cli", cask: false), .brew("block-goose", cask: true)], data: [".config/goose", ".local/share/goose", ".cache/goose", "Library/Application Support/Goose", "Library/Preferences/com.electron.goose.plist"], app: "Goose", bundleID: "com.electron.goose"),
        .init(name: "Aider", command: "aider", site: "https://aider.chat", channels: [.brew("aider", cask: false), .uv("aider-chat")], data: [".aider.conf.yml", ".aider.model.settings.yml", ".aider.model.metadata.json", ".aider.chat.history.md", ".aider.input.history", ".aider"]),
        .init(name: "OpenHands CLI", command: "openhands", site: "https://github.com/OpenHands/OpenHands-CLI", channels: [.uv("openhands")], data: [".openhands"]),
        .init(name: "Amp", command: "amp", site: "https://ampcode.com/manual", channels: [.npm("@sourcegraph/amp")], data: [".config/amp", ".local/share/amp", ".cache/amp"]),
        .init(name: "Kimi Code CLI", command: "kimi", site: "https://github.com/MoonshotAI/kimi-cli", channels: [.uv("kimi-cli")], data: [".kimi", ".kimi-code"], native: [".kimi-code/bin/kimi"])
    ]
}

struct Invocation: Codable, Hashable {
    let binary: String
    let args: [String]
    var display: String { ([binary] + args).map { $0.contains(" ") ? "«" + $0 + "»" : $0 }.joined(separator: " ") }

    func run(path: String, quietErrors: Bool = false) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: binary)
        process.arguments = args
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = URL(fileURLWithPath: binary).deletingLastPathComponent().path + ":" + path
        env["HOMEBREW_NO_AUTO_UPDATE"] = "1"
        env["HOMEBREW_NO_AUTOREMOVE"] = "1"
        env["CI"] = "1"
        process.environment = env
        process.currentDirectoryURL = FileManager.default.homeDirectoryForCurrentUser
        process.standardInput = FileHandle.nullDevice
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = quietErrors ? FileHandle.nullDevice : pipe
        try process.run()
        let bytes = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        let output = String(decoding: bytes, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        guard process.terminationStatus == 0 else {
            throw Library.Failure("命令退出码 " + String(process.terminationStatus) + "：" + display + "\n" + String(output.suffix(2000)))
        }
        return output
    }
}

struct FileTarget: Codable, Hashable {
    let path: String
    let device: UInt64
    let inode: UInt64

    static func capture(_ path: String) -> Self? {
        guard let a = try? FileManager.default.attributesOfItem(atPath: path),
              let d = a[.systemNumber] as? NSNumber, let i = a[.systemFileNumber] as? NSNumber else { return nil }
        return Self(path: path, device: d.uint64Value, inode: i.uint64Value)
    }

    func trash() throws {
        guard Self.capture(path) == self else { throw Library.Failure("对象已变化，请刷新后重试：" + path) }
        try FileManager.default.trashItem(at: URL(fileURLWithPath: path, isDirectory: false), resultingItemURL: nil)
    }
}

enum SoftwareAction: Codable, Hashable {
    case command(Invocation)
    case trash(FileTarget)
    case native([FileTarget])
    var label: String {
        switch self {
        case let .command(i): return i.display
        case let .trash(t): return "移到废纸篓  " + t.path
        case let .native(files): return files.map { "移到废纸篓  " + $0.path }.joined(separator: "\n")
        }
    }
}

struct SoftwareState: Codable {
    var installs: [SoftwareAction] = []
    var removals: [SoftwareAction] = []
    var expectedReceipts: [SoftwareAction: SoftwareAction] = [:]
    var cleanup: [SoftwareAction] = []
    var locations: [String] = []
    var blockers: [String] = []
    var services: [SoftwareAction] = []
    var installed: Bool { !locations.isEmpty }
}

struct SoftwareInventory {
    let home: URL
    let paths: [String]
    let environment: [String: String]
    var rows = [String: SoftwareState]()
    var path: String { paths.joined(separator: ":") }
    private let fm = FileManager.default

    init(home: URL = FileManager.default.homeDirectoryForCurrentUser, searchPaths: [String]? = nil, environment: [String: String] = ProcessInfo.processInfo.environment) {
        self.home = home
        self.environment = environment
        if let searchPaths { paths = searchPaths; return }
        let nodeBase = home.appendingPathComponent(".nvm/versions/node")
        let nodes = ((try? FileManager.default.contentsOfDirectory(atPath: nodeBase.path)) ?? []).sorted { $0.localizedStandardCompare($1) == .orderedDescending }
        var seen = Set<String>()
        let systemPath = (environment["PATH"] ?? "").split(separator: ":").map(String.init)
        paths = (systemPath + nodes.map { nodeBase.path + "/" + $0 + "/bin" } +
                 [".local/bin", ".bun/bin", "Library/pnpm", "Library/pnpm/bin", ".opencode/bin", ".kilo/bin", ".kimi-code/bin", "go/bin"].map { home.appendingPathComponent($0).path } +
                 ["/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin"]).filter { $0.hasPrefix("/") && seen.insert(URL(fileURLWithPath: $0).standardizedFileURL.path).inserted }
    }

    func executables(_ name: String) -> [String] {
        paths.map { URL(fileURLWithPath: $0).appendingPathComponent(name).standardizedFileURL.path }.filter { fm.isExecutableFile(atPath: $0) }
    }

    // Reject redirected parent directories. The final component may itself be a link.
    func personalTarget(_ relative: String) -> FileTarget? {
        guard !relative.hasPrefix("/"), !relative.split(separator: "/").contains("..") else { return nil }
        let root = home.resolvingSymlinksInPath().standardizedFileURL
        let url = root.appendingPathComponent(relative)
        let parent = url.deletingLastPathComponent()
        guard parent.resolvingSymlinksInPath().standardizedFileURL.path == parent.standardizedFileURL.path else { return nil }
        return FileTarget.capture(url.path)
    }

    mutating func scan(only id: String? = nil, progress: (ScanUpdate) -> Void = { _ in }) {
        let agents = AgentSoftware.all.filter { id == nil || $0.id == id }
        progress(ScanUpdate(0, agents.count + 1, "检测安装渠道"))
        let channels = agents.flatMap(\.channels)
        let usesNode = channels.contains { if case .npm = $0 { return true }; return false }
        let usesUV = channels.contains { if case .uv = $0 { return true }; return false }
        let npmBins = usesNode ? executables("npm") : []
        let brewBins = executables("brew").filter { ["/opt/homebrew/bin/brew", "/usr/local/bin/brew"].contains($0) }
        let uv = usesUV ? executables("uv").first : nil
        let pnpm = executables("pnpm").first
        let code = (["/Applications/Visual Studio Code.app/Contents/Resources/app/bin/code"] + executables("code")).first { fm.isExecutableFile(atPath: $0) }
        func output(_ tool: String?, _ args: [String]) -> String? {
            guard let tool, let value = try? Invocation(binary: tool, args: args).run(path: path, quietErrors: true),
                  value.hasPrefix("/"), !value.contains("\n") else { return nil }
            return value
        }
        var npmRoots = [(String, String)]()
        for bin in npmBins {
            if let prefix = output(bin, ["prefix", "-g"]), !npmRoots.contains(where: { $0.1 == prefix }) { npmRoots.append((bin, prefix)) }
        }
        var pnpmRoots = [(String, String, String)]()
        let cached = home.appendingPathComponent("Library/pnpm/.tools/pnpm")
        let versions = ((try? fm.contentsOfDirectory(atPath: cached.path)) ?? []).filter {
            $0.range(of: #"^10\.[0-9]+\.[0-9]+$"#, options: .regularExpression) != nil
        }.sorted { $0.localizedStandardCompare($1) == .orderedDescending }
        let legacy = versions.first.map { cached.appendingPathComponent($0 + "/bin/pnpm").path }
        for bin in [pnpm, legacy].compactMap({ $0 }) where usesNode && fm.isExecutableFile(atPath: bin) {
            if let root = output(bin, ["root", "-g"]), let dir = output(bin, ["bin", "-g"]),
               !pnpmRoots.contains(where: { $0.1 == root }) { pnpmRoots.append((bin, root, dir)) }
        }
        let bun = executables("bun").first
        let bunRoot = home.appendingPathComponent(".bun/install/global/node_modules")

        let uvRoot = output(uv, ["tool", "dir"])
        let extensions = (try? fm.contentsOfDirectory(atPath: home.appendingPathComponent(".vscode/extensions").path)) ?? []
        for (i, agent) in agents.enumerated() {
            progress(ScanUpdate(i + 1, agents.count + 1, agent.name))
            var state = SoftwareState()
            var covered = Set<String>()
            func canonical(_ path: String) -> String { URL(fileURLWithPath: path).resolvingSymlinksInPath().standardizedFileURL.path }
            func add(_ path: String, _ action: SoftwareAction) {
                if !state.removals.contains(action) { state.removals.append(action); state.locations.append(path) }
            }
            func install(_ tool: String, _ args: [String], undo: [String]) {
                let action = SoftwareAction.command(.init(binary: tool, args: args))
                state.installs.append(action)
                state.expectedReceipts[action] = .command(.init(binary: tool, args: undo))
            }
            var caskApp = false
            let channels = agent.channels + agent.legacyNpm.map { Channel.npm($0) }
            for channel in channels {
                let pkg = channel.package
                switch channel {
                case let .brew(_, cask):
                    for (i, bin) in brewBins.enumerated() {
                        let prefix = URL(fileURLWithPath: bin).deletingLastPathComponent().deletingLastPathComponent().path
                        let args = [cask ? "--cask" : "--formula", pkg]
                        if i == 0 { install(bin, ["install"] + args, undo: ["uninstall"] + args) }
                        let receipt = prefix + (cask ? "/Caskroom/" : "/Cellar/") + pkg
                        guard (try? fm.contentsOfDirectory(atPath: receipt).isEmpty) == false else { continue }
                        add(receipt, .command(.init(binary: bin, args: ["uninstall"] + args)))
                        covered.insert(canonical(prefix + "/bin/" + agent.command))
                        if cask && ["block-goose", "openclaw"].contains(pkg) { caskApp = true }
                    }
                case .npm:
                    if !agent.legacyNpm.contains(pkg), let (bin, prefix) = npmRoots.first { install(bin, ["install", "-g", "--prefix", prefix, pkg], undo: ["uninstall", "-g", "--prefix", prefix, pkg]) }
                    for (bin, prefix) in npmRoots {
                        let root = prefix + "/lib/node_modules/" + pkg
                        if fm.fileExists(atPath: root + "/package.json") {
                            add(root, .command(.init(binary: bin, args: ["uninstall", "-g", "--prefix", prefix, pkg])))
                            covered.insert(canonical(prefix + "/bin/" + agent.command))
                        }
                    }
                    for (tool, root, binDir) in pnpmRoots where fm.fileExists(atPath: root + "/" + pkg + "/package.json") {
                        add(root + "/" + pkg, .command(.init(binary: tool, args: ["remove", "-g", pkg])))
                        covered.insert(canonical(binDir + "/" + agent.command))
                    }
                    if let bun, fm.fileExists(atPath: bunRoot.appendingPathComponent(pkg + "/package.json").path) {
                        add(bunRoot.appendingPathComponent(pkg).path, .command(.init(binary: bun, args: ["remove", "-g", pkg])))
                        covered.insert(canonical(home.appendingPathComponent(".bun/bin/" + agent.command).path))
                    }
                case .uv:
                    if let uv {
                        install(uv, ["tool", "install", pkg], undo: ["tool", "uninstall", pkg])
                        if let root = uvRoot, fm.fileExists(atPath: root + "/" + pkg + "/uv-receipt.toml") {
                            add(root + "/" + pkg, .command(.init(binary: uv, args: ["tool", "uninstall", pkg])))
                            covered.insert(canonical(home.appendingPathComponent(".local/bin/" + agent.command).path))
                        }
                    }
                case .vscode:
                    if let code {
                        install(code, ["--install-extension", pkg], undo: ["--uninstall-extension", pkg])
                        if extensions.contains(where: { $0.lowercased().hasPrefix(pkg + "-") }),
                           let ids = try? Invocation(binary: code, args: ["--list-extensions"]).run(path: path),
                           ids.lowercased().split(separator: "\n").contains(Substring(pkg)) {
                            add("VS Code · " + pkg, .command(.init(binary: code, args: ["--uninstall-extension", pkg])))
                        }
                    }
                }
            }
            if let app = agent.app {
                for base in ["/Applications", home.appendingPathComponent("Applications").path] {
                    let appPath = base + "/" + app + ".app"
                    if fm.fileExists(atPath: appPath), !(caskApp && base == "/Applications"), let target = FileTarget.capture(appPath) {
                        if Bundle(url: URL(fileURLWithPath: appPath))?.bundleIdentifier == agent.bundleID {
                            add(appPath, .trash(target))
                        } else {
                            state.locations.append(appPath)
                            state.blockers.append("应用标识不匹配：" + appPath)
                        }
                    }
                }
            }
            var nativeFiles = [FileTarget]()
            for relative in agent.native {
                if let target = personalTarget(relative) {
                    if relative.hasPrefix(".local/bin/") {
                        let versions = home.appendingPathComponent(".local/share/" + agent.command + "/versions")
                        guard canonical(target.path).hasPrefix(canonical(versions.path) + "/") else { continue }
                    }
                    if !covered.contains(canonical(target.path)) { nativeFiles.append(target); covered.insert(canonical(target.path)) }
                }
            }
            if !nativeFiles.isEmpty {
                add(nativeFiles.map(\.path).joined(separator: "\n"), .native(nativeFiles))
            }
            for bin in executables(agent.command) where !covered.contains(canonical(bin)) {
                if !state.locations.contains(bin) {
                    state.locations.append(bin)
                    state.blockers.append((bin.contains(".app/Contents/") ? "宿主应用内嵌组件：" : "安装来源未识别：") + bin)
                }
            }
            let overrides = ["Codex CLI": ("CODEX_HOME", ".codex"), "Hermes Agent": ("HERMES_HOME", ".hermes"),
                             "Pi": ("PI_CODING_AGENT_DIR", ".pi/agent"), "OpenClaw": ("OPENCLAW_STATE_DIR", ".openclaw")]
            if let (key, relative) = overrides[agent.name], let value = environment[key],
               !value.isEmpty && canonical(value) != canonical(home.appendingPathComponent(relative).path) {
                state.blockers.append("检测到自定义 " + key + "，请单独核对其内容：" + value)
            }
            state.cleanup = agent.data.compactMap { personalTarget($0) }.map(SoftwareAction.trash)
            for relative in agent.data where fm.fileExists(atPath: home.appendingPathComponent(relative).path) && personalTarget(relative) == nil {
                state.blockers.append("数据目录经过重定向：" + home.appendingPathComponent(relative).path)
            }
            if ["OpenClaw", "Hermes Agent"].contains(agent.name) {
                let jobs = (try? fm.contentsOfDirectory(atPath: home.appendingPathComponent("Library/LaunchAgents").path)) ?? []
                let baseLabel = agent.name == "OpenClaw" ? "ai.openclaw.gateway" : "ai.hermes.gateway"
                for job in jobs.sorted() where job.lowercased().contains(agent.name == "OpenClaw" ? "openclaw" : "hermes") {
                    let relative = "Library/LaunchAgents/" + job
                    guard let target = personalTarget(relative),
                          let data = try? Data(contentsOf: URL(fileURLWithPath: target.path)),
                          let plist = (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any],
                          let label = plist["Label"] as? String, job == label + ".plist",
                          label == baseLabel || label.hasPrefix(baseLabel + "-"),
                          let args = plist["ProgramArguments"] as? [String],
                          args.contains(where: { $0.lowercased().contains(agent.command) }) else {
                        state.blockers.append("请在该软件中核对未知后台服务：" + job)
                        continue
                    }
                    let domain = "gui/" + String(getuid()) + "/" + label
                    let tool = "/bin/launchctl"
                    if (try? Invocation(binary: tool, args: ["print", domain]).run(path: path, quietErrors: true)) != nil {
                        state.services.append(.command(.init(binary: tool, args: ["bootout", domain])))
                    }
                    state.services.append(.trash(target))
                }
            }
            let installedActions = Set(state.removals)
            state.installs = state.installs.filter { action in
                guard let receipt = state.expectedReceipts[action] else { return true }
                return !installedActions.contains(receipt)
            }
            rows[agent.id] = state
        }
        progress(ScanUpdate(agents.count + 1, agents.count + 1, "软件检测完成"))
    }
}

enum SoftwareOperation {
    case install(SoftwareAction)
    case remove(SoftwareAction)
    case purge

    var title: String {
        switch self {
        case .install: return "安装"
        case .remove: return "卸载"
        case .purge: return "彻底卸载"
        }
    }

    func steps(_ state: SoftwareState) throws -> [SoftwareAction] {
        switch self {
        case let .install(action):
            guard state.installs.contains(action) else { throw Library.Failure("安装渠道已变化。") }
            return [action]
        case let .remove(action):
            guard state.removals.contains(action) else { throw Library.Failure("安装记录已变化。") }
            return [action]
        case .purge:
            guard state.blockers.isEmpty else { throw Library.Failure(state.blockers.joined(separator: "\n")) }
            return state.services + state.removals + state.cleanup
        }
    }
}

struct SoftwarePlan: Identifiable {
    let id = UUID()
    let agent: AgentSoftware
    let operation: SoftwareOperation
    let steps: [SoftwareAction]
}

extension SoftwareInventory {
    mutating func execute(_ plan: SoftwarePlan, progress: (ScanUpdate) -> Void = { _ in }, moveToTrash: (FileTarget) throws -> Void = { try $0.trash() }) -> String {
        let total = plan.steps.count + 2
        progress(ScanUpdate(0, total, "核对 " + plan.agent.name))
        self.scan(only: plan.agent.id)
        var completed = 0
        var message: String
        do {
            let before = self.rows[plan.agent.id] ?? SoftwareState()
            let actual = try plan.operation.steps(before)
            guard !actual.isEmpty, actual == plan.steps else {
                throw Library.Failure("确认后的路径或安装渠道发生变化，请重新查看操作清单。")
            }
            func run(_ action: SoftwareAction) throws {
                progress(ScanUpdate(completed + 1, total, action.label))
                switch action {
                case let .command(cmd): _ = try cmd.run(path: self.path)
                case let .trash(target): try moveToTrash(target)
                case let .native(files): for target in files { try moveToTrash(target) }
                }
                completed += 1
            }
            if case .purge = plan.operation {
                for step in before.services + before.removals { try run(step) }
                progress(ScanUpdate(completed + 1, total, "核对剩余软件副本"))
                self.scan(only: plan.agent.id)
                let remaining = self.rows[plan.agent.id] ?? SoftwareState()
                guard !remaining.installed, remaining.blockers.isEmpty, remaining.services.isEmpty else {
                    throw Library.Failure("仍有软件副本或后台服务，请检查刷新后的列表。")
                }
                for step in remaining.cleanup {
                    guard before.cleanup.contains(step) else { throw Library.Failure("数据已变化，请重新确认。") }
                    try run(step)
                }
            } else {
                for step in actual { try run(step) }
            }
            progress(ScanUpdate(total - 1, total, "验证操作结果"))
            self.scan(only: plan.agent.id)
            let after = self.rows[plan.agent.id] ?? SoftwareState()
            switch plan.operation {
            case .purge where after.installed || !after.cleanup.isEmpty || !after.blockers.isEmpty || !after.services.isEmpty:
                throw Library.Failure("仍有本地项目需要处理，请查看最新清单。")
            case .remove(let action) where after.removals.contains(action):
                throw Library.Failure("仍然检测到所选安装记录。")
            case .install(let action) where !after.removals.contains(where: { $0 == before.expectedReceipts[action] }):
                throw Library.Failure("安装命令已结束，但尚未检测到软件。")
            default: break
            }
            message = plan.agent.name + "：" + plan.operation.title + "完成。"
        } catch {
            self.scan(only: plan.agent.id)
            message = "已完成 " + String(completed) + " 步。\n" + error.localizedDescription
        }
        return message
    }
}
