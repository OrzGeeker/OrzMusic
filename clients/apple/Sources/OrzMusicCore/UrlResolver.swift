import Foundation

public enum UrlResolver {
    /// 用户可能输入 `host` / `host/dir` / `https://host`；统一补 scheme 和末尾 `/`。
    public static func normalizeBaseUrl(_ raw: String, fallback: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return fallback.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + "/"
        }
        let withScheme: String
        if trimmed.hasPrefix("http://") || trimmed.hasPrefix("https://") {
            withScheme = trimmed
        } else {
            withScheme = "https://" + trimmed
        }
        return withScheme.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + "/"
    }

    /// 后端 `streamUrl` / `rawUrl` 是 `/api/...`；拼到 baseUrl 上。
    public static func resolve(baseUrl: String, path: String) -> String {
        if path.hasPrefix("http://") || path.hasPrefix("https://") { return path }
        let base = baseUrl.hasSuffix("/") ? String(baseUrl.dropLast()) : baseUrl
        let tail = path.hasPrefix("/") ? String(path.dropFirst()) : path
        return base + "/" + tail
    }
}
