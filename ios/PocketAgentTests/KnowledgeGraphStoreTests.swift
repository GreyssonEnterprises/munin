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

// MARK: - KnowledgeGraphStoreTests

final class KnowledgeGraphStoreTests: XCTestCase {

    private var dbQueue: DatabaseQueue!
    private var graphStore: KnowledgeGraphStore!

    override func setUp() async throws {
        try await super.setUp()
        dbQueue    = try TestHelpers.makeDatabase()
        graphStore = KnowledgeGraphStore(dbQueue: dbQueue)
    }

    override func tearDown() async throws {
        graphStore = nil
        dbQueue    = nil
        try await super.tearDown()
    }

    // MARK: - Helpers

    private func makeEntity(
        name:       String,
        entityType: EntityType = .person,
        properties: String?    = nil
    ) -> KnowledgeEntity {
        KnowledgeEntity(name: name, entityType: entityType, properties: properties)
    }

    private func makeRelationship(
        source: KnowledgeEntity,
        target: KnowledgeEntity,
        type:   RelationshipType = .knows
    ) -> EntityRelationship {
        EntityRelationship(
            sourceEntityId:   source.id,
            targetEntityId:   target.id,
            relationshipType: type
        )
    }

    // MARK: - Entity CRUD: Create & Fetch

    func testCreateAndFetchEntity() async throws {
        let entity = makeEntity(name: "Alice", entityType: .person)
        try await graphStore.createEntity(entity)

        let fetched = try await graphStore.fetchEntity(id: entity.id)
        XCTAssertNotNil(fetched)
        XCTAssertEqual(fetched?.id,         entity.id)
        XCTAssertEqual(fetched?.name,        "Alice")
        XCTAssertEqual(fetched?.entityType,  .person)
    }

    func testFetchEntityReturnsNilForMissingId() async throws {
        let result = try await graphStore.fetchEntity(id: "non-existent-id")
        XCTAssertNil(result)
    }

    func testCreateEntityWithPropertiesPreservesJSON() async throws {
        let props  = "{\"role\":\"engineer\"}"
        let entity = KnowledgeEntity(name: "Bob", entityType: .person, properties: props)
        try await graphStore.createEntity(entity)

        let fetched = try await graphStore.fetchEntity(id: entity.id)
        XCTAssertEqual(fetched?.properties, props)
    }

    // MARK: - Fetch All Entities

    func testFetchAllEntitiesReturnsSortedByNameAscending() async throws {
        try await graphStore.createEntity(makeEntity(name: "Zara"))
        try await graphStore.createEntity(makeEntity(name: "Alice"))
        try await graphStore.createEntity(makeEntity(name: "Marcus"))

        let all = try await graphStore.fetchAllEntities()
        XCTAssertEqual(all.map(\.name), ["Alice", "Marcus", "Zara"])
    }

    func testFetchAllEntitiesOnEmptyDatabaseReturnsEmptyArray() async throws {
        let all = try await graphStore.fetchAllEntities()
        XCTAssertTrue(all.isEmpty)
    }

    // MARK: - Fetch Entities by Type

    func testFetchEntitiesByTypeFiltersCorrectly() async throws {
        try await graphStore.createEntity(makeEntity(name: "Alice",   entityType: .person))
        try await graphStore.createEntity(makeEntity(name: "Rocket",  entityType: .project))
        try await graphStore.createEntity(makeEntity(name: "Bob",     entityType: .person))

        let people = try await graphStore.fetchEntitiesByType(.person)
        XCTAssertEqual(people.count, 2)
        XCTAssertTrue(people.allSatisfy { $0.entityType == .person })
    }

    func testFetchEntitiesByTypeReturnsEmptyWhenNoneMatch() async throws {
        try await graphStore.createEntity(makeEntity(name: "Alice", entityType: .person))

        let places = try await graphStore.fetchEntitiesByType(.place)
        XCTAssertTrue(places.isEmpty)
    }

    // MARK: - Search Entities

    func testSearchEntitiesMatchesByNameSubstring() async throws {
        try await graphStore.createEntity(makeEntity(name: "Alice Smith"))
        try await graphStore.createEntity(makeEntity(name: "Bob Jones"))
        try await graphStore.createEntity(makeEntity(name: "Alice Johnson"))

        let results = try await graphStore.searchEntities(name: "Alice")
        XCTAssertEqual(results.count, 2)
        XCTAssertTrue(results.allSatisfy { $0.name.contains("Alice") })
    }

    func testSearchEntitiesReturnsEmptyWhenNoMatch() async throws {
        try await graphStore.createEntity(makeEntity(name: "Alice"))

        let results = try await graphStore.searchEntities(name: "xyzzy-no-match")
        XCTAssertTrue(results.isEmpty)
    }

    // MARK: - Delete Entity

    func testDeleteEntityRemovesTheEntity() async throws {
        let entity = makeEntity(name: "ToDelete")
        try await graphStore.createEntity(entity)

        let deleted = try await graphStore.deleteEntity(entity.id)
        XCTAssertTrue(deleted)

        let fetched = try await graphStore.fetchEntity(id: entity.id)
        XCTAssertNil(fetched)
    }

    func testDeleteEntityCascadesToRelationships() async throws {
        let alice = makeEntity(name: "Alice")
        let bob   = makeEntity(name: "Bob")
        try await graphStore.createEntity(alice)
        try await graphStore.createEntity(bob)

        let rel = makeRelationship(source: alice, target: bob)
        try await graphStore.createRelationship(rel)

        try await graphStore.deleteEntity(alice.id)

        let remaining = try await graphStore.fetchRelationships(entityId: bob.id)
        XCTAssertTrue(remaining.isEmpty, "Relationships involving deleted entity should be removed")
    }

    func testDeleteEntityCascadesToEvolutionLog() async throws {
        let entity = makeEntity(name: "EntityToDelete")
        try await graphStore.createEntity(entity)

        let entry = EntityEvolutionEntry(entityId: entity.id, fieldChanged: "name", newValue: "Updated")
        try await graphStore.logEvolution(entry)

        try await graphStore.deleteEntity(entity.id)

        let history = try await graphStore.fetchEntityHistory(entityId: entity.id)
        XCTAssertTrue(history.isEmpty, "Evolution log should be cleared when entity is deleted")
    }

    func testDeleteNonExistentEntityReturnsFalse() async throws {
        let deleted = try await graphStore.deleteEntity("non-existent-id")
        XCTAssertFalse(deleted)
    }

    // MARK: - Entity Count

    func testEntityCountReturnsCorrectNumber() async throws {
        var count = try await graphStore.entityCount()
        XCTAssertEqual(count, 0)

        try await graphStore.createEntity(makeEntity(name: "A"))
        count = try await graphStore.entityCount()
        XCTAssertEqual(count, 1)

        try await graphStore.createEntity(makeEntity(name: "B"))
        count = try await graphStore.entityCount()
        XCTAssertEqual(count, 2)
    }

    func testEntityCountDecreasesAfterDelete() async throws {
        let a = makeEntity(name: "A")
        let b = makeEntity(name: "B")
        try await graphStore.createEntity(a)
        try await graphStore.createEntity(b)

        try await graphStore.deleteEntity(a.id)
        let count = try await graphStore.entityCount()
        XCTAssertEqual(count, 1)
    }

    // MARK: - Relationship CRUD: Create & Fetch

    func testCreateAndFetchRelationship() async throws {
        let alice = makeEntity(name: "Alice")
        let bob   = makeEntity(name: "Bob")
        try await graphStore.createEntity(alice)
        try await graphStore.createEntity(bob)

        let rel = makeRelationship(source: alice, target: bob, type: .knows)
        try await graphStore.createRelationship(rel)

        let fetched = try await graphStore.fetchRelationships(entityId: alice.id)
        XCTAssertEqual(fetched.count, 1)
        XCTAssertEqual(fetched.first?.sourceEntityId,   alice.id)
        XCTAssertEqual(fetched.first?.targetEntityId,   bob.id)
        XCTAssertEqual(fetched.first?.relationshipType, .knows)
    }

    func testFetchRelationshipsReturnsBothDirections() async throws {
        let alice = makeEntity(name: "Alice")
        let bob   = makeEntity(name: "Bob")
        let carol = makeEntity(name: "Carol")
        try await graphStore.createEntity(alice)
        try await graphStore.createEntity(bob)
        try await graphStore.createEntity(carol)

        // Alice → Bob (alice is source)
        try await graphStore.createRelationship(makeRelationship(source: alice, target: bob))
        // Carol → Alice (alice is target)
        try await graphStore.createRelationship(makeRelationship(source: carol, target: alice))

        let rels = try await graphStore.fetchRelationships(entityId: alice.id)
        XCTAssertEqual(rels.count, 2, "Should return relationships in both directions")
    }

    func testFetchRelationshipsForEntityWithNoneReturnsEmpty() async throws {
        let entity = makeEntity(name: "Lonely")
        try await graphStore.createEntity(entity)

        let rels = try await graphStore.fetchRelationships(entityId: entity.id)
        XCTAssertTrue(rels.isEmpty)
    }

    // MARK: - Get Related Entities (BFS)

    func testGetRelatedEntitiesDepth1() async throws {
        // A -- knows --> B
        let a = makeEntity(name: "A")
        let b = makeEntity(name: "B")
        try await graphStore.createEntity(a)
        try await graphStore.createEntity(b)
        try await graphStore.createRelationship(makeRelationship(source: a, target: b))

        let related = try await graphStore.getRelatedEntities(entityId: a.id, maxDepth: 1)
        XCTAssertEqual(related.count, 1)
        XCTAssertEqual(related.first?.id, b.id)
    }

    func testGetRelatedEntitiesDepth2() async throws {
        // A -- knows --> B -- works_at --> C
        let a = makeEntity(name: "A")
        let b = makeEntity(name: "B")
        let c = makeEntity(name: "C", entityType: .project)
        try await graphStore.createEntity(a)
        try await graphStore.createEntity(b)
        try await graphStore.createEntity(c)

        try await graphStore.createRelationship(makeRelationship(source: a, target: b, type: .knows))
        try await graphStore.createRelationship(makeRelationship(source: b, target: c, type: .worksAt))

        let related = try await graphStore.getRelatedEntities(entityId: a.id, maxDepth: 2)
        let ids     = Set(related.map(\.id))
        XCTAssertTrue(ids.contains(b.id), "Depth-1 neighbour B should be included")
        XCTAssertTrue(ids.contains(c.id), "Depth-2 neighbour C should be included")
        XCTAssertEqual(related.count, 2)
    }

    func testGetRelatedEntitiesDepth1ExcludesDepth2Entities() async throws {
        // A -- knows --> B -- works_at --> C
        let a = makeEntity(name: "A")
        let b = makeEntity(name: "B")
        let c = makeEntity(name: "C", entityType: .project)
        try await graphStore.createEntity(a)
        try await graphStore.createEntity(b)
        try await graphStore.createEntity(c)

        try await graphStore.createRelationship(makeRelationship(source: a, target: b, type: .knows))
        try await graphStore.createRelationship(makeRelationship(source: b, target: c, type: .worksAt))

        let related = try await graphStore.getRelatedEntities(entityId: a.id, maxDepth: 1)
        let ids     = Set(related.map(\.id))
        XCTAssertTrue(ids.contains(b.id),  "Depth-1 B should be included")
        XCTAssertFalse(ids.contains(c.id), "Depth-2 C should NOT be included at maxDepth=1")
    }

    func testGetRelatedEntitiesNoCycles() async throws {
        // A -- knows --> B -- knows --> A (cycle)
        let a = makeEntity(name: "A")
        let b = makeEntity(name: "B")
        try await graphStore.createEntity(a)
        try await graphStore.createEntity(b)
        try await graphStore.createRelationship(makeRelationship(source: a, target: b, type: .knows))
        try await graphStore.createRelationship(makeRelationship(source: b, target: a, type: .knows))

        // Should not loop infinitely and should not include A in its own results.
        let related = try await graphStore.getRelatedEntities(entityId: a.id, maxDepth: 5)
        XCTAssertFalse(related.contains { $0.id == a.id }, "Root entity A should not appear in results")
        XCTAssertEqual(related.count, 1)
    }

    func testGetRelatedEntitiesRespectsMaxEntities() async throws {
        // Star topology: center connects to 10 nodes.
        let center = makeEntity(name: "Center")
        try await graphStore.createEntity(center)

        for i in 1...10 {
            let spoke = makeEntity(name: "Spoke\(i)")
            try await graphStore.createEntity(spoke)
            try await graphStore.createRelationship(makeRelationship(source: center, target: spoke))
        }

        let related = try await graphStore.getRelatedEntities(entityId: center.id, maxDepth: 1, maxEntities: 3)
        XCTAssertLessThanOrEqual(related.count, 3)
    }

    func testGetRelatedEntitiesForIsolatedNodeReturnsEmpty() async throws {
        let isolated = makeEntity(name: "Isolated")
        try await graphStore.createEntity(isolated)

        let related = try await graphStore.getRelatedEntities(entityId: isolated.id)
        XCTAssertTrue(related.isEmpty)
    }

    // MARK: - Delete Relationship

    func testDeleteRelationshipRemovesCorrectRelationship() async throws {
        let alice = makeEntity(name: "Alice")
        let bob   = makeEntity(name: "Bob")
        let carol = makeEntity(name: "Carol")
        try await graphStore.createEntity(alice)
        try await graphStore.createEntity(bob)
        try await graphStore.createEntity(carol)

        let rel1 = makeRelationship(source: alice, target: bob,   type: .knows)
        let rel2 = makeRelationship(source: alice, target: carol, type: .manages)
        try await graphStore.createRelationship(rel1)
        try await graphStore.createRelationship(rel2)

        let deleted = try await graphStore.deleteRelationship(rel1.id)
        XCTAssertTrue(deleted)

        let remaining = try await graphStore.fetchRelationships(entityId: alice.id)
        XCTAssertEqual(remaining.count, 1)
        XCTAssertEqual(remaining.first?.relationshipType, .manages)
    }

    func testDeleteNonExistentRelationshipReturnsFalse() async throws {
        let deleted = try await graphStore.deleteRelationship("non-existent-rel-id")
        XCTAssertFalse(deleted)
    }

    // MARK: - Unique Relationship Triple

    func testDuplicateRelationshipTripleThrows() async throws {
        let a = makeEntity(name: "A")
        let b = makeEntity(name: "B")
        try await graphStore.createEntity(a)
        try await graphStore.createEntity(b)

        let rel1 = EntityRelationship(
            sourceEntityId:   a.id,
            targetEntityId:   b.id,
            relationshipType: .knows
        )
        let rel2 = EntityRelationship(
            sourceEntityId:   a.id,
            targetEntityId:   b.id,
            relationshipType: .knows  // same triple
        )

        try await graphStore.createRelationship(rel1)
        // Second insert must throw a unique-constraint violation.
        do {
            try await graphStore.createRelationship(rel2)
            XCTFail("Expected unique-constraint error for duplicate (source, target, type) triple")
        } catch {
            // Expected path — any GRDB/SQLite error is acceptable.
        }
    }

    func testSameEntityPairWithDifferentTypeIsAllowed() async throws {
        let a = makeEntity(name: "A")
        let b = makeEntity(name: "B")
        try await graphStore.createEntity(a)
        try await graphStore.createEntity(b)

        let knows   = makeRelationship(source: a, target: b, type: .knows)
        let manages = makeRelationship(source: a, target: b, type: .manages)

        try await graphStore.createRelationship(knows)
        // Different relationship type — should NOT throw.
        try await graphStore.createRelationship(manages)

        let rels = try await graphStore.fetchRelationships(entityId: a.id)
        XCTAssertEqual(rels.count, 2)
    }

    // MARK: - Evolution Log

    func testLogEvolutionAndFetchHistory() async throws {
        let entity = makeEntity(name: "Alice")
        try await graphStore.createEntity(entity)

        let entry = EntityEvolutionEntry(
            entityId:     entity.id,
            fieldChanged: "name",
            oldValue:     "Al",
            newValue:     "Alice",
            reason:       "Correction"
        )
        try await graphStore.logEvolution(entry)

        let history = try await graphStore.fetchEntityHistory(entityId: entity.id)
        XCTAssertEqual(history.count, 1)
        XCTAssertEqual(history.first?.fieldChanged, "name")
        XCTAssertEqual(history.first?.oldValue,     "Al")
        XCTAssertEqual(history.first?.newValue,     "Alice")
        XCTAssertEqual(history.first?.reason,       "Correction")
    }

    func testFetchEntityHistoryReturnNewestFirst() async throws {
        let entity = makeEntity(name: "Entity")
        try await graphStore.createEntity(entity)

        let earlier = Int64(Date().timeIntervalSince1970) - 1000
        let later   = Int64(Date().timeIntervalSince1970)

        let entry1 = EntityEvolutionEntry(entityId: entity.id, fieldChanged: "field", newValue: "old",     createdAt: earlier)
        let entry2 = EntityEvolutionEntry(entityId: entity.id, fieldChanged: "field", newValue: "current", createdAt: later)

        try await graphStore.logEvolution(entry1)
        try await graphStore.logEvolution(entry2)

        let history = try await graphStore.fetchEntityHistory(entityId: entity.id)
        XCTAssertEqual(history.first?.newValue, "current", "Most recent entry should be first")
        XCTAssertEqual(history.last?.newValue,  "old",     "Oldest entry should be last")
    }

    func testFetchEntityHistoryForEntityWithNoEntriesReturnsEmpty() async throws {
        let entity = makeEntity(name: "NeverChanged")
        try await graphStore.createEntity(entity)

        let history = try await graphStore.fetchEntityHistory(entityId: entity.id)
        XCTAssertTrue(history.isEmpty)
    }

    func testEvolutionEntryPreservesAllFields() async throws {
        let entity = makeEntity(name: "TestEntity")
        try await graphStore.createEntity(entity)

        // Insert a parent memory row to satisfy FK constraint on source_memory_id.
        let memStore = MemoryStore(dbQueue: dbQueue)
        let parentMemory = Memory(type: .general, content: "parent memory for FK", importance: 0.5)
        try await memStore.create(parentMemory)

        let entry = EntityEvolutionEntry(
            entityId:       entity.id,
            fieldChanged:   "role",
            oldValue:       "junior",
            newValue:       "senior",
            reason:         "Promotion",
            sourceMemoryId: parentMemory.id
        )
        try await graphStore.logEvolution(entry)

        let history = try await graphStore.fetchEntityHistory(entityId: entity.id)
        let fetched = try XCTUnwrap(history.first)
        XCTAssertEqual(fetched.entityId,       entity.id)
        XCTAssertEqual(fetched.fieldChanged,   "role")
        XCTAssertEqual(fetched.oldValue,       "junior")
        XCTAssertEqual(fetched.newValue,       "senior")
        XCTAssertEqual(fetched.reason,         "Promotion")
        XCTAssertEqual(fetched.sourceMemoryId, parentMemory.id)
    }

    // MARK: - Merge Entities

    func testMergeEntitiesRedirectsRelationships() async throws {
        let source = makeEntity(name: "SourceEntity")
        let target = makeEntity(name: "TargetEntity")
        let other  = makeEntity(name: "OtherEntity")
        try await graphStore.createEntity(source)
        try await graphStore.createEntity(target)
        try await graphStore.createEntity(other)

        // source -- knows --> other
        let outbound = makeRelationship(source: source, target: other, type: .knows)
        // other -- manages --> source
        let inbound  = makeRelationship(source: other, target: source, type: .manages)
        try await graphStore.createRelationship(outbound)
        try await graphStore.createRelationship(inbound)

        try await graphStore.mergeEntities(sourceId: source.id, targetId: target.id)

        // source entity must be gone
        let deletedSource = try await graphStore.fetchEntity(id: source.id)
        XCTAssertNil(deletedSource, "Source entity should be deleted after merge")

        // target entity must still exist
        let survivingTarget = try await graphStore.fetchEntity(id: target.id)
        XCTAssertNotNil(survivingTarget)

        // Relationships should now point to target
        let targetRels = try await graphStore.fetchRelationships(entityId: target.id)
        XCTAssertEqual(targetRels.count, 2, "Both redirected relationships should be associated with target")
    }

    func testMergeEntitiesAppendsEvolutionLogEntry() async throws {
        let source = makeEntity(name: "Source")
        let target = makeEntity(name: "Target")
        try await graphStore.createEntity(source)
        try await graphStore.createEntity(target)

        try await graphStore.mergeEntities(sourceId: source.id, targetId: target.id)

        let history = try await graphStore.fetchEntityHistory(entityId: target.id)
        XCTAssertFalse(history.isEmpty, "Merge should leave an evolution log entry")
        let mergeEntry = try XCTUnwrap(history.first { $0.fieldChanged == "merge" })
        XCTAssertEqual(mergeEntry.oldValue, source.id)
        XCTAssertEqual(mergeEntry.newValue, target.id)
    }

    func testMergeEntitiesMovesEvolutionLogFromSource() async throws {
        let source = makeEntity(name: "Source")
        let target = makeEntity(name: "Target")
        try await graphStore.createEntity(source)
        try await graphStore.createEntity(target)

        let entry = EntityEvolutionEntry(entityId: source.id, fieldChanged: "name", newValue: "Renamed")
        try await graphStore.logEvolution(entry)

        try await graphStore.mergeEntities(sourceId: source.id, targetId: target.id)

        // The pre-existing entry should now belong to target
        let targetHistory = try await graphStore.fetchEntityHistory(entityId: target.id)
        XCTAssertTrue(targetHistory.contains { $0.fieldChanged == "name" },
                      "Source evolution entries should be moved to target after merge")
    }
}
