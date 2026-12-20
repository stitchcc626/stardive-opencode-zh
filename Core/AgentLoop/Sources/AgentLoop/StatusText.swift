import Foundation
import StardiveProtocol

/// Why a task ended without finishing. The text is short and fit to show the user.
enum TaskFailure: Error, Equatable {
    case model(String)
    case phone(String)
    case limit(String)

    var label: String {
        switch self {
        case .model: "模型错误"
        case .phone: "手机错误"
        case .limit: "步数上限"
        }
    }

    var detail: String {
        switch self {
        case .model(let text), .phone(let text), .limit(let text): text
        }
    }

    /// One bounded line saying what a phone or model implementation reported.
    static func describe(_ error: any Error) -> String {
        let text = (error as? LocalizedError)?.errorDescription
            ?? (error as? URLError)?.localizedDescription
            ?? String(describing: error)
        let line = text.split(whereSeparator: \.isNewline).first.map(String.init) ?? "未知错误"
        return line.count > 120 ? line.prefix(119) + "\u{2026}" : line
    }
}

extension Action {
    /// One or two words for the Dynamic Island while this action runs.
    var statusLabel: String {
        switch self {
        case .tap, .tapPoint: "点击中"
        case .type: "输入中"
        case .enter: "回车中"
        case .swipe: "滑动中"
        case .home: "回主屏"
        case .open(let app): "打开 \(app)"
        case .wait: "等待中"
        case .confirm: "确认中"
        case .say: "回答中"
        case .done: "完成"
        }
    }
}

extension AgentStatus {
    static let listening = AgentStatus(phase: .listening, label: "正在聆听")

    static func thinking(about heard: String) -> AgentStatus {
        AgentStatus(phase: .thinking, label: "思考中", detail: heard)
    }

    /// `detail` is the utterance being worked on, or the text of a `say`.
    static func acting(_ action: Action, detail: String) -> AgentStatus {
        AgentStatus(phase: .acting, label: action.statusLabel, detail: detail)
    }

    static func confirming(_ what: String, secondsLeft: Int) -> AgentStatus {
        AgentStatus(phase: .confirming, label: "确认中", detail: what, countdown: Double(secondsLeft))
    }

    static func done(_ detail: String) -> AgentStatus {
        AgentStatus(phase: .done, label: "完成", detail: detail)
    }

    /// The user halted the task: "Stopped" or "Cancelled".
    static func halted(_ label: String, detail: String) -> AgentStatus {
        AgentStatus(phase: .done, label: label, detail: detail)
    }

    static func failed(_ failure: TaskFailure) -> AgentStatus {
        AgentStatus(phase: .error, label: failure.label, detail: failure.detail)
    }
}
