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

// MARK: - CachedToolResult

/// A cached result from a tool execution, valid for a finite window.
struct CachedToolResult: Sendable {
    var toolName: String
    var arguments: String
    var result: String
    var cachedAt: Date

    /// Returns `true` when the cache entry is within its TTL window.
    func isValid(ttl: TimeInterval) -> Bool {
        Date().timeIntervalSince(cachedAt) < ttl
    }
}

// MARK: - ToolResultCache

/// Caches tool execution results so that read-only tools can still respond
/// with the last known value when the device is offline.
///
/// Only **safe, idempotent tools** should be cached — tools that fetch
/// data without mutating state (e.g. web_search, location, calendar reads).
/// Write-intent tools (reminders creation, etc.) must not be cached.
///
/// Wired into `AppState` as an optional property. Used by `AgentLoop` when
/// `NetworkMonitor.isConnected` is `false`.
actor ToolResultCache {

    // MARK: - State

    private var cache: [String: CachedToolResult] = [:]

    // MARK: - Configuration

    /// Default time-to-live for cached results (5 minutes).
    static let defaultTTL: TimeInterval = 300

    /// Maximum number of entries kept simultaneously.
    static let maxEntries: Int = 50

    /// Tool names eligible for caching (read-only, idempotent).
    static let cacheableTools: Set<String> = [
        "web_search", "location", "calendar", "contacts"
    ]

    // MARK: - Public API

    /// Stores a tool result in the cache.
    func store(toolName: String, arguments: String, result: String) {
        let key = cacheKey(toolName: toolName, arguments: arguments)
        cache[key] = CachedToolResult(
            toolName: toolName,
            arguments: arguments,
            result: result,
            cachedAt: Date()
        )
        evictIfNeeded()
        Log.network.debug("ToolResultCache: stored \(toolName, privacy: .public) (\(self.cache.count, privacy: .public) entries)")
    }

    /// Returns a valid cached result for the given tool + arguments, or `nil`.
    func result(for toolName: String, arguments: String, ttl: TimeInterval = defaultTTL) -> String? {
        let key = cacheKey(toolName: toolName, arguments: arguments)
        guard let entry = cache[key], entry.isValid(ttl: ttl) else {
            return nil
        }
        return entry.result
    }

    /// Returns `true` when the tool is eligible for caching.
    nonisolated func isCacheable(_ toolName: String) -> Bool {
        ToolResultCache.cacheableTools.contains(toolName)
    }

    /// Removes all cached entries.
    func clear() {
        cache.removeAll()
        Log.network.debug("ToolResultCache: cleared")
    }

    /// Removes stale entries beyond the given TTL.
    func evictExpired(ttl: TimeInterval = defaultTTL) {
        let before = cache.count
        cache = cache.filter { $0.value.isValid(ttl: ttl) }
        let removed = before - cache.count
        if removed > 0 {
            Log.network.debug("ToolResultCache: evicted \(removed, privacy: .public) expired entries")
        }
    }

    // MARK: - Internal

    private func cacheKey(toolName: String, arguments: String) -> String {
        "\(toolName)|\(arguments)"
    }

    private func evictIfNeeded() {
        guard cache.count > ToolResultCache.maxEntries else { return }
        // Remove the oldest entry.
        if let oldest = cache.min(by: { $0.value.cachedAt < $1.value.cachedAt }) {
            cache.removeValue(forKey: oldest.key)
        }
    }
}
