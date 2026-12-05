import AIKit
import Foundation
import Logging

private let mockLogger = Logger(label: "aikit.testsupport.mock")

/// Says, once per process, that a test double answered a real request.
private actor MockUsageAnnouncement {
    static let shared = MockUsageAnnouncement()
    private var announced = false

    func announceOnce(_ body: @Sendable () -> Void) {
        guard !announced else { return }
        announced = true
        body()
    }
}

/// Configurable mock AI provider with call tracking and canned responses.
public final class MockAIProvider: AIProvider, @unchecked Sendable {
    public let id: String
    public let displayName: String
    public let capabilities: AICapabilities
    private let _status: AIProviderStatus
    private var cannedResponses: [AIResponse]
    private var responseIndex: Int = 0
    private var _completeCallCount: Int = 0
    private var _streamCallCount: Int = 0
    private var _receivedRequests: [AIRequest] = []
    public var shouldThrow: Error?

    public var completeCallCount: Int { _completeCallCount }
    public var streamCallCount: Int { _streamCallCount }

    /// Every request this mock was asked to serve, in order. Lets a test prove that what the caller put in a request —
    /// an audio input, a system prompt — actually reached the provider.
    public var receivedRequests: [AIRequest] { _receivedRequests }

    /// The most recent request, or nil if the mock was never called.
    public var lastRequest: AIRequest? { _receivedRequests.last }

    public var status: AIProviderStatus {
        get async { _status }
    }

    public init(
        id: String = "mock",
        displayName: String = "Mock Provider",
        capabilities: AICapabilities = .textGeneration,
        status: AIProviderStatus = .ready,
        responses: [AIResponse] = []
    ) {
        self.id = id
        self.displayName = displayName
        self.capabilities = capabilities
        self._status = status
        self.cannedResponses = responses
        mockLogger.debug("MockAIProvider built", metadata: ["provider.id": .string(id)])
    }

    /// Logs, on the first served request in this process, that a test double
    /// is answering. See the note on the type.
    private func announceMockUse(_ path: String) async {
        let providerID = id
        await MockUsageAnnouncement.shared.announceOnce {
            mockLogger.warning(
                """
                MockAIProvider is serving AI requests in this process. It is a TEST DOUBLE from \
                AIKitTestSupport: it returns canned text and reaches no model, so any answer it \
                gives is fabricated. If this line appears outside a test run, a mock provider was \
                registered in production — look at which AIKit assembly was built and remove the \
                AIKitTestSupport dependency from the shipping target.
                """,
                metadata: [
                    "provider.id": .string(providerID),
                    "provider.path": .string(path),
                ]
            )
        }
    }

    /// Serves the next canned response, stamped with this mock's own `id` when the canned value does not already name a
    /// provider.
    public func complete(request: AIRequest) async throws -> AIResponse {
        await announceMockUse("complete")
        _completeCallCount += 1
        _receivedRequests.append(request)
        if let error = shouldThrow {
            throw error
        }
        guard !cannedResponses.isEmpty else {
            return AIResponse(
                content: "mock response",
                model: "mock-model",
                tokensUsed: TokenUsage(prompt: 10, completion: 5),
                latencyMs: 1,
                providerID: id
            )
        }
        let index = min(responseIndex, cannedResponses.count - 1)
        responseIndex += 1
        var response = cannedResponses[index]
        if response.providerID.isEmpty {
            response.providerID = id
        }
        return response
    }

    public func stream(request: AIRequest) async throws -> AsyncThrowingStream<AIChunk, Error> {
        await announceMockUse("stream")
        _streamCallCount += 1
        if let error = shouldThrow {
            throw error
        }
        let response = try await complete(request: request)
        return AsyncThrowingStream { continuation in
            continuation.yield(AIChunk(delta: response.content, isComplete: true))
            continuation.finish()
        }
    }
}
