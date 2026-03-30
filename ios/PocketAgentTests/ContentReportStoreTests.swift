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

// MARK: - ContentReportStoreTests

final class ContentReportStoreTests: XCTestCase {

    private var store: ContentReportStore!

    override func setUp() async throws {
        try await super.setUp()
        store = try ContentReportStore.inMemory()
    }

    override func tearDown() async throws {
        store = nil
        try await super.tearDown()
    }

    // MARK: - Save and Fetch

    func testSaveAndFetchById() async throws {
        let report = ContentReport(
            messageId: "msg-1",
            conversationId: "conv-1",
            category: .inaccurate,
            notes: "The date was wrong."
        )
        try await store.save(report)

        let fetched = try await store.fetch(id: report.id)
        XCTAssertNotNil(fetched)
        XCTAssertEqual(fetched?.id, report.id)
        XCTAssertEqual(fetched?.category, .inaccurate)
        XCTAssertEqual(fetched?.notes, "The date was wrong.")
    }

    func testFetchByIdReturnsNilForMissing() async throws {
        let result = try await store.fetch(id: "nonexistent-id")
        XCTAssertNil(result)
    }

    func testFetchAllReturnsAllSaved() async throws {
        let report1 = ContentReport(messageId: "m1", conversationId: "c1", category: .offensive)
        let report2 = ContentReport(messageId: "m2", conversationId: "c1", category: .harmful)
        let report3 = ContentReport(messageId: "m3", conversationId: "c2", category: .other, notes: "weird")

        try await store.save(report1)
        try await store.save(report2)
        try await store.save(report3)

        let all = try await store.fetchAll()
        XCTAssertEqual(all.count, 3)
    }

    func testFetchAllReturnsNewestFirst() async throws {
        // Save with explicit createdAt to control ordering.
        let old = ContentReport(messageId: "m1", conversationId: "c1", category: .inaccurate,
                                createdAt: 1_000_000)
        let recent = ContentReport(messageId: "m2", conversationId: "c1", category: .harmful,
                                   createdAt: 2_000_000)
        try await store.save(old)
        try await store.save(recent)

        let all = try await store.fetchAll()
        XCTAssertEqual(all.first?.id, recent.id, "Most recent should be first")
    }

    // MARK: - Fetch by Message ID

    func testFetchByMessageIdReturnsMatchingReports() async throws {
        let r1 = ContentReport(messageId: "target-msg", conversationId: "c1", category: .offensive)
        let r2 = ContentReport(messageId: "target-msg", conversationId: "c1", category: .harmful)
        let r3 = ContentReport(messageId: "other-msg", conversationId: "c1", category: .inaccurate)
        try await store.save(r1)
        try await store.save(r2)
        try await store.save(r3)

        let results = try await store.fetchByMessageId("target-msg")
        XCTAssertEqual(results.count, 2)
        XCTAssertTrue(results.allSatisfy { $0.messageId == "target-msg" })
    }

    func testFetchByMessageIdReturnsEmptyForNoMatch() async throws {
        let results = try await store.fetchByMessageId("msg-does-not-exist")
        XCTAssertEqual(results.count, 0)
    }

    // MARK: - Fetch by Conversation ID

    func testFetchByConversationIdReturnsMatchingReports() async throws {
        let r1 = ContentReport(messageId: "m1", conversationId: "conv-A", category: .offensive)
        let r2 = ContentReport(messageId: "m2", conversationId: "conv-A", category: .harmful)
        let r3 = ContentReport(messageId: "m3", conversationId: "conv-B", category: .inaccurate)
        try await store.save(r1)
        try await store.save(r2)
        try await store.save(r3)

        let results = try await store.fetchByConversationId("conv-A")
        XCTAssertEqual(results.count, 2)
        XCTAssertTrue(results.allSatisfy { $0.conversationId == "conv-A" })
    }

    // MARK: - Count

    func testCountReturnsZeroWhenEmpty() async throws {
        let c = try await store.count()
        XCTAssertEqual(c, 0)
    }

    func testCountReflectsSavedReports() async throws {
        try await store.save(ContentReport(messageId: "m1", conversationId: "c1", category: .other))
        try await store.save(ContentReport(messageId: "m2", conversationId: "c1", category: .harmful))
        let c = try await store.count()
        XCTAssertEqual(c, 2)
    }

    // MARK: - Delete

    func testDeleteRemovesReport() async throws {
        let report = ContentReport(messageId: "m1", conversationId: "c1", category: .offensive)
        try await store.save(report)
        let countBefore = try await store.count()
        XCTAssertEqual(countBefore, 1)

        try await store.delete(id: report.id)
        let countAfter = try await store.count()
        XCTAssertEqual(countAfter, 0)
    }

    func testDeleteNonexistentIsNoOp() async throws {
        try await store.save(ContentReport(messageId: "m1", conversationId: "c1", category: .other))
        try await store.delete(id: "nonexistent")
        let count = try await store.count()
        XCTAssertEqual(count, 1)
    }

    func testDeleteAllRemovesEverything() async throws {
        try await store.save(ContentReport(messageId: "m1", conversationId: "c1", category: .offensive))
        try await store.save(ContentReport(messageId: "m2", conversationId: "c1", category: .harmful))
        try await store.save(ContentReport(messageId: "m3", conversationId: "c2", category: .inaccurate))

        try await store.deleteAll()
        let count = try await store.count()
        XCTAssertEqual(count, 0)
    }

    // MARK: - ContentReport Model

    func testReportFieldsRoundTrip() async throws {
        let report = ContentReport(
            id: "fixed-id",
            messageId: "msg-xyz",
            conversationId: "conv-xyz",
            category: .privacyConcern,
            notes: "Revealed my location.",
            createdAt: 1_700_000_000
        )
        try await store.save(report)

        let fetched = try await store.fetch(id: "fixed-id")
        XCTAssertEqual(fetched?.messageId, "msg-xyz")
        XCTAssertEqual(fetched?.conversationId, "conv-xyz")
        XCTAssertEqual(fetched?.category, .privacyConcern)
        XCTAssertEqual(fetched?.notes, "Revealed my location.")
        XCTAssertEqual(fetched?.createdAt, 1_700_000_000)
    }

    func testReportCreatedDateMatchesTimestamp() {
        let report = ContentReport(
            messageId: "m",
            conversationId: "c",
            category: .other,
            createdAt: 1_700_000_000
        )
        XCTAssertEqual(report.createdDate.timeIntervalSince1970, 1_700_000_000, accuracy: 1)
    }

    func testNilNotesStoredAsNil() async throws {
        let report = ContentReport(messageId: "m", conversationId: "c", category: .inaccurate, notes: nil)
        try await store.save(report)
        let fetched = try await store.fetch(id: report.id)
        XCTAssertNil(fetched?.notes)
    }

    func testAllCategoriesRoundTrip() async throws {
        for category in ReportCategory.allCases {
            let report = ContentReport(messageId: "m", conversationId: "c", category: category)
            try await store.save(report)
            let fetched = try await store.fetch(id: report.id)
            XCTAssertEqual(fetched?.category, category, "Category \(category) failed round-trip")
            try await store.delete(id: report.id)
        }
    }
}
