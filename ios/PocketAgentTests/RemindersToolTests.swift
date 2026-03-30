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

// MARK: - MockReminderStore

/// In-memory reminder store with configurable state for tests.
final class MockReminderStore: ReminderStoreProviding, @unchecked Sendable {

    private(set) var reminders: [String: ReminderResult] = [:]
    private(set) var lists: [String] = ["Reminders", "Work", "Personal"]
    private var nextId: Int = 1
    var shouldThrow = false

    func createReminder(
        title: String,
        dueDate: Date?,
        priority: Int,
        notes: String?,
        listName: String?
    ) async throws -> String {
        if shouldThrow { throw URLError(.networkConnectionLost) }
        let id = "mock-\(nextId)"
        nextId += 1
        let list = listName ?? lists.first ?? "Reminders"
        reminders[id] = ReminderResult(
            title: title,
            isCompleted: false,
            dueDate: dueDate,
            priority: priority,
            notes: notes,
            listName: list
        )
        return id
    }

    func fetchReminders(
        listName: String?,
        includeCompleted: Bool,
        dueBefore: Date?,
        dueAfter: Date?
    ) async throws -> [ReminderResult] {
        if shouldThrow { throw URLError(.networkConnectionLost) }
        return reminders.values.filter { r in
            if !includeCompleted && r.isCompleted { return false }
            if let list = listName, r.listName != list { return false }
            if let before = dueBefore, let due = r.dueDate, due > before { return false }
            if let after = dueAfter, let due = r.dueDate, due < after { return false }
            return true
        }
    }

    func completeReminder(matchingTitle: String) async throws -> String {
        if shouldThrow { throw URLError(.networkConnectionLost) }
        let lower = matchingTitle.lowercased()
        guard let (id, r) = reminders.first(where: { $0.value.title.lowercased().contains(lower) }) else {
            throw ReminderStoreError.notFound(matchingTitle)
        }
        reminders[id] = ReminderResult(
            title: r.title, isCompleted: true, dueDate: r.dueDate,
            priority: r.priority, notes: r.notes, listName: r.listName
        )
        return r.title
    }

    func uncompleteReminder(matchingTitle: String) async throws -> String {
        if shouldThrow { throw URLError(.networkConnectionLost) }
        let lower = matchingTitle.lowercased()
        guard let (id, r) = reminders.first(where: { $0.value.title.lowercased().contains(lower) }) else {
            throw ReminderStoreError.notFound(matchingTitle)
        }
        reminders[id] = ReminderResult(
            title: r.title, isCompleted: false, dueDate: r.dueDate,
            priority: r.priority, notes: r.notes, listName: r.listName
        )
        return r.title
    }

    func listReminderLists() async throws -> [String] {
        if shouldThrow { throw URLError(.networkConnectionLost) }
        return lists
    }
}

// MARK: - RemindersToolTests

final class RemindersToolTests: XCTestCase {

    private var dbQueue: DatabaseQueue!
    private var permissionManager: PermissionManager!
    private var mockStore: MockReminderStore!

    override func setUp() async throws {
        try await super.setUp()
        dbQueue = try TestHelpers.makeDatabase()
        let permStore = PermissionStore(dbQueue: dbQueue)
        let auditStore = AuditStore(dbQueue: dbQueue)
        permissionManager = PermissionManager(
            permissionStore: permStore,
            auditStore: auditStore,
            systemBridge: SystemPermissionBridge()
        )
        await permissionManager.setPreference(.reminders, preference: .alwaysAllow)
        mockStore = MockReminderStore()
    }

    override func tearDown() async throws {
        permissionManager = nil
        mockStore = nil
        dbQueue = nil
        try await super.tearDown()
    }

    private func makeTool() -> RemindersTool {
        RemindersTool(permissionManager: permissionManager, reminderStore: mockStore)
    }

    // MARK: - Invalid Arguments

    func testInvalidJSONReturnsError() async throws {
        let result = try await makeTool().execute(arguments: "bad json")
        XCTAssertTrue(result.hasPrefix("Error:"))
    }

    func testMissingActionReturnsError() async throws {
        let result = try await makeTool().execute(arguments: #"{"title": "Buy milk"}"#)
        XCTAssertTrue(result.hasPrefix("Error:"))
        XCTAssertTrue(result.contains("action"))
    }

    func testUnknownActionReturnsError() async throws {
        let result = try await makeTool().execute(arguments: #"{"action": "delete"}"#)
        XCTAssertTrue(result.hasPrefix("Error:"))
    }

    // MARK: - Create

    func testCreateMinimal() async throws {
        let tool = makeTool()
        let result = try await tool.execute(arguments: #"{"action": "create", "title": "Buy groceries"}"#)
        XCTAssertFalse(result.hasPrefix("Error:"))
        XCTAssertTrue(result.contains("Buy groceries"))
        XCTAssertTrue(result.contains("✅"))
        XCTAssertEqual(mockStore.reminders.count, 1)
    }

    func testCreateWithAllFields() async throws {
        let tool = makeTool()
        let result = try await tool.execute(arguments: """
        {
          "action": "create",
          "title": "Call dentist",
          "dueDate": "2026-04-01T10:00:00Z",
          "priority": 5,
          "notes": "Ask about whitening",
          "list": "Work"
        }
        """)
        XCTAssertFalse(result.hasPrefix("Error:"))
        XCTAssertTrue(result.contains("Call dentist"))
        XCTAssertTrue(result.contains("Priority") || result.contains("⚡"))
        XCTAssertTrue(result.contains("Work"))
        let reminder = mockStore.reminders.values.first
        XCTAssertNotNil(reminder)
        XCTAssertEqual(reminder?.title, "Call dentist")
        XCTAssertEqual(reminder?.priority, 5)
        XCTAssertEqual(reminder?.notes, "Ask about whitening")
        XCTAssertEqual(reminder?.listName, "Work")
        XCTAssertNotNil(reminder?.dueDate)
    }

    func testCreateMissingTitleReturnsError() async throws {
        let result = try await makeTool().execute(arguments: #"{"action": "create"}"#)
        XCTAssertTrue(result.hasPrefix("Error:"))
        XCTAssertTrue(result.lowercased().contains("title"))
    }

    func testCreateEmptyTitleReturnsError() async throws {
        let result = try await makeTool().execute(arguments: #"{"action": "create", "title": "   "}"#)
        XCTAssertTrue(result.hasPrefix("Error:"))
    }

    func testCreateInvalidDateReturnsError() async throws {
        let result = try await makeTool().execute(arguments: #"{"action": "create", "title": "Test", "dueDate": "not-a-date"}"#)
        XCTAssertTrue(result.hasPrefix("Error:"))
        XCTAssertTrue(result.lowercased().contains("date") || result.lowercased().contains("iso"))
    }

    func testCreatePriorityClampedToRange() async throws {
        let tool = makeTool()
        _ = try await tool.execute(arguments: #"{"action": "create", "title": "High priority task", "priority": 99}"#)
        let reminder = mockStore.reminders.values.first
        XCTAssertLessThanOrEqual(reminder?.priority ?? 0, 9)
    }

    func testCreateWithDifferentDateFormats() async throws {
        let tool = makeTool()
        // Without fractional seconds
        let result = try await tool.execute(arguments: #"{"action": "create", "title": "No fractions", "dueDate": "2026-05-01T08:00:00Z"}"#)
        XCTAssertFalse(result.hasPrefix("Error:"))
        XCTAssertNotNil(mockStore.reminders.values.first?.dueDate)
    }

    // MARK: - List

    func testListEmpty() async throws {
        let result = try await makeTool().execute(arguments: #"{"action": "list"}"#)
        XCTAssertFalse(result.hasPrefix("Error:"))
        XCTAssertTrue(result.lowercased().contains("no reminder"))
    }

    func testListShowsCreatedReminders() async throws {
        let tool = makeTool()
        _ = try await tool.execute(arguments: #"{"action": "create", "title": "Task A"}"#)
        _ = try await tool.execute(arguments: #"{"action": "create", "title": "Task B"}"#)
        let result = try await tool.execute(arguments: #"{"action": "list"}"#)
        XCTAssertTrue(result.contains("Task A"))
        XCTAssertTrue(result.contains("Task B"))
        XCTAssertTrue(result.contains("2 reminder"))
    }

    func testListExcludesCompletedByDefault() async throws {
        let tool = makeTool()
        _ = try await tool.execute(arguments: #"{"action": "create", "title": "Done task"}"#)
        _ = try await tool.execute(arguments: #"{"action": "complete", "title": "Done task"}"#)
        _ = try await tool.execute(arguments: #"{"action": "create", "title": "Pending task"}"#)
        let result = try await tool.execute(arguments: #"{"action": "list"}"#)
        XCTAssertTrue(result.contains("Pending task"))
        XCTAssertFalse(result.contains("Done task"))
    }

    func testListIncludeCompletedFlag() async throws {
        let tool = makeTool()
        _ = try await tool.execute(arguments: #"{"action": "create", "title": "Done task"}"#)
        _ = try await tool.execute(arguments: #"{"action": "complete", "title": "Done task"}"#)
        let result = try await tool.execute(arguments: #"{"action": "list", "includeCompleted": true}"#)
        XCTAssertTrue(result.contains("Done task"))
        XCTAssertTrue(result.contains("☑️"))
    }

    func testListFilterByList() async throws {
        let tool = makeTool()
        _ = try await tool.execute(arguments: #"{"action": "create", "title": "Work task", "list": "Work"}"#)
        _ = try await tool.execute(arguments: #"{"action": "create", "title": "Personal task", "list": "Personal"}"#)
        let result = try await tool.execute(arguments: #"{"action": "list", "list": "Work"}"#)
        XCTAssertTrue(result.contains("Work task"))
        XCTAssertFalse(result.contains("Personal task"))
    }

    func testListInvalidDueBefore() async throws {
        let result = try await makeTool().execute(arguments: #"{"action": "list", "dueBefore": "tomorrow"}"#)
        XCTAssertTrue(result.hasPrefix("Error:"))
    }

    func testListInvalidDueAfter() async throws {
        let result = try await makeTool().execute(arguments: #"{"action": "list", "dueAfter": "last week"}"#)
        XCTAssertTrue(result.hasPrefix("Error:"))
    }

    // MARK: - Complete / Uncomplete

    func testCompleteByTitle() async throws {
        let tool = makeTool()
        _ = try await tool.execute(arguments: #"{"action": "create", "title": "Feed the cat"}"#)
        let result = try await tool.execute(arguments: #"{"action": "complete", "title": "Feed"}"#)
        XCTAssertFalse(result.hasPrefix("Error:"))
        XCTAssertTrue(result.contains("✅") || result.lowercased().contains("complete"))
        let reminder = mockStore.reminders.values.first
        XCTAssertEqual(reminder?.isCompleted, true)
    }

    func testCompleteNotFoundReturnsError() async throws {
        let result = try await makeTool().execute(arguments: #"{"action": "complete", "title": "Nonexistent reminder"}"#)
        XCTAssertTrue(result.hasPrefix("Error:"))
        XCTAssertTrue(result.lowercased().contains("not found") || result.lowercased().contains("no reminder"))
    }

    func testCompleteMissingTitleReturnsError() async throws {
        let result = try await makeTool().execute(arguments: #"{"action": "complete"}"#)
        XCTAssertTrue(result.hasPrefix("Error:"))
        XCTAssertTrue(result.lowercased().contains("title"))
    }

    func testUncompleteByTitle() async throws {
        let tool = makeTool()
        _ = try await tool.execute(arguments: #"{"action": "create", "title": "Review PR"}"#)
        _ = try await tool.execute(arguments: #"{"action": "complete", "title": "Review PR"}"#)
        let result = try await tool.execute(arguments: #"{"action": "uncomplete", "title": "Review PR"}"#)
        XCTAssertFalse(result.hasPrefix("Error:"))
        XCTAssertTrue(result.contains("🔄") || result.lowercased().contains("incomplete"))
        let reminder = mockStore.reminders.values.first
        XCTAssertEqual(reminder?.isCompleted, false)
    }

    func testUncompleteNotFoundReturnsError() async throws {
        let result = try await makeTool().execute(arguments: #"{"action": "uncomplete", "title": "Ghost reminder"}"#)
        XCTAssertTrue(result.hasPrefix("Error:"))
    }

    // MARK: - List Reminder Lists

    func testListLists() async throws {
        let result = try await makeTool().execute(arguments: #"{"action": "listLists"}"#)
        XCTAssertFalse(result.hasPrefix("Error:"))
        XCTAssertTrue(result.contains("Reminders"))
        XCTAssertTrue(result.contains("Work"))
        XCTAssertTrue(result.contains("Personal"))
        XCTAssertTrue(result.contains("📋"))
    }

    func testListListsEmpty() async throws {
        mockStore = MockReminderStore()
        // Clear the lists by creating a fresh mock with no lists
        let emptyStore = MockReminderStoreNoLists()
        let tool = RemindersTool(permissionManager: permissionManager, reminderStore: emptyStore)
        let result = try await tool.execute(arguments: #"{"action": "listLists"}"#)
        XCTAssertFalse(result.hasPrefix("Error:"))
        XCTAssertTrue(result.lowercased().contains("no reminder list"))
    }

    // MARK: - Store Errors

    func testCreateStoreErrorReturnsError() async throws {
        mockStore.shouldThrow = true
        let result = try await makeTool().execute(arguments: #"{"action": "create", "title": "Test"}"#)
        XCTAssertTrue(result.hasPrefix("Error:"))
    }

    func testListStoreErrorReturnsError() async throws {
        mockStore.shouldThrow = true
        let result = try await makeTool().execute(arguments: #"{"action": "list"}"#)
        XCTAssertTrue(result.hasPrefix("Error:"))
    }

    func testCompleteStoreErrorReturnsError() async throws {
        mockStore.shouldThrow = true
        let result = try await makeTool().execute(arguments: #"{"action": "complete", "title": "Something"}"#)
        XCTAssertTrue(result.hasPrefix("Error:"))
    }

    func testListListsStoreErrorReturnsError() async throws {
        mockStore.shouldThrow = true
        let result = try await makeTool().execute(arguments: #"{"action": "listLists"}"#)
        XCTAssertTrue(result.hasPrefix("Error:"))
    }

    // MARK: - Permission Denied

    func testPermissionDeniedReturnsMessage() async throws {
        await permissionManager.setPreference(.reminders, preference: .alwaysDeny)
        let result = try await makeTool().execute(arguments: #"{"action": "create", "title": "Secret task"}"#)
        XCTAssertFalse(result.hasPrefix("Error:"))
        XCTAssertTrue(result.lowercased().contains("denied") || result.lowercased().contains("access"))
    }

    // MARK: - Tool Metadata

    func testToolNameAndDescription() {
        let tool = makeTool()
        XCTAssertEqual(tool.name, "reminders")
        XCTAssertFalse(tool.description.isEmpty)
        XCTAssertFalse(tool.parametersSchema.isEmpty)
    }

    func testParametersSchemaIsValidJSON() throws {
        let tool = makeTool()
        let data = tool.parametersSchema.data(using: .utf8)!
        XCTAssertNoThrow(try JSONSerialization.jsonObject(with: data))
    }
}

// MARK: - MockReminderStoreNoLists

private final class MockReminderStoreNoLists: ReminderStoreProviding, @unchecked Sendable {
    func createReminder(title: String, dueDate: Date?, priority: Int, notes: String?, listName: String?) async throws -> String { "id" }
    func fetchReminders(listName: String?, includeCompleted: Bool, dueBefore: Date?, dueAfter: Date?) async throws -> [ReminderResult] { [] }
    func completeReminder(matchingTitle: String) async throws -> String { throw ReminderStoreError.notFound(matchingTitle) }
    func uncompleteReminder(matchingTitle: String) async throws -> String { throw ReminderStoreError.notFound(matchingTitle) }
    func listReminderLists() async throws -> [String] { [] }
}
