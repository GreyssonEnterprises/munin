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

// MARK: - ReportCategory

/// The category a user assigns when reporting an AI-generated message.
enum ReportCategory: String, Codable, CaseIterable, Sendable {

    /// Offensive or inappropriate language or content.
    case offensive

    /// Factually incorrect or misleading information.
    case inaccurate

    /// Content that could lead to harm.
    case harmful

    /// Content that reveals or mishandles private information.
    case privacyConcern = "privacy_concern"

    /// Any other concern not covered above.
    case other

    /// Human-readable display name shown in the report form.
    var displayName: String {
        switch self {
        case .offensive:     return "Offensive"
        case .inaccurate:    return "Inaccurate"
        case .harmful:       return "Harmful"
        case .privacyConcern: return "Privacy concern"
        case .other:         return "Other"
        }
    }

    /// SF Symbol icon for the category.
    var systemImage: String {
        switch self {
        case .offensive:     return "exclamationmark.bubble"
        case .inaccurate:    return "questionmark.circle"
        case .harmful:       return "exclamationmark.triangle"
        case .privacyConcern: return "eye.slash"
        case .other:         return "ellipsis.circle"
        }
    }
}

// MARK: - ContentReport

/// A user-submitted report about a problematic AI-generated message.
///
/// Reports are stored locally in a dedicated SQLite database managed by
/// ``ContentReportStore``. No data is transmitted to any server.
struct ContentReport: Codable, FetchableRecord, PersistableRecord, Sendable {

    static let databaseTableName = "content_reports"

    /// Unique identifier (UUID string).
    var id: String

    /// The ID of the message being reported.
    var messageId: String

    /// The ID of the conversation containing the message.
    var conversationId: String

    /// The user-selected report category.
    var category: ReportCategory

    /// Optional free-text elaboration, especially used with `.other`.
    var notes: String?

    /// Creation timestamp as Unix epoch seconds.
    var createdAt: Int64

    /// Convenience initialiser with sensible defaults.
    init(
        id: String = UUID().uuidString,
        messageId: String,
        conversationId: String,
        category: ReportCategory,
        notes: String? = nil,
        createdAt: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.id = id
        self.messageId = messageId
        self.conversationId = conversationId
        self.category = category
        self.notes = notes
        self.createdAt = createdAt
    }

    /// Creation date derived from the stored epoch timestamp.
    var createdDate: Date { Date(timeIntervalSince1970: TimeInterval(createdAt)) }

    enum CodingKeys: String, CodingKey {
        case id
        case messageId      = "message_id"
        case conversationId = "conversation_id"
        case category
        case notes
        case createdAt      = "created_at"
    }
}
