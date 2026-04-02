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

// MARK: - ConversationSummary

/// A cached summary of older messages in a conversation.
///
/// Summaries are produced by ``ConversationSummarizer`` and stored via
/// ``SummaryStore``. Each summary covers a contiguous range of messages
/// identified by `startMessageId` … `endMessageId` and records the
/// compression ratio for observability.
struct ConversationSummary: Codable, FetchableRecord, PersistableRecord, Sendable {
    static let databaseTableName = "conversation_summaries"

    var id: String
    var conversationId: String
    /// The LLM-generated summary text.
    var content: String
    /// ID of the first message covered by this summary.
    var startMessageId: String
    /// ID of the last message covered by this summary.
    var endMessageId: String
    /// Number of messages collapsed into this summary.
    var messageCount: Int
    /// Estimated token cost of the original messages.
    var originalTokens: Int
    /// Estimated token cost of the summary itself.
    var summaryTokens: Int
    /// Creation timestamp as Unix epoch seconds.
    var createdAt: Int64

    init(
        id: String = UUID().uuidString,
        conversationId: String,
        content: String,
        startMessageId: String,
        endMessageId: String,
        messageCount: Int,
        originalTokens: Int,
        summaryTokens: Int,
        createdAt: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.id = id
        self.conversationId = conversationId
        self.content = content
        self.startMessageId = startMessageId
        self.endMessageId = endMessageId
        self.messageCount = messageCount
        self.originalTokens = originalTokens
        self.summaryTokens = summaryTokens
        self.createdAt = createdAt
    }

    enum CodingKeys: String, CodingKey {
        case id
        case conversationId  = "conversation_id"
        case content
        case startMessageId  = "start_message_id"
        case endMessageId    = "end_message_id"
        case messageCount    = "message_count"
        case originalTokens  = "original_tokens"
        case summaryTokens   = "summary_tokens"
        case createdAt       = "created_at"
    }
}
