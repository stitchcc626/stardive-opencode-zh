import StardiveProtocol

/// A model may jitter by a few points while aiming at the same unlisted icon.
struct MissedPoint {
    let x: Double
    let y: Double
    private let repeated: Bool

    init(x: Double, y: Double, previous: MissedPoint?) {
        self.x = x
        self.y = y
        repeated = previous?.near(x, y) == true
    }

    private func near(_ px: Double, _ py: Double) -> Bool {
        abs(px - x) <= 22 && abs(py - y) <= 22
    }

    func repeats(_ action: Action) -> Bool {
        guard repeated, case .tapPoint(let px, let py) = action else { return false }
        return near(px, py)
    }
}

extension ScreenElement {
    func sameControl(as other: ScreenElement) -> Bool {
        kind == other.kind && label == other.label && identifier == other.identifier &&
            x == other.x && y == other.y && width == other.width && height == other.height
    }

    var editorKind: String? {
        guard kind == "Button" else { return nil }
        let label = label.isEmpty ? identifier : label
        if label.contains("发帖") || label.contains("发推") || label.contains("撰写") { return "post" }
        if label.contains("新消息") || label.contains("发私信") { return "message" }
        if label.contains("新邮件") || label.contains("写邮件") { return "email" }
        if label.contains("新备忘录") || label.contains("写备忘录") { return "note" }
        let words = RiskGate.words(in: label)
        guard words.count == 2, ["compose", "create", "new"].contains(words[0]),
              ["post", "message", "email", "note", "draft"].contains(words[1]) else { return nil }
        return words[1]
    }
}

extension Observation {
    func sameControls(as other: Observation) -> Bool {
        appBundleID == other.appBundleID && width == other.width && height == other.height &&
            keyboardVisible == other.keyboardVisible && elements == other.elements
    }

    /// Do not redirect a tap silently. The model must choose the editor itself, through
    /// the same speech and confirmation checks as any other action.
    func conflictingTap(_ action: Action, instruction: String) -> String? {
        guard let button = target(of: action), button.kind == "Button",
              ["add", "+", "plus", "post", "send", "发布", "发帖", "发推", "发送", "新"].contains(button.label.lowercased()) else { return nil }
        let chineseNouns: [(String, String)] = [("发帖", "post"), ("发推", "post"), ("推文", "post"),
            ("私信", "message"), ("消息", "message"), ("邮件", "email"), ("备忘录", "note")]
        if let match = chineseNouns.first(where: { instruction.contains($0.0) }) {
            let matches = elements.filter { $0.editorKind == match.1 }
            guard matches.count == 1, let target = matches.first else { return nil }
            let name = target.label.isEmpty ? target.identifier : target.label
            return "未点击：要新建\(match.0)请选择“\(name)”按钮，而不是“\(button.label)”"
        }
        var words = RiskGate.words(in: instruction).filter { !["a", "an", "the"].contains($0) }
        if words.count >= 4, ["on", "in"].contains(words[words.count - 2]) { words.removeLast(2) }
        guard let noun = words.popLast(), let verb = words.last, ["new", "compose", "create"].contains(verb) else { return nil }
        let matches = elements.filter { $0.editorKind == noun }
        guard matches.count == 1, let match = matches.first else { return nil }
        let name = match.label.isEmpty ? match.identifier : match.label
        return "未点击：要新建\(noun)请选择“\(name)”按钮，而不是“\(button.label)”"
    }

    func repeatsEditorTap(_ action: Action, missed: ScreenElement?) -> Bool {
        guard let missed, let point = point(of: action) else { return false }
        return missed.contains(x: point.x, y: point.y) && elements.contains { $0.sameControl(as: missed) }
    }

    /// Compare everything under the old point, not just the element number. A sheet can
    /// cover the original button without removing it from the accessibility tree.
    func stillShows(_ action: Action, from old: Observation) -> Bool {
        guard width == old.width, height == old.height, appBundleID == old.appBundleID,
              keyboardVisible == old.keyboardVisible, let point = old.point(of: action) else { return false }
        let previous = old.elements(atX: point.x, y: point.y)
        let current = elements(atX: point.x, y: point.y)
        guard !previous.isEmpty else { return !elements.isEmpty && old.elements == elements }
        return previous.elementsEqual(current) { $0.sameControl(as: $1) }
    }

    func openedEditor(since old: Observation) -> Bool {
        guard appBundleID == old.appBundleID else { return false }
        return elements.contains { field in
            guard field.kind == "TextView" || field.kind == "TextField" else { return false }
            return (keyboardVisible && !old.keyboardVisible) || !old.elements.contains {
                $0.kind == field.kind && $0.identifier == field.identifier && $0.label == field.label
            }
        }
    }
}
