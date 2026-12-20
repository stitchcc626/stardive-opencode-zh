import Foundation

/// What can go wrong talking to the iCTRL runner.
public enum RunnerError: Error, Equatable, LocalizedError {
    /// The client holds no credentials: pair first.
    case notPaired
    /// The user tapped Deny on the phone, or did not answer before the runner gave up (60 seconds).
    case pairingDenied(String)
    /// Another pairing request is already waiting on the phone, or one was refused moments ago.
    case pairingBusy(retryAfterSeconds: Int, message: String)
    /// The runner refused the envelope. `code` is the runner's: `auth_failed` means the key is no
    /// longer valid and the client must pair again; `ts_skew` means this device's clock is more than
    /// 120 seconds off the phone's; `nonce_replayed` means a request was sent twice.
    case unauthorized(code: String, message: String)
    /// Nothing answered at the runner's address, or the connection dropped before a reply.
    case unreachable(String)
    /// The runner ran the method and it failed; `code` and `message` are the runner's JSON-RPC error.
    case rpc(code: Int, message: String)
    /// No reply within the time allowed. The runner may still complete the call, so a retry can
    /// repeat it.
    case timeout(method: String, seconds: Double)
    /// The runner answered with an HTTP error other than the ones above; `code` and `message` come
    /// from its error body when it has one.
    case rejected(status: Int, code: String, message: String)
    /// The reply could not be read: a bad MAC, malformed JSON or a missing field.
    case invalidResponse(String)
    /// `Action.open(app:)` failed because the phone is locked; apps open only once it is unlocked.
    case phoneLocked
    /// `Action.tap(element:)` named a number the observation does not list.
    case unknownElement(Int, listed: Int)
    /// The action is the agent loop's to handle, not the phone's (`confirm`, `say`, `done`).
    case notAPhoneAction(String)

    public var errorDescription: String? {
        switch self {
        case .notPaired:
            "尚未与 iCTRL 运行器配对：请先配对，然后在手机上批准请求。"
        case .pairingDenied(let message):
            "手机上的配对请求被拒绝：\(message)"
        case .pairingBusy(let seconds, let message):
            "当前无法配对（\(message)），请在 \(seconds) 秒后重试。"
        case .unauthorized(let code, let message):
            "运行器拒绝了请求（\(code)）：\(message)"
        case .unreachable(let detail):
            "无法连接到 iCTRL 运行器：\(detail)"
        case .rpc(let code, let message):
            "运行器报告错误（\(code)）：\(message)"
        case .timeout(let method, let seconds):
            "运行器在 \(String(format: "%g", seconds)) 秒内未响应 \(method)；该操作仍可能完成。"
        case .rejected(let status, let code, let message):
            "运行器以 HTTP \(status) 拒绝了请求（\(code)）：\(message)"
        case .invalidResponse(let detail):
            "无法解析运行器的回复：\(detail)"
        case .phoneLocked:
            "手机已锁定，解锁后才能打开应用。"
        case .unknownElement(let index, let listed):
            "屏幕上没有编号 \(index) 的元素；上次查看共列出 \(listed) 个。"
        case .notAPhoneAction(let action):
            "\(action) 由智能体循环处理，不在手机上执行。"
        }
    }
}
