import Foundation

enum KeyProvider: String, CaseIterable, Identifiable {
    case openRouter = "OpenRouter"
    case openCode = "OpenCode"
    case soniox = "Soniox"

    var id: String { rawValue }

    var account: SecretStore.Name {
        switch self {
        case .openRouter: .openrouter
        case .openCode: .opencode
        case .soniox: .soniox
        }
    }

    var dashboard: URL {
        let value = switch self {
        case .openRouter: "https://openrouter.ai/settings/keys"
        case .openCode: "https://opencode.ai/auth"
        case .soniox: "https://console.soniox.com/"
        }
        return URL(string: value)!
    }

    static func cleaned(_ input: String) -> String? {
        let value = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, value.utf8.allSatisfy({ (33...126).contains($0) }) else { return nil }
        return value
    }

    func request(key: String) -> URLRequest {
        let endpoint = switch self {
        case .openRouter: "https://openrouter.ai/api/v1/key"
        case .openCode: "https://opencode.ai/inference/openai/v1/models"
        case .soniox: "https://api.soniox.com/v1/models"
        }
        var request = URLRequest(url: URL(string: endpoint)!, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        return request
    }

    enum Check: Equatable {
        case accepted, rejected, limited, unavailable, offline

        var message: String {
            switch self {
            case .accepted: "连接成功，密钥有效。"
            case .rejected: "访问被拒绝，请检查密钥及其权限。"
            case .limited: "请求过于频繁，请稍后再试。"
            case .unavailable: "无法验证此密钥，请稍后再试。"
            case .offline: "无法连接，请检查网络。"
            }
        }
    }

    func result(status: Int, data: Data) -> Check {
        switch status {
        case 401, 403: return .rejected
        case 429: return .limited
        case 200:
            let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
            let valid: Bool = switch self {
            case .openRouter: json?["data"] is [String: Any]
            case .openCode: json?["data"] is [[String: Any]]
            case .soniox: json?["models"] is [[String: Any]]
            }
            return valid ? .accepted : .unavailable
        default: return .unavailable
        }
    }

    func check(key: String) async -> Check {
        let session = URLSession(configuration: .ephemeral)
        defer { session.invalidateAndCancel() }
        do {
            let (data, response) = try await session.data(for: request(key: key), delegate: NoRedirects())
            guard let http = response as? HTTPURLResponse else { return .unavailable }
            return result(status: http.statusCode, data: data)
        } catch {
            return .offline
        }
    }
}

private final class NoRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest) async -> URLRequest? {
        nil
    }
}
