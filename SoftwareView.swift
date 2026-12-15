import SwiftUI
import AppKit

@MainActor final class SoftwareModel: ObservableObject {
    @Published var inventory = SoftwareInventory()
    @Published var busy = false
    @Published var status = ""
    @Published var selected = AgentSoftware.all.first!.id
    var scanned = false

    @Published var lastScan: Date?
    @Published var progress: ScanUpdate?
    private var restoring = false
    private var operationID = UUID()

    func refreshIfDue(interval: Int) {
        guard !busy, !restoring else { return }
        if scanned {
            if ScanPolicy.due(lastScan, every: interval) { refresh() }
            return
        }
        restoring = true
        Task {
            let cached = await ScanCache.shared.read("software", as: [String: SoftwareState].self)
            restoring = false
            guard !busy, !scanned else { return }
            if let cached {
                inventory.rows = cached.value
                lastScan = cached.scanned
                scanned = true
            }
            if ScanPolicy.due(lastScan, every: interval) { refresh() }
        }
    }

    private func reporter(_ title: String) -> (ScanUpdate) -> Void {
        let id = UUID()
        operationID = id
        progress = ScanUpdate(0, 1, title)
        return { update in
            DispatchQueue.main.async {
                if self.busy && self.operationID == id { self.progress = update }
            }
        }
    }

    func refresh() {
        guard !busy else { return }
        busy = true
        status = "扫描本机软件"
        let report = reporter(status)
        Task {
            let result = await Task.detached(priority: .userInitiated) {
                var value = SoftwareInventory()
                value.scan(progress: report)
                return value
            }.value
            inventory = result
            let now = Date()
            lastScan = now
            ScanCache.shared.store(ScanSnapshot(scanned: now, value: result.rows), key: "software")
            scanned = true
            busy = false
            progress = nil
            status = ""
        }
    }

    func execute(_ plan: SoftwarePlan) {
        guard !busy else { return }
        busy = true
        status = "正在" + plan.operation.title + " " + plan.agent.name
        let report = reporter(status)
        let previous = inventory.rows
        Task {
            let (result, message) = await Task.detached(priority: .userInitiated) {
                var inventory = SoftwareInventory()
                inventory.rows = previous
                let message = inventory.execute(plan, progress: report)
                return (inventory, message)
            }.value
            inventory = result
            if let lastScan { ScanCache.shared.store(ScanSnapshot(scanned: lastScan, value: result.rows), key: "software") }
            status = message
            busy = false
            progress = nil
        }
    }
}

struct SoftwareView: View {
    @ObservedObject var model: SoftwareModel
    let interval: Int
    let customAgents: [String]
    let openLibrary: (String, SectionKind) -> Void
    @State private var query = ""
    @State private var installedOnly = false
    @State private var plan: SoftwarePlan?
    @State private var confirmation = ""
    var agents: [AgentSoftware] {
        AgentSoftware.all.filter {
            (query.isEmpty || ($0.name + " " + $0.command).localizedCaseInsensitiveContains(query)) &&
            (!installedOnly || model.inventory.rows[$0.id]?.installed == true)
        }
    }
    var visibleNames: [String] {
        let names = agents.map(\.name)
        guard !installedOnly else { return names }
        let builtin = Set(AgentSoftware.all.map(\.name))
        return names + Set(customAgents).subtracting(builtin).filter { query.isEmpty || $0.localizedCaseInsensitiveContains(query) }.sorted()
    }
    func prepare(_ agent: AgentSoftware, _ operation: SoftwareOperation) {
        do {
            let steps = try operation.steps(model.inventory.rows[agent.id] ?? SoftwareState())
            confirmation = ""
            plan = SoftwarePlan(agent: agent, operation: operation, steps: steps)
        } catch { model.status = error.localizedDescription }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                TextField("搜索 Agent 软件", text: $query).textFieldStyle(.roundedBorder)
                Toggle("仅已安装", isOn: $installedOnly).toggleStyle(.checkbox)
                Button("重新检测") { model.refresh() }.disabled(model.busy)
            }
            if !model.status.isEmpty {
                VStack(alignment: .leading) { if let update = model.progress { ScanProgressBar(title: model.status, update: update) }
                    if !model.busy { ScrollView { Text(model.status).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }.frame(maxHeight: 70) }
                }
            }
            HSplitView {
                List(visibleNames, id: \.self, selection: Binding<String?>(get: { model.selected }, set: { if let id = $0 { model.selected = id } })) { name in
                    HStack { Text(name); Spacer()
                        if model.inventory.rows[name]?.installed == true { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).accessibilityLabel("已安装") }
                    }.tag(name)
                }.frame(minWidth: 170, idealWidth: 200)
                ScrollView {
                    if let agent = agents.first(where: { $0.id == model.selected }) {
                        let state = model.inventory.rows[agent.id] ?? SoftwareState()
                        VStack(alignment: .leading, spacing: 12) {
                            Text(agent.name).font(.title2.bold())
                            Text(!model.scanned ? "等待检测" : state.installed ? "已检测到安装" : state.cleanup.isEmpty ? "未检测到安装" : "检测到残留数据").foregroundStyle(.secondary)
                            HStack {
                                Button("查看技能") { openLibrary(agent.name, .skills) }
                                Button("查看入口") { openLibrary(agent.name, .entries) }
                            }
                            Link("官方安装说明", destination: URL(string: agent.site)!)
                            if !state.locations.isEmpty {
                                Text("安装位置").font(.headline)
                                ForEach(state.locations, id: \.self) { Text($0).font(.caption.monospaced()).textSelection(.enabled) }
                            }
                            if !state.blockers.isEmpty {
                                ForEach(state.blockers, id: \.self) { Text($0).font(.callout).foregroundStyle(.secondary).textSelection(.enabled) }
                            }
                            HStack {
                                Menu("添加 / 安装") {
                                    ForEach(state.installs, id: \.self) { action in
                                        Button(action.label) { prepare(agent, .install(action)) }
                                    }
                                }.disabled(state.installs.isEmpty)
                                Menu("卸载") {
                                    ForEach(state.removals, id: \.self) { action in
                                        Button(action.label) { prepare(agent, .remove(action)) }
                                    }
                                }.disabled(state.removals.isEmpty)
                                Button("彻底卸载…", role: .destructive) { prepare(agent, .purge) }
                                    .disabled(!state.blockers.isEmpty || (state.removals.isEmpty && state.cleanup.isEmpty && state.services.isEmpty))
                            }.disabled(model.busy)
                            if state.installs.isEmpty && model.scanned && !state.installed { Text("本机缺少对应安装渠道，请使用上方官方安装说明。").font(.callout) }
                            if !state.services.isEmpty {
                                Text("彻底卸载时将移除的后台服务").font(.headline)
                                ForEach(state.services, id: \.self) { Text($0.label).font(.caption.monospaced()).textSelection(.enabled) }
                            }
                            if !state.cleanup.isEmpty {
                                Divider()
                                Text("彻底卸载涉及的个人数据").font(.headline)
                                ForEach(state.cleanup, id: \.self) { action in
                                    if case let .trash(target) = action { Text(target.path).font(.caption.monospaced()).textSelection(.enabled) }
                                }
                            }
                        }.padding(.horizontal, 12).frame(maxWidth: .infinity, alignment: .leading)
                    } else if visibleNames.contains(model.selected) {
                        VStack(alignment: .leading, spacing: 12) {
                            Text(model.selected).font(.title2.bold())
                            Text("自定义配置来源").foregroundStyle(.secondary)
                            HStack {
                                Button("查看技能") { openLibrary(model.selected, .skills) }
                                Button("查看入口") { openLibrary(model.selected, .entries) }
                            }
                        }.frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 12)
                    } else { Text("没有匹配的软件").foregroundStyle(.secondary) }
                }.frame(minWidth: 320)
            }
        }
        .onAppear { model.refreshIfDue(interval: interval) }
        .onChange(of: visibleNames) { ids in if !ids.contains(model.selected) { model.selected = ids.first ?? "" } }
        .sheet(item: $plan) { pending in
            VStack(alignment: .leading, spacing: 14) {
                Text(pending.operation.title + " " + pending.agent.name).font(.title2.bold())
                if case .purge = pending.operation {
                    Text("程序将卸载，列出的数据将移到废纸篓。目录可能包含凭据、会话、技能和工作区，也可能被同一软件的其他客户端使用。请先退出相关程序。")
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) { ForEach(pending.steps, id: \.self) { Text($0.label).font(.body.monospaced()).textSelection(.enabled) } }.frame(maxWidth: .infinity, alignment: .leading)
                }
                if case .purge = pending.operation { TextField("输入 " + pending.agent.name + " 确认", text: $confirmation).textFieldStyle(.roundedBorder) }
                HStack { Spacer(); Button("取消") { plan = nil }.keyboardShortcut(.cancelAction)
                    Button("确认" + pending.operation.title) { plan = nil; model.execute(pending) }.disabled({
                        if case .purge = pending.operation { return confirmation != pending.agent.name }
                        return false
                    }())
                }
            }.padding(24).frame(width: 620, height: 370)
        }
    }
}
