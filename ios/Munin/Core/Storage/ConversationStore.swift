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

/// Provides async CRUD access to the `conversations` table.
struct ConversationStore: Sendable {

    private let dbQueue: DatabaseQueue

    /// Creates a store backed by the given database queue.
    init(dbQueue: DatabaseQueue) {
        self.dbQueue = dbQueue
    }

    // MARK: - Read

    /// Returns all conversations sorted by `updated_at` descending.
    func fetchAll() async throws -> [Conversation] {
        Log.storage.debug("ConversationStore.fetchAll")
        do {
            return try await dbQueue.read { db in
                try Conversation
                    .order(Column("updated_at").desc)
                    .fetchAll(db)
            }
        } catch {
            Log.storage.error("ConversationStore.fetchAll failed: \(error)")
            throw error
        }
    }

    /// Returns the conversation with the given ID, or `nil` if not found.
    func fetchById(_ id: String) async throws -> Conversation? {
        Log.storage.debug("ConversationStore.fetchById: \(id, privacy: .public)")
        do {
            return try await dbQueue.read { db in
                try Conversation.fetchOne(db, key: id)
            }
        } catch {
            Log.storage.error("ConversationStore.fetchById failed: \(error)")
            throw error
        }
    }

    // MARK: - Write

    /// Inserts a new conversation. Throws if a conversation with the same ID already exists.
    func create(_ conversation: Conversation) async throws {
        Log.storage.debug("ConversationStore.create: \(conversation.id, privacy: .public)")
        do {
            try await dbQueue.write { db in
                try conversation.insert(db)
            }
        } catch {
            Log.storage.error("ConversationStore.create failed: \(error)")
            throw error
        }
    }

    /// Updates an existing conversation, refreshing `updated_at` to now.
    func update(_ conversation: Conversation) async throws {
        // Build an immutable copy before crossing the actor boundary.
        // Swift 6 @Sendable closures cannot capture `var` bindings.
        var mutable = conversation
        mutable.updatedAt = Int64(Date().timeIntervalSince1970)
        let updated = mutable
        Log.storage.debug("ConversationStore.update: \(updated.id, privacy: .public)")
        do {
            try await dbQueue.write { db in
                try updated.update(db)
            }
        } catch {
            Log.storage.error("ConversationStore.update failed: \(error)")
            throw error
        }
    }

    /// Deletes all conversations. Messages and summaries are removed via CASCADE.
    ///
    /// - Returns: The number of rows deleted.
    @discardableResult
    func deleteAll() async throws -> Int {
        Log.storage.debug("ConversationStore.deleteAll")
        do {
            return try await dbQueue.write { db in
                try Conversation.deleteAll(db)
            }
        } catch {
            Log.storage.error("ConversationStore.deleteAll failed: \(error)")
            throw error
        }
    }

    /// Deletes the conversation with the given ID. Messages are removed via CASCADE.
    /// - Returns: `true` if a row was deleted, `false` if the ID was not found.
    @discardableResult
    func delete(_ id: String) async throws -> Bool {
        Log.storage.debug("ConversationStore.delete: \(id, privacy: .public)")
        do {
            return try await dbQueue.write { db in
                try Conversation
                    .filter(Column("id") == id)
                    .deleteAll(db) > 0
            }
        } catch {
            Log.storage.error("ConversationStore.delete failed: \(error)")
            throw error
        }
    }
}
