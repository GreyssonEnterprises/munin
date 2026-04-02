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

/// Formats retrieved ``MemoryResult`` values into a context string suitable
/// for prepending to the LLM system prompt.
struct MemoryFormatter: Sendable {

    /// Formats memories into a context block that fits within the given token budget.
    ///
    /// - Parameters:
    ///   - memories: Scored memories to include, already sorted by relevance.
    ///   - budget: Approximate token budget (~4 chars per token).
    /// - Returns: A formatted string, or empty if no memories qualify.
    func formatForContext(memories: [MemoryResult], budget: Int) -> String {
        guard !memories.isEmpty else { return "" }

        let charBudget = budget * 4
        var lines: [String] = []
        var totalChars = 0

        for result in memories {
            let line: String
            if result.memory.isVault {
                line = "[vault] \(result.memory.content)"
            } else {
                line = "- \(result.memory.content)"
            }

            if totalChars + line.count > charBudget { break }
            lines.append(line)
            totalChars += line.count
        }

        guard !lines.isEmpty else { return "" }
        return "## Relevant Memories\n\(lines.joined(separator: "\n"))"
    }
}
