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
import os

// MARK: - SummaryStore

/// Provides async CRUD access to the `conversation_summaries` table.
struct SummaryStore: Sendable {

    private let dbQueue: DatabaseQueue

    /// Creates a store backed by the given database queue.
    init(dbQueue: DatabaseQueue) {
        self.dbQueue = dbQueue
    }

    // MARK: - Read

    /// Fetches the most recent summary for a conversation, or `nil` if none exists.
    func fetchLatest(conversationId: String) async throws -> ConversationSummary? {
        Log.storage.debug("SummaryStore.fetchLatest: \(conversationId, privacy: .public)")
        do {
            return try await dbQueue.read { db in
                try ConversationSummary
                    .filter(Column("conversation_id") == conversationId)
                    .order(Column("created_at").desc)
                    .fetchOne(db)
            }
        } catch {
            Log.storage.error("SummaryStore.fetchLatest failed: \(error)")
            throw error
        }
    }

    /// Fetches all summaries for a conversation, newest first.
    func fetchAll(conversationId: String) async throws -> [ConversationSummary] {
        Log.storage.debug("SummaryStore.fetchAll: \(conversationId, privacy: .public)")
        do {
            return try await dbQueue.read { db in
                try ConversationSummary
                    .filter(Column("conversation_id") == conversationId)
                    .order(Column("created_at").desc)
                    .fetchAll(db)
            }
        } catch {
            Log.storage.error("SummaryStore.fetchAll failed: \(error)")
            throw error
        }
    }

    // MARK: - Write

    /// Persists a new summary record.
    func create(_ summary: ConversationSummary) async throws {
        Log.storage.debug("SummaryStore.create: \(summary.id, privacy: .public)")
        do {
            try await dbQueue.write { db in
                try summary.insert(db)
            }
        } catch {
            Log.storage.error("SummaryStore.create failed: \(error)")
            throw error
        }
    }

    // MARK: - Delete

    /// Deletes every summary across all conversations.
    func deleteAll() async throws {
        Log.storage.debug("SummaryStore.deleteAll")
        do {
            try await dbQueue.write { db in
                _ = try ConversationSummary.deleteAll(db)
            }
        } catch {
            Log.storage.error("SummaryStore.deleteAll failed: \(error)")
            throw error
        }
    }

    /// Deletes all summaries for a conversation.
    func deleteAll(conversationId: String) async throws {
        Log.storage.debug("SummaryStore.deleteAll: \(conversationId, privacy: .public)")
        do {
            try await dbQueue.write { db in
                _ = try ConversationSummary
                    .filter(Column("conversation_id") == conversationId)
                    .deleteAll(db)
            }
        } catch {
            Log.storage.error("SummaryStore.deleteAll failed: \(error)")
            throw error
        }
    }
}
