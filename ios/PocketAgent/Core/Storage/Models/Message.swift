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

// MARK: - Message

/// A single message within a conversation.
struct Message: Codable, FetchableRecord, PersistableRecord, Sendable {
    static let databaseTableName = "messages"
    /// Message role values.
    enum Role: String, Codable, Sendable {
        case user, assistant, system, tool
    }

    var id: String
    var conversationId: String
    /// The speaker role for this message.
    var role: Role
    /// Plain text content (may be nil for pure tool-call messages).
    var content: String?
    /// JSON-encoded array of tool calls requested by the assistant.
    var toolCalls: String?
    /// For tool-result messages, the ID of the call being answered.
    var toolCallId: String?
    /// Creation timestamp as Unix epoch seconds.
    var createdAt: Int64
    /// Input token count (estimated or reported by provider).
    var tokensIn: Int?
    /// Output token count.
    var tokensOut: Int?
    /// The model that generated this message (may differ from conversation default).
    var modelId: String?

    init(
        id: String = UUID().uuidString,
        conversationId: String,
        role: Role,
        content: String? = nil,
        toolCalls: String? = nil,
        toolCallId: String? = nil,
        createdAt: Int64 = Int64(Date().timeIntervalSince1970),
        tokensIn: Int? = nil,
        tokensOut: Int? = nil,
        modelId: String? = nil
    ) {
        self.id = id
        self.conversationId = conversationId
        self.role = role
        self.content = content
        self.toolCalls = toolCalls
        self.toolCallId = toolCallId
        self.createdAt = createdAt
        self.tokensIn = tokensIn
        self.tokensOut = tokensOut
        self.modelId = modelId
    }

    var createdDate: Date { Date(timeIntervalSince1970: TimeInterval(createdAt)) }

    enum CodingKeys: String, CodingKey {
        case id
        case conversationId = "conversation_id"
        case role
        case content
        case toolCalls      = "tool_calls"
        case toolCallId     = "tool_call_id"
        case createdAt      = "created_at"
        case tokensIn       = "tokens_in"
        case tokensOut      = "tokens_out"
        case modelId        = "model_id"
    }
}

// MARK: - DatabaseValueConvertible

extension Message.Role: DatabaseValueConvertible {
    var databaseValue: DatabaseValue { rawValue.databaseValue }
    static func fromDatabaseValue(_ dbValue: DatabaseValue) -> Self? {
        guard let string = String.fromDatabaseValue(dbValue) else { return nil }
        return Self(rawValue: string)
    }
}
