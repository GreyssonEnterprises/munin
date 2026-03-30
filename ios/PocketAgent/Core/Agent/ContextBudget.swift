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

// MARK: - ContextBudget

/// Defines token budget allocation for context assembly.
///
/// A budget partitions the provider's context window into named segments
/// so that history trimming, summarization, and memory injection each have
/// guaranteed headroom.
///
/// ```
/// maxContextTokens
/// ├── responseReserve      — space for the model's reply
/// ├── memoryBudget         — injected long-term memory snippets
/// ├── summaryBudget        — conversation summary prefix
/// ├── graphContextBudget   — knowledge-graph entity context
/// ├── vaultBudget          — vault memory extracts
/// └── historyBudget        — recent message turns (computed)
/// ```
struct ContextBudget: Sendable {
    /// Total token budget for the provider's context window.
    let maxContextTokens: Int
    /// Tokens to reserve for the model's response.
    let responseReserve: Int
    /// Maximum tokens for injected long-term memory snippets.
    let memoryBudget: Int
    /// Maximum tokens for a conversation summary prefix.
    let summaryBudget: Int
    /// Minimum tokens that must remain available for recent message history.
    let minHistoryBudget: Int
    /// Number of most-recent user turns to protect from trimming unconditionally.
    let protectedTurnCount: Int
    /// Maximum tokens for knowledge-graph entity context.
    let graphContextBudget: Int
    /// Maximum tokens for vault memory extracts.
    let vaultBudget: Int

    // MARK: - Presets

    /// Default budget suitable for 128 K-context models (e.g. GPT-4o, Claude Sonnet).
    static let `default` = ContextBudget(
        maxContextTokens:  100_000,
        responseReserve:     4_096,
        memoryBudget:        2_000,
        summaryBudget:       2_000,
        minHistoryBudget:    4_000,
        protectedTurnCount:      3,
        graphContextBudget:    500,
        vaultBudget:           500
    )

    /// Compact budget for small-context models (4 K–8 K windows).
    static let compact = ContextBudget(
        maxContextTokens:   8_000,
        responseReserve:    1_024,
        memoryBudget:         500,
        summaryBudget:        500,
        minHistoryBudget:   1_000,
        protectedTurnCount:     2,
        graphContextBudget:   200,
        vaultBudget:          300
    )

    // MARK: - Derived

    /// Tokens available for recent message turns after all reserved segments are subtracted.
    ///
    /// Never falls below `minHistoryBudget` so the model always receives at least a
    /// few turns of context even on very small windows.
    var historyBudget: Int {
        max(
            minHistoryBudget,
            maxContextTokens
                - responseReserve
                - memoryBudget
                - summaryBudget
                - graphContextBudget
                - vaultBudget
        )
    }
}
