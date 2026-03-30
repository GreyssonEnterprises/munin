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

// MARK: - MemoryStoreTests

final class MemoryStoreTests: XCTestCase {

    private var dbQueue: DatabaseQueue!
    private var memoryStore: MemoryStore!
    private var conversationStore: ConversationStore!

    override func setUp() async throws {
        try await super.setUp()
        dbQueue = try TestHelpers.makeDatabase()
        memoryStore = MemoryStore(dbQueue: dbQueue)
        conversationStore = ConversationStore(dbQueue: dbQueue)
    }

    override func tearDown() async throws {
        memoryStore = nil
        conversationStore = nil
        dbQueue = nil
        try await super.tearDown()
    }

    // MARK: - Helpers

    private func makeMemory(
        content: String = "Test fact",
        type: MemoryType = .general,
        importance: Double = 0.5,
        isVault: Bool = false,
        conversationId: String? = nil,
        embeddingBlob: Data? = nil
    ) -> Memory {
        Memory(
            type:                   type,
            content:                content,
            sourceConversationId:   conversationId,
            importance:             importance,
            isVault:                isVault,
            embeddingBlob:          embeddingBlob
        )
    }

    // MARK: - Create & Fetch by ID

    func testCreateAndFetch() async throws {
        let memory = makeMemory(content: "User likes coffee", type: .preference, importance: 0.8)
        try await memoryStore.create(memory)

        let fetched = try await memoryStore.fetch(id: memory.id)
        let f = try XCTUnwrap(fetched)
        XCTAssertEqual(f.id,         memory.id)
        XCTAssertEqual(f.content,    "User likes coffee")
        XCTAssertEqual(f.type,       .preference)
        XCTAssertEqual(f.importance, 0.8, accuracy: 0.001)
        XCTAssertFalse(f.isVault)
    }

    func testFetchReturnsNilForMissingId() async throws {
        let result = try await memoryStore.fetch(id: "does-not-exist")
        XCTAssertNil(result)
    }

    // MARK: - Fetch All

    func testFetchAllReturnsAllMemories() async throws {
        try await memoryStore.create(makeMemory(content: "A", importance: 0.3))
        try await memoryStore.create(makeMemory(content: "B", importance: 0.7))
        try await memoryStore.create(makeMemory(content: "C", importance: 0.5))

        let all = try await memoryStore.fetchAll()
        XCTAssertEqual(all.count, 3)
    }

    func testFetchAllSortedByImportanceDescending() async throws {
        try await memoryStore.create(makeMemory(content: "Low",    importance: 0.2))
        try await memoryStore.create(makeMemory(content: "High",   importance: 0.9))
        try await memoryStore.create(makeMemory(content: "Medium", importance: 0.5))

        let all = try await memoryStore.fetchAll()
        let contents = all.map(\.content)
        XCTAssertEqual(contents, ["High", "Medium", "Low"])
    }

    func testFetchAllOnEmptyDatabaseReturnsEmptyArray() async throws {
        let all = try await memoryStore.fetchAll()
        XCTAssertTrue(all.isEmpty)
    }

    // MARK: - Vault Filtering

    func testFetchVaultMemoriesReturnsOnlyVaultEntries() async throws {
        try await memoryStore.create(makeMemory(content: "Vault 1",   importance: 0.8, isVault: true))
        try await memoryStore.create(makeMemory(content: "Vault 2",   importance: 0.6, isVault: true))
        try await memoryStore.create(makeMemory(content: "NonVault",  importance: 0.9, isVault: false))

        let vault = try await memoryStore.fetchVaultMemories()
        XCTAssertEqual(vault.count, 2)
        XCTAssertTrue(vault.allSatisfy(\.isVault))
    }

    func testFetchVaultMemoriesSortedByImportanceDescending() async throws {
        try await memoryStore.create(makeMemory(content: "V-Low",  importance: 0.3, isVault: true))
        try await memoryStore.create(makeMemory(content: "V-High", importance: 0.9, isVault: true))

        let vault = try await memoryStore.fetchVaultMemories()
        XCTAssertEqual(vault.first?.content, "V-High")
        XCTAssertEqual(vault.last?.content,  "V-Low")
    }

    func testFetchNonVaultMemoriesExcludesVaultEntries() async throws {
        try await memoryStore.create(makeMemory(content: "Vault",    isVault: true))
        try await memoryStore.create(makeMemory(content: "NonVault", isVault: false))

        let nonVault = try await memoryStore.fetchNonVaultMemories()
        XCTAssertEqual(nonVault.count, 1)
        XCTAssertEqual(nonVault.first?.content, "NonVault")
        XCTAssertFalse(nonVault.first?.isVault ?? true)
    }

    func testFetchNonVaultMemoriesOnlyVaultInDBReturnsEmpty() async throws {
        try await memoryStore.create(makeMemory(isVault: true))
        try await memoryStore.create(makeMemory(isVault: true))

        let nonVault = try await memoryStore.fetchNonVaultMemories()
        XCTAssertTrue(nonVault.isEmpty)
    }

    // MARK: - Fetch by Type

    func testFetchByTypeFiltersCorrectly() async throws {
        try await memoryStore.create(makeMemory(content: "Pref",     type: .preference))
        try await memoryStore.create(makeMemory(content: "Personal", type: .personal))
        try await memoryStore.create(makeMemory(content: "Pref 2",   type: .preference))

        let prefs = try await memoryStore.fetchByType(.preference)
        XCTAssertEqual(prefs.count, 2)
        XCTAssertTrue(prefs.allSatisfy { $0.type == .preference })
    }

    func testFetchByTypeReturnsEmptyWhenNoneMatch() async throws {
        try await memoryStore.create(makeMemory(type: .general))

        let tech = try await memoryStore.fetchByType(.technical)
        XCTAssertTrue(tech.isEmpty)
    }

    // MARK: - Fetch by Conversation

    func testFetchByConversationFiltersCorrectly() async throws {
        // Insert real conversations to satisfy the FK constraint on source_conversation_id.
        let convA = try await TestHelpers.makeConversation(store: conversationStore, title: "A")
        let convB = try await TestHelpers.makeConversation(store: conversationStore, title: "B")

        try await memoryStore.create(makeMemory(content: "A1", conversationId: convA.id))
        try await memoryStore.create(makeMemory(content: "A2", conversationId: convA.id))
        try await memoryStore.create(makeMemory(content: "B1", conversationId: convB.id))

        let forA = try await memoryStore.fetchByConversation(convA.id)
        XCTAssertEqual(forA.count, 2)
        XCTAssertTrue(forA.allSatisfy { $0.sourceConversationId == convA.id })
    }

    func testFetchByConversationReturnsEmptyForUnknownConversation() async throws {
        // Insert a real conversation to satisfy FK, then query with a non-existent ID.
        let realConv = try await TestHelpers.makeConversation(store: conversationStore, title: "Real")
        try await memoryStore.create(makeMemory(conversationId: realConv.id))

        let result = try await memoryStore.fetchByConversation("non-existent-conv")
        XCTAssertTrue(result.isEmpty)
    }

    // MARK: - Search

    func testSearchMatchesSubstring() async throws {
        try await memoryStore.create(makeMemory(content: "User loves hiking"))
        try await memoryStore.create(makeMemory(content: "User hates early mornings"))
        try await memoryStore.create(makeMemory(content: "Prefers Python over Ruby"))

        let results = try await memoryStore.search(query: "User")
        XCTAssertEqual(results.count, 2)
        XCTAssertTrue(results.allSatisfy { $0.content.contains("User") })
    }

    func testSearchIsCaseInsensitiveLike() async throws {
        try await memoryStore.create(makeMemory(content: "User prefers DARK MODE"))

        // SQLite LIKE is case-insensitive for ASCII
        let upper = try await memoryStore.search(query: "dark")
        let lower = try await memoryStore.search(query: "DARK")
        XCTAssertEqual(upper.count, 1)
        XCTAssertEqual(lower.count, 1)
    }

    func testSearchReturnsEmptyWhenNoMatch() async throws {
        try await memoryStore.create(makeMemory(content: "Totally unrelated"))

        let results = try await memoryStore.search(query: "xyzzy-no-match")
        XCTAssertTrue(results.isEmpty)
    }

    func testSearchSortsByImportanceDescending() async throws {
        try await memoryStore.create(makeMemory(content: "Swift fact low",  importance: 0.2))
        try await memoryStore.create(makeMemory(content: "Swift fact high", importance: 0.9))

        let results = try await memoryStore.search(query: "Swift")
        XCTAssertEqual(results.first?.content, "Swift fact high")
    }

    // MARK: - Record Access

    func testRecordAccessIncrementsAccessCount() async throws {
        let memory = makeMemory()
        XCTAssertEqual(memory.accessCount, 0)
        try await memoryStore.create(memory)

        try await memoryStore.recordAccess(memory.id)

        let fetched = try await memoryStore.fetch(id: memory.id)
        XCTAssertEqual(fetched?.accessCount, 1)
    }

    func testRecordAccessUpdatesLastAccessed() async throws {
        let pastTimestamp = Int64(Date().timeIntervalSince1970) - 10_000
        let memory = Memory(
            content:      "Old access",
            lastAccessed: pastTimestamp
        )
        try await memoryStore.create(memory)

        let before = Int64(Date().timeIntervalSince1970)
        try await memoryStore.recordAccess(memory.id)

        let fetched = try await memoryStore.fetch(id: memory.id)
        XCTAssertGreaterThanOrEqual(fetched?.lastAccessed ?? 0, before)
    }

    func testRecordAccessMultipleTimesAccumulates() async throws {
        let memory = makeMemory()
        try await memoryStore.create(memory)

        try await memoryStore.recordAccess(memory.id)
        try await memoryStore.recordAccess(memory.id)
        try await memoryStore.recordAccess(memory.id)

        let fetched = try await memoryStore.fetch(id: memory.id)
        XCTAssertEqual(fetched?.accessCount, 3)
    }

    // MARK: - Set Vault

    func testSetVaultToTrue() async throws {
        let memory = makeMemory(isVault: false)
        try await memoryStore.create(memory)

        try await memoryStore.setVault(memory.id, isVault: true)

        let fetched = try await memoryStore.fetch(id: memory.id)
        XCTAssertTrue(fetched?.isVault ?? false)
    }

    func testSetVaultToFalse() async throws {
        let memory = makeMemory(isVault: true)
        try await memoryStore.create(memory)

        try await memoryStore.setVault(memory.id, isVault: false)

        let fetched = try await memoryStore.fetch(id: memory.id)
        XCTAssertFalse(fetched?.isVault ?? true)
    }

    // MARK: - Update Embedding

    func testUpdateEmbeddingStoresBlob() async throws {
        let memory = makeMemory()
        try await memoryStore.create(memory)

        let embedding = Data([0xDE, 0xAD, 0xBE, 0xEF])
        try await memoryStore.updateEmbedding(memory.id, embedding: embedding)

        let fetched = try await memoryStore.fetch(id: memory.id)
        XCTAssertEqual(fetched?.embeddingBlob, embedding)
    }

    func testUpdateEmbeddingReplacesExistingBlob() async throws {
        let original = Data([0x01, 0x02])
        let memory   = makeMemory(embeddingBlob: original)
        try await memoryStore.create(memory)

        let replacement = Data([0xFF, 0xFE, 0xFD])
        try await memoryStore.updateEmbedding(memory.id, embedding: replacement)

        let fetched = try await memoryStore.fetch(id: memory.id)
        XCTAssertEqual(fetched?.embeddingBlob, replacement)
    }

    // MARK: - Update

    func testUpdateModifiesContent() async throws {
        var memory = makeMemory(content: "Original content")
        try await memoryStore.create(memory)

        memory.content = "Updated content"
        try await memoryStore.update(memory)

        let fetched = try await memoryStore.fetch(id: memory.id)
        XCTAssertEqual(fetched?.content, "Updated content")
    }

    func testUpdateModifiesImportance() async throws {
        var memory = makeMemory(importance: 0.3)
        try await memoryStore.create(memory)

        memory.importance = 0.99
        try await memoryStore.update(memory)

        let fetched = try await memoryStore.fetch(id: memory.id)
        XCTAssertEqual(fetched?.importance ?? 0, 0.99, accuracy: 0.001)
    }

    // MARK: - Delete

    func testDeleteRemovesRecord() async throws {
        let memory = makeMemory()
        try await memoryStore.create(memory)

        let deleted = try await memoryStore.delete(memory.id)
        XCTAssertTrue(deleted)

        let fetched = try await memoryStore.fetch(id: memory.id)
        XCTAssertNil(fetched)
    }

    func testDeleteNonExistentReturnsFalse() async throws {
        let deleted = try await memoryStore.delete("non-existent-id")
        XCTAssertFalse(deleted)
    }

    // MARK: - Delete All

    func testDeleteAllRemovesAllRecords() async throws {
        try await memoryStore.create(makeMemory(content: "A"))
        try await memoryStore.create(makeMemory(content: "B"))
        try await memoryStore.create(makeMemory(content: "C"))

        try await memoryStore.deleteAll()

        let all = try await memoryStore.fetchAll()
        XCTAssertTrue(all.isEmpty)
    }

    func testDeleteAllOnEmptyDatabaseDoesNotThrow() async throws {
        // Should complete without error even when there is nothing to delete.
        try await memoryStore.deleteAll()
    }

    // MARK: - Count

    func testCountReturnsCorrectNumber() async throws {
        var count = try await memoryStore.count()
        XCTAssertEqual(count, 0)

        try await memoryStore.create(makeMemory())
        count = try await memoryStore.count()
        XCTAssertEqual(count, 1)

        try await memoryStore.create(makeMemory())
        count = try await memoryStore.count()
        XCTAssertEqual(count, 2)
    }

    func testCountAfterDeleteIsReduced() async throws {
        let m1 = makeMemory(content: "One")
        let m2 = makeMemory(content: "Two")
        try await memoryStore.create(m1)
        try await memoryStore.create(m2)

        try await memoryStore.delete(m1.id)
        let count = try await memoryStore.count()
        XCTAssertEqual(count, 1)
    }

    // MARK: - Embedding Presence Filtering

    func testFetchWithEmbeddingsReturnsOnlyEmbeddedMemories() async throws {
        let withBlob    = makeMemory(content: "Has embedding",  embeddingBlob: Data([0x01]))
        let withoutBlob = makeMemory(content: "No embedding",   embeddingBlob: nil)
        try await memoryStore.create(withBlob)
        try await memoryStore.create(withoutBlob)

        let result = try await memoryStore.fetchWithEmbeddings()
        XCTAssertEqual(result.count, 1)
        XCTAssertEqual(result.first?.content, "Has embedding")
    }

    func testFetchWithoutEmbeddingsReturnsOnlyNonEmbeddedMemories() async throws {
        let withBlob    = makeMemory(content: "Has embedding",  embeddingBlob: Data([0x02]))
        let withoutBlob = makeMemory(content: "No embedding",   embeddingBlob: nil)
        try await memoryStore.create(withBlob)
        try await memoryStore.create(withoutBlob)

        let result = try await memoryStore.fetchWithoutEmbeddings()
        XCTAssertEqual(result.count, 1)
        XCTAssertEqual(result.first?.content, "No embedding")
    }

    func testFetchWithEmbeddingsAllHaveBlobs() async throws {
        try await memoryStore.create(makeMemory(embeddingBlob: Data([0xAA])))
        try await memoryStore.create(makeMemory(embeddingBlob: Data([0xBB])))

        let result = try await memoryStore.fetchWithEmbeddings()
        XCTAssertEqual(result.count, 2)
        XCTAssertTrue(result.allSatisfy { $0.embeddingBlob != nil })
    }

    func testFetchWithoutEmbeddingsWhenAllHaveBlobsReturnsEmpty() async throws {
        try await memoryStore.create(makeMemory(embeddingBlob: Data([0x01])))
        try await memoryStore.create(makeMemory(embeddingBlob: Data([0x02])))

        let result = try await memoryStore.fetchWithoutEmbeddings()
        XCTAssertTrue(result.isEmpty)
    }
}
