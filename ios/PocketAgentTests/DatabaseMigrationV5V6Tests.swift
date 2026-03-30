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

// MARK: - DatabaseMigrationV5V6Tests

/// Tests that migrations v5 (memories) and v6 (knowledge graph) produce the
/// correct table schemas, indexes, and foreign-key constraints.
final class DatabaseMigrationV5V6Tests: XCTestCase {

    // MARK: - Setup

    /// Returns an in-memory database with all migrations applied.
    private func makeDB() throws -> DatabaseQueue {
        let db = try DatabaseQueue()
        var migrator = DatabaseMigrator()
        AppDatabase.registerMigrations(&migrator)
        try migrator.migrate(db)
        return db
    }

    /// Returns column names for the given table.
    private func columns(in table: String, db: DatabaseQueue) throws -> [String] {
        try db.read { connection in
            let info = try Row.fetchAll(connection, sql: "PRAGMA table_info(\(table))")
            return info.map { $0["name"] as String }
        }
    }

    /// Returns all index names (from sqlite_master).
    private func indexNames(db: DatabaseQueue) throws -> [String] {
        try db.read { connection in
            try String.fetchAll(
                connection,
                sql: "SELECT name FROM sqlite_master WHERE type = 'index' ORDER BY name"
            )
        }
    }

    /// Returns all table names (from sqlite_master), excluding internal SQLite tables.
    private func tableNames(db: DatabaseQueue) throws -> [String] {
        try db.read { connection in
            try String.fetchAll(
                connection,
                sql: "SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%' ORDER BY name"
            )
        }
    }

    // MARK: - v5: Memories Table

    func testV5MemoriesTableCreated() throws {
        let db = try makeDB()
        let tables = try tableNames(db: db)
        XCTAssertTrue(tables.contains("memories"), "v5 migration should create the 'memories' table")
    }

    func testV5MemoriesTableHasExpectedColumns() throws {
        let db   = try makeDB()
        let cols = try columns(in: "memories", db: db)

        let expected = [
            "id",
            "type",
            "content",
            "source_conversation_id",
            "source_message_id",
            "created_at",
            "last_accessed",
            "access_count",
            "importance",
            "is_vault",
            "embedding_blob",
            "metadata"
        ]
        for col in expected {
            XCTAssertTrue(cols.contains(col), "memories table missing column: \(col)")
        }
    }

    func testV5MemoriesTableColumnCount() throws {
        let db   = try makeDB()
        let cols = try columns(in: "memories", db: db)
        XCTAssertEqual(cols.count, 12, "memories table should have exactly 12 columns")
    }

    func testV5MemoriesIndexOnType() throws {
        let db      = try makeDB()
        let indexes = try indexNames(db: db)
        XCTAssertTrue(indexes.contains("idx_memories_type"),
                      "idx_memories_type index missing from v5 migration")
    }

    func testV5MemoriesIndexOnImportance() throws {
        let db      = try makeDB()
        let indexes = try indexNames(db: db)
        XCTAssertTrue(indexes.contains("idx_memories_importance"),
                      "idx_memories_importance index missing from v5 migration")
    }

    func testV5MemoriesIndexOnVault() throws {
        let db      = try makeDB()
        let indexes = try indexNames(db: db)
        XCTAssertTrue(indexes.contains("idx_memories_vault"),
                      "idx_memories_vault index missing from v5 migration")
    }

    func testV5MemoriesIndexOnSourceConversation() throws {
        let db      = try makeDB()
        let indexes = try indexNames(db: db)
        XCTAssertTrue(indexes.contains("idx_memories_source_conversation"),
                      "idx_memories_source_conversation index missing from v5 migration")
    }

    func testV5ForeignKeyToConversationsWithSetNull() throws {
        // Inserting a memory with a valid conversation, then deleting the conversation
        // should set source_conversation_id to NULL (ON DELETE SET NULL).
        let db = try makeDB()

        try db.write { conn in
            // Insert a conversation.
            try conn.execute(
                sql: """
                    INSERT INTO conversations (id, created_at, updated_at)
                    VALUES ('conv-fk-test', \(Int64(Date().timeIntervalSince1970)), \(Int64(Date().timeIntervalSince1970)))
                    """
            )
            // Insert a memory referencing that conversation.
            try conn.execute(
                sql: """
                    INSERT INTO memories
                        (id, type, content, source_conversation_id, created_at, last_accessed, access_count, importance, is_vault)
                    VALUES
                        ('mem-fk-test', 'general', 'FK test content', 'conv-fk-test',
                         \(Int64(Date().timeIntervalSince1970)),
                         \(Int64(Date().timeIntervalSince1970)),
                         0, 0.5, 0)
                    """
            )
        }

        // Delete the parent conversation — memory should survive with NULL FK.
        try db.write { conn in
            try conn.execute(sql: "DELETE FROM conversations WHERE id = 'conv-fk-test'")
        }

        let sourceConvId: String? = try db.read { conn in
            let row = try Row.fetchOne(conn, sql: "SELECT source_conversation_id FROM memories WHERE id = 'mem-fk-test'")
            return row?["source_conversation_id"]
        }
        XCTAssertNil(sourceConvId, "source_conversation_id should be NULL after parent conversation is deleted (ON DELETE SET NULL)")
    }

    // MARK: - v6: Knowledge Entities Table

    func testV6KnowledgeEntitiesTableCreated() throws {
        let db     = try makeDB()
        let tables = try tableNames(db: db)
        XCTAssertTrue(tables.contains("knowledge_entities"),
                      "v6 migration should create the 'knowledge_entities' table")
    }

    func testV6KnowledgeEntitiesTableHasExpectedColumns() throws {
        let db   = try makeDB()
        let cols = try columns(in: "knowledge_entities", db: db)

        let expected = ["id", "name", "entity_type", "properties", "created_at", "updated_at"]
        for col in expected {
            XCTAssertTrue(cols.contains(col), "knowledge_entities table missing column: \(col)")
        }
    }

    func testV6KnowledgeEntitiesColumnCount() throws {
        let db   = try makeDB()
        let cols = try columns(in: "knowledge_entities", db: db)
        XCTAssertEqual(cols.count, 6, "knowledge_entities table should have exactly 6 columns")
    }

    func testV6KnowledgeEntitiesIndexOnTypeAndName() throws {
        let db      = try makeDB()
        let indexes = try indexNames(db: db)
        XCTAssertTrue(indexes.contains("idx_knowledge_entities_type_name"),
                      "idx_knowledge_entities_type_name index missing from v6 migration")
    }

    // MARK: - v6: Entity Relationships Table

    func testV6EntityRelationshipsTableCreated() throws {
        let db     = try makeDB()
        let tables = try tableNames(db: db)
        XCTAssertTrue(tables.contains("entity_relationships"),
                      "v6 migration should create the 'entity_relationships' table")
    }

    func testV6EntityRelationshipsTableHasExpectedColumns() throws {
        let db   = try makeDB()
        let cols = try columns(in: "entity_relationships", db: db)

        let expected = [
            "id",
            "source_entity_id",
            "target_entity_id",
            "relationship_type",
            "properties",
            "source_memory_id",
            "created_at"
        ]
        for col in expected {
            XCTAssertTrue(cols.contains(col), "entity_relationships table missing column: \(col)")
        }
    }

    func testV6EntityRelationshipsColumnCount() throws {
        let db   = try makeDB()
        let cols = try columns(in: "entity_relationships", db: db)
        XCTAssertEqual(cols.count, 7, "entity_relationships table should have exactly 7 columns")
    }

    func testV6EntityRelationshipsUniqueTripleIndex() throws {
        let db      = try makeDB()
        let indexes = try indexNames(db: db)
        XCTAssertTrue(indexes.contains("idx_entity_relationships_triple"),
                      "Unique (source, target, type) index missing from v6 migration")
    }

    func testV6EntityRelationshipsSourceIndex() throws {
        let db      = try makeDB()
        let indexes = try indexNames(db: db)
        XCTAssertTrue(indexes.contains("idx_entity_relationships_source"),
                      "idx_entity_relationships_source index missing from v6 migration")
    }

    func testV6EntityRelationshipsTargetIndex() throws {
        let db      = try makeDB()
        let indexes = try indexNames(db: db)
        XCTAssertTrue(indexes.contains("idx_entity_relationships_target"),
                      "idx_entity_relationships_target index missing from v6 migration")
    }

    // MARK: - v6: Entity Evolution Log Table

    func testV6EntityEvolutionLogTableCreated() throws {
        let db     = try makeDB()
        let tables = try tableNames(db: db)
        XCTAssertTrue(tables.contains("entity_evolution_log"),
                      "v6 migration should create the 'entity_evolution_log' table")
    }

    func testV6EntityEvolutionLogTableHasExpectedColumns() throws {
        let db   = try makeDB()
        let cols = try columns(in: "entity_evolution_log", db: db)

        let expected = [
            "id",
            "entity_id",
            "field_changed",
            "old_value",
            "new_value",
            "reason",
            "source_memory_id",
            "created_at"
        ]
        for col in expected {
            XCTAssertTrue(cols.contains(col), "entity_evolution_log table missing column: \(col)")
        }
    }

    func testV6EntityEvolutionLogColumnCount() throws {
        let db   = try makeDB()
        let cols = try columns(in: "entity_evolution_log", db: db)
        XCTAssertEqual(cols.count, 8, "entity_evolution_log table should have exactly 8 columns")
    }

    func testV6EntityEvolutionLogEntityIdIndex() throws {
        let db      = try makeDB()
        let indexes = try indexNames(db: db)
        XCTAssertTrue(indexes.contains("idx_entity_evolution_entity_id"),
                      "idx_entity_evolution_entity_id index missing from v6 migration")
    }

    // MARK: - v6: Foreign Keys to knowledge_entities

    func testV6EntityRelationshipsFKCascadesOnEntityDelete() throws {
        // Insert entity A and B, link them, delete A — relationship must be removed.
        let db = try makeDB()
        let now = Int64(Date().timeIntervalSince1970)

        try db.write { conn in
            try conn.execute(
                sql: "INSERT INTO knowledge_entities (id, name, entity_type, created_at, updated_at) VALUES ('ent-A', 'A', 'person', \(now), \(now))")
            try conn.execute(
                sql: "INSERT INTO knowledge_entities (id, name, entity_type, created_at, updated_at) VALUES ('ent-B', 'B', 'person', \(now), \(now))")
            try conn.execute(
                sql: "INSERT INTO entity_relationships (id, source_entity_id, target_entity_id, relationship_type, created_at) VALUES ('rel-1', 'ent-A', 'ent-B', 'knows', \(now))")
        }

        try db.write { conn in
            try conn.execute(sql: "DELETE FROM knowledge_entities WHERE id = 'ent-A'")
        }

        let count: Int = try db.read { conn in
            try Int.fetchOne(conn, sql: "SELECT COUNT(*) FROM entity_relationships WHERE id = 'rel-1'") ?? 0
        }
        XCTAssertEqual(count, 0, "entity_relationships should cascade-delete when source entity is deleted")
    }

    func testV6EvolutionLogFKCascadesOnEntityDelete() throws {
        let db  = try makeDB()
        let now = Int64(Date().timeIntervalSince1970)

        try db.write { conn in
            try conn.execute(
                sql: "INSERT INTO knowledge_entities (id, name, entity_type, created_at, updated_at) VALUES ('ent-cascade', 'CascadeEntity', 'concept', \(now), \(now))")
            try conn.execute(
                sql: "INSERT INTO entity_evolution_log (id, entity_id, field_changed, created_at) VALUES ('evo-1', 'ent-cascade', 'name', \(now))")
        }

        try db.write { conn in
            try conn.execute(sql: "DELETE FROM knowledge_entities WHERE id = 'ent-cascade'")
        }

        let count: Int = try db.read { conn in
            try Int.fetchOne(conn, sql: "SELECT COUNT(*) FROM entity_evolution_log WHERE id = 'evo-1'") ?? 0
        }
        XCTAssertEqual(count, 0, "entity_evolution_log should cascade-delete when parent entity is deleted")
    }

    func testV6EntityRelationshipsSourceMemoryIdFKSetsNull() throws {
        // If a memory is deleted, source_memory_id in entity_relationships is set to NULL.
        let db  = try makeDB()
        let now = Int64(Date().timeIntervalSince1970)

        try db.write { conn in
            // Create two entities and a memory
            try conn.execute(
                sql: "INSERT INTO knowledge_entities (id, name, entity_type, created_at, updated_at) VALUES ('ent-X', 'X', 'person', \(now), \(now))")
            try conn.execute(
                sql: "INSERT INTO knowledge_entities (id, name, entity_type, created_at, updated_at) VALUES ('ent-Y', 'Y', 'person', \(now), \(now))")
            try conn.execute(
                sql: "INSERT INTO memories (id, type, content, created_at, last_accessed, access_count, importance, is_vault) VALUES ('mem-src', 'general', 'ref content', \(now), \(now), 0, 0.5, 0)")
            try conn.execute(
                sql: "INSERT INTO entity_relationships (id, source_entity_id, target_entity_id, relationship_type, source_memory_id, created_at) VALUES ('rel-mem', 'ent-X', 'ent-Y', 'knows', 'mem-src', \(now))")
        }

        // Delete the memory
        try db.write { conn in
            try conn.execute(sql: "DELETE FROM memories WHERE id = 'mem-src'")
        }

        let sourceMemoryId: String? = try db.read { conn in
            let row = try Row.fetchOne(conn, sql: "SELECT source_memory_id FROM entity_relationships WHERE id = 'rel-mem'")
            return row?["source_memory_id"]
        }
        XCTAssertNil(sourceMemoryId,
                     "source_memory_id should be NULL after referenced memory is deleted (ON DELETE SET NULL)")
    }

    // MARK: - All v5 + v6 Tables Present

    func testAllV5AndV6TablesExist() throws {
        let db     = try makeDB()
        let tables = try tableNames(db: db)

        let v5Tables = ["memories"]
        let v6Tables = ["knowledge_entities", "entity_relationships", "entity_evolution_log"]

        for table in v5Tables + v6Tables {
            XCTAssertTrue(tables.contains(table), "Expected table '\(table)' not found after migration")
        }
    }

    // MARK: - Migration Idempotency

    func testMigrationsAreIdempotent() throws {
        let db = try makeDB()
        var migrator = DatabaseMigrator()
        AppDatabase.registerMigrations(&migrator)
        // Running migrator again on an already-migrated DB should not throw.
        XCTAssertNoThrow(try migrator.migrate(db))
    }
}
