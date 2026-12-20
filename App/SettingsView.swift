import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var session: SessionController
    @State private var showingCountdownWarning = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(KeyProvider.allCases, id: \.self) { provider in
                        ProviderRow(provider: provider)
                    }
                } header: {
                    Text("API 密钥")
                } footer: {
                    Label("密钥保存在此 iPhone 的钥匙串中。", systemImage: "lock.fill")
                }

                Section("模型") {
                    ModelPickers()
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }

                Section {
                    Toggle("跳过操作倒计时", isOn: Binding(
                        get: { session.skipActionCountdowns },
                        set: { skip in
                            if skip { showingCountdownWarning = true }
                            else { session.skipActionCountdowns = false }
                        }
                    ))
                    .accessibilityIdentifier("skip-action-countdowns")
                    .alert("跳过操作倒计时？", isPresented: $showingCountdownWarning) {
                        Button("取消", role: .cancel) {}
                        Button("跳过倒计时", role: .destructive) {
                            session.skipActionCountdowns = true
                        }
                    } message: {
                        Text("开启后，Stardive 可能立即发送消息、发布内容、付款或删除项目，即使它误解了你的意思，你也没有时间取消。此设置会一直生效，直到你手动关闭。")
                    }
                } header: {
                    Text("安全")
                } footer: {
                    Text(session.skipActionCountdowns
                         ? "操作将在没有倒计时的情况下执行。关闭此项可恢复取消时间。"
                         : "默认情况下，Stardive 会为它判定为有风险的操作提供 3 秒取消时间。")
                }

                Section("诊断") {
                    NavigationLink("最近点击") { RecentTapsView() }
                        .accessibilityIdentifier("recent-taps")
                }
            }
            .navigationTitle("设置")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成", systemImage: "checkmark") { dismiss() }
                        .accessibilityIdentifier("settings-done")
                }
            }
        }
    }
}

private struct RecentTapsView: View {
    @EnvironmentObject private var session: SessionController
    @State private var taps: [String] = []

    var body: some View {
        List {
            if taps.isEmpty {
                Text("暂无最近点击").foregroundStyle(.secondary)
            } else {
                Section {
                    ForEach(taps.indices, id: \.self) { index in
                        Text(taps[index]).monospacedDigit()
                    }
                } footer: {
                    Text("按从新到旧排列。每次尝试点击都会显示目标、屏幕坐标以及用于决策的屏幕画面的时间。最多保留 20 条记录，直到应用退出。")
                }
                Button("清空点击记录", role: .destructive) {
                    session.clearTaps()
                    taps = []
                }
            }
        }
        .navigationTitle("最近点击")
        .onAppear { taps = session.recentTaps }
    }
}

private struct ProviderRow: View {
    let provider: KeyProvider
    @State private var saved = false

    var body: some View {
        NavigationLink {
            KeyEditor(provider: provider, saved: $saved)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: provider == .openRouter ? "arrow.triangle.branch" : (provider == .openCode ? "chevron.left.forwardslash.chevron.right" : "waveform"))
                    .font(.body.weight(.medium))
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .background(provider == .openRouter ? Color.blue : (provider == .openCode ? Color.orange : Color.indigo), in: .rect(cornerRadius: 9))
                VStack(alignment: .leading, spacing: 3) {
                    Text(provider.rawValue)
                    Text(provider == .openRouter ? "动作与语音输入" : (provider == .openCode ? "动作模型（OpenCode Zen）" : "可选实时转写"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if saved {
                    Label("已保存", systemImage: "checkmark.circle.fill")
                        .font(.subheadline)
                        .foregroundStyle(.green)
                } else {
                    Text("添加").foregroundStyle(.tint)
                }
            }
            .padding(.vertical, 5)
        }
        .accessibilityIdentifier("provider-\(provider.account.rawValue)")
        .onAppear { saved = SecretStore.get(provider.account) != nil }
    }
}

private struct KeyEditor: View {
    let provider: KeyProvider
    @Binding var saved: Bool
    @EnvironmentObject private var session: SessionController
    @State private var draft = ""
    @State private var replacing = false
    @State private var confirmingRemoval = false
    @State private var testing = false
    @State private var result: KeyProvider.Check?
    @State private var storageError: String?

    private var editing: Bool { !saved || replacing }
    private var input: String? { KeyProvider.cleaned(draft) }

    var body: some View {
        Form {
            Section {
                if editing {
                    HStack {
                        Image(systemName: "key.fill").foregroundStyle(.secondary)
                        SecureField(replacing ? "新 API 密钥" : "粘贴 API 密钥", text: $draft)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .privacySensitive()
                            .accessibilityIdentifier("key-input")
                            .onChange(of: draft) { resetFeedback() }
                    }
                    if !draft.isEmpty && input == nil {
                        Text("请输入单个密钥，不要包含空格。").foregroundStyle(.red)
                    }
                    Button(replacing ? "保存替换密钥" : "保存密钥", action: save)
                        .disabled(input == nil || result == .rejected)
                        .accessibilityIdentifier("save-key")
                    if replacing {
                        Button("取消替换", role: .cancel) { finishEditing() }
                    }
                } else {
                    Label("已保存到钥匙串", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                    Button("替换密钥") {
                        resetFeedback()
                        replacing = true
                    }
                }
            } header: {
                Text("API 密钥")
            } footer: {
                if replacing {
                    Text("在保存新密钥之前，仍会继续使用已保存的密钥。")
                } else {
                    Text(provider == .openRouter
                         ? "OpenRouter 用于驱动动作模型，也可转写你的语音。"
                         : (provider == .openCode
                            ? "OpenCode Zen 用于驱动动作模型（GPT、Claude、Grok 等），按量计费。"
                            : "Soniox 会在你说话时实时转写。未填写密钥时，“自动”会使用苹果语音识别。"))
                }
            }

            Section {
                Button {
                    resetFeedback()
                    testing = true
                } label: {
                    HStack {
                        Label("测试连接", systemImage: "network")
                        Spacer()
                        if testing { ProgressView() }
                    }
                }
                .disabled(editing && input == nil)
                .accessibilityIdentifier("test-key")
                if let result {
                    Label(result.message, systemImage: result == .accepted ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(result == .accepted ? Color.green : Color.orange)
                        .font(.subheadline)
                }
            } footer: {
                Text("使用 \(provider.rawValue) 检查密钥，不会发送音频或屏幕截图。")
            }

            Section {
                Link(destination: provider.dashboard) {
                    Label("从 \(provider.rawValue) 获取 API 密钥", systemImage: "arrow.up.right.square")
                }
                if !editing {
                    Button("移除密钥", role: .destructive) { confirmingRemoval = true }
                        .accessibilityIdentifier("remove-key")
                }
            }
        }
        .disabled(testing)
        .navigationTitle(provider.rawValue)
        .task(id: testing) {
            guard testing else { return }
            guard let key = editing ? input : SecretStore.get(provider.account) else {
                storageError = "无法读取密钥。请重新打开“设置”后再试。"
                testing = false
                return
            }
            let check = await provider.check(key: key)
            guard !Task.isCancelled else { return }
            result = check
            testing = false
        }
        .alert("移除 \(provider.rawValue) 密钥？", isPresented: $confirmingRemoval) {
            Button("移除", role: .destructive) {
                guard session.canConfigure else { return }
                guard SecretStore.remove(provider.account) else {
                    storageError = "无法移除密钥，请重试。"
                    return
                }
                saved = false
                finishEditing()
                session.settingsDidChange()
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("这会从此 iPhone 删除密钥，但不会在 \(provider.rawValue) 处吊销它。")
        }
        .alert("钥匙串", isPresented: Binding(get: { storageError != nil }, set: { if !$0 { storageError = nil } })) {
            Button("好") {}
        } message: {
            Text(storageError ?? "")
        }
    }

    private func save() {
        guard session.canConfigure, let input else { return }
        guard SecretStore.set(input, for: provider.account) else {
            storageError = "无法保存密钥，请重试。"
            return
        }
        saved = true
        finishEditing()
        session.settingsDidChange()
    }

    private func finishEditing() {
        draft = ""
        replacing = false
        resetFeedback()
    }

    private func resetFeedback() {
        result = nil
        storageError = nil
    }
}
