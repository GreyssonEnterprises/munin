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

/// Provides async CRUD access to the knowledge graph tables.
struct KnowledgeGraphStore: Sendable {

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

    // MARK: - Entity CRUD

    /// Inserts a new entity. Throws if an entity with the same ID already exists.
    func createEntity(_ entity: KnowledgeEntity) async throws {
        Log.storage.debug("KnowledgeGraphStore.createEntity: \(entity.name, privacy: .public)")
        do {
            try await dbQueue.write { db in
                try entity.insert(db)
            }
        } catch {
            Log.storage.error("KnowledgeGraphStore.createEntity failed: \(error)")
            throw error
        }
    }

    /// Updates an existing entity record.
    func updateEntity(_ entity: KnowledgeEntity) async throws {
        Log.storage.debug("KnowledgeGraphStore.updateEntity: \(entity.id, privacy: .public)")
        do {
            try await dbQueue.write { db in
                try entity.update(db)
            }
        } catch {
            Log.storage.error("KnowledgeGraphStore.updateEntity failed: \(error)")
            throw error
        }
    }

    /// Returns the entity with the given ID, or `nil` if not found.
    func fetchEntity(id: String) async throws -> KnowledgeEntity? {
        Log.storage.debug("KnowledgeGraphStore.fetchEntity: \(id, privacy: .public)")
        do {
            return try await dbQueue.read { db in
                try KnowledgeEntity.fetchOne(db, key: id)
            }
        } catch {
            Log.storage.error("KnowledgeGraphStore.fetchEntity failed: \(error)")
            throw error
        }
    }

    /// Returns all entities sorted by name ascending.
    func fetchAllEntities() async throws -> [KnowledgeEntity] {
        Log.storage.debug("KnowledgeGraphStore.fetchAllEntities")
        do {
            return try await dbQueue.read { db in
                try KnowledgeEntity.order(Column("name").asc).fetchAll(db)
            }
        } catch {
            Log.storage.error("KnowledgeGraphStore.fetchAllEntities failed: \(error)")
            throw error
        }
    }

    /// Returns only the names of all entities — lightweight alternative to `fetchAllEntities()`
    /// for use cases that only need name matching (e.g. relevance boosting).
    func fetchAllEntityNames() async throws -> [String] {
        Log.storage.debug("KnowledgeGraphStore.fetchAllEntityNames")
        do {
            return try await dbQueue.read { db in
                try String.fetchAll(db, sql: "SELECT name FROM knowledge_entities ORDER BY name ASC")
            }
        } catch {
            Log.storage.error("KnowledgeGraphStore.fetchAllEntityNames failed: \(error)")
            throw error
        }
    }

    /// Returns all entities of a given type, sorted by name ascending.
    func fetchEntitiesByType(_ type: EntityType) async throws -> [KnowledgeEntity] {
        Log.storage.debug("KnowledgeGraphStore.fetchEntitiesByType: \(type.rawValue, privacy: .public)")
        do {
            return try await dbQueue.read { db in
                try KnowledgeEntity
                    .filter(Column("entity_type") == type.rawValue)
                    .order(Column("name").asc)
                    .fetchAll(db)
            }
        } catch {
            Log.storage.error("KnowledgeGraphStore.fetchEntitiesByType failed: \(error)")
            throw error
        }
    }

    /// Searches entities by name using a case-insensitive LIKE query.
    func searchEntities(name: String) async throws -> [KnowledgeEntity] {
        Log.storage.debug("KnowledgeGraphStore.searchEntities: \(name, privacy: .public)")
        do {
            let escaped = KnowledgeGraphStore.escapeLikePattern(name)
            return try await dbQueue.read { db in
                try KnowledgeEntity
                    .filter(SQL("name LIKE ? ESCAPE '\\'", ["%\(escaped)%"]))
                    .order(Column("name").asc)
                    .fetchAll(db)
            }
        } catch {
            Log.storage.error("KnowledgeGraphStore.searchEntities failed: \(error)")
            throw error
        }
    }

    /// Deletes an entity and all of its associated relationships and evolution entries.
    /// - Returns: `true` if the entity was found and deleted, `false` otherwise.
    @discardableResult
    func deleteEntity(_ id: String) async throws -> Bool {
        Log.storage.debug("KnowledgeGraphStore.deleteEntity: \(id, privacy: .public)")
        do {
            return try await dbQueue.write { db in
                // Cascade-delete relationships in both directions.
                _ = try EntityRelationship
                    .filter(Column("source_entity_id") == id || Column("target_entity_id") == id)
                    .deleteAll(db)
                // Cascade-delete evolution log entries.
                _ = try EntityEvolutionEntry
                    .filter(Column("entity_id") == id)
                    .deleteAll(db)
                return try KnowledgeEntity.filter(Column("id") == id).deleteAll(db) > 0
            }
        } catch {
            Log.storage.error("KnowledgeGraphStore.deleteEntity failed: \(error)")
            throw error
        }
    }

    /// Returns the total count of stored entities.
    func entityCount() async throws -> Int {
        do {
            return try await dbQueue.read { db in
                try KnowledgeEntity.fetchCount(db)
            }
        } catch {
            Log.storage.error("KnowledgeGraphStore.entityCount failed: \(error)")
            throw error
        }
    }

    // MARK: - Relationship CRUD

    /// Inserts a new relationship. Throws if the unique (source, target, type) triple already exists.
    func createRelationship(_ relationship: EntityRelationship) async throws {
        Log.storage.debug("KnowledgeGraphStore.createRelationship")
        do {
            try await dbQueue.write { db in
                try relationship.insert(db)
            }
        } catch {
            Log.storage.error("KnowledgeGraphStore.createRelationship failed: \(error)")
            throw error
        }
    }

    /// Returns every relationship in the graph.
    ///
    /// Used by ``DataExporter`` for a full-graph snapshot.
    func fetchAllRelationships() async throws -> [EntityRelationship] {
        Log.storage.debug("KnowledgeGraphStore.fetchAllRelationships")
        do {
            return try await dbQueue.read { db in
                try EntityRelationship.fetchAll(db)
            }
        } catch {
            Log.storage.error("KnowledgeGraphStore.fetchAllRelationships failed: \(error)")
            throw error
        }
    }

    /// Deletes all entities, relationships, and evolution log entries in a single transaction.
    func deleteAllEntities() async throws {
        Log.storage.debug("KnowledgeGraphStore.deleteAllEntities")
        do {
            try await dbQueue.write { db in
                _ = try EntityEvolutionEntry.deleteAll(db)
                _ = try EntityRelationship.deleteAll(db)
                _ = try KnowledgeEntity.deleteAll(db)
            }
        } catch {
            Log.storage.error("KnowledgeGraphStore.deleteAllEntities failed: \(error)")
            throw error
        }
    }

    /// Returns all relationships where the given entity is either the source or the target.
    func fetchRelationships(entityId: String) async throws -> [EntityRelationship] {
        Log.storage.debug("KnowledgeGraphStore.fetchRelationships: \(entityId, privacy: .public)")
        do {
            return try await dbQueue.read { db in
                try EntityRelationship
                    .filter(Column("source_entity_id") == entityId || Column("target_entity_id") == entityId)
                    .fetchAll(db)
            }
        } catch {
            Log.storage.error("KnowledgeGraphStore.fetchRelationships failed: \(error)")
            throw error
        }
    }

    /// Performs a breadth-first traversal starting from `entityId` and returns neighbouring entities.
    ///
    /// - Parameters:
    ///   - entityId: The root entity to start from (not included in the result).
    ///   - maxDepth: Maximum number of hops to traverse (default: 2).
    ///   - maxEntities: Upper bound on the number of entities returned (default: 50).
    func getRelatedEntities(
        entityId: String,
        maxDepth: Int = 2,
        maxEntities: Int = 50
    ) async throws -> [KnowledgeEntity] {
        Log.storage.debug("KnowledgeGraphStore.getRelatedEntities: \(entityId, privacy: .public)")
        do {
            return try await dbQueue.read { db in
                var visited = Set<String>([entityId])
                var queue = [entityId]
                var result: [KnowledgeEntity] = []
                var depth = 0

                while depth < maxDepth && !queue.isEmpty && result.count < maxEntities {
                    var nextLevel: [String] = []
                    for currentId in queue {
                        let relationships = try EntityRelationship
                            .filter(Column("source_entity_id") == currentId || Column("target_entity_id") == currentId)
                            .fetchAll(db)

                        for rel in relationships {
                            let neighborId = rel.sourceEntityId == currentId
                                ? rel.targetEntityId
                                : rel.sourceEntityId
                            guard !visited.contains(neighborId) else { continue }
                            visited.insert(neighborId)

                            if let entity = try KnowledgeEntity.fetchOne(db, key: neighborId) {
                                result.append(entity)
                                if result.count >= maxEntities { break }
                                nextLevel.append(neighborId)
                            }
                        }
                        if result.count >= maxEntities { break }
                    }
                    queue = nextLevel
                    depth += 1
                }

                return result
            }
        } catch {
            Log.storage.error("KnowledgeGraphStore.getRelatedEntities failed: \(error)")
            throw error
        }
    }

    /// Deletes the relationship with the given ID.
    /// - Returns: `true` if a row was deleted, `false` if the ID was not found.
    @discardableResult
    func deleteRelationship(_ id: String) async throws -> Bool {
        Log.storage.debug("KnowledgeGraphStore.deleteRelationship: \(id, privacy: .public)")
        do {
            return try await dbQueue.write { db in
                try EntityRelationship.filter(Column("id") == id).deleteAll(db) > 0
            }
        } catch {
            Log.storage.error("KnowledgeGraphStore.deleteRelationship failed: \(error)")
            throw error
        }
    }

    // MARK: - Evolution Log

    /// Appends an evolution entry to the log for the given entity.
    func logEvolution(_ entry: EntityEvolutionEntry) async throws {
        Log.storage.debug("KnowledgeGraphStore.logEvolution: entity=\(entry.entityId, privacy: .public)")
        do {
            try await dbQueue.write { db in
                try entry.insert(db)
            }
        } catch {
            Log.storage.error("KnowledgeGraphStore.logEvolution failed: \(error)")
            throw error
        }
    }

    /// Returns the complete evolution history for an entity, newest first.
    func fetchEntityHistory(entityId: String) async throws -> [EntityEvolutionEntry] {
        Log.storage.debug("KnowledgeGraphStore.fetchEntityHistory: \(entityId, privacy: .public)")
        do {
            return try await dbQueue.read { db in
                try EntityEvolutionEntry
                    .filter(Column("entity_id") == entityId)
                    .order(Column("created_at").desc)
                    .fetchAll(db)
            }
        } catch {
            Log.storage.error("KnowledgeGraphStore.fetchEntityHistory failed: \(error)")
            throw error
        }
    }

    // MARK: - Merge

    /// Merges `sourceId` into `targetId` in a single atomic transaction.
    ///
    /// All relationships and evolution log entries that referenced `sourceId` are
    /// re-pointed to `targetId`. A merge entry is appended to the evolution log,
    /// and the source entity record is deleted.
    func mergeEntities(sourceId: String, targetId: String) async throws {
        Log.storage.debug("KnowledgeGraphStore.mergeEntities: \(sourceId, privacy: .public) → \(targetId, privacy: .public)")
        do {
            try await dbQueue.write { db in
                // Re-point outbound relationships from source to target.
                try db.execute(
                    sql: "UPDATE entity_relationships SET source_entity_id = ? WHERE source_entity_id = ?",
                    arguments: [targetId, sourceId]
                )
                // Re-point inbound relationships from source to target.
                try db.execute(
                    sql: "UPDATE entity_relationships SET target_entity_id = ? WHERE target_entity_id = ?",
                    arguments: [targetId, sourceId]
                )
                // Move evolution log entries.
                try db.execute(
                    sql: "UPDATE entity_evolution_log SET entity_id = ? WHERE entity_id = ?",
                    arguments: [targetId, sourceId]
                )
                // Record the merge itself.
                let mergeEntry = EntityEvolutionEntry(
                    entityId: targetId,
                    fieldChanged: "merge",
                    oldValue: sourceId,
                    newValue: targetId,
                    reason: "Entity merge"
                )
                try mergeEntry.insert(db)
                // Remove the now-redundant source entity.
                _ = try KnowledgeEntity.filter(Column("id") == sourceId).deleteAll(db)
            }
        } catch {
            Log.storage.error("KnowledgeGraphStore.mergeEntities failed: \(error)")
            throw error
        }
    }
}
