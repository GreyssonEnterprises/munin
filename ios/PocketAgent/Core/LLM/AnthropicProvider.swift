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

// MARK: - AnthropicProvider

/// Anthropic Messages API provider with SSE streaming and tool use.
final class AnthropicProvider: LLMProvider {

    private let apiKey: String
    private let baseURL: URL

    private static let anthropicVersion = "2023-06-01"

    /// Shared pinned URLSession reused across all Anthropic provider instances.
    private static let sharedSession: URLSession = {
        URLSession(
            configuration: .default,
            delegate: PinnedSessionDelegate(),
            delegateQueue: nil
        )
    }()

    private let session: URLSession

    /// Creates a provider using the default Anthropic base URL.
    /// - Parameter apiKey: Anthropic API key (stored in Keychain; passed in at construction time).
    init(apiKey: String) {
        self.apiKey = apiKey
        self.baseURL = ProviderType.anthropic.defaultBaseURL
        self.session = Self.sharedSession
    }

    /// Creates a provider with a custom base URL.
    ///
    /// Certificate pinning is applied only to `api.anthropic.com`. Custom hosts fall
    /// through to default system trust evaluation automatically.
    /// - Parameters:
    ///   - apiKey: Anthropic API key.
    ///   - baseURL: Custom base URL (e.g. a self-hosted proxy).
    init(apiKey: String, baseURL: URL) {
        self.apiKey = apiKey
        self.baseURL = baseURL
        self.session = Self.sharedSession
    }

    // MARK: - LLMProvider

    /// Sends messages and returns a streaming async sequence of ``StreamChunk`` values.
    ///
    /// Anthropic SSE events are: `message_start`, `content_block_start`,
    /// `content_block_delta`, `content_block_stop`, `message_delta`, `message_stop`.
    /// Text deltas are forwarded immediately. Tool use chunks are assembled from
    /// incremental `input_json_delta` fragments and emitted on `content_block_stop`.
    func sendMessage(
        messages: [Message],
        tools: [ToolDefinition],
        config: LLMRequestConfig
    ) -> AsyncThrowingStream<StreamChunk, Error> {
        let apiKey = self.apiKey
        let url = baseURL.appendingPathComponent("v1/messages")

        return AsyncThrowingStream { continuation in
            Task {
                let requestStart = Date()
                let model = config.model ?? "claude-sonnet-4-20250514"
                Log.network.info("Anthropic request: model=\(model, privacy: .public), url=\(url.absoluteString, privacy: .public)")
                do {
                    var request = URLRequest(url: url)
                    request.httpMethod = "POST"
                    request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
                    request.setValue(AnthropicProvider.anthropicVersion, forHTTPHeaderField: "anthropic-version")
                    request.setValue("application/json", forHTTPHeaderField: "Content-Type")

                    let (anthropicMessages, systemPrompt) = AnthropicProvider.convertMessages(
                        messages,
                        configSystemPrompt: config.systemPrompt
                    )

                    var body: [String: Any] = [
                        "model": config.model ?? "claude-sonnet-4-20250514",
                        "stream": true,
                        "max_tokens": config.maxTokens,
                        "messages": anthropicMessages
                    ]
                    if let systemPrompt, !systemPrompt.isEmpty {
                        body["system"] = systemPrompt
                    }
                    if !tools.isEmpty {
                        body["tools"] = tools.map { AnthropicProvider.convertTool($0) }
                    }
                    request.httpBody = try JSONSerialization.data(withJSONObject: body)

                    let (bytes, response) = try await session.bytes(for: request)
                    guard let httpResponse = response as? HTTPURLResponse else {
                        throw ProviderError.networkError(URLError(.badServerResponse))
                    }
                    try AnthropicProvider.checkHTTPStatus(httpResponse)
                    let latency = Date().timeIntervalSince(requestStart)
                    Log.network.info("Anthropic response: status=\(httpResponse.statusCode, privacy: .public), latency=\(String(format: "%.3f", latency), privacy: .public)s")

                    // Track content blocks by index for incremental assembly.
                    var contentBlocks: [Int: ContentBlockState] = [:]
                    var currentEventType: String = ""

                    for try await line in bytes.lines {
                        try Task.checkCancellation()
                        guard let sseData = StreamParser.parse(line: line) else { continue }

                        switch sseData {
                        case .done:
                            continuation.yield(.finished)
                            continuation.finish()
                            return

                        case .event(let name):
                            currentEventType = name

                        case .data(let json):
                            switch currentEventType {
                            case "content_block_start":
                                guard let event = StreamParser.decode(ContentBlockStartEvent.self, from: json) else {
                                    Log.network.error("Anthropic: failed to decode content_block_start event")
                                    continue
                                }
                                if event.contentBlock.type == "tool_use" {
                                    contentBlocks[event.index] = .toolUse(
                                        id: event.contentBlock.id ?? "",
                                        name: event.contentBlock.name ?? "",
                                        arguments: ""
                                    )
                                } else {
                                    contentBlocks[event.index] = .text
                                }

                            case "content_block_delta":
                                guard let event = StreamParser.decode(ContentBlockDeltaEvent.self, from: json) else {
                                    Log.network.error("Anthropic: failed to decode content_block_delta event")
                                    continue
                                }
                                switch event.delta.type {
                                case "text_delta":
                                    if let text = event.delta.text, !text.isEmpty {
                                        continuation.yield(.text(text))
                                    }
                                case "input_json_delta":
                                    if let partial = event.delta.partialJson,
                                       case .toolUse(let id, let name, let existing) = contentBlocks[event.index] {
                                        contentBlocks[event.index] = .toolUse(
                                            id: id,
                                            name: name,
                                            arguments: existing + partial
                                        )
                                    }
                                default:
                                    break
                                }

                            case "content_block_stop":
                                guard let event = StreamParser.decode(ContentBlockStopEvent.self, from: json) else {
                                    Log.network.error("Anthropic: failed to decode content_block_stop event")
                                    continue
                                }
                                if case .toolUse(let id, let name, let arguments) = contentBlocks[event.index] {
                                    continuation.yield(.toolCall(id: id, name: name, arguments: arguments))
                                }
                                contentBlocks.removeValue(forKey: event.index)

                            case "message_stop":
                                // Emit any remaining assembled tool calls then finish.
                                for (_, block) in contentBlocks {
                                    if case .toolUse(let id, let name, let arguments) = block {
                                        continuation.yield(.toolCall(id: id, name: name, arguments: arguments))
                                    }
                                }
                                continuation.yield(.finished)
                                continuation.finish()
                                return

                            default:
                                break
                            }
                        }
                    }

                    // Stream ended without explicit message_stop.
                    continuation.yield(.finished)
                    continuation.finish()
                } catch is CancellationError {
                    continuation.finish()
                } catch {
                    Log.network.error("Anthropic stream error: \(error)")
                    continuation.finish(throwing: error)
                }
            }
        }
    }

    /// Returns a hardcoded list of available Anthropic models.
    ///
    /// Anthropic does not expose a public list-models endpoint, so this is
    /// maintained manually and updated with each major release.
    func listModels() async throws -> [LLMModel] {
        [
            LLMModel(id: "claude-opus-4-20250514",     name: "Claude Opus 4",     contextWindow: 200_000),
            LLMModel(id: "claude-sonnet-4-20250514",   name: "Claude Sonnet 4",   contextWindow: 200_000),
            LLMModel(id: "claude-haiku-3-5-20241022",  name: "Claude Haiku 3.5",  contextWindow: 200_000),
        ]
    }

    // MARK: - Message Conversion

    /// Converts the internal ``Message`` array to the Anthropic API format.
    ///
    /// Returns the converted messages array and the extracted system prompt string.
    /// Anthropic requires the system prompt as a top-level field, not as a message role.
    static func convertMessages(
        _ messages: [Message],
        configSystemPrompt: String?
    ) -> (messages: [[String: Any]], systemPrompt: String?) {
        var result: [[String: Any]] = []
        var systemPrompt: String? = configSystemPrompt

        let nonSystem = messages.filter { $0.role != .system }

        // Extract first system message if no config system prompt provided.
        if systemPrompt?.isEmpty ?? true {
            systemPrompt = messages.first(where: { $0.role == .system })?.content
        }

        var i = 0
        while i < nonSystem.count {
            let message = nonSystem[i]

            if message.role == .tool {
                // Collect consecutive tool result messages into a single user message.
                var toolResults: [[String: Any]] = []
                while i < nonSystem.count && nonSystem[i].role == .tool {
                    let tm = nonSystem[i]
                    toolResults.append([
                        "type": "tool_result",
                        "tool_use_id": tm.toolCallId ?? "",
                        "content": tm.content ?? ""
                    ])
                    i += 1
                }
                result.append(["role": "user", "content": toolResults])

            } else if message.role == .assistant {
                if let toolCallsJSON = message.toolCalls,
                   let data = toolCallsJSON.data(using: .utf8),
                   let raw = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] {
                    // Build content array with optional text + tool_use blocks.
                    var content: [[String: Any]] = []
                    if let text = message.content, !text.isEmpty {
                        content.append(["type": "text", "text": text])
                    }
                    for tc in raw {
                        let argsStr = tc["arguments"] as? String ?? "{}"
                        let argsData = argsStr.data(using: .utf8) ?? Data()
                        let argsObj = (try? JSONSerialization.jsonObject(with: argsData)) ?? [String: Any]()
                        content.append([
                            "type": "tool_use",
                            "id": tc["id"] as? String ?? "",
                            "name": tc["name"] as? String ?? "",
                            "input": argsObj
                        ])
                    }
                    result.append(["role": "assistant", "content": content])
                } else {
                    result.append(["role": "assistant", "content": message.content ?? ""])
                }
                i += 1

            } else {
                result.append(["role": message.role.rawValue, "content": message.content ?? ""])
                i += 1
            }
        }

        return (result, systemPrompt)
    }

    /// Converts a ``ToolDefinition`` to the Anthropic tool format.
    static func convertTool(_ tool: ToolDefinition) -> [String: Any] {
        let schemaData = tool.parametersSchema.data(using: .utf8) ?? Data()
        let schema = (try? JSONSerialization.jsonObject(with: schemaData)) ?? [String: Any]()
        return [
            "name": tool.name,
            "description": tool.description,
            "input_schema": schema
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
}

// MARK: - Content Block State

/// Tracks the state of an in-progress content block during streaming.
private enum ContentBlockState {
    case text
    case toolUse(id: String, name: String, arguments: String)
}

// MARK: - Codable Event Types

private struct ContentBlockStartEvent: Decodable {
    let index: Int
    let contentBlock: ContentBlock

    struct ContentBlock: Decodable {
        let type: String
        let id: String?
        let name: String?

        enum CodingKeys: String, CodingKey {
            case type, id, name
        }
    }

    enum CodingKeys: String, CodingKey {
        case index
        case contentBlock = "content_block"
    }
}

private struct ContentBlockDeltaEvent: Decodable {
    let index: Int
    let delta: Delta

    struct Delta: Decodable {
        let type: String
        let text: String?
        let partialJson: String?

        enum CodingKeys: String, CodingKey {
            case type, text
            case partialJson = "partial_json"
        }
    }
}

private struct ContentBlockStopEvent: Decodable {
    let index: Int
}
