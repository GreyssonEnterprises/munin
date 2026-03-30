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

/// Tests for ``DecayAwareMemoryRetriever`` and ``MemoryFormatter``.
final class MemoryRetrieverTests: XCTestCase {

    private var dbQueue: DatabaseQueue!
    private var memoryStore: MemoryStore!
    private var graphStore: KnowledgeGraphStore!

    override func setUp() async throws {
        dbQueue = try TestHelpers.makeDatabase()
        memoryStore = MemoryStore(dbQueue: dbQueue)
        graphStore = KnowledgeGraphStore(dbQueue: dbQueue)
    }

    override func tearDown() async throws {
        dbQueue = nil
        memoryStore = nil
        graphStore = nil
    }

    // MARK: - DecayAwareMemoryRetriever

    func testRetrieveReturnsEmptyWhenNoMemories() async throws {
        let retriever = DecayAwareMemoryRetriever(memoryStore: memoryStore)
        let results = try await retriever.retrieve(
            query: "hello",
            limit: 10,
            minRelevance: 0.0,
            includeVault: true,
            includeGraphContext: false
        )
        XCTAssertTrue(results.isEmpty)
    }

    func testRetrieveReturnsVaultMemoriesFirst() async throws {
        let vault = Memory(type: .personal, content: "Allergic to peanuts", importance: 0.9, isVault: true)
        let regular = Memory(type: .preference, content: "Likes blue color", importance: 0.5, isVault: false)
        try await memoryStore.create(vault)
        try await memoryStore.create(regular)

        let retriever = DecayAwareMemoryRetriever(memoryStore: memoryStore)
        let results = try await retriever.retrieve(
            query: "blue color",
            limit: 10,
            minRelevance: 0.0,
            includeVault: true,
            includeGraphContext: false
        )

        XCTAssertGreaterThanOrEqual(results.count, 1)
        // Vault memories should come first.
        XCTAssertTrue(results[0].isVault)
        XCTAssertEqual(results[0].memory.content, "Allergic to peanuts")
    }

    func testRetrieveExcludesVaultWhenNotRequested() async throws {
        let vault = Memory(type: .personal, content: "Secret info", importance: 0.9, isVault: true)
        let regular = Memory(type: .general, content: "General info about weather", importance: 0.5)
        try await memoryStore.create(vault)
        try await memoryStore.create(regular)

        let retriever = DecayAwareMemoryRetriever(memoryStore: memoryStore)
        let results = try await retriever.retrieve(
            query: "weather",
            limit: 10,
            minRelevance: 0.0,
            includeVault: false,
            includeGraphContext: false
        )

        XCTAssertTrue(results.allSatisfy { !$0.isVault })
    }

    func testRetrieveRespectsLimit() async throws {
        for i in 0..<10 {
            let mem = Memory(type: .general, content: "Memory item \(i) about coding", importance: 0.5)
            try await memoryStore.create(mem)
        }

        let retriever = DecayAwareMemoryRetriever(memoryStore: memoryStore)
        let results = try await retriever.retrieve(
            query: "coding",
            limit: 3,
            minRelevance: 0.0,
            includeVault: false,
            includeGraphContext: false
        )

        XCTAssertLessThanOrEqual(results.count, 3)
    }

    func testRetrieveFiltersbyMinRelevance() async throws {
        let lowImportance = Memory(type: .general, content: "Unrelated trivia", importance: 0.01)
        try await memoryStore.create(lowImportance)

        let retriever = DecayAwareMemoryRetriever(memoryStore: memoryStore)
        let results = try await retriever.retrieve(
            query: "something completely different",
            limit: 10,
            minRelevance: 0.5,
            includeVault: false,
            includeGraphContext: false
        )

        // With keyword fallback and no matches, low importance should be filtered out.
        for result in results {
            XCTAssertGreaterThanOrEqual(result.relevanceScore, 0.5)
        }
    }

    func testRetrieveKeywordMatchBoostsScore() async throws {
        let matching = Memory(type: .preference, content: "Prefers dark mode in all apps", importance: 0.5)
        let nonMatching = Memory(type: .general, content: "Random unrelated content here", importance: 0.5)
        try await memoryStore.create(matching)
        try await memoryStore.create(nonMatching)

        let retriever = DecayAwareMemoryRetriever(memoryStore: memoryStore)
        let results = try await retriever.retrieve(
            query: "dark mode",
            limit: 10,
            minRelevance: 0.0,
            includeVault: false,
            includeGraphContext: false
        )

        // The matching memory should have a higher score due to keyword match.
        if results.count >= 2 {
            let matchingResult = results.first { $0.memory.content.contains("dark mode") }
            let nonMatchingResult = results.first { $0.memory.content.contains("Random") }
            if let m = matchingResult, let n = nonMatchingResult {
                XCTAssertGreaterThan(m.relevanceScore, n.relevanceScore)
            }
        }
    }

    func testRetrieveRecordsAccess() async throws {
        let mem = Memory(type: .general, content: "Test memory for access", importance: 0.5)
        try await memoryStore.create(mem)

        let retriever = DecayAwareMemoryRetriever(memoryStore: memoryStore)
        _ = try await retriever.retrieve(
            query: "test access",
            limit: 10,
            minRelevance: 0.0,
            includeVault: false,
            includeGraphContext: false
        )

        // Verify access was recorded.
        let updated = try await memoryStore.fetch(id: mem.id)
        XCTAssertNotNil(updated)
        XCTAssertGreaterThan(updated!.accessCount, 0)
    }

    func testRetrieveWithGraphContextBoostsEntityMentions() async throws {
        let entity = KnowledgeEntity(name: "Swift", entityType: .concept)
        try await graphStore.createEntity(entity)

        let mem = Memory(type: .technical, content: "Uses Swift for iOS development", importance: 0.5)
        try await memoryStore.create(mem)

        let retriever = DecayAwareMemoryRetriever(memoryStore: memoryStore, graphStore: graphStore)
        let results = try await retriever.retrieve(
            query: "development",
            limit: 10,
            minRelevance: 0.0,
            includeVault: false,
            includeGraphContext: true
        )

        XCTAssertFalse(results.isEmpty)
    }

    func testRetrieveVaultMemoriesAlwaysReturnedRegardlessOfRelevance() async throws {
        let vault = Memory(type: .personal, content: "Blood type is O+", importance: 0.9, isVault: true)
        try await memoryStore.create(vault)

        let retriever = DecayAwareMemoryRetriever(memoryStore: memoryStore)
        let results = try await retriever.retrieve(
            query: "totally unrelated query about weather",
            limit: 10,
            minRelevance: 0.99,
            includeVault: true,
            includeGraphContext: false
        )

        // Vault memories bypass minRelevance threshold.
        let vaultResults = results.filter { $0.isVault }
        XCTAssertEqual(vaultResults.count, 1)
        XCTAssertEqual(vaultResults[0].relevanceScore, 1.0)
    }

    // MARK: - MemoryFormatter

    func testFormatterReturnsEmptyStringForNoMemories() {
        let formatter = MemoryFormatter()
        let result = formatter.formatForContext(memories: [], budget: 1000)
        XCTAssertEqual(result, "")
    }

    func testFormatterIncludesVaultPrefix() {
        let formatter = MemoryFormatter()
        let scored = ScoredMemory(
            memory: Memory(type: .personal, content: "Allergic to peanuts", importance: 0.9, isVault: true),
            relevanceScore: 1.0,
            isVault: true
        )
        let result = formatter.formatForContext(memories: [scored], budget: 1000)
        XCTAssertTrue(result.contains("🔒"))
        XCTAssertTrue(result.contains("Allergic to peanuts"))
    }

    func testFormatterIncludesRelevancePercentage() {
        let formatter = MemoryFormatter()
        let scored = ScoredMemory(
            memory: Memory(type: .preference, content: "Likes blue", importance: 0.5),
            relevanceScore: 0.75,
            isVault: false
        )
        let result = formatter.formatForContext(memories: [scored], budget: 1000)
        XCTAssertTrue(result.contains("relevance: 75%"))
    }

    func testFormatterRespectsTokenBudget() {
        let formatter = MemoryFormatter()
        var memories: [ScoredMemory] = []
        for i in 0..<50 {
            memories.append(ScoredMemory(
                memory: Memory(type: .general, content: "Memory content number \(i) with some extra text for length"),
                relevanceScore: 0.5,
                isVault: false
            ))
        }

        let result = formatter.formatForContext(memories: memories, budget: 50)
        let tokens = ContextManager.estimateTokens(result)
        XCTAssertLessThanOrEqual(tokens, 55) // Small buffer for estimate imprecision
    }

    func testFormatterIncludesGraphContextSection() {
        let formatter = MemoryFormatter()
        let scored = ScoredMemory(
            memory: Memory(type: .personal, content: "Works at Acme"),
            relevanceScore: 0.8,
            isVault: false
        )
        let entity = KnowledgeEntity(name: "Acme Corp", entityType: .project)
        let graphEntry = GraphContextEntry(entity: entity, relatedEntityNames: ["Engineering", "Product"])

        let result = formatter.formatForContext(
            memories: [scored],
            graphContext: [graphEntry],
            budget: 2000
        )

        XCTAssertTrue(result.contains("Related Context"))
        XCTAssertTrue(result.contains("Acme Corp"))
        XCTAssertTrue(result.contains("Engineering"))
    }

    func testFormatterHeaderPresent() {
        let formatter = MemoryFormatter()
        let scored = ScoredMemory(
            memory: Memory(type: .general, content: "Test"),
            relevanceScore: 0.5,
            isVault: false
        )
        let result = formatter.formatForContext(memories: [scored], budget: 1000)
        XCTAssertTrue(result.contains("What you know about the user"))
    }

    // MARK: - ScoredMemory

    func testScoredMemoryProperties() {
        let mem = Memory(type: .personal, content: "Test", importance: 0.8, isVault: true)
        let scored = ScoredMemory(memory: mem, relevanceScore: 0.95, isVault: true)
        XCTAssertEqual(scored.relevanceScore, 0.95)
        XCTAssertTrue(scored.isVault)
        XCTAssertEqual(scored.memory.content, "Test")
    }
}
