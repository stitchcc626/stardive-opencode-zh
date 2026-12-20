import Foundation

/// An utterance the loop acts on itself, at once, without asking the model.
///
/// A command is recognised only when it is the whole utterance after normalising: case and
/// punctuation are ignored, filler words ("please", "okay", "now", "just", "um", "uh") are
/// dropped and an immediately repeated word counts once, so "Stop!", "please stop" and
/// "stop stop stop" all stop. A longer instruction that merely contains a command, such as
/// "stop the timer" or "scroll down and tap Save", goes to the model.
///
/// "Go back" is deliberately absent: iOS has no universal back, so the model handles it.
enum LocalCommand: Equatable {
    /// Halt the current task and any countdown.
    case stop
    /// Press Home.
    case home
    /// Reveal content further down the page.
    case scrollDown
    /// Reveal content further up the page.
    case scrollUp

    init?(utterance: String) {
        switch Self.normalised(utterance) {
        case "stop", "stop it", "cancel", "cancel it", "cancel that", "never mind", "nevermind",
             "停下", "停止", "停", "停一下", "取消", "取消吧", "算了", "不用了", "别做了", "停止执行", "取消任务":
            self = .stop
        case "home", "go home", "回主屏幕", "回到主屏幕", "主屏幕", "回桌面", "回到桌面", "主页":
            self = .home
        case "scroll down", "向下滑", "下滑", "往下滑", "向下滚动", "往下翻", "下翻", "向下翻":
            self = .scrollDown
        case "scroll up", "向上滑", "上滑", "往上滑", "向上滚动", "往上翻", "上翻", "向上翻":
            self = .scrollUp
        default:
            return nil
        }
    }

    private static let filler: Set<String> = [
        "please", "ok", "okay", "now", "just", "um", "uh",
        "请", "麻烦", "一下", "现在", "嗯", "那个", "帮我", "请你", "吧", "啊", "呀", "哦", "好", "好的",
    ]

    /// Lower-case words joined by single spaces, without punctuation, filler or stutters.
    static func normalised(_ utterance: String) -> String {
        var words: [String] = []
        let spoken = utterance.lowercased()
            .replacingOccurrences(of: "'", with: "")
            .replacingOccurrences(of: "\u{2019}", with: "")
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
        for word in spoken.map(String.init) where !filler.contains(word) && word != words.last {
            words.append(word)
        }
        return words.joined(separator: " ")
    }
}
