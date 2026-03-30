// Copyright 2026 Munin Contributors
// SPDX-License-Identifier: Apache-2.0
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

import Foundation
import os

// MARK: - OpenAIProvider

/// OpenAI Chat Completions API provider with SSE streaming and tool calling.
final class OpenAIProvider: LLMProvider {

    private let apiKey: String
    private let baseURL: URL

    /// Shared pinned URLSession reused across all OpenAI provider instances.
    /// Creating one session per provider wastes kernel resources (connection pools, TLS state).
    private static let sharedSession: URLSession = {
        URLSession(
            configuration: .default,
            delegate: PinnedSessionDelegate(),
            delegateQueue: nil
        )
    }()

    private let session: URLSession

    /// Creates a provider using the default OpenAI base URL.
    /// - Parameter apiKey: OpenAI API key (stored in Keychain; passed in at construction time).
    init(apiKey: String) {
        self.apiKey = apiKey
        self.baseURL = ProviderType.openai.defaultBaseURL
        self.session = Self.sharedSession
    }

    /// Creates a provider with a custom base URL for OpenAI-compatible endpoints.
    ///
    /// Certificate pinning is applied only to `api.openai.com`. Custom hosts fall
    /// through to default system trust evaluation automatically.
    /// - Parameters:
    ///   - apiKey: OpenAI API key.
    ///   - baseURL: Custom base URL (e.g. a local proxy or Azure OpenAI endpoint).
    init(apiKey: String, baseURL: URL) {
        self.apiKey = apiKey
        self.baseURL = baseURL
        self.session = Self.sharedSession
    }

    // MARK: - LLMProvider

    /// Sends messages and returns a streaming async sequence of ``StreamChunk`` values.
    ///
    /// Text deltas are forwarded immediately. Tool call chunks are emitted with
    /// complete arguments only after the full tool call is assembled from incremental
    /// `arguments` deltas. `.finished` is emitted once after all chunks.
    func sendMessage(
        messages: [Message],
        tools: [ToolDefinition],
        config: LLMRequestConfig
    ) -> AsyncThrowingStream<StreamChunk, Error> {
        let apiKey = self.apiKey
        let url = baseURL.appendingPathComponent("v1/chat/completions")

        return AsyncThrowingStream { continuation in
            Task {
                let requestStart = Date()
                let model = config.model ?? "gpt-4o"
                Log.network.info("OpenAI request: model=\(model, privacy: .public), url=\(url.absoluteString, privacy: .public)")
                do {
                    var request = URLRequest(url: url)
                    request.httpMethod = "POST"
                    request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
                    request.setValue("application/json", forHTTPHeaderField: "Content-Type")

                    var body: [String: Any] = [
                        "model": config.model ?? "gpt-4o",
                        "stream": true,
                        "max_tokens": config.maxTokens,
                        "temperature": config.temperature,
                        "messages": OpenAIProvider.convertMessages(messages, systemPrompt: config.systemPrompt)
                    ]
                    if !tools.isEmpty {
                        body["tools"] = tools.map { OpenAIProvider.convertTool($0) }
                    }
                    request.httpBody = try JSONSerialization.data(withJSONObject: body)

                    let (bytes, response) = try await session.bytes(for: request)

                    guard let httpResponse = response as? HTTPURLResponse else {
                        throw ProviderError.networkError(URLError(.badServerResponse))
                    }
                    try OpenAIProvider.checkHTTPStatus(httpResponse)
                    let latency = Date().timeIntervalSince(requestStart)
                    Log.network.info("OpenAI response: status=\(httpResponse.statusCode, privacy: .public), latency=\(String(format: "%.3f", latency), privacy: .public)s")

                    // Accumulates tool call fragments keyed by tool call index.
                    var toolAccumulators: [Int: ToolCallAccumulator] = [:]

                    for try await line in bytes.lines {
                        try Task.checkCancellation()
                        guard let sseData = StreamParser.parse(line: line) else { continue }
                        switch sseData {
                        case .done:
                            // Emit any buffered tool calls before finishing.
                            for (_, acc) in toolAccumulators.sorted(by: { $0.key < $1.key }) {
                                continuation.yield(.toolCall(id: acc.id, name: acc.name, arguments: acc.arguments))
                            }
                            continuation.yield(.finished)
                            continuation.finish()
                            return
                        case .event:
                            continue
                        case .data(let json):
                            guard let chunk = StreamParser.decode(OpenAIChunk.self, from: json) else {
                                Log.network.error("OpenAI: failed to decode SSE chunk")
                                continue
                            }
                            guard let choice = chunk.choices.first else { continue }

                            // Stream text content immediately.
                            if let text = choice.delta.content, !text.isEmpty {
                                continuation.yield(.text(text))
                            }

                            // Accumulate tool call deltas by index.
                            if let toolCallDeltas = choice.delta.toolCalls {
                                for delta in toolCallDeltas {
                                    var acc = toolAccumulators[delta.index] ?? ToolCallAccumulator()
                                    if let id = delta.id { acc.id = id }
                                    if let fn = delta.function {
                                        if let name = fn.name { acc.name = name }
                                        if let args = fn.arguments { acc.arguments += args }
                                    }
                                    toolAccumulators[delta.index] = acc
                                }
                            }

                            // On stop, emit assembled tool calls.
                            if let reason = choice.finishReason, !reason.isEmpty {
                                if reason == "tool_calls" {
                                    for (_, acc) in toolAccumulators.sorted(by: { $0.key < $1.key }) {
                                        continuation.yield(.toolCall(id: acc.id, name: acc.name, arguments: acc.arguments))
                                    }
                                    toolAccumulators.removeAll()
                                }
                                // If the stream ends without a [DONE] event, finish here.
                                if reason == "stop" || reason == "length" {
                                    continuation.yield(.finished)
                                    continuation.finish()
                                    return
                                }
                            }
                        }
                    }

                    // Stream ended without [DONE] — emit any remaining tool calls.
                    for (_, acc) in toolAccumulators.sorted(by: { $0.key < $1.key }) {
                        continuation.yield(.toolCall(id: acc.id, name: acc.name, arguments: acc.arguments))
                    }
                    continuation.yield(.finished)
                    continuation.finish()
                } catch is CancellationError {
                    continuation.finish()
                } catch {
                    Log.network.error("OpenAI stream error: \(error)")
                    continuation.finish(throwing: error)
                }
            }
        }
    }

    /// Lists available chat models from the OpenAI API.
    func listModels() async throws -> [LLMModel] {
        let url = baseURL.appendingPathComponent("v1/models")
        var request = URLRequest(url: url)
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw ProviderError.networkError(URLError(.badServerResponse))
        }
        try OpenAIProvider.checkHTTPStatus(httpResponse)

        let modelsResponse = try JSONDecoder().decode(OpenAIModelsResponse.self, from: data)
        return modelsResponse.data
            .filter { $0.id.hasPrefix("gpt-") }
            .map { model in
                LLMModel(
                    id: model.id,
                    name: model.id,
                    contextWindow: OpenAIProvider.contextWindowForModel(model.id)
                )
            }
            .sorted { $0.id > $1.id }
    }

    // MARK: - Message Conversion

    /// Converts the internal ``Message`` array to the OpenAI API format.
    static func convertMessages(_ messages: [Message], systemPrompt: String?) -> [[String: Any]] {
        var result: [[String: Any]] = []

        if let systemPrompt, !systemPrompt.isEmpty {
            result.append(["role": "system", "content": systemPrompt])
        }

        for message in messages {
            switch message.role {
            case .system:
                // Only add if there is no top-level system prompt.
                if systemPrompt?.isEmpty ?? true {
                    result.append(["role": "system", "content": message.content ?? ""])
                }

            case .assistant:
                if let toolCallsJSON = message.toolCalls,
                   let data = toolCallsJSON.data(using: .utf8),
                   let raw = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] {
                    var msg: [String: Any] = ["role": "assistant"]
                    if let text = message.content { msg["content"] = text } else { msg["content"] = NSNull() }
                    msg["tool_calls"] = raw.map { tc -> [String: Any] in
                        [
                            "id": tc["id"] as? String ?? "",
                            "type": "function",
                            "function": [
                                "name": tc["name"] as? String ?? "",
                                "arguments": tc["arguments"] as? String ?? "{}"
                            ]
                        ]
                    }
                    result.append(msg)
                } else {
                    result.append(["role": "assistant", "content": message.content ?? ""])
                }

            case .tool:
                result.append([
                    "role": "tool",
                    "tool_call_id": message.toolCallId ?? "",
                    "content": message.content ?? ""
                ])

            default:
                result.append(["role": message.role.rawValue, "content": message.content ?? ""])
            }
        }
        return result
    }

    /// Converts a ``ToolDefinition`` to the OpenAI function tool format.
    static func convertTool(_ tool: ToolDefinition) -> [String: Any] {
        let schemaData = tool.parametersSchema.data(using: .utf8) ?? Data()
        let schema = (try? JSONSerialization.jsonObject(with: schemaData)) ?? [String: Any]()
        return [
            "type": "function",
            "function": [
                "name": tool.name,
                "description": tool.description,
                "parameters": schema
            ]
        ]
    }

    // MARK: - Private Helpers

    private static func checkHTTPStatus(_ response: HTTPURLResponse) throws {
        switch response.statusCode {
        case 200..<300: break
        case 401: throw ProviderError.invalidAPIKey
        case 429: throw ProviderError.rateLimited
        default:  throw ProviderError.serverError(response.statusCode)
        }
    }

    private static func contextWindowForModel(_ id: String) -> Int {
        switch id {
        case let m where m.contains("gpt-4o"):        return 128_000
        case let m where m.contains("gpt-4-turbo"):   return 128_000
        case let m where m.contains("gpt-4"):         return 8_192
        case let m where m.contains("gpt-3.5-turbo"): return 16_385
        default: return 8_192
        }
    }
}

// MARK: - Internal Accumulator

/// Accumulates incremental tool call delta fragments into a complete tool call.
private struct ToolCallAccumulator {
    var id: String = ""
    var name: String = ""
    var arguments: String = ""
}

// MARK: - Codable Response Types

private struct OpenAIChunk: Decodable {
    let choices: [Choice]

    struct Choice: Decodable {
        let delta: Delta
        let finishReason: String?

        enum CodingKeys: String, CodingKey {
            case delta
            case finishReason = "finish_reason"
        }
    }

    struct Delta: Decodable {
        let content: String?
        let toolCalls: [ToolCallDelta]?

        enum CodingKeys: String, CodingKey {
            case content
            case toolCalls = "tool_calls"
        }
    }

    struct ToolCallDelta: Decodable {
        let index: Int
        let id: String?
        let function: FunctionDelta?

        struct FunctionDelta: Decodable {
            let name: String?
            let arguments: String?
        }
    }
}

private struct OpenAIModelsResponse: Decodable {
    let data: [OpenAIModelInfo]

    struct OpenAIModelInfo: Decodable {
        let id: String
    }
}

// MARK: - ProviderError

/// Errors that can be thrown by LLM provider implementations.
enum ProviderError: LocalizedError {
    case notImplemented
    case invalidAPIKey
    case rateLimited
    case serverError(Int)
    case networkError(Error)
    /// Request exceeded the configured timeout. Associated value is the timeout in seconds.
    case timeout(Double)

    var errorDescription: String? {
        switch self {
        case .notImplemented:         return "Provider not yet implemented"
        case .invalidAPIKey:          return "Invalid API key"
        case .rateLimited:            return "Rate limit exceeded"
        case .serverError(let code):  return "Server error: HTTP \(code)"
        case .networkError(let e):    return "Network error: \(e.localizedDescription)"
        case .timeout(let s):         return "Request timed out after \(Int(s)) seconds"
        }
    }
}
