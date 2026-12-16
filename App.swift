import SwiftUI
import AppKit

enum SectionKind: String, CaseIterable {
    case skills = "技能库", entries = "Agent 入口", sources = "配置来源", software = "本机软件"
    var icon: String {
        switch self { case .skills: return "square.grid.2x2"; case .entries: return "doc.text"; case .sources: return "folder"; case .software: return "macwindow" }
    }
}

struct Draft: Identifiable {
    let id = UUID()
    let item: Item
    let original: String?
}
struct Editor: View {
    let draft: Draft
    let saved: () -> Void
    @Environment(\.dismiss) var dismiss
    @State private var content: String
    @State private var error = ""
    init(_ draft: Draft, saved: @escaping () -> Void) {
        self.draft = draft
        self.saved = saved
        _content = State(initialValue: draft.original ?? "")
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(draft.item.name).font(.title2.bold())
            Text(draft.item.url.path).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
            TextEditor(text: $content).font(.system(.body, design: .monospaced)).border(Color.secondary.opacity(0.25))
            if !error.isEmpty { Text(error).foregroundStyle(.red).textSelection(.enabled) }
            HStack { Spacer(); Button("取消") { dismiss() }; Button("保存") {
                do { try Library.write(draft.item.url, original: draft.original, content: content); saved(); dismiss() }
                catch { self.error = error.localizedDescription }
            }.keyboardShortcut(.defaultAction) }
        }.padding(24).frame(minWidth: 700, minHeight: 480).interactiveDismissDisabled(content != draft.original ?? "")
    }
}

private struct PreviewKey: Equatable { let id: String?; let revision: Int }

struct ScanProgressBar: View {
    let title: String
    let update: ScanUpdate
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack { Text(title).bold(); Text(update.label).lineLimit(1).truncationMode(.middle); Spacer()
                Text("\(update.done) / \(update.total)").monospacedDigit()
            }.font(.caption)
            ProgressView(value: Double(update.done), total: Double(update.total)).progressViewStyle(.linear)
        }.accessibilityElement(children: .combine)
    }
}

struct MainView: View {
    @AppStorage("automaticScanSeconds") var scanInterval = ScanPolicy.day
    @State var lastScan: Date?
    @State var activeKey = ""
    @State var scanID = UUID()
    @State var scanProgress = ScanUpdate(0, 1, "读取索引")
    @State var deletion: ScanUpdate?
    @State var showSettings = false
    @Environment(\.scenePhase) var scenePhase
    @AppStorage("project") var project = ""
    @AppStorage("sources") var extraData = Data()
    @StateObject var software = SoftwareModel()
    @State var section = SectionKind.skills
    @State var filter = LibraryFilter()
    @State var catalog = Catalog()
    @State var duplicates = [String: [Item]]()
    @State var managing: CopyGroup?
    @State var visible = [Item]()
    @State var scanTask: Task<Void, Never>?
    @State var loading = false
    @State var revision = 0
    @FocusState var searching: Bool
    @State var selection: String?
    @State var preview = ""
    @State var error = ""
    @State var draft: Draft?
    @State var newSkill = false
    @State var name = ""
    @State var destination = ""
    var extras: [Source] { (try? JSONDecoder().decode([Source].self, from: extraData)) ?? [] }
    var sources: [Source] { catalog.sources }
    var sectionSources: [Source] { sources.filter { $0.skills == (section == .skills) } }
    var sourceChoices: [Source] { sectionSources.filter { filter.matches($0) } }
    var creationSources: [Source] {
        let singleRoots = Set(catalog.items.filter(\.isSourceManifest).map(\.source.id))
        return sourceChoices.filter { !singleRoots.contains($0.id) && !["插件", "系统"].contains($0.location) }
    }
    var preferredDestination: String? {
        creationSources.first(where: { $0.id == filter.sourceID })?.id ?? creationSources.first?.id
    }
    var emptyMessage: String {
        if loading { return "正在读取技能与入口…" }
        if section == .skills && filter.app == "Aider" && sourceChoices.isEmpty {
            return "Aider 通过 .aider.conf.yml 的 read 选项引用约定文件。可在「Agent 入口」管理该配置。"
        }
        if project.isEmpty && section == .entries && !filter.app.isEmpty && sourceChoices.isEmpty {
            return "选择项目根目录以查看项目级入口，或在「配置来源」关联其他文件。"
        }
        let count = catalog.items.lazy.filter { $0.source.skills == (section == .skills) }.count
        if count > 0 { return "当前条件没有匹配项。全部来源共有 " + String(count) + " 项。" }
        return section == .skills ? "当前来源尚未发现技能。" : "尚未发现入口。"
    }
    var current: Item? { visible.first { $0.id == selection } }

    func setCatalog(_ snapshot: Catalog) {
        catalog = snapshot
        duplicates = Item.groups(snapshot.items)
    }
    func manage(_ item: Item) {
        guard let rows = duplicates[item.skillKey] else { return }
        let initial = rows.first { $0.id == item.id } ?? rows[0]
        managing = CopyGroup(items: rows, initial: initial)
    }
    func applyFilter(preferred: String? = nil) {
        visible = (section == .sources || section == .software) ? [] : filter.apply(catalog.items, skills: section == .skills)
        if let preferred, visible.contains(where: { $0.id == preferred }) { selection = preferred }
        else if current == nil { selection = visible.first?.id }
    }
    func reload(force: Bool = true) {
        let key = ScanCache.libraryKey(project: project, extras: extraData)
        let changed = key != activeKey
        guard deletion == nil, changed || (!loading && (force || ScanPolicy.due(lastScan, every: scanInterval))) else { return }
        scanTask?.cancel()
        let id = UUID()
        scanID = id
        if changed {
            activeKey = key
            lastScan = nil
            setCatalog(Catalog())
            applyFilter()
        }
        let folder = project.isEmpty ? nil : URL(fileURLWithPath: project)
        let custom = extras
        loading = true
        scanProgress = ScanUpdate(0, 1, changed ? "读取本地索引" : "查找来源")
        scanTask = Task { @MainActor in
            defer { if scanID == id { loading = false } }
            if changed && !force, let cached = await ScanCache.shared.read(key, as: Catalog.self) {
                guard !Task.isCancelled, scanID == id else { return }
                setCatalog(cached.value)
                lastScan = cached.scanned
                applyFilter()
                revision += 1
                if !ScanPolicy.due(cached.scanned, every: scanInterval) { return }
            }
            guard !Task.isCancelled else { return }
            let worker = Task.detached(priority: .userInitiated) {
                var lastUpdate = Date.distantPast
                return try Catalog.load(home: FileManager.default.homeDirectoryForCurrentUser, project: folder, extras: custom) { progress in
                    if progress.done == progress.total || Date().timeIntervalSince(lastUpdate) >= 0.08 {
                        lastUpdate = Date()
                        DispatchQueue.main.async { if scanID == id && loading { scanProgress = progress } }
                    }
                }
            }
            do {
                let snapshot = try await withTaskCancellationHandler(operation: { try await worker.value }, onCancel: { worker.cancel() })
                guard !Task.isCancelled, scanID == id else { return }
                setCatalog(snapshot)
                lastScan = Date()
                if !sourceChoices.contains(where: { $0.id == filter.sourceID }) { filter.sourceID = "" }
                applyFilter()
                revision += 1
                if snapshot.errors.isEmpty {
                    ScanCache.shared.store(ScanSnapshot(scanned: lastScan!, value: snapshot), key: key)
                } else { error = snapshot.errors.joined(separator: "\n") }
            } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
        }
    }

    func automaticCheck() {
        reload(force: false)
        if software.scanned || section == .software { software.refreshIfDue(interval: scanInterval) }
    }

    func acceptChange(_ snapshot: Catalog, preferred: String? = nil) {
        scanID = UUID()
        scanTask?.cancel()
        loading = false
        setCatalog(snapshot)
        applyFilter(preferred: preferred)
        revision += 1
        ScanCache.shared.store(ScanSnapshot(scanned: lastScan ?? .distantPast, value: snapshot), key: activeKey, invalidateOtherLibraries: true)
    }

    func updateItem(_ item: Item, select: Bool = false) {
        var updated = catalog
        updated.update(item)
        acceptChange(updated, preferred: select ? item.id : nil)
    }

    @ViewBuilder var softwareFilters: some View {
        Text("软件").font(.caption.bold()).foregroundStyle(.secondary)
        ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                ForEach([""] + Set(AgentSoftware.all.map(\.name) + extras.flatMap(\.software)).sorted(), id: \.self) { app in
                    Button { filter.app = app; filter.sourceID = "" } label: {
                        HStack {
                            Text(app.isEmpty ? "全部软件" : app)
                            Spacer()
                            if filter.app == app { Image(systemName: "checkmark").foregroundStyle(Color.accentColor) }
                        }.frame(maxWidth: .infinity, minHeight: 26, alignment: .leading).padding(.horizontal, 8)
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
            }
        }
    }

    func confirmDeletion(_ item: Item) {
        do {
            let target = try Library.trashTarget(for: item)
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = "将「" + item.name + "」移到废纸篓？"
            let impact = target.isLink ? "将移除此位置的符号链接，原技能仍可在目标目录使用。" : item.deletesFile ? "将移动这个技能文件。所在目录和其他文件会保留。" : "将移动整个技能目录及其附属文件。指向此目录的其他 Agent 链接也会受影响。"
            alert.informativeText = impact + "\n\n" + target.url.path
            alert.addButton(withTitle: "取消")
            alert.addButton(withTitle: "移到废纸篓").hasDestructiveAction = true
            guard alert.runModal() == .alertSecondButtonReturn else { return }
            scanTask?.cancel()
            scanID = UUID()
            loading = false
            let previous = catalog
            deletion = ScanUpdate(0, 2, "移到废纸篓")
            Task { @MainActor in
                defer { deletion = nil }
                do {
                    try await Task.detached(priority: .userInitiated) { try Library.trash(item, confirmed: target) }.value
                    deletion = ScanUpdate(1, 2, "更新索引")
                    let updated = await Task.detached(priority: .userInitiated) {
                        var snapshot = previous
                        snapshot.update(item)
                        return snapshot
                    }.value
                    acceptChange(updated)
                } catch { self.error = error.localizedDescription }
            }
        } catch { self.error = error.localizedDescription }
    }

    func edit(_ item: Item) {
        do { draft = Draft(item: item, original: item.exists ? try String(contentsOf: item.url, encoding: .utf8) : nil) }
        catch { self.error = error.localizedDescription }
    }
    func choose(_ folder: Bool, title: String) -> URL? {
        let panel = NSOpenPanel()
        panel.title = title
        panel.canChooseDirectories = folder
        panel.canChooseFiles = !folder
        panel.showsHiddenFiles = true
        return panel.runModal() == .OK ? panel.url : nil
    }
    func addSource(_ skills: Bool) {
        guard let url = choose(skills, title: skills ? "选择包含各技能子目录的文件夹" : "选择 Agent 入口文件") else { return }
        let prompt = NSAlert()
        prompt.messageText = "此来源属于哪个 Agent？"
        prompt.informativeText = url.path
        let box = NSComboBox(frame: NSRect(x: 0, y: 0, width: 340, height: 28))
        box.addItems(withObjectValues: Array(Set(AgentSoftware.all.map(\.name) + extras.flatMap(\.software))).sorted())
        box.placeholderString = "选择已有 Agent，或输入新 Agent 名称"
        box.stringValue = filter.app
        prompt.accessoryView = box
        prompt.window.initialFirstResponder = box
        prompt.addButton(withTitle: "添加")
        prompt.addButton(withTitle: "取消")
        guard prompt.runModal() == .alertFirstButtonReturn else { return }
        let name = box.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let owner = name.isEmpty ? "自定义" : name
        let source = Source(label: owner + " · 自定义", path: url.standardizedFileURL.path, skills: skills, apps: [owner], scope: "自定义")
        var saved = extras
        if let i = saved.firstIndex(where: { $0.id == source.id }) {
            saved[i].apps = Array(Set(saved[i].software + [owner])).sorted()
        } else { saved.append(source) }
        store(saved)
        section = .sources
    }
    func store(_ list: [Source]) {
        do { extraData = try JSONEncoder().encode(list); reload(force: false) } catch { self.error = error.localizedDescription }
    }
    var body: some View {
        NavigationSplitView {
            VStack(alignment: .leading, spacing: 10) {
                Text("工作空间").font(.caption.bold()).foregroundStyle(.secondary)
                ForEach(SectionKind.allCases, id: \.self) { part in
                    Button { section = part; filter = LibraryFilter(); applyFilter() } label: {
                        Label(part.rawValue, systemImage: part.icon).frame(maxWidth: .infinity, alignment: .leading).padding(8)
                            .contentShape(Rectangle())
                            .background(section == part ? Color.accentColor.opacity(0.18) : .clear, in: RoundedRectangle(cornerRadius: 7))
                    }.buttonStyle(.plain)
                }
                if section == .skills || section == .entries { Divider(); softwareFilters }
                Spacer(minLength: 0)
                Button { showSettings.toggle() } label: { Label("扫描设置", systemImage: "gearshape") }
                    .popover(isPresented: $showSettings) {
                        VStack(alignment: .leading, spacing: 12) {
                            Picker("自动扫描频率", selection: $scanInterval) {
                                Text("每小时").tag(3600); Text("每 6 小时").tag(21600)
                                Text("每天").tag(ScanPolicy.day); Text("每周").tag(604800); Text("仅手动").tag(0)
                            }
                            if let lastScan { Text("配置上次扫描  " + lastScan.formatted()).font(.caption) }
                            if let date = software.lastScan { Text("软件上次扫描  " + date.formatted()).font(.caption) }
                        }.padding().frame(width: 290)
                    }
                Text(project.isEmpty ? "个人配置" : URL(fileURLWithPath: project).lastPathComponent).font(.headline).lineLimit(1).help(project)
                Button("选择项目…") { if let url = choose(true, title: "选择项目根目录") { project = url.path; filter.sourceID = ""; reload(force: false) } }
                if !project.isEmpty { Button("移除项目选择") { project = ""; filter.sourceID = ""; reload(force: false) } }
            }.padding(14).navigationSplitViewColumnWidth(175)
        } detail: {
            VStack(alignment: .leading, spacing: 12) {
                HStack { Text(section.rawValue).font(.largeTitle.bold()); Spacer()
                    if section == .skills { Button("新建技能") { destination = preferredDestination ?? ""; name = ""; newSkill = true }.disabled(creationSources.isEmpty) }
                    if section == .sources { Menu("添加来源") { Button("技能目录…") { addSource(true) }; Button("入口文件…") { addSource(false) } } }
                    if section != .software { Button { reload() } label: { Image(systemName: "arrow.clockwise") }.help("立即扫描").keyboardShortcut("r").disabled(loading) }
                }
                if let deletion { ScanProgressBar(title: "删除技能", update: deletion) }
                else if loading { ScanProgressBar(title: "配置索引", update: scanProgress) }
                if section == .software { SoftwareView(model: software, interval: scanInterval, customAgents: extras.flatMap(\.software)) { agent, target in
                    section = target
                    filter = LibraryFilter(app: agent)
                    applyFilter()
                } } else if section == .sources {
                    List(sources) { source in
                        HStack { VStack(alignment: .leading) { Text(source.displayLabel + (source.skills ? " · 技能目录" : " · 入口文件")).bold(); Text(source.path).font(.caption).textSelection(.enabled) }; Spacer()
                            if extras.contains(where: { $0.id == source.id }) { Button("移除自定义来源") { store(extras.filter { $0.id != source.id }) } }
                        }.padding(.vertical, 4)
                    }
                } else {
                    HStack {
                        TextField(section == .skills ? "搜索技能名称、描述、正文或路径" : "搜索入口名称或路径", text: $filter.query).textFieldStyle(.roundedBorder).focused($searching)
                        Button { searching = true } label: { Image(systemName: "magnifyingglass") }.keyboardShortcut("f").help("搜索（⌘F）")
                        if filter != LibraryFilter() { Button("清除筛选") { filter = LibraryFilter() } }
                    }
                    HStack {
                        Picker("范围", selection: Binding(get: { filter.scope }, set: { filter.scope = $0; filter.sourceID = "" })) {
                            Text("全部").tag("")
                            ForEach((["个人", "工作区", "项目", "自定义"] + ["插件", "系统"].filter { scope in sectionSources.contains { $0.location == scope } }), id: \.self) { Text($0).tag($0) }
                        }.pickerStyle(.segmented).fixedSize()
                        Menu {
                            Button("全部来源") { filter.sourceID = "" }
                            ForEach(sourceChoices) { source in
                                Button(source.path) { filter.sourceID = source.id }
                            }
                        } label: { Text(filter.sourceID.isEmpty ? "来源目录" : "已选来源").lineLimit(1) }.fixedSize()
                            .help(sourceChoices.first { $0.id == filter.sourceID }?.path ?? "限定到具体目录或文件")
                        if section == .entries { Toggle("仅已有", isOn: $filter.onlyExisting).toggleStyle(.checkbox) }
                    }
                    HSplitView {
                        VStack(alignment: .leading) {
                            Text("\(visible.count) 项").font(.caption).foregroundStyle(.secondary)
                            List(visible, selection: $selection) { item in
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(item.name).bold()
                                    Text(item.source.displayLabel).font(.caption).foregroundStyle(.secondary)
                                    if item.source.skills, let group = duplicates[item.skillKey] {
                                        Label("重复 ×" + String(group.count) + " · " + item.linkLabel, systemImage: item.linkLabel == "实体" ? "square.stack" : "link")
                                            .font(.caption.bold()).foregroundStyle(selection == item.id ? Color.primary : Color.orange)
                                    } else if item.source.skills && item.linkLabel != "实体" {
                                        Label(item.linkLabel, systemImage: "link").font(.caption)
                                    }
                                }.padding(.vertical, 3).tag(item.id)
                                    .listRowBackground(item.source.skills && duplicates[item.skillKey] != nil && selection != item.id ? Color.orange.opacity(0.13) : Color.clear)
                                    .contextMenu { if item.source.skills { Button("删除技能…", role: .destructive) { confirmDeletion(item) } } }
                            }
                        }.frame(minWidth: 190, idealWidth: 240)
                        VStack(alignment: .leading, spacing: 12) {
                            if let item = current {
                                Text(item.name).font(.title2.bold())
                                if item.source.skills, let group = duplicates[item.skillKey] {
                                    Button("统一管理 " + String(group.count) + " 个位置…") { manage(item) }
                                }
                                if item.source.software.count > 1 { Text(item.source.software.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary) }
                                Text(item.url.path).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
                                HStack { Button(item.exists ? "编辑" : "创建入口") { edit(item) }
                                    if item.source.skills { Button("删除技能…", role: .destructive) { confirmDeletion(item) } }
                                    if item.exists { Button("在 Finder 中显示") { NSWorkspace.shared.activateFileViewerSelecting([item.url]) } }
                                }
                                Divider()
                                ScrollView { Text(item.exists ? preview : "此位置尚无入口文件。").font(.system(.body, design: .monospaced)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }
                            } else {
                                Text(visible.isEmpty ? emptyMessage : "选择一项以查看内容").foregroundStyle(.secondary)
                                if visible.isEmpty && !loading {
                                    if filter != LibraryFilter() { Button("显示全部") { filter = LibraryFilter() } }
                                    else if section == .skills { Button("添加技能来源…") { addSource(true) } }
                                }
                            }
                            Spacer(minLength: 0)
                        }.padding(.leading, 14).frame(minWidth: 290, maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    }
                }
            }.padding(20)
        }.frame(minWidth: 840, minHeight: 490)
        .disabled(deletion != nil)
        .onAppear { automaticCheck() }
        .onChange(of: scanInterval) { _ in automaticCheck() }
        .onChange(of: scenePhase) { phase in if phase == .active { automaticCheck() } }
        .task {
            while !Task.isCancelled {
                do { try await Task.sleep(nanoseconds: 60_000_000_000) } catch { return }
                automaticCheck()
            }
        }
        .onChange(of: filter) { _ in applyFilter() }
        .task(id: PreviewKey(id: selection, revision: revision)) {
            preview = ""
            guard let item = current else { return }
            do {
                // Skip disk reads for selections passed during keyboard navigation.
                try await Task.sleep(nanoseconds: 45_000_000)
                let value = try await Task.detached(priority: .userInitiated) { try Catalog.preview(item) }.value
                try Task.checkCancellation()
                preview = value
            } catch { if !Task.isCancelled { preview = error.localizedDescription } }
        }
        .sheet(item: $managing) { group in
            CopyManagementView(group: group) {
                var updated = catalog
                for item in group.items { updated.update(item) }
                acceptChange(updated)
            }
        }
        .sheet(item: $draft) { item in Editor(item) { updateItem(item.item) } }
        .sheet(isPresented: $newSkill) {
            VStack(alignment: .leading, spacing: 16) {
                Text("新建技能").font(.title2.bold())
                Picker("技能目录", selection: $destination) { ForEach(creationSources) { Text($0.displayLabel + " · " + $0.path).tag($0.id) } }
                if let source = sources.first(where: { $0.id == destination }) { Text(source.path).font(.caption).foregroundStyle(.secondary) }
                TextField("技能名，例如 review-notes", text: $name)
                HStack { Spacer(); Button("取消") { newSkill = false }; Button("创建") {
                    guard let source = sources.first(where: { $0.id == destination }) else { return }
                    do { let url = try Library.createSkill(name, in: source); filter.query = ""; filter.sourceID = source.id; updateItem(Item(url: url, source: source), select: true); newSkill = false }
                    catch { self.error = error.localizedDescription; newSkill = false }
                }.keyboardShortcut(.defaultAction) }
            }.padding(24).frame(width: 440)
        }
        .alert("操作提示", isPresented: Binding(get: { !error.isEmpty }, set: { if !$0 { error = "" } })) { Button("好") { error = "" } } message: { Text(error) }
    }
}

@main struct ManagerApp: App {
    var body: some Scene {
        Window("Agent Manager", id: "library") { MainView() }.defaultSize(width: 1080, height: 680)
    }
}
