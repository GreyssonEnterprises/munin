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

// MARK: - ToolStorageRecord

/// A single key-value record in the per-tool storage table.
struct ToolStorageRecord: Codable, FetchableRecord, PersistableRecord, Sendable {
    static let databaseTableName = "tool_storage"

    /// Composite key: tool name.
    let toolName: String
    /// Composite key: storage key.
    let key: String
    /// The stored value.
    var value: String
    /// Timestamp of last update (Unix epoch seconds).
    var updatedAt: Int64

    enum Columns {
        static let toolName = Column(CodingKeys.toolName)
        static let key = Column(CodingKeys.key)
        static let value = Column(CodingKeys.value)
        static let updatedAt = Column(CodingKeys.updatedAt)
    }
}

// MARK: - ToolStorage

/// Actor managing per-tool sandboxed key-value storage backed by SQLite.
///
/// Each tool gets an isolated namespace — tools cannot read or write
/// each other's data. Storage persists across app restarts.
actor ToolStorage {

    private let dbQueue: DatabaseQueue

    // MARK: - Init

    /// Creates a ToolStorage with the given database queue.
    ///
    /// The `tool_storage` table is created if it doesn't exist.
    init(dbQueue: DatabaseQueue) throws {
        self.dbQueue = dbQueue
        try dbQueue.write { db in
            try db.create(table: "tool_storage", ifNotExists: true) { t in
                t.column("toolName", .text).notNull()
                t.column("key", .text).notNull()
                t.column("value", .text).notNull()
                t.column("updatedAt", .integer).notNull()
                t.primaryKey(["toolName", "key"])
            }
        }
    }

    /// Creates an in-memory ToolStorage for testing.
    static func inMemory() throws -> ToolStorage {
        let dbQueue = try DatabaseQueue()
        return try ToolStorage(dbQueue: dbQueue)
    }

    // MARK: - CRUD

    /// Retrieve a value by key within a tool's namespace.
    func get(key: String, toolName: String) -> String? {
        try? dbQueue.read { db in
            try ToolStorageRecord
                .filter(ToolStorageRecord.Columns.toolName == toolName)
                .filter(ToolStorageRecord.Columns.key == key)
                .fetchOne(db)?
                .value
        }
    }

    /// Store a key-value pair within a tool's namespace.
    func set(key: String, value: String, toolName: String) {
        try? dbQueue.write { db in
            let record = ToolStorageRecord(
                toolName: toolName,
                key: key,
                value: value,
                updatedAt: Int64(Date().timeIntervalSince1970)
            )
            try record.save(db)
        }
    }

    /// Delete a key within a tool's namespace.
    func delete(key: String, toolName: String) {
        try? dbQueue.write { db in
            _ = try ToolStorageRecord
                .filter(ToolStorageRecord.Columns.toolName == toolName)
                .filter(ToolStorageRecord.Columns.key == key)
                .deleteAll(db)
        }
    }

    /// Delete all storage for a specific tool (used during uninstall).
    func deleteAll(toolName: String) {
        try? dbQueue.write { db in
            _ = try ToolStorageRecord
                .filter(ToolStorageRecord.Columns.toolName == toolName)
                .deleteAll(db)
        }
    }

    /// Returns the total storage used by a tool in bytes (approximate).
    func storageUsed(toolName: String) -> Int64 {
        (try? dbQueue.read { db in
            try Int64.fetchOne(
                db,
                sql: """
                    SELECT COALESCE(SUM(LENGTH(key) + LENGTH(value)), 0)
                    FROM tool_storage WHERE toolName = ?
                    """,
                arguments: [toolName]
            )
        }) ?? 0
    }
}
