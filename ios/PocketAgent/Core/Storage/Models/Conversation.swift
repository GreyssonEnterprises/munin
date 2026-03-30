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

// MARK: - Conversation

/// A conversation between the user and an AI agent.
struct Conversation: Codable, FetchableRecord, PersistableRecord, Sendable {
    /// Maps to the "conversations" table (GRDB defaults to the lowercased type name).
    static let databaseTableName = "conversations"
    /// Unique identifier (UUID string).
    var id: String
    /// Display title, often derived from the first message.
    var title: String?
    /// Creation timestamp as Unix epoch seconds.
    var createdAt: Int64
    /// Last-modified timestamp as Unix epoch seconds.
    var updatedAt: Int64
    /// The LLM model identifier used in this conversation.
    var modelId: String?
    /// The provider identifier (e.g. "openai", "anthropic").
    var providerId: String?
    /// Arbitrary JSON metadata.
    var metadata: String?

    /// Convenience initialiser with sensible defaults.
    init(
        id: String = UUID().uuidString,
        title: String? = nil,
        createdAt: Int64 = Int64(Date().timeIntervalSince1970),
        updatedAt: Int64 = Int64(Date().timeIntervalSince1970),
        modelId: String? = nil,
        providerId: String? = nil,
        metadata: String? = nil
    ) {
        self.id = id
        self.title = title
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.modelId = modelId
        self.providerId = providerId
        self.metadata = metadata
    }

    /// Creation date derived from the stored timestamp.
    var createdDate: Date { Date(timeIntervalSince1970: TimeInterval(createdAt)) }
    /// Last-modified date derived from the stored timestamp.
    var updatedDate: Date { Date(timeIntervalSince1970: TimeInterval(updatedAt)) }

    enum CodingKeys: String, CodingKey {
        case id
        case title
        case createdAt  = "created_at"
        case updatedAt  = "updated_at"
        case modelId    = "model_id"
        case providerId = "provider_id"
        case metadata
    }
}
