import Foundation

/// Why a recognizer could not start or had to give up. `description` is the text of the
/// `SpeechEvent.failed` event.
public enum SonioxError: Error, Equatable, CustomStringConvertible {
    /// Soniox refused the session for a reason retrying will not fix. `code` is Soniox's status:
    /// 400 invalid settings, 401 bad API key, 402 balance or budget exhausted, 403 no permission.
    case refused(code: Int, message: String)
    /// `start(sampleRate:)` was given a rate that is not a positive whole number of hertz.
    case invalidSampleRate(Double)
    /// `start(sampleRate:)` was called on a recognizer that had already started.
    case alreadyStarted
    /// `stop()` ran before `start(sampleRate:)`, or before Soniox accepted the first stream.
    case stopped
    /// Soniox sent a message this client cannot read.
    case unreadableMessage(String)
    /// Soniox stayed unreachable until this much unsent audio had piled up.
    case unreachable(bufferedSeconds: Int)

    public var description: String {
        switch self {
        case let .refused(code, message):
            "Soniox 拒绝了会话（\(code)）：\(message)"
        case let .invalidSampleRate(rate):
            "采样率必须为正整数赫兹，不能是 \(rate)。"
        case .alreadyStarted:
            "识别器已启动，请新建一个再开始聆听。"
        case .stopped:
            "在 Soniox 接受会话之前，识别器已被停止。"
        case let .unreadableMessage(prefix):
            "Soniox 发送了此客户端无法读取的消息：\(prefix)"
        case let .unreachable(seconds):
            "Soniox 已失联超过 \(seconds) 秒语音，语音识别已停止。"
        }
    }
}
