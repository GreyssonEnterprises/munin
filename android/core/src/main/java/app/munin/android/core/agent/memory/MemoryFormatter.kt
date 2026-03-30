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
import app.munin.android.core.storage.entity.MemoryType

/// Formats memories for injection into the LLM system prompt.
/// Mirrors iOS MemoryFormatter.
class MemoryFormatter {

    /// Format a list of memories into a string for the system prompt.
    fun format(memories: List<MemoryEntity>): String {
        if (memories.isEmpty()) return ""

        val grouped = memories.groupBy { MemoryType.fromValue(it.type) }
        val sections = mutableListOf<String>()

        sections.add("## What you know about the user:")
        for ((type, mems) in grouped) {
            sections.add("### ${type.displayName}")
            for (mem in mems) {
                sections.add("- ${mem.content}")
            }
        }

        return sections.joinToString("\n")
    }

    /// Estimate token count for formatted memories.
    fun estimateTokens(memories: List<MemoryEntity>): Int {
        val formatted = format(memories)
        return (formatted.length / 4).coerceAtLeast(1)
    }

    private val MemoryType.displayName: String
        get() = when (this) {
            MemoryType.PERSONAL -> "Personal Information"
            MemoryType.PREFERENCE -> "Preferences"
            MemoryType.RELATIONSHIP -> "Relationships"
            MemoryType.EVENT -> "Events"
            MemoryType.PROCEDURE -> "Procedures"
            MemoryType.COMMITMENT -> "Commitments"
            MemoryType.TECHNICAL -> "Technical Knowledge"
            MemoryType.GENERAL -> "General Knowledge"
            MemoryType.PERSONALITY -> "Personality"
        }
}
