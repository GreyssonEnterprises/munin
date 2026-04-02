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

/// A chunk of data emitted by a streaming LLM response.
enum StreamChunk: Sendable {
    case text(String)
    case toolCall(id: String, name: String, arguments: String)
    case finished
    case error(Error)
}

/// Describes an available LLM model.
struct LLMModel: Sendable {
    let id: String
    let name: String
    let contextWindow: Int
}

/// Configuration for a single LLM request.
struct LLMRequestConfig: Sendable {
    /// The model identifier to use (e.g. "gpt-4o", "claude-sonnet-4-20250514").
    /// Falls back to provider default when `nil`.
    var model: String?
    var maxTokens: Int
    var temperature: Double
    var systemPrompt: String?

    /// Creates a request configuration.
    ///
    /// - Parameters:
    ///   - model: Provider-specific model identifier. Passes `nil` to use the
    ///     provider's current default.
    ///   - maxTokens: Maximum tokens the model may generate. Defaults to `4096`.
    ///   - temperature: Sampling temperature between `0.0` (deterministic) and
    ///     `2.0` (creative). Defaults to `0.7`.
    ///   - systemPrompt: Optional system-level instruction prepended to each request.
    init(
        model: String? = nil,
        maxTokens: Int = 4096,
        temperature: Double = 0.7,
        systemPrompt: String? = nil
    ) {
        self.model = model
        self.maxTokens = maxTokens
        self.temperature = temperature
        self.systemPrompt = systemPrompt
    }
}

/// Defines the contract for all LLM backend integrations.
///
/// Conform to this protocol to add a new provider. The app wires providers into
/// ``AgentLoop`` via ``AgentCoordinator/buildAgentLoop(for:using:)``.
///
/// ## Example — minimal provider stub
/// ```swift
/// struct EchoProvider: LLMProvider {
///     func sendMessage(
///         messages: [Message],
///         tools: [ToolDefinition],
///         config: LLMRequestConfig
///     ) -> AsyncThrowingStream<StreamChunk, Error> {
///         AsyncThrowingStream { continuation in
///             let last = messages.last?.content ?? "(empty)"
///             continuation.yield(.text("Echo: \(last)"))
///             continuation.yield(.finished)
///             continuation.finish()
///         }
///     }
///     func listModels() async throws -> [LLMModel] { [] }
/// }
/// ```
protocol LLMProvider: Sendable {
    /// Sends a conversation to the provider and streams back response chunks.
    ///
    /// - Parameters:
    ///   - messages: Ordered conversation history, including the new user message.
    ///   - tools: Tool definitions available for the LLM to invoke.
    ///   - config: Request-level settings (model, temperature, system prompt, etc.).
    /// - Returns: An ``AsyncThrowingStream`` of ``StreamChunk`` values ending with
    ///   `.finished` on success or an error on failure.
    func sendMessage(
        messages: [Message],
        tools: [ToolDefinition],
        config: LLMRequestConfig
    ) -> AsyncThrowingStream<StreamChunk, Error>

    /// Fetches the list of models available under the configured API key.
    ///
    /// - Returns: An array of ``LLMModel`` descriptors sorted by the provider.
    /// - Throws: A networking or authentication error if the request fails.
    func listModels() async throws -> [LLMModel]

    /// Whether this provider accepts image attachments (multimodal/vision input).
    ///
    /// Defaults to `true` — both OpenAI and Anthropic support vision.
    /// Text-only providers override this to `false`.
    /// Actual message encoding is wired in Phase 2D.
    var supportsVision: Bool { get }
}

// MARK: - Default implementation

extension LLMProvider {
    var supportsVision: Bool { true }
}
