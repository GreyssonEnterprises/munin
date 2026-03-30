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

// MARK: - EntityType

/// The type of entity tracked in the knowledge graph.
enum EntityType: String, Codable, CaseIterable, Sendable {
    case person
    case project
    case system
    case concept
    case place
}

// MARK: - KnowledgeEntity

/// An entity node in the knowledge graph.
struct KnowledgeEntity: Codable, FetchableRecord, PersistableRecord, Sendable {
    static let databaseTableName = "knowledge_entities"

    /// Unique identifier (UUID string).
    var id: String
    /// Human-readable name for the entity.
    var name: String
    /// The semantic category of this entity.
    var entityType: EntityType
    /// Arbitrary JSON metadata describing entity properties.
    var properties: String?
    /// Creation timestamp as Unix epoch seconds.
    var createdAt: Int64
    /// Last-modified timestamp as Unix epoch seconds.
    var updatedAt: Int64

    /// Convenience initialiser with sensible defaults.
    init(
        id: String = UUID().uuidString,
        name: String,
        entityType: EntityType,
        properties: String? = nil,
        createdAt: Int64 = Int64(Date().timeIntervalSince1970),
        updatedAt: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.id = id
        self.name = name
        self.entityType = entityType
        self.properties = properties
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    /// Creation date derived from the stored timestamp.
    var createdDate: Date { Date(timeIntervalSince1970: TimeInterval(createdAt)) }
    /// Last-updated date derived from the stored timestamp.
    var updatedDate: Date { Date(timeIntervalSince1970: TimeInterval(updatedAt)) }

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case entityType  = "entity_type"
        case properties
        case createdAt   = "created_at"
        case updatedAt   = "updated_at"
    }
}
