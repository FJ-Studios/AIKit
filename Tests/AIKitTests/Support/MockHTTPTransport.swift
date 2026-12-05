import Foundation
import NetKit
@testable import AIKit

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// A stub ``AIHTTPTransport``: answers with what a test configured, and records every request it was asked to send.
final class MockHTTPTransport: AIHTTPTransport, @unchecked Sendable {

    /// Status `send` and `open` report. Default 200.
    var status = 200
    /// Body `send` answers with.
    var body = Data()
    /// Error `send` and `open` throw instead of answering.
    var error: (any Error)?
    /// Lines `open` yields, in order, when the status is 2xx.
    var lines: [String] = []
    /// Error the LINE STREAM finishes with, after yielding `lines`.
    var lineStreamError: (any Error)?
    /// Seconds the transport puts on a request it builds.
    var timeout: TimeInterval = AIProviderEntry.defaultRequestTimeout

    /// Every request actually SENT, in order. Not every request built.
    private(set) var sentRequests: [URLRequest] = []
    /// The byte cap `open` was called with, if it was.
    private(set) var observedLineByteCap: Int?

    /// The first request sent, for a test that only sends one.
    var sentRequest: URLRequest? { sentRequests.first }

    /// The JSON body of the first request sent, as a dictionary.
    func sentBodyObject() throws -> [String: Any]? {
        guard let data = sentRequests.first?.httpBody else { return nil }
        return try JSONSerialization.jsonObject(with: data) as? [String: Any]
    }

    /// Answers `send` with this JSON text and a 200.
    func answer(json: String, status: Int = 200) {
        self.status = status
        self.body = Data(json.utf8)
    }

    func createRequest(endPoint: EndPoint) throws(NetworkError) -> URLRequest {
        var request = try NetworkService().createRequest(endPoint: endPoint)
        request.timeoutInterval = timeout
        return request
    }

    /// Answers from the configured state, and records the request.
    func sendRequest<T: Decodable & Sendable>(endpoint: EndPoint) async throws -> T {
        let reply = try await send(try createRequest(endPoint: endpoint))
        guard 200..<300 ~= reply.status else {
            throw NetworkError.unexpectedStatusCode(reply.status)
        }
        do {
            return try JSONDecoder().decode(T.self, from: reply.body)
        } catch let error as DecodingError {
            throw NetworkError.jsonParsingFailed(error)
        }
    }

    func sendRequest<T: Decodable>(
        endpoint: EndPoint,
        resultHandler: @escaping @Sendable (Result<T, NetworkError>) -> Void
    ) {
        resultHandler(.failure(.requestFailed(description: "MockHTTPTransport has no callback path")))
    }

    func send(_ request: URLRequest) async throws -> AIHTTPReply {
        sentRequests.append(request)
        if let error { throw error }
        return AIHTTPReply(status: status, body: body)
    }

    func open(_ request: URLRequest, lineByteCap: Int) async throws -> AIHTTPStream {
        sentRequests.append(request)
        observedLineByteCap = lineByteCap
        if let error { throw error }

        guard 200..<300 ~= status else {
            let text =
                String(data: body.prefix(lineByteCap), encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return .rejected(status: status, body: text)
        }

        let lines = self.lines
        let streamError = self.lineStreamError
        let cap = lineByteCap
        return .open(
            status: status,
            lines: AsyncThrowingStream { continuation in
                for line in lines {
                    guard line.utf8.count <= cap else {
                        continuation.finish(throwing: AIHTTPTransportError.lineExceededCap(cap))
                        return
                    }
                    continuation.yield(line)
                }
                continuation.finish(throwing: streamError)
            }
        )
    }
}

extension MockHTTPTransport {

    /// A transport factory that hands the SAME stub whatever the deadline.
    static func factory(_ transport: MockHTTPTransport = MockHTTPTransport())
        -> @Sendable (TimeInterval) -> any AIHTTPTransport {
        { _ in transport }
    }

    /// A factory that also RECORDS every deadline it was asked for, so a test
    /// can prove the caller's shorter timeout still narrows the transport.
    static func recordingFactory(
        _ transport: MockHTTPTransport = MockHTTPTransport(),
        into deadlines: DeadlineLog
    ) -> @Sendable (TimeInterval) -> any AIHTTPTransport {
        { deadline in
            deadlines.record(deadline)
            return transport
        }
    }
}

/// Every deadline a transport factory was asked for, in order.
final class DeadlineLog: @unchecked Sendable {
    private(set) var deadlines: [TimeInterval] = []
    private let lock = NSLock()

    func record(_ deadline: TimeInterval) {
        lock.lock()
        defer { lock.unlock() }
        deadlines.append(deadline)
    }
}
