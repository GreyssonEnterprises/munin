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

// MARK: - ToolManifestTests

final class ToolManifestTests: XCTestCase {

    // MARK: - Validation

    func testValidManifest() throws {
        let manifest = ToolManifest(
            name: "test_tool",
            version: "1.0.0",
            description: "A test tool",
            parameters: "{\"type\":\"object\",\"properties\":{}}"
        )
        XCTAssertNoThrow(try manifest.validate())
    }

    func testInvalidName_TooShort() {
        let manifest = ToolManifest(name: "ab", version: "1.0.0", description: "Test", parameters: "{}")
        XCTAssertThrowsError(try manifest.validate()) { error in
            XCTAssertTrue(error.localizedDescription.contains("Invalid tool name"))
        }
    }

    func testInvalidName_UpperCase() {
        let manifest = ToolManifest(name: "MyTool", version: "1.0.0", description: "Test", parameters: "{}")
        XCTAssertThrowsError(try manifest.validate()) { error in
            XCTAssertTrue(error.localizedDescription.contains("Invalid tool name"))
        }
    }

    func testInvalidVersion() {
        let manifest = ToolManifest(name: "test_tool", version: "1.0", description: "Test", parameters: "{}")
        XCTAssertThrowsError(try manifest.validate()) { error in
            XCTAssertTrue(error.localizedDescription.contains("Invalid version"))
        }
    }

    func testEmptyDescription() {
        let manifest = ToolManifest(name: "test_tool", version: "1.0.0", description: "", parameters: "{}")
        XCTAssertThrowsError(try manifest.validate()) { error in
            XCTAssertTrue(error.localizedDescription.contains("Description"))
        }
    }

    func testInvalidParameters() {
        let manifest = ToolManifest(name: "test_tool", version: "1.0.0", description: "Test", parameters: "not json")
        XCTAssertThrowsError(try manifest.validate()) { error in
            XCTAssertTrue(error.localizedDescription.contains("Parameters"))
        }
    }

    func testTooManyTags() {
        let tags = (0...10).map { "tag\($0)" }
        let manifest = ToolManifest(name: "test_tool", version: "1.0.0", description: "Test", parameters: "{}", tags: tags)
        XCTAssertThrowsError(try manifest.validate()) { error in
            XCTAssertTrue(error.localizedDescription.contains("Too many tags"))
        }
    }

    func testTagTooLong() {
        let longTag = String(repeating: "a", count: 31)
        let manifest = ToolManifest(name: "test_tool", version: "1.0.0", description: "Test", parameters: "{}", tags: [longTag])
        XCTAssertThrowsError(try manifest.validate()) { error in
            XCTAssertTrue(error.localizedDescription.contains("exceeds"))
        }
    }

    // MARK: - Codable

    func testManifestEncodeDecode() throws {
        let manifest = ToolManifest(
            name: "test_tool",
            version: "1.0.0",
            description: "A test tool",
            author: ToolAuthor(name: "Tester"),
            license: "MIT",
            permissions: [.network],
            parameters: "{\"type\":\"object\"}",
            tags: ["test"]
        )

        let data = try JSONEncoder().encode(manifest)
        let decoded = try JSONDecoder().decode(ToolManifest.self, from: data)

        XCTAssertEqual(manifest, decoded)
    }
}

// MARK: - ToolStorageTests

final class ToolStorageTests: XCTestCase {

    func testSetAndGet() async throws {
        let storage = try ToolStorage.inMemory()
        await storage.set(key: "foo", value: "bar", toolName: "test_tool")
        let result = await storage.get(key: "foo", toolName: "test_tool")
        XCTAssertEqual(result, "bar")
    }

    func testIsolation() async throws {
        let storage = try ToolStorage.inMemory()
        await storage.set(key: "key", value: "value1", toolName: "tool_a")
        await storage.set(key: "key", value: "value2", toolName: "tool_b")

        let a = await storage.get(key: "key", toolName: "tool_a")
        let b = await storage.get(key: "key", toolName: "tool_b")
        XCTAssertEqual(a, "value1")
        XCTAssertEqual(b, "value2")
    }

    func testDelete() async throws {
        let storage = try ToolStorage.inMemory()
        await storage.set(key: "key", value: "value", toolName: "test_tool")
        await storage.delete(key: "key", toolName: "test_tool")
        let result = await storage.get(key: "key", toolName: "test_tool")
        XCTAssertNil(result)
    }

    func testDeleteAll() async throws {
        let storage = try ToolStorage.inMemory()
        await storage.set(key: "a", value: "1", toolName: "test_tool")
        await storage.set(key: "b", value: "2", toolName: "test_tool")
        await storage.deleteAll(toolName: "test_tool")

        let a = await storage.get(key: "a", toolName: "test_tool")
        let b = await storage.get(key: "b", toolName: "test_tool")
        XCTAssertNil(a)
        XCTAssertNil(b)
    }

    func testStorageUsed() async throws {
        let storage = try ToolStorage.inMemory()
        await storage.set(key: "hello", value: "world", toolName: "test_tool")
        let used = await storage.storageUsed(toolName: "test_tool")
        XCTAssertGreaterThan(used, 0)
    }
}

// MARK: - InstalledToolStoreTests

final class InstalledToolStoreTests: XCTestCase {

    private func makeStore() throws -> InstalledToolStore {
        let db = try AppDatabase.inMemory()
        return InstalledToolStore(dbQueue: db.dbQueue)
    }

    private func sampleManifest(name: String = "test_tool") -> ToolManifest {
        ToolManifest(
            name: name,
            version: "1.0.0",
            description: "A test tool",
            parameters: "{\"type\":\"object\"}"
        )
    }

    func testSaveAndFetch() throws {
        let store = try makeStore()
        let tool = try InstalledTool(manifest: sampleManifest())
        try store.save(tool)

        let fetched = try store.fetch(name: "test_tool")
        XCTAssertNotNil(fetched)
        XCTAssertEqual(fetched?.name, "test_tool")
        XCTAssertEqual(fetched?.version, "1.0.0")
        XCTAssertTrue(fetched?.enabled ?? false)
    }

    func testFetchAll() throws {
        let store = try makeStore()
        try store.save(try InstalledTool(manifest: sampleManifest(name: "aaa_tool")))
        try store.save(try InstalledTool(manifest: sampleManifest(name: "zzz_tool")))

        let all = try store.fetchAll()
        XCTAssertEqual(all.count, 2)
        XCTAssertEqual(all[0].name, "aaa_tool")
        XCTAssertEqual(all[1].name, "zzz_tool")
    }

    func testDelete() throws {
        let store = try makeStore()
        try store.save(try InstalledTool(manifest: sampleManifest()))
        let deleted = try store.delete(name: "test_tool")
        XCTAssertTrue(deleted)
        XCTAssertNil(try store.fetch(name: "test_tool"))
    }

    func testSetEnabled() throws {
        let store = try makeStore()
        try store.save(try InstalledTool(manifest: sampleManifest()))
        try store.setEnabled(false, name: "test_tool")

        let fetched = try store.fetch(name: "test_tool")
        XCTAssertEqual(fetched?.enabled, false)
    }

    func testSetRating() throws {
        let store = try makeStore()
        try store.save(try InstalledTool(manifest: sampleManifest()))
        try store.setRating(4, name: "test_tool")

        let fetched = try store.fetch(name: "test_tool")
        XCTAssertEqual(fetched?.userRating, 4)
    }

    func testRatingClamped() throws {
        let store = try makeStore()
        try store.save(try InstalledTool(manifest: sampleManifest()))
        try store.setRating(10, name: "test_tool")

        let fetched = try store.fetch(name: "test_tool")
        XCTAssertEqual(fetched?.userRating, 5)
    }

    func testIsInstalled() throws {
        let store = try makeStore()
        XCTAssertFalse(try store.isInstalled(name: "test_tool"))
        try store.save(try InstalledTool(manifest: sampleManifest()))
        XCTAssertTrue(try store.isInstalled(name: "test_tool"))
    }

    func testCount() throws {
        let store = try makeStore()
        XCTAssertEqual(try store.count(), 0)
        try store.save(try InstalledTool(manifest: sampleManifest()))
        XCTAssertEqual(try store.count(), 1)
    }
}

// MARK: - Example Tool Tests

final class UnitConverterToolTests: XCTestCase {

    private let tool = UnitConverterTool()

    func testCelsiusToFahrenheit() async throws {
        let storage = try ToolStorage.inMemory()
        let ctx = ToolContext(toolName: "unit_converter", storage: storage, networkAllowed: false)
        let result = try await tool.execute(
            arguments: ["value": 100.0, "from": "celsius", "to": "fahrenheit"],
            context: ctx
        )
        XCTAssertTrue(result.success)
        XCTAssertTrue(result.data.contains("212"))
    }

    func testMetersToFeet() async throws {
        let storage = try ToolStorage.inMemory()
        let ctx = ToolContext(toolName: "unit_converter", storage: storage, networkAllowed: false)
        let result = try await tool.execute(
            arguments: ["value": 1.0, "from": "meters", "to": "feet"],
            context: ctx
        )
        XCTAssertTrue(result.success)
        XCTAssertTrue(result.data.contains("3.28"))
    }

    func testKgToLbs() async throws {
        let storage = try ToolStorage.inMemory()
        let ctx = ToolContext(toolName: "unit_converter", storage: storage, networkAllowed: false)
        let result = try await tool.execute(
            arguments: ["value": 1.0, "from": "kg", "to": "lbs"],
            context: ctx
        )
        XCTAssertTrue(result.success)
        XCTAssertTrue(result.data.contains("2.20"))
    }

    func testInvalidConversion() async throws {
        let storage = try ToolStorage.inMemory()
        let ctx = ToolContext(toolName: "unit_converter", storage: storage, networkAllowed: false)
        let result = try await tool.execute(
            arguments: ["value": 1.0, "from": "kg", "to": "celsius"],
            context: ctx
        )
        XCTAssertFalse(result.success)
    }

    func testMissingArguments() async throws {
        let storage = try ToolStorage.inMemory()
        let ctx = ToolContext(toolName: "unit_converter", storage: storage, networkAllowed: false)
        let result = try await tool.execute(arguments: [:], context: ctx)
        XCTAssertFalse(result.success)
    }

    func testManifestValid() throws {
        XCTAssertNoThrow(try tool.manifest.validate())
    }
}

final class RandomNumberToolTests: XCTestCase {

    private let tool = RandomNumberTool()

    func testDefaultRange() async throws {
        let storage = try ToolStorage.inMemory()
        let ctx = ToolContext(toolName: "random_number", storage: storage, networkAllowed: false)
        let result = try await tool.execute(arguments: [:], context: ctx)
        XCTAssertTrue(result.success)
        XCTAssertTrue(result.data.contains("result"))
    }

    func testCustomRange() async throws {
        let storage = try ToolStorage.inMemory()
        let ctx = ToolContext(toolName: "random_number", storage: storage, networkAllowed: false)
        let result = try await tool.execute(
            arguments: ["min": 5.0, "max": 5.0],
            context: ctx
        )
        XCTAssertTrue(result.success)
        XCTAssertTrue(result.data.contains("5"))
    }

    func testMultipleResults() async throws {
        let storage = try ToolStorage.inMemory()
        let ctx = ToolContext(toolName: "random_number", storage: storage, networkAllowed: false)
        let result = try await tool.execute(
            arguments: ["count": 5],
            context: ctx
        )
        XCTAssertTrue(result.success)
        XCTAssertTrue(result.data.contains("results"))
        XCTAssertTrue(result.data.contains("\"count\": 5"))
    }

    func testMinGreaterThanMax() async throws {
        let storage = try ToolStorage.inMemory()
        let ctx = ToolContext(toolName: "random_number", storage: storage, networkAllowed: false)
        let result = try await tool.execute(
            arguments: ["min": 10.0, "max": 5.0],
            context: ctx
        )
        XCTAssertFalse(result.success)
    }

    func testManifestValid() throws {
        XCTAssertNoThrow(try tool.manifest.validate())
    }
}

final class TextTransformToolTests: XCTestCase {

    private let tool = TextTransformTool()

    func testUppercase() async throws {
        let storage = try ToolStorage.inMemory()
        let ctx = ToolContext(toolName: "text_transform", storage: storage, networkAllowed: false)
        let result = try await tool.execute(
            arguments: ["text": "hello", "operation": "uppercase"],
            context: ctx
        )
        XCTAssertTrue(result.success)
        XCTAssertTrue(result.data.contains("HELLO"))
    }

    func testLowercase() async throws {
        let storage = try ToolStorage.inMemory()
        let ctx = ToolContext(toolName: "text_transform", storage: storage, networkAllowed: false)
        let result = try await tool.execute(
            arguments: ["text": "HELLO", "operation": "lowercase"],
            context: ctx
        )
        XCTAssertTrue(result.success)
        XCTAssertTrue(result.data.contains("hello"))
    }

    func testWordCount() async throws {
        let storage = try ToolStorage.inMemory()
        let ctx = ToolContext(toolName: "text_transform", storage: storage, networkAllowed: false)
        let result = try await tool.execute(
            arguments: ["text": "hello world foo", "operation": "word_count"],
            context: ctx
        )
        XCTAssertTrue(result.success)
        XCTAssertTrue(result.data.contains("3"))
    }

    func testReverse() async throws {
        let storage = try ToolStorage.inMemory()
        let ctx = ToolContext(toolName: "text_transform", storage: storage, networkAllowed: false)
        let result = try await tool.execute(
            arguments: ["text": "abc", "operation": "reverse"],
            context: ctx
        )
        XCTAssertTrue(result.success)
        XCTAssertTrue(result.data.contains("cba"))
    }

    func testSlug() async throws {
        let storage = try ToolStorage.inMemory()
        let ctx = ToolContext(toolName: "text_transform", storage: storage, networkAllowed: false)
        let result = try await tool.execute(
            arguments: ["text": "Hello World!", "operation": "slug"],
            context: ctx
        )
        XCTAssertTrue(result.success)
        XCTAssertTrue(result.data.contains("hello-world"))
    }

    func testUnknownOperation() async throws {
        let storage = try ToolStorage.inMemory()
        let ctx = ToolContext(toolName: "text_transform", storage: storage, networkAllowed: false)
        let result = try await tool.execute(
            arguments: ["text": "test", "operation": "encrypt"],
            context: ctx
        )
        XCTAssertFalse(result.success)
    }

    func testMissingArguments() async throws {
        let storage = try ToolStorage.inMemory()
        let ctx = ToolContext(toolName: "text_transform", storage: storage, networkAllowed: false)
        let result = try await tool.execute(arguments: [:], context: ctx)
        XCTAssertFalse(result.success)
    }

    func testManifestValid() throws {
        XCTAssertNoThrow(try tool.manifest.validate())
    }
}

// MARK: - MarketplaceTool Bridge Tests

final class MarketplaceToolBridgeTests: XCTestCase {

    func testBridgeExecutesProvider() async throws {
        let tool = UnitConverterTool()
        let storage = try ToolStorage.inMemory()

        let bridge = MarketplaceTool(
            provider: tool,
            contextFactory: { name in
                ToolContext(toolName: name, storage: storage, networkAllowed: false)
            }
        )

        XCTAssertEqual(bridge.name, "unit_converter")
        XCTAssertFalse(bridge.description.isEmpty)

        let result = try await bridge.execute(
            arguments: "{\"value\": 0, \"from\": \"celsius\", \"to\": \"fahrenheit\"}"
        )
        XCTAssertTrue(result.contains("32"))
    }

    func testBridgeHandlesError() async throws {
        let tool = UnitConverterTool()
        let storage = try ToolStorage.inMemory()

        let bridge = MarketplaceTool(
            provider: tool,
            contextFactory: { name in
                ToolContext(toolName: name, storage: storage, networkAllowed: false)
            }
        )

        let result = try await bridge.execute(arguments: "{}")
        XCTAssertTrue(result.contains("Error"))
    }
}

// MARK: - ToolContext Tests

final class ToolContextTests: XCTestCase {

    func testNetworkNotAllowed() async throws {
        let storage = try ToolStorage.inMemory()
        let ctx = ToolContext(toolName: "test", storage: storage, networkAllowed: false)

        do {
            _ = try await ctx.fetch(url: URL(string: "https://example.com")!)
            XCTFail("Should have thrown")
        } catch let error as ToolContextError {
            XCTAssertTrue(error.localizedDescription.contains("not allowed"))
        }
    }

    func testStorageViaContext() async throws {
        let storage = try ToolStorage.inMemory()
        let ctx = ToolContext(toolName: "test", storage: storage, networkAllowed: false)

        await ctx.set("key", value: "value")
        let result = await ctx.get("key")
        XCTAssertEqual(result, "value")
    }
}

// MARK: - CatalogEntry Tests

final class CatalogEntryTests: XCTestCase {

    func testCodable() throws {
        let entry = CatalogEntry(
            manifest: ToolManifest(
                name: "test_tool",
                version: "1.0.0",
                description: "A test",
                parameters: "{}"
            ),
            rating: 4.5,
            ratingCount: 100,
            installCount: 1000,
            featured: true,
            category: .utilities
        )

        let data = try JSONEncoder().encode(entry)
        let decoded = try JSONDecoder().decode(CatalogEntry.self, from: data)

        XCTAssertEqual(decoded.manifest.name, "test_tool")
        XCTAssertEqual(decoded.rating, 4.5)
        XCTAssertEqual(decoded.category, .utilities)
        XCTAssertEqual(decoded.featured, true)
    }

    func testIdentifiable() {
        let entry = CatalogEntry(
            manifest: ToolManifest(name: "my_tool", version: "1.0.0", description: "Test", parameters: "{}"),
            category: .fun
        )
        XCTAssertEqual(entry.id, "my_tool")
    }
}
