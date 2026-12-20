import SonioxSpeech
import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var session: SessionController
    @State private var showingSettings = false

    var body: some View {
        VStack(spacing: 24) {
            VStack(spacing: 6) {
                Text("Stardive")
                    .font(.largeTitle.weight(.bold))
                    .frame(maxWidth: .infinity)
                    .overlay(alignment: .trailing) {
                        Button("设置", systemImage: "gearshape") { showingSettings = true }
                            .labelStyle(.iconOnly)
                            .buttonStyle(.borderedProminent)
                            .buttonBorderShape(.circle)
                            .controlSize(.large)
                            .accessibilityIdentifier("settings")
                            .disabled(!session.canConfigure)
                            .padding(.trailing, 20)
                    }
                Text(session.isRunning || session.isStarting ? session.label : "点按“说话”，然后离开应用直接开口即可。")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .padding(.top, 40)

            LevelBar(level: session.isRunning ? session.level : 0)
                .frame(height: 6)
                .padding(.horizontal, 48)

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ModelPickers()
                        .disabled(!session.canConfigure)

                    ForEach(Array(session.utterances.enumerated()), id: \.offset) { _, text in
                        Text(text)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                            .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                    }
                    if session.isRunning, !session.heard.isEmpty, session.heard != session.utterances.last {
                        Text(session.heard)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                    }
                }
                .padding(.horizontal, 20)
            }

            if !session.problem.isEmpty {
                Text(session.problem)
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
            }

            Button {
                Task {
                    if session.isRunning || session.isStarting { await session.stop() } else { await session.start() }
                }
            } label: {
                Label(buttonTitle, systemImage: session.isRunning || session.isStarting ? "stop.fill" : "waveform")
                    .font(.title3.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
            }
            .buttonStyle(.borderedProminent)
            .tint(session.isRunning || session.isStarting ? .red : .blue)
            .disabled(session.isStopping)
            .accessibilityIdentifier("talk-button")
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
        .accessibilityHidden(showingSettings)
        .sheet(isPresented: $showingSettings) {
            SettingsView()
                .disabled(!session.canConfigure)
        }
        .onChange(of: session.canConfigure) { _, idle in
            if !idle { showingSettings = false }
        }
        .onChange(of: session.actionChoice) { session.settingsDidChange() }
        .onChange(of: session.voiceChoice) { session.settingsDidChange() }
    }

    private var buttonTitle: String {
        if session.isStarting { return "取消" }
        if session.isStopping { return "正在停止…" }
        return session.isRunning ? "停止" : "说话"
    }
}

struct ModelPickers: View {
    @EnvironmentObject private var session: SessionController
    @State private var showingActions = false

    private var actionTitle: String {
        switch session.actionChoice {
        case .automatic: "自动"
        case .model(let id): session.actionCatalog.model(id).name
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(spacing: 0) {
                Button {
                    showingActions = true
                } label: {
                    HStack {
                        Label("动作模型", systemImage: "hand.tap")
                            .foregroundStyle(.primary)
                        Spacer()
                        Text(actionTitle)
                            .lineLimit(2)
                            .multilineTextAlignment(.trailing)
                            .foregroundStyle(.tint)
                        Image(systemName: "chevron.right")
                            .font(.caption.bold())
                            .foregroundStyle(.tertiary)
                    }
                    .padding(.trailing, 8)
                    .frame(minHeight: 48)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("action-model")
                .sheet(isPresented: $showingActions) {
                    ActionModelPicker(catalog: session.actionCatalog)
                }
                .onChange(of: session.canConfigure) { _, idle in
                    if !idle { showingActions = false }
                }
                Divider()
                LabeledContent {
                    Picker("语音输入", selection: $session.voiceChoice) {
                        ForEach([VoiceChoice.automatic, .soniox, .apple], id: \.self) { choice in
                            Text(choice.title).tag(choice)
                        }
                        Section("OpenRouter · 实时（体验版）") {
                            options(live: true)
                        }
                        Section("OpenRouter · 停顿后转写") {
                            options(live: false)
                        }
                    }
                    .labelsHidden()
                    .accessibilityIdentifier("voice-model")
                } label: {
                    Label("语音输入", systemImage: "waveform")
                }
                .frame(minHeight: 48)
            }
            .pickerStyle(.menu)
            .buttonStyle(.borderless)
            .padding(.leading, 16)
            .padding(.trailing, 8)
            .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 16))

            Text(hint)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
        }
    }

    private func options(live: Bool) -> some View {
        ForEach(OpenRouterSpeechRecognizer.Model.allCases.filter { $0.isLive == live }, id: \.self) { model in
            let choice = VoiceChoice.openRouter(model)
            Text(choice.title).tag(choice)
        }
    }

    private var hint: String {
        if session.isRunning { return "请先停止会话，再更改模型。" }
        switch session.voiceChoice {
        case .automatic: return "自动：有 Soniox 密钥时使用 Soniox，否则使用苹果语音识别。"
        case .apple: return "苹果语音识别会在可用时使用设备端离线识别。"
        case .soniox: return "使用你的 Soniox 密钥实时转写。"
        case .openRouter(let model):
            return model.isLive
                ? "实时音频会发送给 OpenRouter，需要 Realtime 权限，连接期间会计费。"
                : "OpenRouter 会在你停顿后转写每条指令。想立即停止请按“停止”按钮。"
        }
    }
}

private struct LevelBar: View {
    let level: Float

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.12))
                Capsule()
                    .fill(.cyan)
                    .frame(width: max(6, proxy.size.width * CGFloat(level)))
                    .animation(.linear(duration: 0.1), value: level)
            }
        }
    }
}
