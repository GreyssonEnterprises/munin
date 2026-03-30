/*
 * Copyright 2026 Munin Contributors
 * SPDX-License-Identifier: Apache-2.0
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 */

package app.munin.android.core.tools

import java.util.concurrent.ConcurrentHashMap

/// Per-tool rate limiter. Tracks call timestamps and enforces limits.
class RateLimiter(
    private val maxCalls: Int = 10,
    private val windowMs: Long = 60_000L,
) {
    private val callTimestamps = ConcurrentHashMap<String, MutableList<Long>>()

    /// Check if a tool call is allowed. Returns true if within rate limit.
    fun tryAcquire(toolName: String): Boolean {
        val now = System.currentTimeMillis()
        val timestamps = callTimestamps.getOrPut(toolName) { mutableListOf() }

        synchronized(timestamps) {
            timestamps.removeAll { now - it > windowMs }
            if (timestamps.size >= maxCalls) return false
            timestamps.add(now)
        }
        return true
    }

    /// Get remaining calls for a tool in the current window.
    fun remainingCalls(toolName: String): Int {
        val now = System.currentTimeMillis()
        val timestamps = callTimestamps[toolName] ?: return maxCalls
        synchronized(timestamps) {
            timestamps.removeAll { now - it > windowMs }
            return (maxCalls - timestamps.size).coerceAtLeast(0)
        }
    }

    /// Reset rate limit state for a tool.
    fun reset(toolName: String) {
        callTimestamps.remove(toolName)
    }

    /// Reset all rate limits.
    fun resetAll() {
        callTimestamps.clear()
    }
}
