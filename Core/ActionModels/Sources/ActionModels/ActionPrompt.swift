import Foundation
import StardiveProtocol

/// What every action model is told: the system prompt and the text describing one request.
public enum ActionPrompt {
    /// Teaches the action lines of `Action` and when to use them, with positions in
    /// `coordinates`. Kept short: every prompt token adds latency to every step.
    public static func system(coordinates: ModelCoordinates = .points) -> String {
        let tapPoint: String
        let readPoint: String
        switch coordinates {
        case .points:
            tapPoint = "点击屏幕上的一个坐标点（单位为点 point，不是 0-1000），原点在左上角"
            readPoint = "从截图中读取坐标（截图 1 像素等于 1 点）"
        case .normalized1000:
            tapPoint = "点击一个坐标点，横向 0-1000，纵向 0-1000"
            readPoint = "从截图中读取坐标"
        }
        return """
        你在操作用户的 iPhone。每条消息会给出用户的指令、已执行过的步骤、屏幕尺寸、可见元素的编号列表，通常还会附带一张截图。

        你没有可用工具。只输出纯文本动作，每行一个，不要输出任何其他内容：
        tap <n>                 点击列表中的第 n 个元素
        tap_xy <x> <y>          \(tapPoint)
        type "<文本>"           向当前聚焦的输入框输入文本
        enter                   按下键盘的回车、搜索或发送键
        swipe <up|down|left|right>
        home                    回到主屏幕
        open "<应用名>"          直接打开某个应用
        wait <秒数>
        confirm "<描述>"         在执行有风险的操作前先播报确认
        say "<文本>"            给用户的简短回答
        done "<几个词>"          指令已完成

        规则：
        - 把你能根据当前屏幕决定的所有动作按顺序全部输出，然后停止。除非你已输出 done，否则之后会向你展示新的屏幕。如果某个动作会进入你尚不可见的屏幕，请停在该动作之后。
        - 优先对最具体的控件使用 tap <n>。请结合它的标签、位置和图标判断。发布新内容时选择“发帖/撰写帖子”而不是笼统的“添加”；打开草稿不等于允许你按下发布。只有当截图里的东西没有匹配的列表元素时，才使用 tap_xy。它的 y 坐标可参考同一行已列出的元素，x 坐标参考同一列已列出的元素；否则\(readPoint)。
        - 标记为“unlabelled key”的按键虽然显示在屏幕上，但手机没有给出名称：请根据截图中该位置的按键来判断它是哪个键。
        - 截图顶部中央的黑色胶囊是本助手自己的状态显示，请忽略它。
        - type 需要先有聚焦的输入框：除非键盘已弹出，否则先点击输入框。
        - 在执行发送、发帖、付款、购买或删除操作之前，先输出 confirm "<将要做什么>"。
        - 需要回答问题或给出回答时，使用 say，依据屏幕内容作答。
        - 标记为未说完的指令是在句子中途被截断的：用户仍在说话，后续还会再问你。只输出无论对方接下来还说什么都已经确定的步骤，比如打开对方提到的应用，然后停止。如果目前还什么都不确定，就只回复：wait
        - 当指令已完成，或你的动作将完成它时，以 done 结尾。
        - 已执行过的步骤是在之前的屏幕上完成的，其中的编号指的是那些屏幕，而不是当前屏幕；括号里的名称是当时点击的目标。对于 tap 来说，ok 只表示触摸事件已发出，不代表操作成功。继续之前请先确认当前屏幕。如果预期结果没有出现，尝试另一个控件或说明问题。绝不要为了检查是否生效而重复发送、发帖、付款或删除。
        """
    }

    /// The text of the user message: the instruction (marked when the user is still speaking), the steps taken with their outcomes, the
    /// screen (its size, plus the app and keyboard when known) and the element list, one element
    /// per line as `<n> <Kind> "<label>" at <cx>,<cy>`. Positions are in `coordinates`. The
    /// screenshot is sent separately.
    public static func userText(for request: ModelRequest, coordinates: ModelCoordinates = .points) -> String {
        let observation = request.observation
        var text = request.sentenceUnfinished
            ? "指令（未说完，用户仍在说话）：\(request.instruction)\n"
            : "指令：\(request.instruction)\n"
        if request.history.isEmpty {
            text += "已执行步骤：无\n"
        } else {
            text += "已执行步骤：\n"
            for step in request.history {
                let action = coordinates.fromScreen(step.action, width: observation.width, height: observation.height)
                let target = step.target.isEmpty ? "" : " (\(step.target))"
                text += "\(ActionLine.format(action))\(target) -> \(step.outcome)\n"
            }
        }
        switch coordinates {
        case .points: text += "屏幕：\(integer(observation.width))x\(integer(observation.height)) 点"
        case .normalized1000: text += "屏幕：坐标范围为横向、纵向 0-1000"
        }
        if !observation.appBundleID.isEmpty { text += "，应用 \(observation.appBundleID)" }
        if observation.keyboardVisible { text += "，键盘已弹出" }
        text += observation.elements.isEmpty ? "\n元素：无" : "\n元素："
        for element in observation.elements {
            let center = coordinates.fromScreen(x: element.centerX, y: element.centerY, width: observation.width, height: observation.height)
            text += "\n\(element.index) \(element.kind)\(quotedName(of: element)) 位于 \(integer(center.x)),\(integer(center.y))"
            if element.kind == "Button", !element.label.isEmpty {
                text += buttonHint(element, on: observation)
            }
        }
        return text
    }

    private static func buttonHint(_ button: ScreenElement, on screen: Observation) -> String {
        let x = button.centerX, y = button.centerY
        var hint = ""
        if (x < screen.width / 3 || x > screen.width * 2 / 3),
           (y < screen.height / 3 || y > screen.height * 2 / 3) {
            hint = " [\(y < screen.height / 2 ? "上" : "下")\(x < screen.width / 2 ? "左" : "右")]"
        }
        // Some apps use opaque record IDs or user text as identifiers. Only include short control names.
        let id = button.identifier
        if id.count <= 48, id.lowercased().hasSuffix("button"), id.lowercased() != button.label.lowercased(),
           id.allSatisfy({ $0.isASCII && ($0.isLetter || "._-".contains($0)) }) {
            hint += " id:\(id)"
        }
        return hint
    }

    /// The element's label, or its identifier when it has no label, quoted with a leading space;
    /// empty when it has neither.
    private static func quotedName(of element: ScreenElement) -> String {
        let name = element.label.isEmpty ? element.identifier : element.label
        guard !name.isEmpty else { return "" }
        return " \"\(name.replacingOccurrences(of: "\"", with: "\\\"").replacingOccurrences(of: "\n", with: " "))\""
    }

    private static func integer(_ value: Double) -> Int {
        value.isFinite ? Int(value.rounded()) : 0
    }
}
