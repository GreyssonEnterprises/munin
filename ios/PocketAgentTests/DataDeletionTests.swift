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

// MARK: - DataDeletionTests

/// Validates the store-level deletion APIs used by PrivacySettingsView's
/// "Delete All Data" and selective deletion flows.
final class DataDeletionTests: XCTestCase {

    private var dbQueue: DatabaseQueue!
    private var conversationStore: ConversationStore!
    private var messageStore: MessageStore!
    private var memoryStore: MemoryStore!
    private var knowledgeGraphStore: KnowledgeGraphStore!
    private var summaryStore: SummaryStore!
    private var auditStore: AuditStore!
    private var usageStore: UsageStore!

    override func setUp() async throws {
        try await super.setUp()
        dbQueue             = try TestHelpers.makeDatabase()
        conversationStore   = ConversationStore(dbQueue: dbQueue)
        messageStore        = MessageStore(dbQueue: dbQueue)
        memoryStore         = MemoryStore(dbQueue: dbQueue)
        knowledgeGraphStore = KnowledgeGraphStore(dbQueue: dbQueue)
        summaryStore        = SummaryStore(dbQueue: dbQueue)
        auditStore          = AuditStore(dbQueue: dbQueue)
        usageStore          = UsageStore(dbQueue: dbQueue)
    }

    override func tearDown() async throws {
        usageStore          = nil
        auditStore          = nil
        summaryStore        = nil
        knowledgeGraphStore = nil
        memoryStore         = nil
        messageStore        = nil
        conversationStore   = nil
        dbQueue             = nil
        try await super.tearDown()
    }

    // MARK: - Helpers

    private func makeConversation(title: String = "Chat") async throws -> Conversation {
        let conv = Conversation(title: title)
        try await conversationStore.create(conv)
        return conv
    }

    private func makeMessage(conversationId: String, content: String = "Hi") async throws -> Message {
        let msg = Message(conversationId: conversationId, role: .user, content: content)
        try await messageStore.create(msg)
        return msg
    }

    private func makeMemory(content: String = "Fact", isVault: Bool = false) async throws -> Memory {
        let mem = Memory(type: .general, content: content, importance: 0.5, isVault: isVault)
        try await memoryStore.create(mem)
        return mem
    }

    private func makeEntity(name: String = "Alice") async throws -> KnowledgeEntity {
        let entity = KnowledgeEntity(name: name, entityType: .person)
        try await knowledgeGraphStore.createEntity(entity)
        return entity
    }

    private func makeRelationship(sourceId: String, targetId: String) async throws {
        let rel = EntityRelationship(sourceEntityId: sourceId, targetEntityId: targetId, relationshipType: .knows)
        try await knowledgeGraphStore.createRelationship(rel)
    }

    private func makeAuditEntry(capability: DeviceCapability = .location) async throws {
        let entry = AuditEntry(capability: capability, toolName: "location", action: "allowed", detail: nil)
        try await auditStore.create(entry)
    }

    private func makeUsageRecord(conversationId: String) async throws {
        let record = UsageRecord(
            conversationId: conversationId,
            modelId: "gpt-4o",
            tokensIn: 10,
            tokensOut: 20,
            estimatedCost: 0.001
        )
        try await usageStore.insert(record)
    }

    // MARK: - ConversationStore.deleteAll

    func testDeleteAllConversationsRemovesAllRecords() async throws {
        try await makeConversation(title: "A")
        try await makeConversation(title: "B")
        try await makeConversation(title: "C")

        try await conversationStore.deleteAll()

        let remaining = try await conversationStore.fetchAll()
        XCTAssertTrue(remaining.isEmpty)
    }

    func testDeleteAllConversationsIsIdempotentOnEmptyDB() async throws {
        // Should not throw.
        try await conversationStore.deleteAll()
        try await conversationStore.deleteAll()
        let remaining = try await conversationStore.fetchAll()
        XCTAssertTrue(remaining.isEmpty)
    }

    // MARK: - ConversationStore.delete (selective)

    func testDeleteSingleConversationRemovesOnlyThat() async throws {
        let keep   = try await makeConversation(title: "Keep")
        let remove = try await makeConversation(title: "Remove")

        let deleted = try await conversationStore.delete(remove.id)
        XCTAssertTrue(deleted)

        let remaining = try await conversationStore.fetchAll()
        XCTAssertEqual(remaining.count, 1)
        XCTAssertEqual(remaining[0].id, keep.id)
    }

    func testDeleteNonExistentConversationReturnsFalse() async throws {
        let result = try await conversationStore.delete("non-existent-id")
        XCTAssertFalse(result)
    }

    // MARK: - MessageStore.fetchAll

    func testMessageStoreFetchAllReturnAllMessages() async throws {
        let conv = try await makeConversation()
        try await makeMessage(conversationId: conv.id, content: "Msg1")
        try await makeMessage(conversationId: conv.id, content: "Msg2")

        let all = try await messageStore.fetchAll()
        XCTAssertEqual(all.count, 2)
    }

    func testMessageStoreFetchAllEmptyReturnsEmpty() async throws {
        let all = try await messageStore.fetchAll()
        XCTAssertTrue(all.isEmpty)
    }

    // MARK: - MemoryStore.deleteAll

    func testDeleteAllMemoriesRemovesAllRecords() async throws {
        try await makeMemory(content: "Fact 1")
        try await makeMemory(content: "Fact 2")
        try await makeMemory(content: "Fact 3", isVault: true)

        try await memoryStore.deleteAll()

        let count = try await memoryStore.count()
        XCTAssertEqual(count, 0)
    }

    func testDeleteAllMemoriesIsIdempotent() async throws {
        try await memoryStore.deleteAll()
        try await memoryStore.deleteAll()
        let count = try await memoryStore.count()
        XCTAssertEqual(count, 0)
    }

    // MARK: - MemoryStore.delete (selective)

    func testDeleteSingleMemoryRemovesOnlyThat() async throws {
        let keep   = try await makeMemory(content: "Keep this")
        let remove = try await makeMemory(content: "Remove this")

        let deleted = try await memoryStore.delete(remove.id)
        XCTAssertTrue(deleted)

        let all = try await memoryStore.fetchAll()
        XCTAssertEqual(all.count, 1)
        XCTAssertEqual(all[0].id, keep.id)
    }

    func testDeleteNonExistentMemoryReturnsFalse() async throws {
        let result = try await memoryStore.delete("ghost-id")
        XCTAssertFalse(result)
    }

    func testDeleteAllLeavesVaultMemoryDeletable() async throws {
        // deleteAll() must remove vault memories too — the caller (PrivacySettingsView)
        // owns the nuclear-wipe responsibility; vault protection is only in selective deletion.
        let vault = try await makeMemory(content: "Vault secret", isVault: true)
        try await memoryStore.deleteAll()
        let fetched = try await memoryStore.fetch(id: vault.id)
        XCTAssertNil(fetched)
    }

    // MARK: - KnowledgeGraphStore.deleteAllEntities

    func testDeleteAllEntitiesRemovesEntities() async throws {
        try await makeEntity(name: "Alice")
        try await makeEntity(name: "Bob")

        try await knowledgeGraphStore.deleteAllEntities()

        let count = try await knowledgeGraphStore.entityCount()
        XCTAssertEqual(count, 0)
    }

    func testDeleteAllEntitiesRemovesRelationships() async throws {
        let alice = try await makeEntity(name: "Alice")
        let bob   = try await makeEntity(name: "Bob")
        try await makeRelationship(sourceId: alice.id, targetId: bob.id)

        try await knowledgeGraphStore.deleteAllEntities()

        let rels = try await knowledgeGraphStore.fetchAllRelationships()
        XCTAssertTrue(rels.isEmpty)
    }

    func testDeleteAllEntitiesIsIdempotent() async throws {
        try await knowledgeGraphStore.deleteAllEntities()
        try await knowledgeGraphStore.deleteAllEntities()
        let eCount = try await knowledgeGraphStore.entityCount()
        XCTAssertEqual(eCount, 0)
    }

    // MARK: - AuditStore.deleteAll

    func testDeleteAllAuditEntriesRemovesAllRecords() async throws {
        try await makeAuditEntry()
        try await makeAuditEntry(capability: .camera)

        try await auditStore.deleteAll()

        // Verify by fetching an impossibly wide time range.
        let entries = try await auditStore.fetchRange(from: 0, to: Int64.max)
        XCTAssertTrue(entries.isEmpty)
    }

    func testDeleteAllAuditEntriesIsIdempotent() async throws {
        try await auditStore.deleteAll()
        try await auditStore.deleteAll()
        let entries = try await auditStore.fetchRange(from: 0, to: Int64.max)
        XCTAssertTrue(entries.isEmpty)
    }

    // MARK: - UsageStore.deleteAll

    func testDeleteAllUsageRecordsRemovesAllRecords() async throws {
        let conv = try await makeConversation()
        try await makeUsageRecord(conversationId: conv.id)
        try await makeUsageRecord(conversationId: conv.id)

        try await usageStore.deleteAll()

        let all = try await usageStore.fetchAll()
        XCTAssertTrue(all.isEmpty)
    }

    func testDeleteAllUsageRecordsIsIdempotent() async throws {
        try await usageStore.deleteAll()
        try await usageStore.deleteAll()
        let all = try await usageStore.fetchAll()
        XCTAssertTrue(all.isEmpty)
    }

    // MARK: - Full GDPR Wipe Sequence

    func testFullWipeSequenceLeavesAllStoresEmpty() async throws {
        // Populate every store.
        let conv = try await makeConversation(title: "Wipe me")
        try await makeMessage(conversationId: conv.id)
        try await makeMemory(content: "Forget me")
        let alice = try await makeEntity(name: "Alice")
        let bob   = try await makeEntity(name: "Bob")
        try await makeRelationship(sourceId: alice.id, targetId: bob.id)
        try await makeAuditEntry()
        try await makeUsageRecord(conversationId: conv.id)

        // Execute wipe in the same order as PrivacySettingsView.performDeleteAll().
        try await memoryStore.deleteAll()
        try await knowledgeGraphStore.deleteAllEntities()
        try await summaryStore.deleteAll()
        try await auditStore.deleteAll()
        try await usageStore.deleteAll()
        try await conversationStore.deleteAll()

        // Assert all stores are empty.
        let memCount = try await memoryStore.count()
        XCTAssertEqual(memCount, 0)
        let entityCount = try await knowledgeGraphStore.entityCount()
        XCTAssertEqual(entityCount, 0)
        let rels = try await knowledgeGraphStore.fetchAllRelationships()
        XCTAssertTrue(rels.isEmpty)
        let auditEntries = try await auditStore.fetchRange(from: 0, to: Int64.max)
        XCTAssertTrue(auditEntries.isEmpty)
        let usageRecords = try await usageStore.fetchAll()
        XCTAssertTrue(usageRecords.isEmpty)
        let conversations = try await conversationStore.fetchAll()
        XCTAssertTrue(conversations.isEmpty)
        let messages = try await messageStore.fetchAll()
        XCTAssertTrue(messages.isEmpty)
    }
}
