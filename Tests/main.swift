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
