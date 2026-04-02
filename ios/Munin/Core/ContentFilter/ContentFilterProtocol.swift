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

// MARK: - FilterResult

/// The outcome of running text through a content filter.
enum FilterResult: Sendable, Equatable {

    /// Text passes without modification.
    case pass

    /// Text is potentially problematic but is allowed through with a notice.
    /// The associated value describes why the text was flagged.
    case flagged(reason: String)

    /// Text is blocked and must not be shown to the user.
    /// The associated value describes the reason for blocking.
    case blocked(reason: String)

    // MARK: - Equatable helpers

    static func == (lhs: FilterResult, rhs: FilterResult) -> Bool {
        switch (lhs, rhs) {
        case (.pass, .pass): return true
        case (.flagged(let l), .flagged(let r)): return l == r
        case (.blocked(let l), .blocked(let r)): return l == r
        default: return false
        }
    }
}

// MARK: - ContentFilter Protocol

/// A component that evaluates LLM-generated text and produces a ``FilterResult``.
///
/// Filters are composable: ``ContentFilterService`` chains multiple filters and
/// combines their results into a single authoritative outcome.
protocol ContentFilter: Sendable {

    /// Evaluates the given text and returns a filtering decision.
    ///
    /// - Parameter text: The full text produced by the LLM for evaluation.
    /// - Returns: A ``FilterResult`` indicating pass, flag, or block.
    func filter(_ text: String) async -> FilterResult
}
