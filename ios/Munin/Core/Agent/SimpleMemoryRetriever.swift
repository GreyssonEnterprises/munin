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

/// A keyword-based memory retriever for the open-core build.
///
/// Splits the query into keywords and uses ``MemoryStore/fetchNonVaultByKeywords(_:)``
/// to find matching memories. No embedding search, no decay scoring, no graph context.
/// The product layer can replace this with ``DecayAwareMemoryRetriever`` for richer retrieval.
final class SimpleMemoryRetriever: MemoryRetriever, Sendable {

    private let memoryStore: MemoryStore

    init(memoryStore: MemoryStore) {
        self.memoryStore = memoryStore
    }

    func retrieve(
        query: String,
        limit: Int,
        minRelevance: Double,
        includeVault: Bool,
        includeGraphContext: Bool
    ) async throws -> [MemoryResult] {
        var results: [MemoryResult] = []

        // Keyword-based retrieval from non-vault memories.
        let keywords = Self.extractKeywords(from: query)
        if !keywords.isEmpty {
            let memories = try await memoryStore.fetchNonVaultByKeywords(keywords)
            let scored = memories.prefix(limit).map { memory in
                MemoryResult(memory: memory, relevance: memory.importance)
            }
            results.append(contentsOf: scored)
        }

        // Include vault memories when requested.
        if includeVault {
            let vaultMemories = try await memoryStore.fetchVaultMemories()
            let vaultResults = vaultMemories.map { memory in
                MemoryResult(memory: memory, relevance: 1.0)
            }
            results.append(contentsOf: vaultResults)
        }

        // Sort by relevance descending, deduplicate, and cap at limit.
        var seen = Set<String>()
        results = results
            .sorted { $0.relevance > $1.relevance }
            .filter { seen.insert($0.memory.id).inserted }
            .prefix(limit)
            .filter { $0.relevance >= minRelevance }

        Log.agent.debug("SimpleMemoryRetriever: \(results.count) memories for \(keywords.count) keywords")
        return Array(results)
    }

    /// Splits a query string into lowercase keywords, filtering out short/common words.
    private static func extractKeywords(from query: String) -> [String] {
        let stopWords: Set<String> = [
            "a", "an", "the", "is", "are", "was", "were", "be", "been",
            "do", "does", "did", "have", "has", "had", "will", "would",
            "can", "could", "shall", "should", "may", "might", "must",
            "i", "me", "my", "you", "your", "he", "she", "it", "we",
            "they", "this", "that", "what", "which", "who", "how",
            "to", "of", "in", "for", "on", "with", "at", "by", "from",
            "and", "or", "not", "no", "but", "if", "so", "just", "about",
        ]
        return query
            .lowercased()
            .components(separatedBy: .alphanumerics.inverted)
            .filter { $0.count >= 3 && !stopWords.contains($0) }
    }
}
