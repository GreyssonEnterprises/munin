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

// MARK: - EntityEvolutionEntry

/// Tracks a single change to a knowledge entity over time.
struct EntityEvolutionEntry: Codable, FetchableRecord, PersistableRecord, Sendable {
    static let databaseTableName = "entity_evolution_log"

    /// Unique identifier (UUID string).
    var id: String
    /// The entity whose field changed.
    var entityId: String
    /// The name of the field (or logical concept) that changed.
    var fieldChanged: String
    /// The previous value of the field, serialised as a string.
    var oldValue: String?
    /// The new value of the field, serialised as a string.
    var newValue: String?
    /// Free-text rationale for the change.
    var reason: String?
    /// The memory record that triggered this change, if any.
    var sourceMemoryId: String?
    /// Creation timestamp as Unix epoch seconds.
    var createdAt: Int64

    /// Convenience initialiser with sensible defaults.
    init(
        id: String = UUID().uuidString,
        entityId: String,
        fieldChanged: String,
        oldValue: String? = nil,
        newValue: String? = nil,
        reason: String? = nil,
        sourceMemoryId: String? = nil,
        createdAt: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.id = id
        self.entityId = entityId
        self.fieldChanged = fieldChanged
        self.oldValue = oldValue
        self.newValue = newValue
        self.reason = reason
        self.sourceMemoryId = sourceMemoryId
        self.createdAt = createdAt
    }

    /// Creation date derived from the stored timestamp.
    var createdDate: Date { Date(timeIntervalSince1970: TimeInterval(createdAt)) }

    enum CodingKeys: String, CodingKey {
        case id
        case entityId       = "entity_id"
        case fieldChanged   = "field_changed"
        case oldValue       = "old_value"
        case newValue       = "new_value"
        case reason
        case sourceMemoryId = "source_memory_id"
        case createdAt      = "created_at"
    }
}
