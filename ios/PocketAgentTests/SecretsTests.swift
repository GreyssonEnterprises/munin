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

/// Tests for the Keychain wrapper.
///
/// These run against the real simulator Keychain. Each test uses unique keys
/// prefixed with the test name to avoid collisions.
final class SecretsTests: XCTestCase {

    // MARK: - Helpers

    private func uniqueKey(_ suffix: String = "") -> String {
        "test_\(name)_\(suffix)"
    }

    override func tearDown() async throws {
        // Best-effort cleanup — ignore errors.
        try? Secrets.delete(key: uniqueKey("save"))
        try? Secrets.delete(key: uniqueKey("load"))
        try? Secrets.delete(key: uniqueKey("delete"))
        try? Secrets.delete(key: uniqueKey("overwrite"))
        try await super.tearDown()
    }

    // MARK: - Tests

    func testSaveAndLoad() throws {
        let key = uniqueKey("save")
        try Secrets.save(key: key, value: "sk-test-12345")
        let loaded = try Secrets.load(key: key)
        XCTAssertEqual(loaded, "sk-test-12345")
    }

    func testLoadMissingKeyReturnsNil() throws {
        let result = try Secrets.load(key: "pocket_agent_definitely_missing_\(UUID())")
        XCTAssertNil(result)
    }

    func testDeleteRemovesKey() throws {
        let key = uniqueKey("delete")
        try Secrets.save(key: key, value: "to-delete")
        try Secrets.delete(key: key)
        let result = try Secrets.load(key: key)
        XCTAssertNil(result)
    }

    func testDeleteNonExistentKeyDoesNotThrow() {
        XCTAssertNoThrow(try Secrets.delete(key: "pocket_agent_no_such_key_\(UUID())"))
    }

    func testOverwriteUpdatesValue() throws {
        let key = uniqueKey("overwrite")
        try Secrets.save(key: key, value: "original")
        try Secrets.save(key: key, value: "overwritten")
        let loaded = try Secrets.load(key: key)
        XCTAssertEqual(loaded, "overwritten")
    }

    func testSaveEmptyString() throws {
        let key = uniqueKey("empty")
        try Secrets.save(key: key, value: "")
        let loaded = try Secrets.load(key: key)
        XCTAssertEqual(loaded, "")
        try Secrets.delete(key: key)
    }

    func testSaveUnicodeValue() throws {
        let key = uniqueKey("unicode")
        let value = "こんにちは🔑"
        try Secrets.save(key: key, value: value)
        let loaded = try Secrets.load(key: key)
        XCTAssertEqual(loaded, value)
        try Secrets.delete(key: key)
    }
}
