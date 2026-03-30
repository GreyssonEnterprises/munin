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

final class PermissionStoreTests: XCTestCase {

    private var dbQueue: DatabaseQueue!
    private var store: PermissionStore!

    override func setUp() async throws {
        try await super.setUp()
        dbQueue = try TestHelpers.makeDatabase()
        store = PermissionStore(dbQueue: dbQueue)
    }

    override func tearDown() async throws {
        store = nil
        dbQueue = nil
        try await super.tearDown()
    }

    // MARK: - Tests

    func testUpsertAndFetchByCapability() async throws {
        let record = PermissionRecord(capability: .calendar)
        try await store.upsert(record)

        let fetched = try await store.fetchByCapability(.calendar)
        XCTAssertNotNil(fetched)
        XCTAssertEqual(fetched?.capability, DeviceCapability.calendar.rawValue)
        XCTAssertEqual(fetched?.inAppPreference, .askEachTime)
        XCTAssertEqual(fetched?.approvalCount, 0)
    }

    func testFetchByCapabilityReturnsNilWhenMissing() async throws {
        let fetched = try await store.fetchByCapability(.contacts)
        XCTAssertNil(fetched)
    }

    func testUpsertUpdatesExistingRecord() async throws {
        var record = PermissionRecord(capability: .location)
        try await store.upsert(record)

        record.inAppPreference = .alwaysAllow
        record.approvalCount = 5
        try await store.upsert(record)

        let fetched = try await store.fetchByCapability(.location)
        XCTAssertEqual(fetched?.inAppPreference, .alwaysAllow)
        XCTAssertEqual(fetched?.approvalCount, 5)
    }

    func testFetchAllReturnsAllRecords() async throws {
        try await store.upsert(PermissionRecord(capability: .calendar))
        try await store.upsert(PermissionRecord(capability: .camera))
        try await store.upsert(PermissionRecord(capability: .contacts))

        let all = try await store.fetchAll()
        XCTAssertEqual(all.count, 3)
    }

    func testFetchAllEmptyDatabase() async throws {
        let all = try await store.fetchAll()
        XCTAssertTrue(all.isEmpty)
    }

    func testCapabilityUniquenessConstraint() async throws {
        let first = PermissionRecord(capability: .notifications)
        try await store.upsert(first)

        // Upsert again with the same capability — should update, not create a new row.
        var second = PermissionRecord(capability: .notifications)
        second.inAppPreference = .alwaysDeny
        try await store.upsert(second)

        let all = try await store.fetchAll()
        XCTAssertEqual(all.count, 1)
        XCTAssertEqual(all.first?.inAppPreference, .alwaysDeny)
    }
}
