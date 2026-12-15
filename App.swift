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

struct MainView: View {
    @AppStorage("project") var project = ""
    @AppStorage("sources") var extraData = Data()
    @StateObject var software = SoftwareModel()
    @State var section = SectionKind.skills
    @State var filter = LibraryFilter()
    @State var catalog = Catalog()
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
    var emptyMessage: String {
        if section == .skills && filter.app == "Aider" && sourceChoices.isEmpty {
            return "Aider 通过 .aider.conf.yml 的 read 选项引用约定文件。可在「Agent 入口」管理该配置。"
        }
        if project.isEmpty && section == .entries && !filter.app.isEmpty && sourceChoices.isEmpty {
            return "选择项目根目录以查看项目级入口，或在「配置来源」关联其他文件。"
        }
        return "没有匹配的项目"
    }
    var current: Item? { visible.first { $0.id == selection } }

    func applyFilter(preferred: String? = nil) {
        visible = (section == .sources || section == .software) ? [] : filter.apply(catalog.items, skills: section == .skills)
        if let preferred, visible.contains(where: { $0.id == preferred }) { selection = preferred }
        else if current == nil { selection = visible.first?.id }
    }
    func reload(preferred: String? = nil) {
        scanTask?.cancel()
        let folder = project.isEmpty ? nil : URL(fileURLWithPath: project)
        let custom = extras
        loading = true
        scanTask = Task { @MainActor in
            let worker = Task.detached(priority: .userInitiated) {
                try Catalog.load(home: FileManager.default.homeDirectoryForCurrentUser, project: folder, extras: custom)
            }
            do {
                let snapshot = try await withTaskCancellationHandler(operation: { try await worker.value }, onCancel: { worker.cancel() })
                guard !Task.isCancelled else { return }
                catalog = snapshot
                if !sourceChoices.contains(where: { $0.id == filter.sourceID }) { filter.sourceID = "" }
                applyFilter(preferred: preferred)
                revision += 1
                if !snapshot.errors.isEmpty { error = snapshot.errors.joined(separator: "\n") }
            } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
            if !Task.isCancelled { loading = false }
        }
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
                        }.padding(.horizontal, 8).padding(.vertical, 4)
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
            let impact = target.isLink ? "将移除此位置的符号链接，原技能仍可在目标目录使用。" : item.singleFile ? "将移动这个技能文件。" : "将移动整个技能目录及其附属文件。指向此目录的其他 Agent 链接也会受影响。"
            alert.informativeText = impact + "\n\n" + target.url.path
            alert.addButton(withTitle: "取消")
            alert.addButton(withTitle: "移到废纸篓").hasDestructiveAction = true
            guard alert.runModal() == .alertSecondButtonReturn else { return }
            try Library.trash(item, confirmed: target)
            reload()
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
        do { extraData = try JSONEncoder().encode(list); reload() } catch { self.error = error.localizedDescription }
    }
    var body: some View {
        NavigationSplitView {
            VStack(alignment: .leading, spacing: 10) {
                Text("工作空间").font(.caption.bold()).foregroundStyle(.secondary)
                ForEach(SectionKind.allCases, id: \.self) { part in
                    Button { section = part; filter.sourceID = ""; applyFilter() } label: {
                        Label(part.rawValue, systemImage: part.icon).frame(maxWidth: .infinity, alignment: .leading).padding(8)
                            .background(section == part ? Color.accentColor.opacity(0.18) : .clear, in: RoundedRectangle(cornerRadius: 7))
                    }.buttonStyle(.plain)
                }
                if section == .skills || section == .entries { Divider(); softwareFilters }
                Spacer(minLength: 0)
                Text(project.isEmpty ? "个人配置" : URL(fileURLWithPath: project).lastPathComponent).font(.headline).lineLimit(1).help(project)
                Button("选择项目…") { if let url = choose(true, title: "选择项目根目录") { project = url.path; filter.sourceID = ""; reload() } }
                if !project.isEmpty { Button("移除项目选择") { project = ""; filter.sourceID = ""; reload() } }
            }.padding(14).navigationSplitViewColumnWidth(175)
        } detail: {
            VStack(alignment: .leading, spacing: 12) {
                HStack { Text(section.rawValue).font(.largeTitle.bold()); Spacer()
                    if section == .skills { Button("新建技能") { destination = filter.sourceID.isEmpty ? (sourceChoices.first?.id ?? "") : filter.sourceID; name = ""; newSkill = true }.disabled(sourceChoices.isEmpty) }
                    if section == .sources { Menu("添加来源") { Button("技能目录…") { addSource(true) }; Button("入口文件…") { addSource(false) } } }
                    if loading { ProgressView().controlSize(.small).help("正在扫描配置目录") }
                    if section != .software { Button { reload() } label: { Image(systemName: "arrow.clockwise") }.help("刷新").keyboardShortcut("r") }
                }
                if section == .software { SoftwareView(model: software, customAgents: extras.flatMap(\.software)) { agent, target in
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
                            ForEach(["个人", "工作区", "项目", "自定义"], id: \.self) { Text($0).tag($0) }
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
                                VStack(alignment: .leading, spacing: 4) { Text(item.name).bold(); Text(item.source.displayLabel).font(.caption).foregroundStyle(.secondary) }.padding(.vertical, 3).tag(item.id)
                                    .contextMenu { if item.source.skills { Button("删除技能…", role: .destructive) { confirmDeletion(item) } } }
                            }
                        }.frame(minWidth: 190, idealWidth: 240)
                        VStack(alignment: .leading, spacing: 12) {
                            if let item = current {
                                Text(item.name).font(.title2.bold())
                                if item.source.software.count > 1 { Text(item.source.software.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary) }
                                Text(item.url.path).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
                                HStack { Button(item.exists ? "编辑" : "创建入口") { edit(item) }
                                    if item.source.skills { Button("删除技能…", role: .destructive) { confirmDeletion(item) } }
                                    if item.exists { Button("在 Finder 中显示") { NSWorkspace.shared.activateFileViewerSelecting([item.url]) } }
                                }
                                Divider()
                                ScrollView { Text(item.exists ? preview : "此位置尚无入口文件。").font(.system(.body, design: .monospaced)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }
                            } else { Text(visible.isEmpty ? emptyMessage : "选择一项以查看内容").foregroundStyle(.secondary) }
                            Spacer(minLength: 0)
                        }.padding(.leading, 14).frame(minWidth: 290, maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    }
                }
            }.padding(20)
        }.frame(minWidth: 840, minHeight: 490)
        .onAppear { reload() }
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
        .sheet(item: $draft) { item in Editor(item) { reload() } }
        .sheet(isPresented: $newSkill) {
            VStack(alignment: .leading, spacing: 16) {
                Text("新建技能").font(.title2.bold())
                Picker("技能目录", selection: $destination) { ForEach(sourceChoices) { Text($0.displayLabel + " · " + $0.path).tag($0.id) } }
                if let source = sources.first(where: { $0.id == destination }) { Text(source.path).font(.caption).foregroundStyle(.secondary) }
                TextField("技能名，例如 review-notes", text: $name)
                HStack { Spacer(); Button("取消") { newSkill = false }; Button("创建") {
                    guard let source = sources.first(where: { $0.id == destination }) else { return }
                    do { let url = try Library.createSkill(name, in: source); filter.query = ""; filter.sourceID = source.id; reload(preferred: Item(url: url, source: source).id); newSkill = false }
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
