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

/// A scored memory suitable for injection into LLM context.
struct MemoryResult: Sendable {
    let memory: Memory
    let relevance: Double
    let graphContext: String?

    init(memory: Memory, relevance: Double = 1.0, graphContext: String? = nil) {
        self.memory = memory
        self.relevance = relevance
        self.graphContext = graphContext
    }
}

/// Retrieves memories relevant to a query for injection into the agent loop context.
///
/// The product layer provides ``DecayAwareMemoryRetriever`` with embedding search
/// and knowledge-graph context. The open-core ships ``SimpleMemoryRetriever`` which
/// uses keyword matching against ``MemoryStore``.
protocol MemoryRetriever: Sendable {
    /// Retrieve memories relevant to the given query.
    ///
    /// - Parameters:
    ///   - query: The user's message text to match against.
    ///   - limit: Maximum number of results to return.
    ///   - minRelevance: Minimum relevance score in [0, 1] to include.
    ///   - includeVault: When `true`, always include vault memories regardless of relevance.
    ///   - includeGraphContext: When `true`, attach related knowledge graph context.
    /// - Returns: An array of scored ``MemoryResult`` values, sorted by relevance descending.
    func retrieve(
        query: String,
        limit: Int,
        minRelevance: Double,
        includeVault: Bool,
        includeGraphContext: Bool
    ) async throws -> [MemoryResult]
}
