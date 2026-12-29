import Foundation

public enum DomainMatching {
    /// Normalize Settings input (domain or URL) to a host rule.
    public static func normalizeRule(_ raw: String) -> String? {
        normalizeHost(raw, stripWildcard: true)
    }

    /// Normalize a browser tab URL or host for matching.
    public static func normalizeHost(_ raw: String, stripWildcard: Bool = false) -> String? {
        var value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return nil }

        if stripWildcard, value.hasPrefix("*.") {
            value.removeFirst(2)
        }

        if let url = URL(string: value), let host = url.host, !host.isEmpty, value.contains("://") {
            value = host
        } else if value.contains("://") {
            return nil
        } else {
            if let slash = value.firstIndex(of: "/") {
                value = String(value[..<slash])
            }
            if let at = value.lastIndex(of: "@") {
                value = String(value[value.index(after: at)...])
            }
            if value.hasPrefix("["), let close = value.firstIndex(of: "]") {
                value = String(value[value.index(after: value.startIndex)..<close])
            } else if let colon = value.lastIndex(of: ":"), value[colon...].dropFirst().allSatisfy(\.isNumber) {
                value = String(value[..<colon])
            }
        }

        value = value.trimmingCharacters(in: CharacterSet(charactersIn: "."))
        value = value.lowercased()
        guard !value.isEmpty else { return nil }

        if value.hasPrefix("www.") {
            value.removeFirst(4)
        }

        guard let punycode = punycodeHost(value) else { return nil }
        guard isValidHostname(punycode) else { return nil }
        return punycode
    }

    public static func host(fromURLString urlString: String) -> String? {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        if let url = URL(string: trimmed), let host = url.host, !host.isEmpty {
            return normalizeHost(host)
        }
        return normalizeHost(trimmed)
    }

    /// `example.com` matches `example.com` and any subdomain, never lookalikes.
    public static func matches(host: String, rule: String) -> Bool {
        guard let normalizedHost = normalizeHost(host), let normalizedRule = normalizeRule(rule) else {
            return false
        }
        if normalizedHost == normalizedRule {
            return true
        }
        return normalizedHost.hasSuffix("." + normalizedRule)
    }

    public static func matches(urlString: String, rules: [String]) -> Bool {
        guard let host = host(fromURLString: urlString) else { return false }
        if isLoopbackHost(host) { return false }
        return rules.contains { matches(host: host, rule: $0) }
    }

    public static func isLoopbackHost(_ host: String) -> Bool {
        let lowered = host.lowercased()
        return lowered == "127.0.0.1" || lowered == "localhost" || lowered == "::1" || lowered == "[::1]"
    }

    public static func isBlockPageURL(_ urlString: String, blockPageURL: URL?) -> Bool {
        guard let blockPageURL else { return false }
        guard let url = URL(string: urlString) else { return false }
        guard let host = url.host, isLoopbackHost(host) else { return false }
        return url.port == blockPageURL.port || (url.port == nil && blockPageURL.port == 80)
    }

    private static func punycodeHost(_ host: String) -> String? {
        if host.unicodeScalars.allSatisfy({ $0.isASCII }) {
            return host
        }
        var components = URLComponents()
        components.scheme = "https"
        components.host = host
        return components.url?.host?.lowercased()
    }

    private static func isValidHostname(_ host: String) -> Bool {
        if host.range(of: #"^\d{1,3}(\.\d{1,3}){3}$"#, options: .regularExpression) != nil {
            return host.split(separator: ".").allSatisfy { part in
                guard let value = Int(part) else { return false }
                return (0...255).contains(value)
            }
        }
        let labels = host.split(separator: ".", omittingEmptySubsequences: false)
        guard labels.count >= 2 else { return false }
        let labelPattern = #"^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$"#
        return labels.allSatisfy { label in
            String(label).range(of: labelPattern, options: .regularExpression) != nil
        }
    }
}
