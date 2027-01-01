import Foundation

/// The server address from Settings, checked and brought to one form.
///
/// The address is kept as the user wrote it: only a missing path becomes `/v1` and trailing slashes go.
/// `https` is accepted for any host; plain `http` only for this Mac and the local network.
public struct AIEndpoint: Sendable, Equatable {
    public enum Problem: Error, Equatable, Sendable {
        /// Not an `http(s)://host…` address.
        case notAnAddress
        /// Plain `http` to a host outside the local network.
        case plainHTTPNotLocal
    }

    /// The API root, e.g. `https://server.example/v1`.
    public let baseURL: URL

    public init(address: String) throws(Problem) {
        let trimmed = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard var components = URLComponents(string: trimmed, encodingInvalidCharacters: false),
              let scheme = components.scheme?.lowercased(), scheme == "https" || scheme == "http",
              let host = components.host, !host.isEmpty,
              // A name and password in the address would be stored and shown as plain text.
              components.user == nil, components.password == nil
        else { throw .notAnAddress }
        if scheme == "http", !Self.isLocal(host: host.lowercased()) {
            throw .plainHTTPNotLocal
        }
        components.scheme = scheme
        if host != host.lowercased() { components.host = host.lowercased() }
        components.query = nil
        components.fragment = nil
        var path = components.path
        while path.hasSuffix("/") { path.removeLast() }
        components.path = path.isEmpty ? "/v1" : path
        guard let url = components.url else { throw .notAnAddress }
        baseURL = url
    }

    /// Where chat requests go.
    public var chatCompletionsURL: URL {
        baseURL.appending(path: "chat/completions")
    }

    /// The normalized address as text: what a stored key belongs to.
    public var identity: String {
        baseURL.absoluteString
    }

    /// The server's name for display: host and, when given, port.
    public var displayName: String {
        let host = baseURL.host() ?? ""
        return baseURL.port.map { "\(host):\($0)" } ?? host
    }

    /// This Mac, a `.local` or unqualified name, or a private network address.
    static func isLocal(host: String) -> Bool {
        let host = host.trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
        if host.contains(":") {
            // IPv6: loopback, link-local (fe80::/10) and unique local (fc00::/7).
            return host == "::1"
                || ["fe8", "fe9", "fea", "feb", "fc", "fd"].contains { host.hasPrefix($0) }
        }
        let parts = host.split(separator: ".", omittingEmptySubsequences: false)
        if parts.count == 4, parts.allSatisfy({ $0.allSatisfy(\.isNumber) }) {
            let numbers = parts.compactMap { UInt8($0) }
            guard numbers.count == 4 else { return false }
            switch (numbers[0], numbers[1]) {
            case (127, _), (10, _), (192, 168), (169, 254): return true
            case (172, 16...31): return true
            default: return false
            }
        }
        return host == "localhost" || host.hasSuffix(".localhost") || host.hasSuffix(".local") || parts.count == 1
    }
}
