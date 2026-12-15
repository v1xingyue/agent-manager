import Foundation

// Paths are relative to the user's home or the selected project. A repeated path
// across agents describes one shared file or directory with several consumers.
struct AgentLayout {
    var personalSkills: [String] = []
    var projectSkills: [String] = []
    var personalEntries: [String] = []
    var projectEntries: [String] = []
    var personalRules: [RuleFolder] = []
    var projectRules: [RuleFolder] = []
}

struct RuleFolder {
    let path: String
    let suffix: String
    let starter: String
    init(_ path: String, _ suffix: String = ".md", _ starter: String = "instructions.md") {
        self.path = path
        self.suffix = suffix
        self.starter = starter
    }
}

extension AgentSoftware {
    // The catalog's stable executable identifier ties layouts to the software page.
    var layout: AgentLayout {
        let shared = ".agents/skills"
        let entry = "AGENTS.md"
        switch command {
        case "claude": return .init(personalSkills: [".claude/skills"], projectSkills: [".claude/skills"], personalEntries: [".claude/CLAUDE.md"], projectEntries: ["CLAUDE.md"], personalRules: [.init(".claude/rules")], projectRules: [.init(".claude/rules")])
        case "codex": return .init(personalSkills: [".codex/skills", shared], projectSkills: [shared], personalEntries: [".codex/AGENTS.md"], projectEntries: [entry])
        case "pi": return .init(personalSkills: [".pi/agent/skills", shared], projectSkills: [".pi/skills", shared], personalEntries: [".pi/agent/AGENTS.md", ".pi/agent/SYSTEM.md"], projectEntries: [entry])
        case "openclaw": return .init(personalSkills: [".openclaw/skills"])
        case "hermes": return .init(personalSkills: [".hermes/skills"], projectSkills: [".hermes/skills"], personalEntries: [".hermes/SOUL.md"], projectEntries: [entry])
        case "opencode": return .init(personalSkills: [".config/opencode/skills", shared], projectSkills: [".opencode/skills", shared], personalEntries: [".config/opencode/AGENTS.md"], projectEntries: [entry])
        case "gemini": return .init(personalSkills: [".gemini/skills"], projectSkills: [".gemini/skills", shared], personalEntries: [".gemini/GEMINI.md"], projectEntries: ["GEMINI.md"])
        case "cursor-agent": return .init(personalSkills: [".cursor/skills"], projectSkills: [".cursor/skills", shared], projectEntries: [entry], projectRules: [.init(".cursor/rules", ".mdc", "instructions.mdc")])
        case "copilot": return .init(personalSkills: [".copilot/skills"], projectSkills: [".github/skills", shared], personalEntries: [".copilot/copilot-instructions.md"], projectEntries: [".github/copilot-instructions.md", entry], projectRules: [.init(".github/instructions", ".instructions.md", "project.instructions.md")])
        case "qwen": return .init(personalSkills: [".qwen/skills"], projectSkills: [".qwen/skills"], personalEntries: [".qwen/AGENTS.md", ".qwen/QWEN.md"], projectEntries: [entry, "QWEN.md"])
        case "cline": return .init(personalSkills: [".cline/skills", shared], projectSkills: [".cline/skills", ".clinerules/skills", shared], personalEntries: [".agents/AGENTS.md"], projectEntries: [entry], personalRules: [.init("Documents/Cline/Rules"), .init(".cline/rules")], projectRules: [.init(".clinerules"), .init(".cline/rules")])
        case "cn": return .init(personalSkills: [".continue/skills"], projectSkills: [".continue/skills"], personalRules: [.init(".continue/rules")], projectRules: [.init(".continue/rules")])
        case "kilo": return .init(personalSkills: [".kilo/skills"], projectSkills: [".kilocode/skills", shared], projectEntries: [entry], projectRules: [.init(".kilocode/rules")])
        case "goose": return .init(personalSkills: [".config/goose/skills", shared], projectSkills: [".goose/skills", shared], personalEntries: [".config/goose/.goosehints"], projectEntries: [".goosehints"])
        case "aider": return .init(personalEntries: [".aider.conf.yml"], projectEntries: [".aider.conf.yml"])
        case "openhands": return .init(personalSkills: [".openhands/skills"], projectSkills: [".openhands/skills"], projectEntries: [entry])
        case "amp": return .init(personalSkills: [".config/agents/skills"], projectSkills: [shared], personalEntries: [".config/amp/AGENTS.md"], projectEntries: [entry])
        case "kimi": return .init(personalSkills: [".kimi/skills", ".config/agents/skills", shared, ".claude/skills", ".codex/skills"], projectSkills: [".kimi/skills", shared, ".claude/skills", ".codex/skills"], projectEntries: [entry])
        default: return .init()
        }
    }
}

enum Compatibility {
    private struct OpenClawConfig: Decodable {
        struct Agent: Decodable { let workspace: String? }
        struct Agents: Decodable { let defaults: Agent?; let list: [Agent]? }
        let agents: Agents?
    }

    private static func configuredWorkspaces(_ config: URL, home: URL) -> [URL] {
        let decoder = JSONDecoder()
        decoder.allowsJSON5 = true
        guard let data = try? Data(contentsOf: config),
              let agents = (try? decoder.decode(OpenClawConfig.self, from: data))?.agents else { return [] }
        return ([agents.defaults].compactMap { $0 } + (agents.list ?? [])).compactMap { agent in
            guard let path = agent.workspace else { return nil }
            if path.hasPrefix("~/") { return home.appendingPathComponent(String(path.dropFirst(2))) }
            return path.hasPrefix("/") ? URL(fileURLWithPath: path) : nil
        }
    }

    static func sources(home: URL, project: URL?, extras: [Source], environment: [String: String]) -> [Source] {
        let fm = FileManager.default
        let roots = [(".claude", "CLAUDE_CONFIG_DIR"), (".codex", "CODEX_HOME"), (".pi/agent", "PI_CODING_AGENT_DIR"), (".hermes", "HERMES_HOME"), (".openclaw", "OPENCLAW_STATE_DIR"), (".config", "XDG_CONFIG_HOME")]
        func personal(_ path: String) -> URL {
            for (prefix, variable) in roots where path == prefix || path.hasPrefix(prefix + "/") {
                if let value = environment[variable], value.hasPrefix("/") {
                    return URL(fileURLWithPath: value).appendingPathComponent(String(path.dropFirst(prefix.count)).trimmingCharacters(in: CharacterSet(charactersIn: "/")))
                }
            }
            return home.appendingPathComponent(path)
        }
        var result = [Source]()
        var positions = [String: Int]()
        func merge(_ source: Source) {
            if let i = positions[source.id] {
                result[i].apps = Array(Set(result[i].software + source.software)).sorted()
            } else {
                positions[source.id] = result.count
                result.append(source)
            }
        }
        func add(_ url: URL, _ agent: AgentSoftware, _ scope: String, skills: Bool) {
            merge(Source(label: agent.name + " · " + scope, path: url.standardizedFileURL.path, skills: skills, apps: [agent.name], scope: scope))
        }
        func rules(_ folder: URL, _ rule: RuleFolder, _ agent: AgentSoftware, _ scope: String) {
            // Older versions of Cline also accept a single .clinerules file.
            if (try? folder.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true {
                if folder.lastPathComponent == ".clinerules" { add(folder, agent, scope, skills: false) }
                return
            }
            let files = ((try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles])) ?? []).filter {
                $0.lastPathComponent.lowercased().hasSuffix(rule.suffix) && (try? $0.resolvingSymlinksInPath().resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true
            }.sorted { $0.path < $1.path }
            for file in files.isEmpty ? [folder.appendingPathComponent(rule.starter)] : files { add(file, agent, scope, skills: false) }
        }
        func subdirectories(_ parent: URL) -> [URL] {
            ((try? fm.contentsOfDirectory(at: parent, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles])) ?? [])
                .filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
                .sorted { $0.path < $1.path }
        }
        for agent in AgentSoftware.all {
            let layout = agent.layout
            for path in layout.personalSkills { add(personal(path), agent, "个人", skills: true) }
            for path in layout.personalEntries { add(personal(path), agent, "个人", skills: false) }
            for rule in layout.personalRules { rules(personal(rule.path), rule, agent, "个人") }
            if ["claude", "codex"].contains(agent.command) {
                let base = personal(agent.command == "claude" ? ".claude" : ".codex")
                let cache = base.appendingPathComponent("plugins/cache")
                for marketplace in subdirectories(cache) {
                    for plugin in subdirectories(marketplace) {
                        for version in subdirectories(plugin) {
                            let skills = version.appendingPathComponent("skills")
                            if (try? skills.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
                                let label = agent.name + " · " + plugin.lastPathComponent + " " + version.lastPathComponent
                                merge(Source(label: label, path: skills.standardizedFileURL.path, skills: true, apps: [agent.name], scope: "插件"))
                            }
                        }
                    }
                }
                let system = base.appendingPathComponent("skills/.system")
                if agent.command == "codex", fm.fileExists(atPath: system.path) { add(system, agent, "系统", skills: true) }
            }
            if agent.command == "openclaw" {
                let base = personal(".openclaw")
                let dirs = (try? fm.contentsOfDirectory(at: base, includingPropertiesForKeys: [.isDirectoryKey])) ?? []
                let workspaces = [base.appendingPathComponent("workspace")] + dirs.filter {
                    $0.lastPathComponent.hasPrefix("workspace-") && (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
                }.sorted { $0.path < $1.path }
                let config = environment["OPENCLAW_CONFIG_PATH"].flatMap { $0.hasPrefix("/") ? URL(fileURLWithPath: $0) : nil } ?? base.appendingPathComponent("openclaw.json")
                for workspace in workspaces + configuredWorkspaces(config, home: home) {
                    add(workspace.appendingPathComponent("skills"), agent, "工作区", skills: true)
                    for file in ["AGENTS.md", "SOUL.md", "IDENTITY.md", "USER.md"] { add(workspace.appendingPathComponent(file), agent, "工作区", skills: false) }
                }
            }
            guard let project else { continue }
            for path in layout.projectSkills { add(project.appendingPathComponent(path), agent, "项目", skills: true) }
            for path in layout.projectEntries { add(project.appendingPathComponent(path), agent, "项目", skills: false) }
            for rule in layout.projectRules { rules(project.appendingPathComponent(rule.path), rule, agent, "项目") }
            let optional = ["claude": [".claude/CLAUDE.md", "CLAUDE.local.md"], "codex": ["AGENTS.override.md"], "cursor-agent": [".cursorrules"], "pi": [".pi/SYSTEM.md", ".pi/APPEND_SYSTEM.md"]]
            for file in optional[agent.command] ?? [] where fm.fileExists(atPath: project.appendingPathComponent(file).path) {
                add(project.appendingPathComponent(file), agent, "项目", skills: false)
            }
        }
        extras.forEach(merge)
        return result
    }
}
