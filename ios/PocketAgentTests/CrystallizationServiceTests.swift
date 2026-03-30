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
@testable import PocketAgent

// MARK: - MockCrystallizationEngine

/// In-memory engine that returns predetermined clusters and topics for testing.
final class MockCrystallizationEngine: CrystallizationEngine, @unchecked Sendable {

    var clusterResult: [(title: String, memories: [Memory])] = []
    var synthesizedTopics: [CrystalizedTopic] = []
    var crystallizeCallCount = 0
    var shouldThrowOnCluster = false
    var shouldThrowOnCrystallize = false

    func findRelatedClusters(
        memories: [Memory],
        minClusterSize: Int
    ) async throws -> [(title: String, memories: [Memory])] {
        if shouldThrowOnCluster {
            throw NSError(domain: "test", code: 1, userInfo: [NSLocalizedDescriptionKey: "Cluster failed"])
        }
        return clusterResult
    }

    func crystallize(
        title: String,
        memories: [Memory],
        existingTopic: CrystalizedTopic?,
        entities: [KnowledgeEntity]
    ) async throws -> CrystalizedTopic {
        if shouldThrowOnCrystallize {
            throw NSError(domain: "test", code: 2, userInfo: [NSLocalizedDescriptionKey: "Synthesis failed"])
        }
        crystallizeCallCount += 1
        if let existing = existingTopic {
            var updated = existing
            updated.content = "Updated: \(title)"
            updated.version += 1
            updated.lastSynthesized = Int64(Date().timeIntervalSince1970)
            return updated
        }
        return CrystalizedTopic(
            title: title,
            content: "Synthesized: \(title)",
            relatedMemoryIds: memories.map(\.id)
        )
    }
}

// MARK: - CrystallizationServiceTests

final class CrystallizationServiceTests: XCTestCase {

    private func makeMemory(id: String = UUID().uuidString, content: String) -> Memory {
        Memory(id: id, content: content)
    }

    private func makeService(
        memories: [Memory] = [],
        engine: MockCrystallizationEngine = MockCrystallizationEngine(),
        storageProvider: MockStorageProvider = MockStorageProvider(name: "Test"),
        config: CrystallizationConfig = CrystallizationConfig(isEnabled: true, autoThreshold: 3)
    ) async throws -> (CrystallizationService, MockCrystallizationEngine, MockStorageProvider) {
        let db = try AppDatabase.inMemory()
        let memoryStore = MemoryStore(dbQueue: db.dbQueue)
        let graphStore = KnowledgeGraphStore(dbQueue: db.dbQueue)

        for mem in memories {
            try await memoryStore.create(mem)
        }

        let storageManager = KnowledgeStorageManager(
            providers: [storageProvider]
        )

        let service = CrystallizationService(
            memoryStore: memoryStore,
            graphStore: graphStore,
            storageManager: storageManager,
            engine: engine,
            config: config
        )

        return (service, engine, storageProvider)
    }

    // MARK: - Tests

    func testCrystallizeCreatesNewTopics() async throws {
        let m1 = makeMemory(content: "User works at Red Hat")
        let m2 = makeMemory(content: "User prefers dark mode")

        let engine = MockCrystallizationEngine()
        engine.clusterResult = [
            (title: "Work", memories: [m1]),
            (title: "Preferences", memories: [m2])
        ]

        let (service, _, provider) = try await makeService(
            memories: [m1, m2],
            engine: engine,
            config: CrystallizationConfig(isEnabled: true, minClusterSize: 1)
        )

        let result = try await service.crystallize()

        XCTAssertEqual(result.topicsCreated, 2)
        XCTAssertEqual(result.topicsUpdated, 0)
        XCTAssertEqual(provider.count, 2)
    }

    func testCrystallizeUpdatesExistingTopic() async throws {
        let m1 = makeMemory(content: "User works at Red Hat")

        let engine = MockCrystallizationEngine()
        engine.clusterResult = [(title: "Work Life", memories: [m1])]

        let storageProvider = MockStorageProvider(name: "Test")
        // Pre-populate an existing topic with similar title.
        let existing = CrystalizedTopic(title: "Work Life", content: "Old content", version: 1)
        try await storageProvider.save(existing)

        let (service, _, _) = try await makeService(
            memories: [m1],
            engine: engine,
            storageProvider: storageProvider,
            config: CrystallizationConfig(isEnabled: true, minClusterSize: 1)
        )

        let result = try await service.crystallize()

        XCTAssertEqual(result.topicsCreated, 0)
        XCTAssertEqual(result.topicsUpdated, 1)

        let topics = try await storageProvider.listAll()
        // Updated topic should have version 2.
        let updatedTopic = topics.first { $0.id == existing.id }
        XCTAssertNotNil(updatedTopic)
        XCTAssertEqual(updatedTopic?.version, 2)
    }

    func testConcurrentCrystallizationIsIdempotent() async throws {
        let m1 = makeMemory(content: "Test memory")

        let engine = MockCrystallizationEngine()
        engine.clusterResult = [(title: "Test", memories: [m1])]

        let (service, eng, _) = try await makeService(
            memories: [m1],
            engine: engine,
            config: CrystallizationConfig(isEnabled: true, minClusterSize: 1)
        )

        // Fire two concurrent crystallization requests.
        async let r1 = service.crystallize()
        async let r2 = service.crystallize()

        let result1 = try await r1
        let result2 = try await r2

        // One should create topics, the other should be a no-op.
        let totalCreated = result1.topicsCreated + result2.topicsCreated
        XCTAssertEqual(totalCreated, 1, "Only one pass should create topics")
    }

    func testCrystallizeResetsCounter() async throws {
        UserDefaults.standard.set(15, forKey: "crystallization_pending_memory_count")

        let m1 = makeMemory(content: "Test")
        let engine = MockCrystallizationEngine()
        engine.clusterResult = [(title: "T", memories: [m1])]

        let (service, _, _) = try await makeService(
            memories: [m1],
            engine: engine,
            config: CrystallizationConfig(isEnabled: true, minClusterSize: 1)
        )

        _ = try await service.crystallize()

        let counter = await service.pendingMemoryCount
        XCTAssertEqual(counter, 0)
    }

    func testCrystallizeDoesNotResetCounterOnClusterFailure() async throws {
        UserDefaults.standard.set(10, forKey: "crystallization_pending_memory_count")

        let m1 = makeMemory(content: "Test")
        let engine = MockCrystallizationEngine()
        engine.shouldThrowOnCluster = true

        let (service, _, _) = try await makeService(
            memories: [m1],
            engine: engine
        )

        do {
            _ = try await service.crystallize()
            XCTFail("Should have thrown")
        } catch {
            // Expected.
        }

        let counter = await service.pendingMemoryCount
        XCTAssertEqual(counter, 10, "Counter should not be reset on failure")
    }

    func testRecordNewMemoryIncrementsCounter() async throws {
        UserDefaults.standard.set(0, forKey: "crystallization_pending_memory_count")

        let (service, _, _) = try await makeService()

        await service.recordNewMemory()
        await service.recordNewMemory()

        let counter = await service.pendingMemoryCount
        XCTAssertEqual(counter, 2)
    }

    func testCrystallizationResultCounts() async throws {
        let m1 = makeMemory(content: "Fact A")
        let m2 = makeMemory(content: "Fact B")
        let m3 = makeMemory(content: "Fact C")

        let engine = MockCrystallizationEngine()
        engine.clusterResult = [
            (title: "Group 1", memories: [m1, m2]),
            (title: "Group 2", memories: [m3])
        ]

        let (service, _, _) = try await makeService(
            memories: [m1, m2, m3],
            engine: engine,
            config: CrystallizationConfig(isEnabled: true, minClusterSize: 1)
        )

        let result = try await service.crystallize()

        XCTAssertEqual(result.topicsCreated, 2)
        XCTAssertEqual(result.memoriesProcessed, 3)
        XCTAssertGreaterThan(result.duration, 0)
    }

    func testNoMemoriesReturnsEmptyResult() async throws {
        let engine = MockCrystallizationEngine()
        let (service, _, _) = try await makeService(engine: engine)

        let result = try await service.crystallize()

        XCTAssertEqual(result.topicsCreated, 0)
        XCTAssertEqual(result.topicsUpdated, 0)
        XCTAssertEqual(result.memoriesProcessed, 0)
    }
}
