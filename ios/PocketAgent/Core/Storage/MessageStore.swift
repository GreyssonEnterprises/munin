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

/// Provides async CRUD access to the `messages` table.
struct MessageStore: Sendable {

    private let dbQueue: DatabaseQueue

    /// Creates a store backed by the given database queue.
    init(dbQueue: DatabaseQueue) {
        self.dbQueue = dbQueue
    }

    // MARK: - Read

    /// Returns all messages for the given conversation, ordered by `created_at` ascending.
    func fetchByConversation(_ conversationId: String) async throws -> [Message] {
        Log.storage.debug("MessageStore.fetchByConversation: \(conversationId, privacy: .public)")
        do {
            return try await dbQueue.read { db in
                try Message
                    .filter(Column("conversation_id") == conversationId)
                    .order(Column("created_at").asc)
                    .fetchAll(db)
            }
        } catch {
            Log.storage.error("MessageStore.fetchByConversation failed: \(error)")
            throw error
        }
    }

    /// Returns messages for the given conversation with pagination support.
    ///
    /// - Parameters:
    ///   - conversationId: The conversation to fetch messages from.
    ///   - limit: Maximum number of messages to return.
    ///   - offset: Number of messages to skip (for pagination).
    func fetchByConversation(_ conversationId: String, limit: Int, offset: Int) async throws -> [Message] {
        Log.storage.debug("MessageStore.fetchByConversation(paginated): \(conversationId, privacy: .public) limit=\(limit, privacy: .public) offset=\(offset, privacy: .public)")
        do {
            return try await dbQueue.read { db in
                try Message
                    .filter(Column("conversation_id") == conversationId)
                    .order(Column("created_at").asc)
                    .limit(limit, offset: offset)
                    .fetchAll(db)
            }
        } catch {
            Log.storage.error("MessageStore.fetchByConversation(paginated) failed: \(error)")
            throw error
        }
    }

    /// Returns the message with the given ID, or `nil` if not found.
    func fetchById(_ id: String) async throws -> Message? {
        Log.storage.debug("MessageStore.fetchById: \(id, privacy: .public)")
        do {
            return try await dbQueue.read { db in
                try Message.fetchOne(db, key: id)
            }
        } catch {
            Log.storage.error("MessageStore.fetchById failed: \(error)")
            throw error
        }
    }

    /// Returns all messages across all conversations, ordered by `created_at` ascending.
    ///
    /// Used by ``DataExporter`` to gather a full snapshot. Prefer
    /// ``fetchByConversation(_:)`` for per-conversation access.
    func fetchAll() async throws -> [Message] {
        Log.storage.debug("MessageStore.fetchAll")
        do {
            return try await dbQueue.read { db in
                try Message.order(Column("created_at").asc).fetchAll(db)
            }
        } catch {
            Log.storage.error("MessageStore.fetchAll failed: \(error)")
            throw error
        }
    }

    /// Returns the total number of messages for the given conversation.
    func messageCount(forConversation conversationId: String) async throws -> Int {
        Log.storage.debug("MessageStore.messageCount: \(conversationId, privacy: .public)")
        do {
            return try await dbQueue.read { db in
                try Message
                    .filter(Column("conversation_id") == conversationId)
                    .fetchCount(db)
            }
        } catch {
            Log.storage.error("MessageStore.messageCount failed: \(error)")
            throw error
        }
    }

    /// Returns the most recent messages for a conversation, ordered ascending by `created_at`.
    ///
    /// Fetches the newest `limit` messages by using a descending sub-query, then reverses
    /// the result so the caller receives messages in chronological order.
    ///
    /// - Parameters:
    ///   - conversationId: The conversation to fetch from.
    ///   - limit: Maximum number of messages to return.
    ///   - beforeTimestamp: If provided, only returns messages with `created_at` strictly less
    ///     than this Unix epoch value (for cursor-based paging).
    func fetchRecentMessages(
        _ conversationId: String,
        limit: Int,
        beforeTimestamp: Int64? = nil
    ) async throws -> [Message] {
        Log.storage.debug("MessageStore.fetchRecentMessages: \(conversationId, privacy: .public) limit=\(limit, privacy: .public)")
        do {
            return try await dbQueue.read { db in
                var request = Message
                    .filter(Column("conversation_id") == conversationId)

                if let beforeTimestamp {
                    request = request.filter(Column("created_at") < beforeTimestamp)
                }

                let descending = try request
                    .order(Column("created_at").desc)
                    .limit(limit)
                    .fetchAll(db)

                return descending.reversed()
            }
        } catch {
            Log.storage.error("MessageStore.fetchRecentMessages failed: \(error)")
            throw error
        }
    }

    // MARK: - Write

    /// Inserts a new message into the database.
    func create(_ message: Message) async throws {
        Log.storage.debug("MessageStore.create: role=\(message.role.rawValue, privacy: .public), conversation=\(message.conversationId, privacy: .public)")
        do {
            try await dbQueue.write { db in
                try message.insert(db)
            }
        } catch {
            Log.storage.error("MessageStore.create failed: \(error)")
            throw error
        }
    }

    /// Deletes the message with the given ID.
    /// - Returns: `true` if a row was deleted, `false` if the ID was not found.
    @discardableResult
    func delete(_ id: String) async throws -> Bool {
        Log.storage.debug("MessageStore.delete: \(id, privacy: .public)")
        do {
            return try await dbQueue.write { db in
                try Message
                    .filter(Column("id") == id)
                    .deleteAll(db) > 0
            }
        } catch {
            Log.storage.error("MessageStore.delete failed: \(error)")
            throw error
        }
    }

    /// Deletes all messages for the given conversation.
    /// - Returns: The number of rows deleted.
    @discardableResult
    func deleteAll(conversationId: String) async throws -> Int {
        Log.storage.debug("MessageStore.deleteAll: conversation=\(conversationId, privacy: .public)")
        do {
            return try await dbQueue.write { db in
                try Message
                    .filter(Column("conversation_id") == conversationId)
                    .deleteAll(db)
            }
        } catch {
            Log.storage.error("MessageStore.deleteAll failed: \(error)")
            throw error
        }
    }
}
