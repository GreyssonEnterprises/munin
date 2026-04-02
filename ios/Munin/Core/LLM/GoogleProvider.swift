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

// MARK: - GoogleProvider

/// Google Gemini API provider with SSE streaming and function calling.
///
/// Authentication uses the API key as a URL query parameter (`?key=API_KEY`)
/// rather than a Bearer token header. Tool definitions are translated to
/// Gemini's `functionDeclarations` format.
final class GoogleProvider: LLMProvider {

    private let apiKey: String
    private let baseURL: URL

    /// Shared URLSession reused across all Google provider instances.
    /// No certificate pinning — Google's TLS infrastructure uses its own CA;
    /// system trust is sufficient.
    private static let sharedSession = URLSession(configuration: .default)

    private let session: URLSession

    /// Creates a provider using the default Google Generative Language base URL.
    /// - Parameter apiKey: Google AI API key (stored in Keychain; passed in at construction time).
    init(apiKey: String) {
        self.apiKey = apiKey
        self.baseURL = ProviderType.google.defaultBaseURL
        self.session = Self.sharedSession
    }

    /// Creates a provider with a custom base URL.
    /// - Parameters:
    ///   - apiKey: Google AI API key.
    ///   - baseURL: Custom base URL (e.g. a proxy endpoint).
    init(apiKey: String, baseURL: URL) {
        self.apiKey = apiKey
        self.baseURL = baseURL
        self.session = Self.sharedSession
    }

    // MARK: - LLMProvider

    /// Sends messages and returns a streaming async sequence of ``StreamChunk`` values.
    ///
    /// Uses Gemini's `streamGenerateContent` endpoint. Text parts are forwarded
    /// immediately. Function call parts are emitted as `.toolCall` chunks.
    func sendMessage(
        messages: [Message],
        tools: [ToolDefinition],
        config: LLMRequestConfig
    ) -> AsyncThrowingStream<StreamChunk, Error> {
        let apiKey = self.apiKey
        let model = config.model ?? "gemini-3.1-pro"

        // Build URL: /v1beta/models/{model}:streamGenerateContent?alt=sse&key=API_KEY
        let endpoint = baseURL
            .appendingPathComponent("v1beta/models/\(model):streamGenerateContent")
        var components = URLComponents(url: endpoint, remuninngAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "alt", value: "sse"),
            URLQueryItem(name: "key", value: apiKey)
        ]
        let url = components.url!

        return AsyncThrowingStream { continuation in
            Task {
                let requestStart = Date()
                Log.network.info("Google request: model=\(model, privacy: .public), url=\(url.host() ?? "", privacy: .public)")
                do {
                    var request = URLRequest(url: url)
                    request.httpMethod = "POST"
                    request.setValue("application/json", forHTTPHeaderField: "Content-Type")

                    var body: [String: Any] = [
                        "contents": GoogleProvider.convertMessages(messages),
                        "generationConfig": [
                            "maxOutputTokens": config.maxTokens,
                            "temperature": config.temperature
                        ]
                    ]

                    if let systemPrompt = config.systemPrompt, !systemPrompt.isEmpty {
                        body["systemInstruction"] = [
                            "parts": [["text": systemPrompt]]
                        ]
                    }

                    if !tools.isEmpty {
                        body["tools"] = [
                            ["functionDeclarations": tools.map { GoogleProvider.convertTool($0) }]
                        ]
                    }

                    request.httpBody = try JSONSerialization.data(withJSONObject: body)

                    let (bytes, response) = try await session.bytes(for: request)

                    guard let httpResponse = response as? HTTPURLResponse else {
                        throw ProviderError.networkError(URLError(.badServerResponse))
                    }
                    try GoogleProvider.checkHTTPStatus(httpResponse)
                    let latency = Date().timeIntervalSince(requestStart)
                    Log.network.info("Google response: status=\(httpResponse.statusCode, privacy: .public), latency=\(String(format: "%.3f", latency), privacy: .public)s")

                    for try await line in bytes.lines {
                        try Task.checkCancellation()
                        guard let sseData = StreamParser.parse(line: line) else { continue }

                        switch sseData {
                        case .done:
                            continuation.yield(.finished)
                            continuation.finish()
                            return

                        case .event:
                            continue

                        case .data(let json):
                            guard let chunk = StreamParser.decode(GeminiChunk.self, from: json) else {
                                Log.network.error("Google: failed to decode SSE chunk")
                                continue
                            }

                            guard let candidate = chunk.candidates?.first else { continue }

                            if let parts = candidate.content?.parts {
                                for part in parts {
                                    if let text = part.text, !text.isEmpty {
                                        continuation.yield(.text(text))
                                    }
                                    if let functionCall = part.functionCall {
                                        let argsData = try JSONSerialization.data(
                                            withJSONObject: functionCall.args ?? [:]
                                        )
                                        let argsString = String(data: argsData, encoding: .utf8) ?? "{}"
                                        continuation.yield(.toolCall(
                                            id: UUID().uuidString,
                                            name: functionCall.name,
                                            arguments: argsString
                                        ))
                                    }
                                }
                            }

                            // Check finish reason.
                            if let reason = candidate.finishReason,
                               reason == "STOP" || reason == "MAX_TOKENS" {
                                continuation.yield(.finished)
                                continuation.finish()
                                return
                            }
                        }
                    }

                    // Stream ended without explicit finish.
                    continuation.yield(.finished)
                    continuation.finish()
                } catch is CancellationError {
                    continuation.finish()
                } catch {
                    Log.network.error("Google stream error: \(error)")
                    continuation.finish(throwing: error)
                }
            }
        }
    }

    /// Returns a hardcoded list of available Gemini models.
    ///
    /// Google does expose a list-models endpoint, but for consistency with
    /// ``AnthropicProvider`` we maintain a curated list.
    func listModels() async throws -> [LLMModel] {
        // Validate the key by hitting the models endpoint.
        var components = URLComponents(
            url: baseURL.appendingPathComponent("v1beta/models"),
            remuninngAgainstBaseURL: false
        )!
        components.queryItems = [URLQueryItem(name: "key", value: apiKey)]

        var request = URLRequest(url: components.url!)
        request.httpMethod = "GET"

        let (_, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw ProviderError.networkError(URLError(.badServerResponse))
        }
        try GoogleProvider.checkHTTPStatus(httpResponse)

        return [
            LLMModel(id: "gemini-3.1-pro",    name: "Gemini 3.1 Pro",    contextWindow: 2_000_000),
            LLMModel(id: "gemini-3.1-flash",   name: "Gemini 3.1 Flash",  contextWindow: 1_000_000),
            LLMModel(id: "gemini-2.5-pro",     name: "Gemini 2.5 Pro",    contextWindow: 1_000_000),
            LLMModel(id: "gemini-2.5-flash",   name: "Gemini 2.5 Flash",  contextWindow: 1_000_000),
        ]
    }

    // MARK: - Message Conversion

    /// Converts the internal ``Message`` array to the Gemini `contents` format.
    ///
    /// Gemini uses `user` and `model` roles with a `parts` array containing
    /// `text`, `functionCall`, or `functionResponse` objects.
    static func convertMessages(_ messages: [Message]) -> [[String: Any]] {
        var result: [[String: Any]] = []

        for message in messages {
            switch message.role {
            case .system:
                // System messages are handled via systemInstruction, skip here.
                continue

            case .user:
                result.append([
                    "role": "user",
                    "parts": [["text": message.content ?? ""]]
                ])

            case .assistant:
                if let toolCallsJSON = message.toolCalls,
                   let data = toolCallsJSON.data(using: .utf8),
                   let raw = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] {
                    var parts: [[String: Any]] = []
                    if let text = message.content, !text.isEmpty {
                        parts.append(["text": text])
                    }
                    for tc in raw {
                        let name = tc["name"] as? String ?? ""
                        let argsStr = tc["arguments"] as? String ?? "{}"
                        let argsData = argsStr.data(using: .utf8) ?? Data()
                        let argsObj = (try? JSONSerialization.jsonObject(with: argsData)) ?? [String: Any]()
                        parts.append([
                            "functionCall": [
                                "name": name,
                                "args": argsObj
                            ]
                        ])
                    }
                    result.append(["role": "model", "parts": parts])
                } else {
                    result.append([
                        "role": "model",
                        "parts": [["text": message.content ?? ""]]
                    ])
                }

            case .tool:
                // Gemini expects function responses as user-role messages.
                let responseContent = message.content ?? ""
                let responseData = responseContent.data(using: .utf8) ?? Data()
                let responseObj = (try? JSONSerialization.jsonObject(with: responseData)) ?? ["result": responseContent]
                result.append([
                    "role": "user",
                    "parts": [[
                        "functionResponse": [
                            "name": message.toolCallId ?? "unknown",
                            "response": responseObj
                        ]
                    ]]
                ])

            default:
                result.append([
                    "role": "user",
                    "parts": [["text": message.content ?? ""]]
                ])
            }
        }
        return result
    }

    /// Converts a ``ToolDefinition`` to the Gemini `functionDeclarations` format.
    static func convertTool(_ tool: ToolDefinition) -> [String: Any] {
        let schemaData = tool.parametersSchema.data(using: .utf8) ?? Data()
        let schema = (try? JSONSerialization.jsonObject(with: schemaData) as? [String: Any]) ?? [:]

        var declaration: [String: Any] = [
            "name": tool.name,
            "description": tool.description
        ]
        if !schema.isEmpty {
            declaration["parameters"] = schema
        }
        return declaration
    }

    // MARK: - Private Helpers

    private static func checkHTTPStatus(_ response: HTTPURLResponse) throws {
        switch response.statusCode {
        case 200..<300: break
        case 400:
            // Google returns 400 for invalid API key (unlike OpenAI/Anthropic's 401).
            throw ProviderError.invalidAPIKey
        case 401, 403: throw ProviderError.invalidAPIKey
        case 429: throw ProviderError.rateLimited
        default:  throw ProviderError.serverError(response.statusCode)
        }
    }
}

// MARK: - Codable Response Types

private struct GeminiChunk: Decodable {
    let candidates: [Candidate]?

    struct Candidate: Decodable {
        let content: Content?
        let finishReason: String?
    }

    struct Content: Decodable {
        let parts: [Part]?
        let role: String?
    }

    struct Part: Decodable {
        let text: String?
        let functionCall: FunctionCall?
    }

    struct FunctionCall: Decodable {
        let name: String
        let args: [String: Any]?

        enum CodingKeys: String, CodingKey {
            case name, args
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            name = try container.decode(String.self, forKey: .name)
            // Decode args as raw JSON dictionary.
            if let argsData = try? container.decode(JSONValue.self, forKey: .args) {
                args = argsData.dictionaryValue
            } else {
                args = nil
            }
        }
    }
}

// MARK: - JSON Value Helper

/// A helper type for decoding arbitrary JSON values from the Gemini API.
private enum JSONValue: Decodable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case object([String: JSONValue])
    case array([JSONValue])
    case null

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Double.self) {
            self = .number(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([String: JSONValue].self) {
            self = .object(value)
        } else if let value = try? container.decode([JSONValue].self) {
            self = .array(value)
        } else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Unsupported JSON value")
        }
    }

    /// Converts to a Foundation dictionary for JSONSerialization.
    var dictionaryValue: [String: Any]? {
        guard case .object(let dict) = self else { return nil }
        var result: [String: Any] = [:]
        for (key, value) in dict {
            result[key] = value.anyValue
        }
        return result
    }

    var anyValue: Any {
        switch self {
        case .string(let s): return s
        case .number(let n): return n
        case .bool(let b): return b
        case .null: return NSNull()
        case .array(let arr): return arr.map { $0.anyValue }
        case .object(let dict):
            var result: [String: Any] = [:]
            for (key, value) in dict {
                result[key] = value.anyValue
            }
            return result
        }
    }
}
