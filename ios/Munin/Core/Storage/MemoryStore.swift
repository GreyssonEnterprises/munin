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

/// Provides async CRUD access to the `memories` table.
struct MemoryStore: Sendable {

    private let dbQueue: DatabaseQueue

    /// Creates a store backed by the given database queue.
    init(dbQueue: DatabaseQueue) {
        self.dbQueue = dbQueue
    }

    /// Escapes SQL LIKE special characters so user input cannot alter the pattern.
    private static func escapeLikePattern(_ input: String) -> String {
        input
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "%", with: "\\%")
            .replacingOccurrences(of: "_", with: "\\_")
    }

    // MARK: - Read

    /// Returns all memories sorted by `importance` descending.
    func fetchAll() async throws -> [Memory] {
        Log.storage.debug("MemoryStore.fetchAll")
        do {
            return try await dbQueue.read { db in
                try Memory.order(Column("importance").desc).fetchAll(db)
            }
        } catch {
            Log.storage.error("MemoryStore.fetchAll failed: \(error)")
            throw error
        }
    }

    /// Returns the memory with the given ID, or `nil` if not found.
    func fetch(id: String) async throws -> Memory? {
        Log.storage.debug("MemoryStore.fetch: \(id, privacy: .public)")
        do {
            return try await dbQueue.read { db in
                try Memory.fetchOne(db, key: id)
            }
        } catch {
            Log.storage.error("MemoryStore.fetch failed: \(error)")
            throw error
        }
    }

    /// Returns all vault memories sorted by `importance` descending.
    func fetchVaultMemories() async throws -> [Memory] {
        Log.storage.debug("MemoryStore.fetchVaultMemories")
        do {
            return try await dbQueue.read { db in
                try Memory
                    .filter(Column("is_vault") == true)
                    .order(Column("importance").desc)
                    .fetchAll(db)
            }
        } catch {
            Log.storage.error("MemoryStore.fetchVaultMemories failed: \(error)")
            throw error
        }
    }

    /// Returns all non-vault memories sorted by `importance` descending.
    func fetchNonVaultMemories() async throws -> [Memory] {
        Log.storage.debug("MemoryStore.fetchNonVaultMemories")
        do {
            return try await dbQueue.read { db in
                try Memory
                    .filter(Column("is_vault") == false)
                    .order(Column("importance").desc)
                    .fetchAll(db)
            }
        } catch {
            Log.storage.error("MemoryStore.fetchNonVaultMemories failed: \(error)")
            throw error
        }
    }

    /// Returns non-vault memories whose content matches any of the given keywords (SQL LIKE).
    ///
    /// Pushes keyword filtering into SQL to avoid loading all memories into RAM.
    func fetchNonVaultByKeywords(_ keywords: [String]) async throws -> [Memory] {
        guard !keywords.isEmpty else { return try await fetchNonVaultMemories() }
        Log.storage.debug("MemoryStore.fetchNonVaultByKeywords: \(keywords.count, privacy: .public) keyword(s)")
        do {
            return try await dbQueue.read { db in
                // Escape LIKE-special characters in user-provided keywords.
                let keywordConditions = keywords.map { keyword -> SQLExpression in
                    let escaped = MemoryStore.escapeLikePattern(keyword)
                    return SQL("content LIKE ? ESCAPE '\\'", ["%\(escaped)%"]).sqlExpression
                }
                let orCondition = keywordConditions.dropFirst().reduce(keywordConditions[0]) { $0 || $1 }

                return try Memory
                    .filter(Column("is_vault") == false)
                    .filter(orCondition)
                    .order(Column("importance").desc)
                    .fetchAll(db)
            }
        } catch {
            Log.storage.error("MemoryStore.fetchNonVaultByKeywords failed: \(error)")
            throw error
        }
    }

    /// Returns memories of a specific type, sorted by `importance` descending.
    func fetchByType(_ type: MemoryType) async throws -> [Memory] {
        Log.storage.debug("MemoryStore.fetchByType: \(type.rawValue, privacy: .public)")
        do {
            return try await dbQueue.read { db in
                try Memory
                    .filter(Column("type") == type.rawValue)
                    .order(Column("importance").desc)
                    .fetchAll(db)
            }
        } catch {
            Log.storage.error("MemoryStore.fetchByType failed: \(error)")
            throw error
        }
    }

    /// Returns memories associated with a specific conversation, sorted by `created_at` descending.
    func fetchByConversation(_ conversationId: String) async throws -> [Memory] {
        Log.storage.debug("MemoryStore.fetchByConversation: \(conversationId, privacy: .public)")
        do {
            return try await dbQueue.read { db in
                try Memory
                    .filter(Column("source_conversation_id") == conversationId)
                    .order(Column("created_at").desc)
                    .fetchAll(db)
            }
        } catch {
            Log.storage.error("MemoryStore.fetchByConversation failed: \(error)")
            throw error
        }
    }

    /// Returns memories that have an embedding blob stored.
    func fetchWithEmbeddings() async throws -> [Memory] {
        Log.storage.debug("MemoryStore.fetchWithEmbeddings")
        do {
            return try await dbQueue.read { db in
                try Memory
                    .filter(Column("embedding_blob") != nil)
                    .fetchAll(db)
            }
        } catch {
            Log.storage.error("MemoryStore.fetchWithEmbeddings failed: \(error)")
            throw error
        }
    }

    /// Returns memories that do not yet have an embedding blob.
    func fetchWithoutEmbeddings() async throws -> [Memory] {
        Log.storage.debug("MemoryStore.fetchWithoutEmbeddings")
        do {
            return try await dbQueue.read { db in
                try Memory
                    .filter(Column("embedding_blob") == nil)
                    .fetchAll(db)
            }
        } catch {
            Log.storage.error("MemoryStore.fetchWithoutEmbeddings failed: \(error)")
            throw error
        }
    }

    /// Returns the total count of stored memories.
    func count() async throws -> Int {
        Log.storage.debug("MemoryStore.count")
        do {
            return try await dbQueue.read { db in
                try Memory.fetchCount(db)
            }
        } catch {
            Log.storage.error("MemoryStore.count failed: \(error)")
            throw error
        }
    }

    /// Performs a simple substring search on the `content` field.
    func search(query: String) async throws -> [Memory] {
        Log.storage.debug("MemoryStore.search: \(query, privacy: .public)")
        do {
            let escaped = MemoryStore.escapeLikePattern(query)
            return try await dbQueue.read { db in
                try Memory
                    .filter(SQL("content LIKE ? ESCAPE '\\'", ["%\(escaped)%"]))
                    .order(Column("importance").desc)
                    .fetchAll(db)
            }
        } catch {
            Log.storage.error("MemoryStore.search failed: \(error)")
            throw error
        }
    }

    // MARK: - Write

    /// Inserts a new memory. Throws if a memory with the same ID already exists.
    func create(_ memory: Memory) async throws {
        Log.storage.debug("MemoryStore.create: \(memory.id, privacy: .public)")
        do {
            try await dbQueue.write { db in
                try memory.insert(db)
            }
        } catch {
            Log.storage.error("MemoryStore.create failed: \(error)")
            throw error
        }
    }

    /// Updates an existing memory record.
    func update(_ memory: Memory) async throws {
        Log.storage.debug("MemoryStore.update: \(memory.id, privacy: .public)")
        do {
            try await dbQueue.write { db in
                try memory.update(db)
            }
        } catch {
            Log.storage.error("MemoryStore.update failed: \(error)")
            throw error
        }
    }

    /// Atomically increments `access_count` and refreshes `last_accessed` to now.
    func recordAccess(_ memoryId: String) async throws {
        Log.storage.debug("MemoryStore.recordAccess: \(memoryId, privacy: .public)")
        do {
            try await dbQueue.write { db in
                try db.execute(
                    sql: """
                        UPDATE memories
                        SET access_count = access_count + 1,
                            last_accessed = ?
                        WHERE id = ?
                        """,
                    arguments: [Int64(Date().timeIntervalSince1970), memoryId]
                )
            }
        } catch {
            Log.storage.error("MemoryStore.recordAccess failed: \(error)")
            throw error
        }
    }

    /// Sets or clears the vault flag for a memory.
    func setVault(_ memoryId: String, isVault: Bool) async throws {
        Log.storage.debug("MemoryStore.setVault: \(memoryId, privacy: .public) = \(isVault, privacy: .public)")
        do {
            try await dbQueue.write { db in
                try db.execute(
                    sql: "UPDATE memories SET is_vault = ? WHERE id = ?",
                    arguments: [isVault, memoryId]
                )
            }
        } catch {
            Log.storage.error("MemoryStore.setVault failed: \(error)")
            throw error
        }
    }

    /// Stores or replaces the embedding blob for a memory.
    func updateEmbedding(_ memoryId: String, embedding: Data) async throws {
        Log.storage.debug("MemoryStore.updateEmbedding: \(memoryId, privacy: .public)")
        do {
            try await dbQueue.write { db in
                try db.execute(
                    sql: "UPDATE memories SET embedding_blob = ? WHERE id = ?",
                    arguments: [embedding, memoryId]
                )
            }
        } catch {
            Log.storage.error("MemoryStore.updateEmbedding failed: \(error)")
            throw error
        }
    }

    /// Deletes the memory with the given ID.
    /// - Returns: `true` if a row was deleted, `false` if the ID was not found.
    @discardableResult
    func delete(_ id: String) async throws -> Bool {
        Log.storage.debug("MemoryStore.delete: \(id, privacy: .public)")
        do {
            return try await dbQueue.write { db in
                try Memory.filter(Column("id") == id).deleteAll(db) > 0
            }
        } catch {
            Log.storage.error("MemoryStore.delete failed: \(error)")
            throw error
        }
    }

    /// Deletes all memories. Primarily used in tests and data-reset flows.
    func deleteAll() async throws {
        Log.storage.debug("MemoryStore.deleteAll")
        do {
            try await dbQueue.write { db in
                _ = try Memory.deleteAll(db)
            }
        } catch {
            Log.storage.error("MemoryStore.deleteAll failed: \(error)")
            throw error
        }
    }
}
