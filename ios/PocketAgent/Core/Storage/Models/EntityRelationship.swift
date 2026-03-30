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
import GRDB

// MARK: - RelationshipType

/// Types of relationships between knowledge entities.
enum RelationshipType: String, Codable, CaseIterable, Sendable {
    case worksAt     = "works_at"
    case knows
    case uses
    case manages
    case livesIn     = "lives_in"
    case partOf      = "part_of"
}

// MARK: - EntityRelationship

/// A directed edge between two knowledge entities.
struct EntityRelationship: Codable, FetchableRecord, PersistableRecord, Sendable {
    static let databaseTableName = "entity_relationships"

    /// Unique identifier (UUID string).
    var id: String
    /// The entity at the tail of this directed edge.
    var sourceEntityId: String
    /// The entity at the head of this directed edge.
    var targetEntityId: String
    /// The semantic type of this relationship.
    var relationshipType: RelationshipType
    /// Arbitrary JSON metadata describing relationship properties.
    var properties: String?
    /// The memory record that originated this relationship, if any.
    var sourceMemoryId: String?
    /// Creation timestamp as Unix epoch seconds.
    var createdAt: Int64

    /// Convenience initialiser with sensible defaults.
    init(
        id: String = UUID().uuidString,
        sourceEntityId: String,
        targetEntityId: String,
        relationshipType: RelationshipType,
        properties: String? = nil,
        sourceMemoryId: String? = nil,
        createdAt: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.id = id
        self.sourceEntityId = sourceEntityId
        self.targetEntityId = targetEntityId
        self.relationshipType = relationshipType
        self.properties = properties
        self.sourceMemoryId = sourceMemoryId
        self.createdAt = createdAt
    }

    /// Creation date derived from the stored timestamp.
    var createdDate: Date { Date(timeIntervalSince1970: TimeInterval(createdAt)) }

    enum CodingKeys: String, CodingKey {
        case id
        case sourceEntityId     = "source_entity_id"
        case targetEntityId     = "target_entity_id"
        case relationshipType   = "relationship_type"
        case properties
        case sourceMemoryId     = "source_memory_id"
        case createdAt          = "created_at"
    }
}
