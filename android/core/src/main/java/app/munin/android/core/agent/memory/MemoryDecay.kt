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

package app.munin.android.core.agent.memory

import app.munin.android.core.storage.entity.MemoryEntity
import kotlin.math.ln
import kotlin.math.pow

/// Applies decay to memory importance based on time since last access.
/// Mirrors iOS Memory+Decay extension.
class MemoryDecay(
    private val config: DecayConfig = DecayConfig(),
) {
    private val decayRate = ln(2.0) / (config.halfLifeDays * 24 * 60 * 60 * 1000)

    /// Calculate decayed importance for a memory at the current time.
    fun decayedImportance(memory: MemoryEntity, now: Long = System.currentTimeMillis()): Double {
        if (memory.isVault) return memory.importance // Vault memories don't decay

        val elapsed = (now - memory.lastAccessed).coerceAtLeast(0)
        val decayFactor = Math.E.pow(-decayRate * elapsed)
        return (memory.importance * decayFactor).coerceAtLeast(config.minimumImportance)
    }

    /// Calculate boosted importance after an access.
    fun boostedImportance(currentImportance: Double): Double {
        return (currentImportance * config.accessBoost).coerceAtMost(config.maxImportance)
    }

    /// Check if a memory has decayed below the prune threshold.
    fun shouldPrune(memory: MemoryEntity, now: Long = System.currentTimeMillis()): Boolean {
        if (memory.isVault) return false
        return decayedImportance(memory, now) <= config.minimumImportance
    }
}
