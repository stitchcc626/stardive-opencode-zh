import ActionModels
import SwiftUI

struct ActionModelPicker: View {
    let catalog: ActionCatalog
    @EnvironmentObject private var session: SessionController
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private var searching: Bool { !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        NavigationStack {
            List {
                if !searching {
                    preferences
                }
                if catalog.failed {
                    Button {
                        Task { await catalog.refresh() }
                    } label: {
                        Label(catalog.models.isEmpty ? "无法获取模型列表，点按重试" : "显示缓存的价格 · 点按重试",
                              systemImage: "arrow.clockwise")
                            .font(.subheadline)
                    }
                }
                modelSections
            }
            .navigationTitle("动作模型")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always),
                        prompt: "搜索模型或服务商")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成", systemImage: "checkmark") { dismiss() }
                        .accessibilityIdentifier("actions-done")
                }
            }
            .refreshable { await catalog.refresh() }
            .task { await catalog.refresh() }
            .disabled(!session.canConfigure)
        }
    }

    @ViewBuilder private var preferences: some View {
        @Bindable var catalog = catalog
        let choice = session.actionChoice
        let model = catalog.model(choice.primaryID)
        let provider = catalog.provider(for: choice)
        let isOpenCode = choice.isOpenCode
        Section {
            if provider == nil && !isOpenCode {
                Picker(selection: $catalog.routing) {
                    ForEach(OpenRouterRouting.allCases, id: \.self) { route in
                        Text(route.title).tag(route)
                    }
                } label: {
                    Label("路由偏好", systemImage: "arrow.triangle.branch")
                }
                .pickerStyle(.menu)
                .accessibilityIdentifier("action-routing")
            }
            if !isOpenCode {
                NavigationLink {
                    ProviderPicker(catalog: catalog, choice: choice)
                } label: {
                    LabeledContent {
                        Text(provider ?? "自动").lineLimit(1)
                    } label: {
                        Label("服务商", systemImage: "server.rack")
                    }
                }
                .accessibilityIdentifier("action-provider")
            }
            if let levels = model.efforts, !levels.isEmpty {
                let effort = Binding<String?>(
                    get: { catalog.effort(for: choice) },
                    set: { catalog.setEffort($0, for: choice) }
                )
                Picker(selection: effort) {
                    Text(model.defaultEffort.map { "默认（\(effortTitle($0))）" } ?? "模型默认")
                        .tag(nil as String?)
                    ForEach(levels, id: \.self) { level in
                        Text(effortTitle(level)).tag(Optional(level))
                    }
                } label: {
                    Label("推理强度", systemImage: "brain")
                }
                .pickerStyle(.menu)
                .accessibilityIdentifier("action-effort")
            }
        } header: {
            Text(choice == .automatic ? "自动 · \(model.name)" : model.name)
        } footer: {
            if isOpenCode {
                Text("由 OpenCode Zen 提供，按量计费；图像输入与推理由所选模型处理。")
            } else if provider != nil {
                Text("已指定服务商将覆盖路由偏好，选择“使用路由偏好”可恢复。")
            } else if catalog.routing == .ultrafast {
                Text("超快档可能费用更高，不可用时依次回退到优先档和标准端点。")
            } else if catalog.routing == .recommended {
                Text(recommendation(for: model.id))
            }
        }

        Section {
            Button { choose(.automatic) } label: {
                HStack(spacing: 12) {
                    Image(systemName: "sparkles").foregroundStyle(.tint)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("自动").font(.body.weight(.medium))
                        Text("优先 DeepSeek，必要时回退到 GPT")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if session.actionChoice == .automatic { checkmark }
                }
                .padding(.vertical, 4)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("automatic")
        } footer: {
            Text("OpenRouter 基础价格（美元/百万 tokens）。图片及服务商费率会使总额变化。")
        }
    }

    private func recommendation(for id: String) -> String {
        switch ActionPreset(rawValue: id) {
        case .deepSeek: "依次尝试 Modal Fast、Fireworks Ultrafast、Particle Fast，这些档位可能更贵。"
        case .terra: "优先尝试 OpenAI Fast，再回退到标准端点，可能按优先价格计费。"
        default: "优先选择响应延迟最低的服务商。"
        }
    }

    private func effortTitle(_ effort: String) -> String {
        switch effort {
        case "none": "关闭"
        case "xhigh": "极高"
        default: effort.capitalized
        }
    }

    @ViewBuilder private var modelSections: some View {
        let favorites = catalog.favorites.map(catalog.model)
        let recommended = ActionPreset.allCases.map { catalog.model($0.rawValue) }
            .filter { !catalog.favorites.contains($0.id) }
        let other = catalog.models.filter {
            ActionPreset(rawValue: $0.id) == nil && !catalog.favorites.contains($0.id)
        }
        if searching {
            let results = (favorites + recommended + other).filter { $0.matches(query) }
            if results.isEmpty && !catalog.loading {
                ContentUnavailableView.search(text: query).listRowBackground(Color.clear)
            } else {
                section("搜索结果 · 美元/百万 tokens", models: results)
            }
        } else {
            section("收藏", models: favorites)
            section("推荐", models: recommended)
            section("OpenCode Zen", models: other.filter { $0.isOpenCode })
            section("全部模型", models: other.filter { !$0.isOpenCode })
        }
        if catalog.loading {
            HStack {
                ProgressView()
                Text("正在更新模型列表…").foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder private func section(_ title: String, models: [CatalogModel]) -> some View {
        if !models.isEmpty {
            Section {
                ForEach(models) { model in
                    row(model)
                }
            } header: {
                HStack {
                    Text(title)
                    Spacer()
                    Text("\(models.count)").monospacedDigit()
                }
            }
        }
    }

    private func row(_ model: CatalogModel) -> some View {
        let pinned = catalog.favorites.contains(model.id)
        let selected = session.actionChoice == .model(model.id)
        return HStack(spacing: 0) {
            Button { choose(.model(model.id)) } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(model.name).font(.body.weight(.medium))
                        Text("\(model.provider)  ·  输入 \(model.inputPrice) / 输出 \(model.outputPrice)")
                            .font(.caption).monospacedDigit().foregroundStyle(.secondary)
                    }
                    Spacer()
                    if selected { checkmark }
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .accessibilityIdentifier("model-\(model.id)")
            .accessibilityAddTraits(selected ? .isSelected : [])
            Button {
                withAnimation { catalog.toggleFavorite(model.id) }
            } label: {
                Image(systemName: pinned ? "star.fill" : "star")
                    .foregroundStyle(pinned ? Color.yellow : Color.secondary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("\(pinned ? "取消收藏" : "收藏") \(model.name)")
            .accessibilityIdentifier("pin-\(model.id)")
        }
        .buttonStyle(.plain)
        .listRowInsets(EdgeInsets(top: 9, leading: 18, bottom: 9, trailing: 5))
    }

    private var checkmark: some View {
        Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(.tint)
    }

    private func choose(_ choice: ActionChoice) {
        guard session.canConfigure else { return }
        session.actionChoice = choice
        dismiss()
    }
}
