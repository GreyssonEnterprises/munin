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

// MARK: - ToolRegistry

/// Manages registration and dispatch of ``AgentTool`` implementations.
///
/// The registry is an actor to provide safe concurrent access from the agent loop.
/// Every execution passes through two security gates before the tool is called:
/// 1. **Argument validation** — ``ArgumentValidator`` enforces the tool's JSON Schema.
/// 2. **Rate limiting** — ``RateLimiter`` enforces per-tool call-rate caps.
///
/// Validation and rate-limit errors are returned as descriptive strings (not thrown)
/// so the agent loop can relay them back to the LLM for graceful recovery.
actor ToolRegistry {

    private var tools: [String: any AgentTool] = [:]

    /// Sliding-window rate limiter. Network tools use the stricter `.network` config.
    private let rateLimiter: RateLimiter

    /// Tool names that access personal device data and require explicit data
    /// transmission consent before their results are sent to the AI provider.
    static let dataConsentToolNames: Set<String> = [
        "location", "contacts", "reminders", "calendar", "camera_tool"
    ]

    /// Optional async hook invoked before executing any data-consent tool.
    ///
    /// The closure receives the tool name and returns `true` if the user has
    /// consented, `false` to block execution. When `nil` (the default), all
    /// tools execute without a consent check — preserving backward compatibility
    /// with existing tests.
    var consentChecker: (@Sendable (String) async -> Bool)?

    // MARK: - Init

    /// Creates a registry with an optional custom rate limiter.
    ///
    /// The default limiter applies 20 calls/60 s for generic tools and
    /// 5 calls/60 s for `web_search` (and any future network tools listed here).
    init(rateLimiter: RateLimiter = RateLimiter(
        defaultConfig: .generic,
        toolConfigs: ["web_search": .network]
    )) {
        self.rateLimiter = rateLimiter
    }

    // MARK: - Registration

    /// Registers a tool, replacing any existing tool with the same name.
    func register(_ tool: some AgentTool) {
        tools[tool.name] = tool
        Log.tools.info("Registered tool: \(tool.name, privacy: .public)")
    }

    /// Removes the tool with the given name. No-op if the name is not registered.
    func unregister(name: String) {
        tools.removeValue(forKey: name)
        Log.tools.info("Unregistered tool: \(name, privacy: .public)")
    }

    // MARK: - Discovery

    /// Returns ``ToolDefinition`` values for all registered tools.
    ///
    /// These are passed to the LLM so it knows which tools are available.
    func definitions() -> [ToolDefinition] {
        tools.values.map { tool in
            ToolDefinition(
                name: tool.name,
                description: tool.description,
                parametersSchema: tool.parametersSchema
            )
        }
        .sorted { $0.name < $1.name }
    }

    // MARK: - Execution

    /// Executes the named tool with the supplied JSON arguments string.
    ///
    /// Before executing, the registry:
    /// 1. Checks the rate limit (returns an error string if exceeded).
    /// 2. Checks data transmission consent for phone-native tools (returns an error string if denied).
    /// 3. Validates arguments against the tool's JSON Schema (returns an error string if invalid).
    ///
    /// - Throws: ``ToolRegistryError/toolNotFound(_:)`` if no tool matches `name`.
    func execute(name: String, arguments: String) async throws -> String {
        guard let tool = tools[name] else {
            Log.tools.error("Tool not found: \(name, privacy: .public)")
            throw ToolRegistryError.toolNotFound(name)
        }

        // 1. Rate limit check.
        do {
            try await rateLimiter.checkAndRecord(tool: name)
        } catch let error as RateLimitError {
            Log.tools.warning("Rate limit hit for '\(name, privacy: .public)': \(error.localizedDescription, privacy: .public)")
            return "Error: \(error.localizedDescription)"
        }

        // 2. Data transmission consent check (phone-native tools only).
        if Self.dataConsentToolNames.contains(name), let checker = consentChecker {
            let consented = await checker(name)
            if !consented {
                Log.tools.warning("Data transmission consent denied for '\(name, privacy: .public)'")
                return "Error: Data transmission consent is required before using the '\(name)' tool. Please grant consent in Settings > Privacy."
            }
        }

        Log.tools.info("Executing tool: \(name, privacy: .public)")
        Log.tools.debug("Tool arguments: \(arguments, privacy: .auto)")

        // 3. Argument validation (enhanced schema subset via ArgumentValidator).
        do {
            _ = try ArgumentValidator.validate(arguments: arguments, against: tool.parametersSchema)
        } catch {
            Log.tools.warning("Validation failed for '\(name, privacy: .public)': \(error.localizedDescription, privacy: .public)")
            return "Error: \(error.localizedDescription)"
        }

        let result = try await tool.execute(arguments: arguments)
        Log.tools.info("Tool '\(name, privacy: .public)' result: \(result.count, privacy: .public) chars")
        return result
    }
}

// MARK: - ToolRegistryError

/// Errors thrown by ``ToolRegistry`` during tool lookup and execution.
///
/// ``toolNotFound(_:)`` is thrown and propagates up the call stack.
/// ``invalidArguments(tool:reason:)`` and ``rateLimitExceeded(tool:)`` are returned as
/// localised strings so the agent loop can relay them to the LLM for graceful recovery.
enum ToolRegistryError: LocalizedError {
    /// No tool with the given name has been registered.
    case toolNotFound(String)
    /// The JSON arguments supplied to a tool failed ``ArgumentValidator`` checks.
    ///
    /// `reason` contains the human-readable description from ``ArgumentValidationError``.
    case invalidArguments(tool: String, reason: String)
    /// The tool exceeded its ``RateLimiter`` call-rate cap for the current window.
    case rateLimitExceeded(tool: String)

    var errorDescription: String? {
        switch self {
        case .toolNotFound(let name):
            return "Tool not found: \(name)"
        case .invalidArguments(let tool, let reason):
            return "Invalid arguments for '\(tool)': \(reason)"
        case .rateLimitExceeded(let tool):
            return "Rate limit exceeded for '\(tool)'"
        }
    }
}
