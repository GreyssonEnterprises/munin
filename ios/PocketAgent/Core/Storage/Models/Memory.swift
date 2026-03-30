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

// MARK: - MemoryType

/// The type of fact stored in a memory record.
enum MemoryType: String, Codable, CaseIterable, Sendable {
    case personal
    case preference
    case relationship
    case event
    case procedure
    case commitment
    case technical
    case general
    case personality
}

// MARK: - Memory

/// A single extracted fact persisted across conversations.
struct Memory: Codable, FetchableRecord, PersistableRecord, Sendable {
    static let databaseTableName = "memories"

    /// Unique identifier (UUID string).
    var id: String
    /// The semantic category of this fact.
    var type: MemoryType
    /// The fact content as plain text.
    var content: String
    /// The conversation this memory was extracted from, if any.
    var sourceConversationId: String?
    /// The specific message this memory was extracted from, if any.
    var sourceMessageId: String?
    /// Creation timestamp as Unix epoch seconds.
    var createdAt: Int64
    /// Timestamp of the most recent access as Unix epoch seconds.
    var lastAccessed: Int64
    /// Number of times this memory has been retrieved.
    var accessCount: Int
    /// Base importance score in [0, 1]. Used as the decay seed.
    var importance: Double
    /// When `true`, this memory is exempt from decay and deletion.
    var isVault: Bool
    /// Optional embedding vector serialised as raw `Float32` bytes.
    var embeddingBlob: Data?
    /// Arbitrary JSON metadata.
    var metadata: String?

    /// Convenience initialiser with sensible defaults.
    init(
        id: String = UUID().uuidString,
        type: MemoryType = .general,
        content: String,
        sourceConversationId: String? = nil,
        sourceMessageId: String? = nil,
        createdAt: Int64 = Int64(Date().timeIntervalSince1970),
        lastAccessed: Int64 = Int64(Date().timeIntervalSince1970),
        accessCount: Int = 0,
        importance: Double = 0.5,
        isVault: Bool = false,
        embeddingBlob: Data? = nil,
        metadata: String? = nil
    ) {
        self.id = id
        self.type = type
        self.content = content
        self.sourceConversationId = sourceConversationId
        self.sourceMessageId = sourceMessageId
        self.createdAt = createdAt
        self.lastAccessed = lastAccessed
        self.accessCount = accessCount
        self.importance = importance
        self.isVault = isVault
        self.embeddingBlob = embeddingBlob
        self.metadata = metadata
    }

    /// Creation date derived from the stored timestamp.
    var createdDate: Date { Date(timeIntervalSince1970: TimeInterval(createdAt)) }
    /// Last-accessed date derived from the stored timestamp.
    var lastAccessedDate: Date { Date(timeIntervalSince1970: TimeInterval(lastAccessed)) }

    enum CodingKeys: String, CodingKey {
        case id
        case type
        case content
        case sourceConversationId = "source_conversation_id"
        case sourceMessageId      = "source_message_id"
        case createdAt            = "created_at"
        case lastAccessed         = "last_accessed"
        case accessCount          = "access_count"
        case importance
        case isVault              = "is_vault"
        case embeddingBlob        = "embedding_blob"
        case metadata
    }
}
