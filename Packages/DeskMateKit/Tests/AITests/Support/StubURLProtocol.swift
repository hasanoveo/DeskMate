import Foundation
import Synchronization

/// Answers requests inside the test process: no real network. Each test uses its own host name.
final class StubURLProtocol: URLProtocol {
    enum Step: Sendable {
        case send(String)
        case fail(URLError.Code)
        /// Says nothing more until the request is stopped.
        case hang
    }

    struct Stub: Sendable {
        var status = 200
        var steps: [Step]
        /// Another answer for a request whose body holds this text.
        var whenBodyContains: [String: Stub] = [:]
    }

    struct Record: Sendable {
        var started = 0
        var stopped = 0
        var sent = 0
        var authorization: [String?] = []
        var bodies: [String] = []
    }

    private static let stubs = Mutex<[String: Stub]>([:])
    private static let records = Mutex<[String: Record]>([:])

    static func set(_ stub: Stub, for host: String) {
        stubs.withLock { $0[host] = stub }
    }

    static func record(for host: String) -> Record {
        records.withLock { $0[host] ?? Record() }
    }

    private static func update(_ host: String, _ change: (inout Record) -> Void) {
        records.withLock { change(&$0[host, default: Record()]) }
    }

    /// The request's body; URLSession hands it over as a stream.
    private static func body(of request: URLRequest) -> String {
        if let data = request.httpBody { return String(decoding: data, as: UTF8.self) }
        guard let stream = request.httpBodyStream else { return "" }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while stream.hasBytesAvailable {
            let count = stream.read(&buffer, maxLength: buffer.count)
            guard count > 0 else { break }
            data.append(buffer, count: count)
        }
        return String(decoding: data, as: UTF8.self)
    }

    private let work = Mutex<Task<Void, Never>?>(nil)

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url, let host = url.host() else { return }
        let authorization = request.value(forHTTPHeaderField: "Authorization")
        let body = Self.body(of: request)
        Self.update(host) {
            $0.started += 1
            $0.authorization.append(authorization)
            $0.bodies.append(body)
        }
        let base = Self.stubs.withLock { $0[host] } ?? Stub(status: 500, steps: [])
        let stub = base.whenBodyContains.first { body.contains($0.key) }?.value ?? base
        // URLProtocol is not Sendable; the system calls `stopLoading` on the same loading thread.
        nonisolated(unsafe) let loader = self
        let task = Task {
            await loader.play(stub, url: url, host: host)
        }
        work.withLock { $0 = task }
    }

    private func play(_ stub: Stub, url: URL, host: String) async {
        var answered = false
        for step in stub.steps {
            if Task.isCancelled { return }
            switch step {
            case .send(let text):
                if !answered { respond(url: url, status: stub.status) }
                answered = true
                client?.urlProtocol(self, didLoad: Data(text.utf8))
                Self.update(host) { $0.sent += 1 }
            case .fail(let code):
                client?.urlProtocol(self, didFailWithError: URLError(code))
                return
            case .hang:
                try? await Task.sleep(for: .seconds(3600))
                return
            }
        }
        if !answered { respond(url: url, status: stub.status) }
        client?.urlProtocolDidFinishLoading(self)
    }

    private func respond(url: URL, status: Int) {
        let response = HTTPURLResponse(
            url: url, statusCode: status, httpVersion: "HTTP/1.1",
            headerFields: ["Content-Type": "text/event-stream"]
        )!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
    }

    override func stopLoading() {
        work.withLock { $0?.cancel() }
        if let host = request.url?.host() {
            Self.update(host) { $0.stopped += 1 }
        }
    }
}
