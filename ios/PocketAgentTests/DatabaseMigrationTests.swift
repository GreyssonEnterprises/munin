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

import XCTest
import GRDB
@testable import PocketAgent

final class DatabaseMigrationTests: XCTestCase {

    func testTablesExistAfterMigration() throws {
        let dbQueue = try DatabaseQueue()
        var migrator = DatabaseMigrator()
        AppDatabase.registerMigrations(&migrator)
        try migrator.migrate(dbQueue)

        let tableNames = try dbQueue.read { db in
            try String.fetchAll(
                db,
                sql: "SELECT name FROM sqlite_master WHERE type = 'table' ORDER BY name"
            )
        }

        XCTAssertTrue(tableNames.contains("conversations"), "conversations table missing")
        XCTAssertTrue(tableNames.contains("messages"),      "messages table missing")
        XCTAssertTrue(tableNames.contains("providers"),     "providers table missing")
    }

    func testConversationsTableSchema() throws {
        let dbQueue = try DatabaseQueue()
        var migrator = DatabaseMigrator()
        AppDatabase.registerMigrations(&migrator)
        try migrator.migrate(dbQueue)

        let columns = try dbQueue.read { db -> [String] in
            let info = try Row.fetchAll(db, sql: "PRAGMA table_info(conversations)")
            return info.map { $0["name"] as String }
        }

        let expected = ["id", "title", "created_at", "updated_at",
                        "model_id", "provider_id", "metadata"]
        for col in expected {
            XCTAssertTrue(columns.contains(col), "Missing column: \(col)")
        }
    }

    func testMessagesTableSchema() throws {
        let dbQueue = try DatabaseQueue()
        var migrator = DatabaseMigrator()
        AppDatabase.registerMigrations(&migrator)
        try migrator.migrate(dbQueue)

        let columns = try dbQueue.read { db -> [String] in
            let info = try Row.fetchAll(db, sql: "PRAGMA table_info(messages)")
            return info.map { $0["name"] as String }
        }

        let expected = ["id", "conversation_id", "role", "content",
                        "tool_calls", "tool_call_id", "created_at",
                        "tokens_in", "tokens_out", "model_id"]
        for col in expected {
            XCTAssertTrue(columns.contains(col), "Missing column: \(col)")
        }
    }

    func testProvidersTableSchema() throws {
        let dbQueue = try DatabaseQueue()
        var migrator = DatabaseMigrator()
        AppDatabase.registerMigrations(&migrator)
        try migrator.migrate(dbQueue)

        let columns = try dbQueue.read { db -> [String] in
            let info = try Row.fetchAll(db, sql: "PRAGMA table_info(providers)")
            return info.map { $0["name"] as String }
        }

        let expected = ["id", "type", "name", "base_url",
                        "default_model", "config", "created_at"]
        for col in expected {
            XCTAssertTrue(columns.contains(col), "Missing column: \(col)")
        }
    }

    func testMigrationIsIdempotent() throws {
        // Running the migrator twice on the same DB must not throw.
        let dbQueue = try DatabaseQueue()
        var migrator = DatabaseMigrator()
        AppDatabase.registerMigrations(&migrator)
        try migrator.migrate(dbQueue)
        try migrator.migrate(dbQueue) // second run — should be a no-op
    }

    func testInMemoryFactoryMethodCompiles() throws {
        let db = try AppDatabase.inMemory()
        XCTAssertNotNil(db)
    }
}
