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

// MARK: - RateLimitError

/// Error thrown when a tool exceeds its configured call rate.
enum RateLimitError: LocalizedError {
    case exceeded(tool: String, limit: Int, windowSeconds: Int)

    var errorDescription: String? {
        switch self {
        case .exceeded(let tool, let limit, let window):
            return "Rate limit exceeded for '\(tool)': max \(limit) calls per \(window)s"
        }
    }
}

// MARK: - RateLimiter

/// Actor-based sliding-window rate limiter for tool calls.
///
/// Tracks per-tool call timestamps within a configurable rolling window. When a tool
/// exceeds its limit, ``checkAndRecord(tool:)`` throws ``RateLimitError/exceeded``.
///
/// Default limits:
/// - Generic tools: 20 calls / 60 seconds
/// - Network tools (e.g. `web_search`): 5 calls / 60 seconds
actor RateLimiter {

    // MARK: - Config

    /// Rate limit configuration for a single tool.
    struct Config: Sendable {
        /// Maximum number of calls permitted within the sliding window.
        let maxCalls: Int
        /// Duration of the sliding window in seconds.
        ///
        /// Calls older than `windowSeconds` ago are discarded when the next call is
        /// evaluated, so the effective limit is always "at most `maxCalls` in any
        /// contiguous `windowSeconds`-second period".
        let windowSeconds: Int

        /// Default limit for tools that make no network requests.
        static let generic = Config(maxCalls: 20, windowSeconds: 60)

        /// Conservative limit for tools that hit external APIs.
        static let network = Config(maxCalls: 5, windowSeconds: 60)
    }

    // MARK: - State

    private let defaultConfig: Config
    private let toolConfigs: [String: Config]

    /// Call timestamp log keyed by tool name.
    private var callTimes: [String: [Date]] = [:]

    // MARK: - Init

    /// Creates a rate limiter.
    ///
    /// - Parameters:
    ///   - defaultConfig: Applied when no tool-specific config exists. Defaults to `.generic`.
    ///   - toolConfigs:   Per-tool overrides (e.g. `["web_search": .network]`).
    init(defaultConfig: Config = .generic, toolConfigs: [String: Config] = [:]) {
        self.defaultConfig = defaultConfig
        self.toolConfigs = toolConfigs
    }

    // MARK: - Public API

    /// Records a call attempt for `tool` and throws if the rate limit is exceeded.
    ///
    /// Uses a sliding window: only calls within the last `windowSeconds` are counted.
    /// - Parameter tool: The tool's name (matches ``AgentTool/name``).
    /// - Throws: ``RateLimitError/exceeded`` if the call count is at or above the limit.
    func checkAndRecord(tool: String) throws {
        let config = toolConfigs[tool] ?? defaultConfig
        let now = Date()
        let cutoff = now.addingTimeInterval(-TimeInterval(config.windowSeconds))

        // Prune expired timestamps.
        var times = callTimes[tool] ?? []
        times = times.filter { $0 > cutoff }

        if times.count >= config.maxCalls {
            callTimes[tool] = times  // Write pruned list back.
            Log.tools.warning(
                "Rate limit exceeded for '\(tool, privacy: .public)': \(times.count, privacy: .public)/\(config.maxCalls, privacy: .public) in \(config.windowSeconds, privacy: .public)s"
            )
            throw RateLimitError.exceeded(
                tool: tool,
                limit: config.maxCalls,
                windowSeconds: config.windowSeconds
            )
        }

        times.append(now)
        callTimes[tool] = times
        Log.tools.debug(
            "Rate limiter: '\(tool, privacy: .public)' call \(times.count, privacy: .public)/\(config.maxCalls, privacy: .public)"
        )
    }

    /// Clears all recorded call history. Useful for testing and session resets.
    func reset() {
        callTimes.removeAll()
        Log.tools.debug("Rate limiter: history cleared")
    }

    /// Returns the number of calls recorded in the current window for `tool`.
    /// Used for testing and observability.
    func callCount(for tool: String) -> Int {
        let config = toolConfigs[tool] ?? defaultConfig
        let cutoff = Date().addingTimeInterval(-TimeInterval(config.windowSeconds))
        return (callTimes[tool] ?? []).filter { $0 > cutoff }.count
    }
}
