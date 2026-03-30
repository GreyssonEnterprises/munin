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
import Foundation
@testable import PocketAgent

// MARK: - MockStorageProvider

/// In-memory storage provider for testing KnowledgeStorageManager.
final class MockStorageProvider: KnowledgeStorageProvider, @unchecked Sendable {

    let displayName: String
    private var store: [String: CrystalizedTopic] = [:]
    var available: Bool = true

    init(name: String) {
        self.displayName = name
    }

    var isAvailable: Bool {
        get async { available }
    }

    func save(_ topic: CrystalizedTopic) async throws {
        store[topic.id] = topic
    }

    func load(id: String) async throws -> CrystalizedTopic? {
        store[id]
    }

    func listAll() async throws -> [CrystalizedTopic] {
        store.values.sorted { $0.lastSynthesized > $1.lastSynthesized }
    }

    @discardableResult
    func delete(id: String) async throws -> Bool {
        if store.removeValue(forKey: id) != nil { return true }
        return false
    }

    func search(query: String) async throws -> [CrystalizedTopic] {
        let lower = query.lowercased()
        return store.values.filter {
            $0.title.lowercased().contains(lower) ||
            $0.content.lowercased().contains(lower)
        }
    }

    /// Number of stored topics (for assertion convenience).
    var count: Int { store.count }
}

// MARK: - KnowledgeStorageManagerTests

final class KnowledgeStorageManagerTests: XCTestCase {

    // MARK: - Helpers

    private func makeTopic(id: String, title: String = "T", content: String = "C") -> CrystalizedTopic {
        CrystalizedTopic(id: id, title: title, content: content)
    }

    // MARK: - Initialization

    func testActiveProviderDefaultsToFirstProvider() async {
        let p1 = MockStorageProvider(name: "Local")
        let p2 = MockStorageProvider(name: "iCloud")
        let mgr = KnowledgeStorageManager(providers: [p1, p2])
        let active = await mgr.activeProvider
        XCTAssertEqual(active.displayName, "Local")
    }

    // MARK: - CRUD Delegation

    func testSaveDelegatesToActiveProvider() async throws {
        let provider = MockStorageProvider(name: "Local")
        let mgr = KnowledgeStorageManager(providers: [provider])
        let topic = makeTopic(id: "s1")
        try await mgr.save(topic)
        XCTAssertEqual(provider.count, 1)
    }

    func testLoadDelegatesToActiveProvider() async throws {
        let provider = MockStorageProvider(name: "Local")
        let mgr = KnowledgeStorageManager(providers: [provider])
        let topic = makeTopic(id: "l1")
        try await provider.save(topic)
        let loaded = try await mgr.load(id: "l1")
        XCTAssertNotNil(loaded)
        XCTAssertEqual(loaded?.id, "l1")
    }

    func testListAllDelegatesToActiveProvider() async throws {
        let provider = MockStorageProvider(name: "Local")
        let mgr = KnowledgeStorageManager(providers: [provider])
        try await provider.save(makeTopic(id: "a"))
        try await provider.save(makeTopic(id: "b"))
        let all = try await mgr.listAll()
        XCTAssertEqual(all.count, 2)
    }

    func testDeleteDelegatesToActiveProvider() async throws {
        let provider = MockStorageProvider(name: "Local")
        let mgr = KnowledgeStorageManager(providers: [provider])
        let topic = makeTopic(id: "d1")
        try await provider.save(topic)
        let deleted = try await mgr.delete(id: "d1")
        XCTAssertTrue(deleted)
        XCTAssertEqual(provider.count, 0)
    }

    // MARK: - Migration

    func testSwitchProviderMigratesAllTopics() async throws {
        let source = MockStorageProvider(name: "Local")
        let destination = MockStorageProvider(name: "iCloud")
        let mgr = KnowledgeStorageManager(providers: [source, destination])

        // Pre-populate source.
        try await source.save(makeTopic(id: "m1", title: "Topic 1"))
        try await source.save(makeTopic(id: "m2", title: "Topic 2"))

        try await mgr.switchProvider(to: destination)

        // All data migrated to destination.
        let destTopics = try await destination.listAll()
        XCTAssertEqual(destTopics.count, 2)
        // Source should be empty after migration.
        let srcTopics = try await source.listAll()
        XCTAssertTrue(srcTopics.isEmpty)

        // Active provider should now be destination.
        let active = await mgr.activeProvider
        XCTAssertEqual(active.displayName, "iCloud")
    }

    func testSwitchProviderToSameProviderIsNoop() async throws {
        let provider = MockStorageProvider(name: "Local")
        let mgr = KnowledgeStorageManager(providers: [provider])
        // Switching to the same provider should not throw and should be a noop.
        try await mgr.switchProvider(to: provider)
        let active = await mgr.activeProvider
        XCTAssertEqual(active.displayName, "Local")
    }
}
