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

// MARK: - CrystalizedTopic

/// A synthesized knowledge artefact representing a crystallized topic extracted
/// from the agent's memory graph. Stored as a flat JSON file on disk (or in a
/// cloud provider) rather than in the SQLite database.
struct CrystalizedTopic: Codable, Sendable, Identifiable {

    /// Unique identifier (UUID string).
    var id: String

    /// Human-readable title summarising the topic.
    var title: String

    /// Full synthesized content for this topic.
    var content: String

    /// Monotonically increasing version counter. Incremented on each update.
    var version: Int

    /// Unix epoch seconds of the most recent synthesis.
    var lastSynthesized: Int64

    /// IDs of `Memory` records that contributed to this topic.
    var relatedMemoryIds: [String]

    /// IDs of `KnowledgeEntity` records related to this topic.
    var relatedEntityIds: [String]

    /// Arbitrary key/value metadata (model name, synthesis strategy, etc.).
    var metadata: [String: String]?

    // MARK: - Init

    /// Convenience initialiser with sensible defaults.
    init(
        id: String = UUID().uuidString,
        title: String,
        content: String,
        version: Int = 1,
        lastSynthesized: Int64 = Int64(Date().timeIntervalSince1970),
        relatedMemoryIds: [String] = [],
        relatedEntityIds: [String] = [],
        metadata: [String: String]? = nil
    ) {
        self.id = id
        self.title = title
        self.content = content
        self.version = version
        self.lastSynthesized = lastSynthesized
        self.relatedMemoryIds = relatedMemoryIds
        self.relatedEntityIds = relatedEntityIds
        self.metadata = metadata
    }

    // MARK: - Derived

    /// Date of last synthesis derived from the stored timestamp.
    var lastSynthesizedDate: Date {
        Date(timeIntervalSince1970: TimeInterval(lastSynthesized))
    }

    enum CodingKeys: String, CodingKey {
        case id
        case title
        case content
        case version
        case lastSynthesized    = "last_synthesized"
        case relatedMemoryIds   = "related_memory_ids"
        case relatedEntityIds   = "related_entity_ids"
        case metadata
    }
}
