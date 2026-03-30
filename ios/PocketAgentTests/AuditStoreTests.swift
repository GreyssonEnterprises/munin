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

final class AuditStoreTests: XCTestCase {

    private var dbQueue: DatabaseQueue!
    private var store: AuditStore!

    override func setUp() async throws {
        try await super.setUp()
        dbQueue = try TestHelpers.makeDatabase()
        store = AuditStore(dbQueue: dbQueue)
    }

    override func tearDown() async throws {
        store = nil
        dbQueue = nil
        try await super.tearDown()
    }

    // MARK: - Helpers

    private func makeEntry(
        capability: DeviceCapability = .calendar,
        toolName: String = "CalendarTool",
        action: String = "allowed",
        createdAt: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> AuditEntry {
        AuditEntry(
            capability: capability,
            toolName: toolName,
            action: action,
            createdAt: createdAt
        )
    }

    // MARK: - Tests

    func testCreateAndFetchRange() async throws {
        let now = Int64(Date().timeIntervalSince1970)
        let entry = makeEntry(createdAt: now)
        try await store.create(entry)

        let fetched = try await store.fetchRange(from: now - 60, to: now + 60)
        XCTAssertEqual(fetched.count, 1)
        XCTAssertEqual(fetched.first?.id, entry.id)
    }

    func testFetchRangeExcludesOutsideBounds() async throws {
        let now = Int64(Date().timeIntervalSince1970)
        let old = makeEntry(createdAt: now - 1000)
        let recent = makeEntry(createdAt: now)
        try await store.create(old)
        try await store.create(recent)

        let fetched = try await store.fetchRange(from: now - 500, to: now + 60)
        XCTAssertEqual(fetched.count, 1)
        XCTAssertEqual(fetched.first?.id, recent.id)
    }

    func testFetchRangeReturnsMostRecentFirst() async throws {
        let base = Int64(Date().timeIntervalSince1970)
        let e1 = makeEntry(createdAt: base)
        let e2 = makeEntry(createdAt: base + 10)
        let e3 = makeEntry(createdAt: base + 20)
        try await store.create(e1)
        try await store.create(e2)
        try await store.create(e3)

        let fetched = try await store.fetchRange(from: base - 60, to: base + 60)
        XCTAssertEqual(fetched.map(\.id), [e3.id, e2.id, e1.id])
    }

    func testFetchByCapability() async throws {
        let calEntry = makeEntry(capability: .calendar)
        let locEntry = makeEntry(capability: .location)
        try await store.create(calEntry)
        try await store.create(locEntry)

        let calFetched = try await store.fetchByCapability(.calendar)
        XCTAssertEqual(calFetched.count, 1)
        XCTAssertEqual(calFetched.first?.capability, DeviceCapability.calendar.rawValue)

        let locFetched = try await store.fetchByCapability(.location)
        XCTAssertEqual(locFetched.count, 1)
    }

    func testFetchByCapabilityLimit() async throws {
        for i in 0..<10 {
            let entry = makeEntry(capability: .camera, createdAt: Int64(Date().timeIntervalSince1970) + Int64(i))
            try await store.create(entry)
        }

        let fetched = try await store.fetchByCapability(.camera, limit: 5)
        XCTAssertEqual(fetched.count, 5)
    }

    func testDeleteOlderThan() async throws {
        let now = Int64(Date().timeIntervalSince1970)
        let old = makeEntry(createdAt: now - 200)
        let recent = makeEntry(createdAt: now)
        try await store.create(old)
        try await store.create(recent)

        try await store.deleteOlderThan(now - 100)

        let all = try await store.fetchRange(from: 0, to: now + 1)
        XCTAssertEqual(all.count, 1)
        XCTAssertEqual(all.first?.id, recent.id)
    }

    func testDeleteOlderThanLeavesTableEmptyWhenAllOld() async throws {
        let now = Int64(Date().timeIntervalSince1970)
        try await store.create(makeEntry(createdAt: now - 500))
        try await store.create(makeEntry(createdAt: now - 400))

        try await store.deleteOlderThan(now)

        let all = try await store.fetchRange(from: 0, to: now + 1)
        XCTAssertTrue(all.isEmpty)
    }

    func testAuditEntryStoresAllFields() async throws {
        let now = Int64(Date().timeIntervalSince1970)
        let entry = AuditEntry(
            capability: .contacts,
            toolName: "ContactSearch",
            action: "denied",
            detail: "User tapped Deny",
            conversationId: "conv-123",
            createdAt: now
        )
        try await store.create(entry)

        let fetched = try await store.fetchByCapability(.contacts)
        XCTAssertEqual(fetched.first?.toolName, "ContactSearch")
        XCTAssertEqual(fetched.first?.action, "denied")
        XCTAssertEqual(fetched.first?.detail, "User tapped Deny")
        XCTAssertEqual(fetched.first?.conversationId, "conv-123")
    }
}
