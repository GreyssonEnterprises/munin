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

// MARK: - LocalFileStorageTests

final class LocalFileStorageTests: XCTestCase {

    // MARK: - Setup / Teardown

    private var tempDirectory: URL!
    private var storage: LocalFileStorage!

    override func setUpWithError() throws {
        try super.setUpWithError()
        tempDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(
            at: tempDirectory,
            withIntermediateDirectories: true
        )
        storage = LocalFileStorage(rootDirectory: tempDirectory)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: tempDirectory)
        try super.tearDownWithError()
    }

    // MARK: - Helpers

    private func makeTopic(
        id: String = UUID().uuidString,
        title: String = "Test Topic",
        content: String = "Test content",
        lastSynthesized: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> CrystalizedTopic {
        CrystalizedTopic(
            id: id,
            title: title,
            content: content,
            lastSynthesized: lastSynthesized
        )
    }

    // MARK: - Save / Load Round-trip

    func testSaveAndLoadRoundTrip() async throws {
        let topic = makeTopic(id: "abc123", title: "Swift Concurrency", content: "Actors are cool")
        try await storage.save(topic)
        let loaded = try await storage.load(id: "abc123")
        let unwrapped = try XCTUnwrap(loaded)
        XCTAssertEqual(unwrapped.id, topic.id)
        XCTAssertEqual(unwrapped.title, topic.title)
        XCTAssertEqual(unwrapped.content, topic.content)
    }

    func testLoadNonexistentIdReturnsNil() async throws {
        let result = try await storage.load(id: "does-not-exist")
        XCTAssertNil(result)
    }

    // MARK: - ListAll

    func testListAllReturnsSortedByLastSynthesizedDescending() async throws {
        let older = makeTopic(id: "old", title: "Older", lastSynthesized: 1_000_000)
        let newer = makeTopic(id: "new", title: "Newer", lastSynthesized: 2_000_000)
        try await storage.save(older)
        try await storage.save(newer)

        let all = try await storage.listAll()
        XCTAssertEqual(all.count, 2)
        XCTAssertEqual(all[0].id, "new")
        XCTAssertEqual(all[1].id, "old")
    }

    func testListAllReturnsEmptyWhenNoTopics() async throws {
        let all = try await storage.listAll()
        XCTAssertTrue(all.isEmpty)
    }

    // MARK: - Delete

    func testDeleteReturnsTrueWhenExists() async throws {
        let topic = makeTopic(id: "del-me")
        try await storage.save(topic)
        let deleted = try await storage.delete(id: "del-me")
        XCTAssertTrue(deleted)
    }

    func testDeleteReturnsFalseWhenNotExists() async throws {
        let deleted = try await storage.delete(id: "ghost")
        XCTAssertFalse(deleted)
    }

    func testDeleteRemovesFileFromDisk() async throws {
        let topic = makeTopic(id: "bye")
        try await storage.save(topic)
        _ = try await storage.delete(id: "bye")
        let file = tempDirectory.appendingPathComponent("bye.json")
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
    }

    // MARK: - Search

    func testSearchMatchesTitleCaseInsensitive() async throws {
        try await storage.save(makeTopic(id: "t1", title: "Swift Actors", content: "concurrency"))
        try await storage.save(makeTopic(id: "t2", title: "Combine", content: "reactive"))
        let results = try await storage.search(query: "SWIFT")
        XCTAssertEqual(results.count, 1)
        XCTAssertEqual(results[0].id, "t1")
    }

    func testSearchMatchesContentCaseInsensitive() async throws {
        try await storage.save(makeTopic(id: "t1", title: "Memory", content: "Decay model"))
        try await storage.save(makeTopic(id: "t2", title: "Tools", content: "Calculator"))
        let results = try await storage.search(query: "decay")
        XCTAssertEqual(results.count, 1)
        XCTAssertEqual(results[0].id, "t1")
    }

    func testSearchReturnsEmptyWhenNoMatch() async throws {
        try await storage.save(makeTopic(id: "t1", title: "Alpha", content: "Beta"))
        let results = try await storage.search(query: "gamma")
        XCTAssertTrue(results.isEmpty)
    }

    // MARK: - Atomic Write

    func testSaveWritesJsonFileToDisk() async throws {
        let topic = makeTopic(id: "disk-check")
        try await storage.save(topic)
        let file = tempDirectory.appendingPathComponent("disk-check.json")
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))
        // Verify the file is valid JSON containing the id.
        let data = try Data(contentsOf: file)
        let json = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(json["id"] as? String, "disk-check")
    }

    // MARK: - Availability

    func testIsAvailableAlwaysReturnsTrue() async {
        let available = await storage.isAvailable
        XCTAssertTrue(available)
    }

    // MARK: - Directory Creation

    func testDirectoryCreatedOnSave() async throws {
        let nested = tempDirectory
            .appendingPathComponent("a", isDirectory: true)
            .appendingPathComponent("b", isDirectory: true)
        let nestedStorage = LocalFileStorage(rootDirectory: nested)
        let topic = makeTopic(id: "nested-test")
        try await nestedStorage.save(topic)
        XCTAssertTrue(FileManager.default.fileExists(atPath: nested.path))
    }
}
