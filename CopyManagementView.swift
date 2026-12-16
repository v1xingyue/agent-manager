import SwiftUI

struct CopyGroup: Identifiable {
    let items: [Item]
    let initial: Item
    var id: String { initial.skillKey }
}

struct CopyManagementView: View {
    let group: CopyGroup
    let changed: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var selected: String
    @State private var plan: CopyPlan?
    @State private var error = ""
    @State private var includeDifferent = false
    @State private var applying = false
    @State private var retry = 0

    init(group: CopyGroup, changed: @escaping () -> Void) {
        self.group = group
        self.changed = changed
        _selected = State(initialValue: group.initial.id)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("统一管理 · " + group.id).font(.title2.bold())
            Picker("保留原件", selection: $selected) {
                ForEach(group.items) { Text($0.resource.path).tag($0.id) }
            }.disabled(applying)
            if let plan, plan.master.item.id == selected {
                Text("软链目标  " + plan.master.snapshot.real.path).font(.callout).textSelection(.enabled)
                List(group.items) { item in
                    VStack(alignment: .leading, spacing: 3) {
                        if let entry = plan.entries.first(where: { $0.id == item.id }) {
                            Text(status(entry, plan)).bold()
                        } else { Text(item.singleFile == plan.master.item.singleFile ? "同一文件位置" : "选择目录型原件即可统一此位置") }
                        Text(item.resource.path).font(.caption).textSelection(.enabled)
                    }
                }
                if plan.entries.contains(where: { !$0.sameContents }) {
                    Toggle("也替换内容不同的副本，以所选原件为准", isOn: $includeDifferent).disabled(applying)
                }
                Text("原位置将改为指向原件的软链，被替换的副本会移到废纸篓。之后编辑原件会影响所有链接。").font(.callout)
            } else if error.isEmpty { ProgressView("正在比较文件和资源…") }
            if !error.isEmpty { Text(error).foregroundStyle(.red).textSelection(.enabled) }
            Spacer(minLength: 0)
            HStack {
                if applying { ProgressView().controlSize(.small) }
                Spacer()
                Button("关闭") { dismiss() }.disabled(applying)
                if !error.isEmpty { Button("重新比较") { retry += 1 }.disabled(applying) }
                if let plan, plan.master.item.id == selected {
                    let count = plan.replacements(includeDifferent: includeDifferent).count
                    Button("确认替换 " + String(count) + " 个位置") { perform(plan) }
                        .disabled(applying || count == 0 || !error.isEmpty)
                }
            }
        }.padding(24).frame(minWidth: 650, minHeight: 420)
        .interactiveDismissDisabled(applying)
        .task(id: selected + String(retry)) {
            plan = nil; error = ""; includeDifferent = false
            guard let item = group.items.first(where: { $0.id == selected }) else { return }
            let worker = Task.detached(priority: .userInitiated) { try CopyPlan.prepare(group.items, master: item) }
            do {
                let value = try await withTaskCancellationHandler(operation: { try await worker.value }, onCancel: { worker.cancel() })
                if !Task.isCancelled { plan = value }
            } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
        }
    }

    private func status(_ entry: CopyPlan.Entry, _ plan: CopyPlan) -> String {
        if entry.id == plan.master.id { return "选中原件 · " + entry.item.linkLabel }
        if entry.sharesOriginal { return "已共用原件 · " + entry.item.linkLabel }
        return entry.sameContents ? "内容相同 · 将改为软链" : includeDifferent ? "内容不同 · 将替换" : "内容不同 · 保留"
    }

    private func perform(_ plan: CopyPlan) {
        applying = true
        let differences = includeDifferent
        Task { @MainActor in
            defer { applying = false }
            do {
                try await Task.detached(priority: .userInitiated) { try plan.apply(includeDifferent: differences) }.value
                changed()
                dismiss()
            } catch { self.error = error.localizedDescription; changed() }
        }
    }
}
