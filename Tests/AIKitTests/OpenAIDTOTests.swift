import CoreKit
import Foundation
import Testing

@testable import AIKit

/// The JSON object a DTO encodes to, for asserting wire key names.
private func wireObject(_ value: some Encodable) throws -> JSONValue {
    let data = try JSONCodec().encode(value)
    return try JSONValue(wire: data)
}

/// Encode, then decode, and hand back both the model and its wire object.
private func roundTrip<T: Codable>(_ value: T) throws -> (model: T, wire: JSONValue) {
    let data = try JSONCodec().encode(value)
    return (try JSONCodec().decode(T.self, from: data), try wireObject(value))
}

@Suite("OpenAI DTOs")
struct OpenAIDTOTests {

    @Test("ChatCompletionRequest encodes correctly")
    func requestEncodesCorrectly() throws {
        let request = ChatCompletionRequest(
            model: "gpt-4",
            messages: [
                .init(role: "system", content: "You are helpful."),
                .init(role: "user", content: "Hello"),
            ],
            temperature: 0.7,
            maxTokens: 1024,
            stream: false,
            tools: nil,
            responseFormat: nil
        )

        let dict = try wireObject(request)

        #expect(dict["model"]?.string == "gpt-4")
        #expect(dict["temperature"]?.double == 0.7)
        #expect(dict["max_tokens"]?.int == 1024)
        #expect(dict["stream"]?.bool == false)

        let messages = try #require(dict["messages"]?.array)
        #expect(messages.count == 2)
        #expect(messages[0]["role"]?.string == "system")
        #expect(messages[1]["content"]?.string == "Hello")
    }

    @Test("ChatCompletionRequest encodes tools")
    func requestEncodesTools() throws {
        let request = ChatCompletionRequest(
            model: "gpt-4",
            messages: [.init(role: "user", content: "Weather?")],
            temperature: 0.7,
            maxTokens: 256,
            stream: false,
            tools: [
                .init(
                    type: "function",
                    function: .init(
                        name: "get_weather",
                        description: "Get weather for a city",
                        parameters: JSONFragment(rawJSON: fixtureToolSchemaWithProperties)
                    )
                ),
            ],
            responseFormat: nil
        )

        let dict = try wireObject(request)
        let tools = try #require(dict["tools"]?.array)
        #expect(tools.count == 1)
        #expect(tools[0]["type"]?.string == "function")

        let function = try #require(tools[0]["function"]?.object)
        #expect(function["name"]?.string == "get_weather")
        let parameters = try #require(function["parameters"]?.object)
        #expect(parameters["type"]?.string == "object")
    }

    @Test("ChatCompletionRequest encodes response_format")
    func requestEncodesResponseFormat() throws {
        let request = ChatCompletionRequest(
            model: "gpt-4",
            messages: [.init(role: "user", content: "Return JSON")],
            temperature: 0.5,
            maxTokens: 512,
            stream: false,
            tools: nil,
            responseFormat: .init(type: "json_object")
        )

        let format = try #require(try wireObject(request)["response_format"]?.object)
        #expect(format["type"]?.string == "json_object")
    }

    @Test("ChatCompletionResponse round trips, and keeps its snake_case wire keys")
    func responseRoundTrips() throws {
        let reply = ChatCompletionResponseDTO(
            id: "chatcmpl-abc123",
            model: fakeReplyModel,
            choices: [
                .init(
                    index: 0,
                    message: .init(role: "assistant", content: "Hi there!", toolCalls: nil),
                    finishReason: "stop"
                ),
            ],
            usage: .init(promptTokens: 10, completionTokens: 5, totalTokens: 15)
        )

        let (decoded, wire) = try roundTrip(reply)

        #expect(decoded == reply)
        #expect(decoded.id == "chatcmpl-abc123")
        #expect(decoded.choices.count == 1)
        #expect(decoded.choices[0].message.content == "Hi there!")
        #expect(decoded.choices[0].message.role == "assistant")
        #expect(decoded.choices[0].finishReason == "stop")
        #expect(decoded.usage?.promptTokens == 10)
        #expect(decoded.usage?.completionTokens == 5)
        #expect(decoded.usage?.totalTokens == 15)

        let choice = try #require((wire["choices"]?.array)?.first)
        #expect(choice["finish_reason"]?.string == "stop")
        let usage = try #require(wire["usage"]?.object)
        #expect(usage["prompt_tokens"]?.int == 10)
        #expect(usage["completion_tokens"]?.int == 5)
        #expect(usage["total_tokens"]?.int == 15)
    }

    @Test("ChatCompletionResponse carries tool calls, under tool_calls")
    func responseRoundTripsToolCalls() throws {
        let reply = ChatCompletionResponseDTO(
            id: "chatcmpl-tool",
            model: fakeReplyModel,
            choices: [
                .init(
                    index: 0,
                    message: .init(
                        role: "assistant",
                        content: nil,
                        toolCalls: [
                            .init(
                                id: "call_abc",
                                type: "function",
                                function: .init(name: "search", arguments: fixtureToolArguments)
                            ),
                        ]
                    ),
                    finishReason: "tool_calls"
                ),
            ],
            usage: .init(promptTokens: 20, completionTokens: 8, totalTokens: 28)
        )

        let (decoded, wire) = try roundTrip(reply)

        #expect(decoded == reply)
        #expect(decoded.choices[0].message.content == nil)
        #expect(decoded.choices[0].message.toolCalls?.count == 1)

        let toolCall = try #require(decoded.choices[0].message.toolCalls?.first)
        #expect(toolCall.id == "call_abc")
        #expect(toolCall.function.name == "search")
        #expect(toolCall.function.arguments == fixtureToolArguments)

        let message = try #require(
            ((wire["choices"]?.array)?.first)?["message"]?.object)
        #expect(message["tool_calls"] != nil)
        let arguments = try #require((message["tool_calls"]?.array)?.first)
        #expect(arguments["function"] != nil)
    }

    @Test("ChatCompletionChunk round trips a content delta")
    func chunkRoundTripsContent() throws {
        let chunk = ChatCompletionChunkDTO(
            id: "chatcmpl-stream1",
            choices: [.init(index: 0, delta: .init(role: nil, content: "Hello", toolCalls: nil), finishReason: nil)]
        )

        let (decoded, _) = try roundTrip(chunk)

        #expect(decoded == chunk)
        #expect(decoded.id == "chatcmpl-stream1")
        #expect(decoded.choices.count == 1)
        #expect(decoded.choices[0].delta.content == "Hello")
        #expect(decoded.choices[0].finishReason == nil)
    }

    @Test("ChatCompletionChunk round trips a final chunk, under finish_reason")
    func chunkRoundTripsFinal() throws {
        let chunk = ChatCompletionChunkDTO(
            id: "chatcmpl-stream2",
            choices: [.init(index: 0, delta: .init(role: nil, content: nil, toolCalls: nil), finishReason: "stop")]
        )

        let (decoded, wire) = try roundTrip(chunk)

        #expect(decoded == chunk)
        #expect(decoded.choices[0].delta.content == nil)
        #expect(decoded.choices[0].finishReason == "stop")
        let choice = try #require((wire["choices"]?.array)?.first)
        #expect(choice["finish_reason"]?.string == "stop")
    }

    @Test("ChatCompletionChunk round trips a role-only delta")
    func chunkRoundTripsRoleDelta() throws {
        let chunk = ChatCompletionChunkDTO(
            id: "chatcmpl-stream0",
            choices: [
                .init(index: 0, delta: .init(role: "assistant", content: nil, toolCalls: nil), finishReason: nil)
            ]
        )

        let (decoded, _) = try roundTrip(chunk)

        #expect(decoded == chunk)
        #expect(decoded.choices[0].delta.role == "assistant")
        #expect(decoded.choices[0].delta.content == nil)
    }

    @Test("ChatCompletionChunk round trips a tool-call delta")
    func chunkRoundTripsToolCallDelta() throws {
        let chunk = ChatCompletionChunkDTO(
            id: "chatcmpl-tooldelta",
            choices: [
                .init(
                    index: 0,
                    delta: .init(
                        role: nil,
                        content: nil,
                        toolCalls: [
                            .init(
                                index: 0,
                                id: "call_xyz",
                                type: "function",
                                function: .init(name: "calc", arguments: fixtureToolArgumentsCity)
                            ),
                        ]
                    ),
                    finishReason: nil
                ),
            ]
        )

        let (decoded, wire) = try roundTrip(chunk)

        #expect(decoded == chunk)
        let toolDelta = try #require(decoded.choices[0].delta.toolCalls?.first)
        #expect(toolDelta.id == "call_xyz")
        #expect(toolDelta.function?.name == "calc")
        #expect(toolDelta.function?.arguments == fixtureToolArgumentsCity)

        let delta = try #require(((wire["choices"]?.array)?.first)?["delta"]?.object)
        #expect(delta["tool_calls"] != nil)
    }

    @Test("ModelsListResponse round trips a model list, under owned_by")
    func modelsListRoundTrips() throws {
        let list = ModelsListResponseDTO(data: [
            .init(id: "gpt-4", ownedBy: "openai", created: 1_700_000_000),
            .init(id: "gpt-3.5-turbo", ownedBy: "openai", created: 1_699_000_000),
            .init(id: "whisper-1", ownedBy: "openai-internal", created: nil),
        ])

        let (decoded, wire) = try roundTrip(list)

        #expect(decoded == list)
        #expect(decoded.data.count == 3)
        #expect(decoded.data[0].id == "gpt-4")
        #expect(decoded.data[0].ownedBy == "openai")
        #expect(decoded.data[0].created == 1_700_000_000)
        #expect(decoded.data[2].id == "whisper-1")
        #expect(decoded.data[2].ownedBy == "openai-internal")
        #expect(decoded.data[2].created == nil)

        let rows = try #require(wire["data"]?.array)
        #expect(rows[0]["owned_by"]?.string == "openai")
        #expect(rows[2]["created"] == nil)
    }

    @Test("ModelsListResponse round trips with the optional fields missing")
    func modelsListRoundTripsMinimal() throws {
        let list = ModelsListResponseDTO(data: [.init(id: "local-model", ownedBy: nil, created: nil)])

        let (decoded, wire) = try roundTrip(list)

        #expect(decoded == list)
        #expect(decoded.data.count == 1)
        #expect(decoded.data[0].id == "local-model")
        #expect(decoded.data[0].ownedBy == nil)
        #expect(decoded.data[0].created == nil)
        let row = try #require((wire["data"]?.array)?.first)
        #expect(row.object?.keys.sorted() == ["id"])
    }

    @Test("ChatMessage encodes assistant message with tool_calls")
    func assistantMessageEncodesToolCalls() throws {
        let request = ChatCompletionRequest(
            model: "m",
            messages: [
                .init(
                    role: "assistant",
                    content: nil,
                    toolCalls: [
                        .init(
                            id: "call_001",
                            type: "function",
                            function: .init(name: "search", arguments: fixtureToolArguments)
                        ),
                    ],
                    toolCallId: nil
                ),
            ],
            temperature: 0.7,
            maxTokens: 256,
            stream: false,
            tools: nil,
            responseFormat: nil
        )

        let messages = try #require(try wireObject(request)["messages"]?.array)
        let msg = messages[0]

        #expect(msg["content"] == nil)
        #expect(msg["role"]?.string == "assistant")

        let toolCalls = try #require(msg["tool_calls"]?.array)
        #expect(toolCalls.count == 1)
        #expect(toolCalls[0]["id"]?.string == "call_001")
        #expect(toolCalls[0]["type"]?.string == "function")

        let fn = try #require(toolCalls[0]["function"]?.object)
        #expect(fn["name"]?.string == "search")
        #expect(fn["arguments"]?.string == fixtureToolArguments)
    }

    @Test("ChatMessage encodes tool result message with tool_call_id")
    func toolMessageEncodesToolCallId() throws {
        let request = ChatCompletionRequest(
            model: "m",
            messages: [.init(role: "tool", content: "42°C", toolCalls: nil, toolCallId: "call_001")],
            temperature: 0.7,
            maxTokens: 256,
            stream: false,
            tools: nil,
            responseFormat: nil
        )

        let messages = try #require(try wireObject(request)["messages"]?.array)
        let msg = messages[0]

        #expect(msg["role"]?.string == "tool")
        #expect(msg["content"]?.string == "42°C")
        #expect(msg["tool_call_id"]?.string == "call_001")
        #expect(msg["tool_calls"] == nil)
    }

    @Test("ChatMessage omits content when empty and toolCalls present")
    func assistantMessageOmitsEmptyContent() throws {
        let request = ChatCompletionRequest(
            model: "m",
            messages: [
                .init(
                    role: "assistant",
                    content: nil,
                    toolCalls: [
                        .init(
                            id: "x", type: "function",
                            function: .init(name: "f", arguments: fixtureEmptyJSONObject)),
                    ],
                    toolCallId: nil
                ),
            ],
            temperature: 0.7,
            maxTokens: 256,
            stream: false,
            tools: nil,
            responseFormat: nil
        )
        let messages = try #require(try wireObject(request)["messages"]?.array)
        #expect(messages[0]["content"] == nil)
    }

    @Test("JSONFragment throws on invalid JSON instead of encoding as plain string")
    func jsonFragmentThrowsOnInvalidJSON() {
        let fragment = JSONFragment(rawJSON: "not-valid-json{")
        #expect(throws: (any Error).self) {
            try JSONCodec().encode(fragment)
        }
    }

    @Test("JSONFragment encodes valid JSON as a nested object")
    func jsonFragmentEncodesValidJSON() throws {
        let fragment = JSONFragment(rawJSON: fixtureToolSchema)
        let data = try JSONCodec().encode(fragment)
        let decoded = try JSONValue(wire: data)
        #expect(decoded["type"]?.string == "object")
    }
}
