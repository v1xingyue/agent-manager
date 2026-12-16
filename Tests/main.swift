import Foundation

// Run in a disposable tree. The fixture never scans the developer's skill directories.
func checkLibrary(in base: URL) throws {
    let fm = FileManager.default
    let skills = base.appendingPathComponent("skills")
    let source = Source(label: "Pi", path: skills.path, skills: true, apps: ["Pi"], scope: "个人")
    let file = try Library.createSkill("receipt-review", in: source)
    let original = try String(contentsOf: file, encoding: .utf8)
    let content = original + "允许搜索账单正文 RECONCILE"
    try Library.write(file, original: original, content: content)
    do {
        try Library.write(file, original: original, content: "conflicting edit")
        fatalError("Overwrote an external edit")
    } catch is Library.Failure {}
    let link = skills.appendingPathComponent("alias")
    try fm.createSymbolicLink(at: link, withDestinationURL: file.deletingLastPathComponent())
    let rows = try Library.items(source)
    let matches = LibraryFilter(app: "Pi", scope: "个人", query: "账单 reconcile").apply(rows, skills: true)
    precondition(matches.count == 2)
    precondition(LibraryFilter(app: "Codex").apply(rows, skills: true).isEmpty)
    let alias = matches.first { $0.name == "alias" }!
    let target = try Library.trashTarget(for: alias)
    precondition(target.isLink && target.url.lastPathComponent == "alias")

    let external = Source(label: "external", path: base.appendingPathComponent("external").path, skills: true)
    _ = try Library.createSkill("external-skill", in: external)
    try fm.createSymbolicLink(at: skills.appendingPathComponent("category"), withDestinationURL: external.url)
    let externalItem = try Library.items(source).first { $0.name == "external-skill" }!
    do {
        _ = try Library.trashTarget(for: externalItem)
        fatalError("Allowed deletion through a linked external category")
    } catch is Library.Failure {}

    let entry = base.appendingPathComponent("AGENTS.md")
    try Library.write(entry, original: nil, content: "project rules")
    do {
        try Library.write(entry, original: nil, content: "duplicate")
        fatalError("Overwrote an existing entry")
    } catch let error as CocoaError {
        precondition(error.code == .fileWriteFileExists)
    }
}

let fixture = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
defer { try? FileManager.default.removeItem(at: fixture) }
try checkLibrary(in: fixture)
print("Library regression checks passed")

// A fake package manager uses an isolated prefix. All install and removal
// commands below are directed at this fixture, including the final purge.
func checkSoftware(in base: URL) throws {
    let fm = FileManager.default
    let bin = base.appendingPathComponent("bin")
    try fm.createDirectory(at: bin, withIntermediateDirectories: true)
    let mock = bin.appendingPathComponent("npm")
    try """
    #!/bin/sh
    set -eu
    prefix=${0%/bin/npm}
    pkg="$prefix/lib/node_modules/@openai/codex"
    case "$1" in
      prefix) echo diagnostic >&2; echo "$prefix" ;;
      install) /bin/mkdir -p "$pkg"; echo '{}' > "$pkg/package.json" ;;
      uninstall)
        /bin/rm "$pkg/package.json"; /bin/rmdir "$pkg"
        if [ -f "$prefix/another-copy" ]; then echo fixture > "$prefix/bin/codex"; /bin/chmod +x "$prefix/bin/codex"; fi
        ;;
      *) exit 13 ;;
    esac
    """.write(to: mock, atomically: true, encoding: .utf8)
    try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: mock.path)
    let agent = AgentSoftware.all.first { $0.command == "codex" }!
    var inventory = SoftwareInventory(home: base, searchPaths: [bin.path], environment: [:])
    inventory.scan()
    func run(_ operation: SoftwareOperation) throws {
        let steps = try operation.steps(inventory.rows[agent.id]!)
        let text = inventory.execute(SoftwarePlan(agent: agent, operation: operation, steps: steps), moveToTrash: { target in
            precondition(target.path.hasPrefix(base.resolvingSymlinksInPath().path + "/"))
            try fm.moveItem(atPath: target.path, toPath: base.appendingPathComponent("fixture-trash").path)
        })
        precondition(text.contains("完成。"), text)
    }
    try run(.install(inventory.rows[agent.id]!.installs.first!))
    let stateDir = base.appendingPathComponent(".codex")
    try fm.createDirectory(at: stateDir, withIntermediateDirectories: true)
    try run(.remove(inventory.rows[agent.id]!.removals.first!))
    precondition(fm.fileExists(atPath: stateDir.path))
    try run(.purge)
    precondition(!fm.fileExists(atPath: stateDir.path))
    // A changed target invalidates the plan before any package or data is touched.
    try fm.createDirectory(at: stateDir, withIntermediateDirectories: true)
    inventory.scan()
    let stale = SoftwarePlan(agent: agent, operation: .purge, steps: try SoftwareOperation.purge.steps(inventory.rows[agent.id]!))
    try fm.moveItem(at: stateDir, to: base.appendingPathComponent("old-config"))
    try fm.createDirectory(at: stateDir, withIntermediateDirectories: true)
    let staleResult = inventory.execute(stale, moveToTrash: { _ in fatalError("Moved an unconfirmed target") })
    precondition(staleResult.contains("重新查看") && fm.fileExists(atPath: stateDir.path))

    // Simulate a second install becoming visible after the package manager exits.
    try run(.install(inventory.rows[agent.id]!.installs.first!))
    try Data().write(to: base.appendingPathComponent("another-copy"))
    let purge = SoftwarePlan(agent: agent, operation: .purge, steps: try SoftwareOperation.purge.steps(inventory.rows[agent.id]!))
    let incomplete = inventory.execute(purge, moveToTrash: { _ in fatalError("Purged data still used by another install") })
    precondition(incomplete.contains("仍有软件副本") && fm.fileExists(atPath: stateDir.path))

    let jobs = base.appendingPathComponent("Library/LaunchAgents")
    try fm.createDirectory(at: jobs, withIntermediateDirectories: true)
    let label = "ai.hermes.gateway-fixture-" + UUID().uuidString
    let plist: [String: Any] = ["Label": label, "ProgramArguments": ["/fixture/bin/hermes", "gateway"]]
    try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        .write(to: jobs.appendingPathComponent(label + ".plist"))
    inventory.scan()
    precondition(inventory.rows["Hermes Agent"]!.services.count == 1)

    let shared = base.appendingPathComponent(".agents")
    try fm.createDirectory(at: shared, withIntermediateDirectories: true)
    let external = base.appendingPathComponent("redirect")
    try fm.createSymbolicLink(at: external, withDestinationURL: shared)
    try Data().write(to: shared.appendingPathComponent("child"))
    precondition(inventory.personalTarget("redirect/child") == nil)
    var unknown = SoftwareState()
    unknown.blockers = ["unknown owner"]
    do { _ = try SoftwareOperation.purge.steps(unknown); fatalError("Allowed purge with unknown owner") }
    catch is Library.Failure {}
    precondition(Set(AgentSoftware.all.map(\.id)).count == AgentSoftware.all.count)
}

try checkSoftware(in: fixture.appendingPathComponent("machine"))
print("Software install, uninstall, residual purge and ownership checks passed")

func checkCompatibility(in home: URL) throws {
    let fm = FileManager.default
    let project = home.appendingPathComponent("project")
    let rule = project.appendingPathComponent(".cursor/rules/testing.mdc")
    try Library.write(rule, original: nil, content: "test rule")
    let shared = project.appendingPathComponent(".agents/skills")
    let custom = Source(label: "Example", path: shared.path, skills: true, apps: ["Example"], scope: "自定义")
    try Library.write(home.appendingPathComponent(".openclaw/openclaw.json"), original: nil,
                      content: "{agents: {list: [{workspace: '~/other-workspace'}]}}")
    let sources = Compatibility.sources(home: home, project: project, extras: [custom], environment: [:])
    precondition(sources.contains { $0.path == home.appendingPathComponent("other-workspace/skills").path && $0.software == ["OpenClaw"] })
    let names = Set(AgentSoftware.all.map(\.name))
    precondition(names.isSubset(of: Set(sources.filter { !$0.skills }.flatMap(\.software))))
    precondition(names.subtracting(["Aider"]).isSubset(of: Set(sources.filter(\.skills).flatMap(\.software))))
    precondition(!sources.contains { $0.skills && $0.software.contains("Aider") })
    precondition(sources.filter { $0.path == shared.path }.count == 1)
    let merged = sources.first { $0.path == shared.path }!
    precondition(["Codex CLI", "Pi", "Kimi Code CLI", "Example"].allSatisfy(merged.software.contains))
    let entry = project.appendingPathComponent("AGENTS.md")
    precondition(sources.filter { $0.path == entry.path }.count == 1)
    precondition(sources.contains { $0.path == rule.path && $0.software == ["Cursor"] })
    let folderSkill = try Library.createSkill("toolbox", in: merged)
    let file = shared.appendingPathComponent("standalone.md")
    try Library.write(file, original: nil, content: "独立技能")
    let rows = try Library.items(merged)
    let flat = rows.first { $0.url.path == file.path }!
    precondition(flat.singleFile && flat.name == "standalone")
    precondition(LibraryFilter(app: "Codex CLI").apply(rows, skills: true).count == 1)
    let plan = try Library.trashTarget(for: flat)
    precondition(plan.url.path == file.resolvingSymlinksInPath().path && fm.fileExists(atPath: folderSkill.path))
}
try checkCompatibility(in: fixture.appendingPathComponent("layouts"))
print("Compatibility checks passed for all built-in products, shared sources, rules and standalone skills")

func checkScanPolicyAndCache(in base: URL) async throws {
    let now = Date()
    precondition(ScanPolicy.due(nil, every: ScanPolicy.day, now: now))
    precondition(!ScanPolicy.due(now.addingTimeInterval(-86399), every: ScanPolicy.day, now: now))
    precondition(ScanPolicy.due(now.addingTimeInterval(-86400), every: ScanPolicy.day, now: now))
    precondition(!ScanPolicy.due(.distantPast, every: 0, now: now))

    let source = Source(label: "Fixture", path: base.appendingPathComponent("skills").path, skills: true)
    let file = try Library.createSkill("receipt-review", in: source)
    let alias = source.url.appendingPathComponent("linked")
    try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: file.deletingLastPathComponent())
    var index = Catalog(sources: [source], items: try Library.items(source))
    let changed = index.items.first { $0.name == "receipt-review" }!
    try "修改后的关键词".write(to: file, atomically: true, encoding: .utf8)
    index.update(changed)
    precondition(LibraryFilter(query: "关键词").apply(index.items, skills: true).count == 2)

    let cache = ScanCache(directory: base.appendingPathComponent("private-cache"))
    let snapshot = ScanSnapshot(scanned: now, value: index)
    cache.store(snapshot, key: "library-A")
    cache.store(snapshot, key: "library-B")
    let restored = await cache.read("library-A", as: Catalog.self)
    precondition(restored?.value.items.map(\.id) == index.items.map(\.id))
    precondition(abs(restored!.scanned.timeIntervalSince(now)) < 0.001)
    try FileManager.default.removeItem(at: file.deletingLastPathComponent())
    index.update(changed)
    precondition(index.items.isEmpty)
    cache.store(ScanSnapshot(scanned: now, value: index), key: "library-A", invalidateOtherLibraries: true)
    let other = await cache.read("library-B", as: Catalog.self)
    precondition(other == nil)

    let install = SoftwareAction.command(Invocation(binary: "/example/npm", args: ["install", "-g", "fixture"]))
    let remove = SoftwareAction.command(Invocation(binary: "/example/npm", args: ["uninstall", "-g", "fixture"]))
    var state = SoftwareState()
    state.expectedReceipts[install] = remove
    cache.store(ScanSnapshot(scanned: now, value: ["Fixture": state]), key: "software")
    let saved = await cache.read("software", as: [String: SoftwareState].self)
    precondition(saved?.value["Fixture"]?.expectedReceipts[install] == remove)
}
try await checkScanPolicyAndCache(in: fixture.appendingPathComponent("schedule"))
print("Scan interval, persisted snapshots and targeted index updates passed")

func checkSkillDiscovery(in home: URL) throws {
    let fm = FileManager.default
    let paths = [
        ".codex/skills/.system/demo/SKILL.md",
        ".codex/plugins/cache/vendor/tool/1/skills/first/SKILL.md",
        ".claude/plugins/cache/vendor/tool/2/skills/second/SKILL.md"
    ]
    for path in paths { try Library.write(home.appendingPathComponent(path), original: nil, content: "plugin-fixture") }
    let sources = Compatibility.sources(home: home, project: nil, extras: [], environment: [:])
    let rows = try sources.filter { ["插件", "系统"].contains($0.location) }.flatMap { try Library.items($0) }
    precondition(rows.count == 3 && Set(rows.map(\.id)).count == 3)
    precondition(LibraryFilter(app: "Codex CLI", scope: "插件").apply(rows, skills: true).count == 1)
    precondition(LibraryFilter(app: "Claude Code", query: "plugin-fixture").apply(rows, skills: true).count == 1)
    let selected = Source(label: "Custom", path: home.appendingPathComponent("one-skill").path, skills: true)
    let file = selected.url.appendingPathComponent("SKILL.md")
    try Library.write(file, original: nil, content: "root manifest")
    let single = try Library.items(selected)
    precondition(single.count == 1 && single[0].name == "one-skill")
    let target = try Library.trashTarget(for: single[0])
    precondition(target.url.path == file.resolvingSymlinksInPath().path)
    precondition(fm.fileExists(atPath: selected.path))
}
try checkSkillDiscovery(in: fixture.appendingPathComponent("discovery"))
print("System skills, two plugin layouts and single-skill sources passed")

func checkConsolidation(in base: URL) throws {
    let fm = FileManager.default
    func resource(_ key: String, script: String) throws -> Item {
        let src = Source(label: key, path: base.appendingPathComponent(key).path, skills: true)
        let url = try Library.createSkill("review", in: src)
        try Library.write(url.deletingLastPathComponent().appendingPathComponent("script"), original: nil, content: script)
        return try Library.items(src)[0]
    }
    let master = try resource("one", script: "A")
    let copy = try resource("two", script: "A")
    let variant = try resource("three", script: "B")
    let plainSource = Source(label: "Pi", path: base.appendingPathComponent("flat").path, skills: true, apps: ["Pi"])
    let plain = plainSource.url.appendingPathComponent("review.md")
    try Library.write(plain, original: nil, content: try String(contentsOf: master.url, encoding: .utf8))
    let standalone = try Library.items(plainSource)[0]
    let mixed = try CopyPlan.prepare([master, standalone], master: master)
    try mixed.apply(includeDifferent: false) { try fm.moveItem(at: $0, to: base.appendingPathComponent(UUID().uuidString)) }
    precondition(plain.resolvingSymlinksInPath().path == master.url.resolvingSymlinksInPath().path)
    let group = [master, copy, variant]
    precondition(Item.groups(group)[master.skillKey]?.count == 3)
    let plan = try CopyPlan.prepare(group, master: master)
    precondition(plan.replacements(includeDifferent: false).count == 1)
    precondition(plan.replacements(includeDifferent: true).count == 2)
    func archive(_ backup: URL) throws {
        try fm.moveItem(at: backup, to: base.appendingPathComponent(UUID().uuidString))
    }
    do {
        try plan.apply(includeDifferent: false) { _ in throw Library.Failure("fixture: archive failed") }
        fatalError("Did not report archive failure")
    } catch is Library.Failure {}
    precondition(FileTarget.capture(copy.resource.path) == plan.entries.first { $0.id == copy.id }!.snapshot.slot)
    try plan.apply(includeDifferent: false, discard: archive)
    precondition(copy.resource.resolvingSymlinksInPath() == master.resource.resolvingSymlinksInPath())
    let after = try CopyPlan.prepare(group, master: master)
    precondition(after.replacements(includeDifferent: false).isEmpty)
    try "changed after preview".write(to: variant.resource.appendingPathComponent("script"), atomically: true, encoding: .utf8)
    do { try after.apply(includeDifferent: true, discard: archive); fatalError("Accepted stale comparison") }
    catch is Library.Failure {}
    let last = try CopyPlan.prepare(group, master: master)
    try last.apply(includeDifferent: true, discard: archive)
    let result = try Library.items(variant.source)
    precondition(result[0].linkLabel == "目录软链")
    precondition(variant.resource.resolvingSymlinksInPath() == master.resource.resolvingSymlinksInPath())
}
try checkConsolidation(in: fixture.appendingPathComponent("consolidation"))
print("Skill consolidation, resource comparison, link identity, rollback and stale checks passed")
