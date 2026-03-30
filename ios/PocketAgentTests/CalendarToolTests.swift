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

// MARK: - MockCalendarStore

final class MockCalendarStore: CalendarStoreProviding, @unchecked Sendable {

    var events: [CalendarEventResult] = []
    var createResult: String = "mock-created-id"
    var updateResult: String = "Event updated"
    var deleteResult: String = "Event deleted"
    var shouldThrow: Bool = false

    private struct MockError: Error {
        let message: String
        var localizedDescription: String { message }
    }

    func listEvents(startDate: Date, endDate: Date, calendarId: String?) async throws -> [CalendarEventResult] {
        if shouldThrow { throw MockError(message: "Store error") }
        return events.filter { $0.startDate >= startDate && $0.startDate <= endDate }
    }

    func searchEvents(query: String, startDate: Date, endDate: Date) async throws -> [CalendarEventResult] {
        if shouldThrow { throw MockError(message: "Store error") }
        let q = query.lowercased()
        return events.filter {
            $0.title.lowercased().contains(q) || $0.notes?.lowercased().contains(q) == true
        }
    }

    func createEvent(
        title: String, startDate: Date, endDate: Date,
        location: String?, notes: String?, isAllDay: Bool,
        calendarId: String?, recurrence: RecurrenceSpec?, alarms: [Int]?
    ) async throws -> String {
        if shouldThrow { throw MockError(message: "Store error") }
        return createResult
    }

    func updateEvent(
        eventId: String, title: String?, startDate: Date?, endDate: Date?,
        location: String?, notes: String?, span: EventSpan
    ) async throws -> String {
        if shouldThrow { throw MockError(message: "Store error") }
        return "Event \(eventId) updated"
    }

    func deleteEvent(eventId: String, span: EventSpan) async throws -> String {
        if shouldThrow { throw MockError(message: "Store error") }
        return "Event \(eventId) deleted"
    }
}

// MARK: - Helpers

private func makeCalendarEvent(
    id: String = UUID().uuidString,
    title: String = "Test Event",
    offsetDays: Int = 0
) -> CalendarEventResult {
    let now = Date()
    let start = Calendar.current.date(byAdding: .day, value: offsetDays, to: now)!
    let end   = Calendar.current.date(byAdding: .hour, value: 1, to: start)!
    return CalendarEventResult(
        eventId: id, title: title, startDate: start, endDate: end,
        isAllDay: false, location: nil, notes: nil, recurrenceRule: nil, calendarName: "Test"
    )
}

private func iso(_ date: Date) -> String {
    let f = ISO8601DateFormatter()
    f.formatOptions = [.withFullDate, .withTime, .withDashSeparatorInDate, .withColonSeparatorInTime]
    return f.string(from: date)
}

// MARK: - CalendarToolTests

final class CalendarToolTests: XCTestCase {

    private var dbQueue: DatabaseQueue!
    private var permissionStore: PermissionStore!
    private var auditStore: AuditStore!
    private var permissionManager: PermissionManager!
    private var mockStore: MockCalendarStore!
    private var tool: CalendarTool!

    override func setUp() async throws {
        try await super.setUp()
        dbQueue          = try TestHelpers.makeDatabase()
        permissionStore  = PermissionStore(dbQueue: dbQueue)
        auditStore       = AuditStore(dbQueue: dbQueue)
        permissionManager = PermissionManager(
            permissionStore: permissionStore,
            auditStore: auditStore,
            systemBridge: SystemPermissionBridge()
        )
        // Auto-allow calendar access for most tests.
        await permissionManager.setConfirmationHandler { _ in true }

        mockStore = MockCalendarStore()
        tool = CalendarTool(store: mockStore, permissionManager: permissionManager)
    }

    override func tearDown() async throws {
        tool             = nil
        mockStore        = nil
        permissionManager = nil
        auditStore       = nil
        permissionStore  = nil
        dbQueue          = nil
        try await super.tearDown()
    }

    // MARK: - list_events

    func testListEvents() async throws {
        let now   = Date()
        let start = Calendar.current.date(byAdding: .day, value: -1, to: now)!
        let end   = Calendar.current.date(byAdding: .day, value: 1,  to: now)!
        mockStore.events = [makeCalendarEvent(title: "Today's Event")]

        let args = #"{"operation":"list_events","start_date":"\#(iso(start))","end_date":"\#(iso(end))"}"#
        let result = try await tool.execute(arguments: args)
        XCTAssertTrue(result.contains("Today's Event"), "Expected event title in result: \(result)")
        XCTAssertFalse(result.hasPrefix("Error:"))
    }

    func testListEventsNoResults() async throws {
        let now   = Date()
        let start = Calendar.current.date(byAdding: .day, value: -5, to: now)!
        let end   = Calendar.current.date(byAdding: .day, value: -4, to: now)!
        mockStore.events = [makeCalendarEvent(title: "Future Event", offsetDays: 10)]

        let args = #"{"operation":"list_events","start_date":"\#(iso(start))","end_date":"\#(iso(end))"}"#
        let result = try await tool.execute(arguments: args)
        XCTAssertTrue(result.contains("No events found"))
    }

    func testDateRangeTooLarge() async throws {
        let now   = Date()
        let start = now
        let end   = Calendar.current.date(byAdding: .day, value: 91, to: now)!

        let args = #"{"operation":"list_events","start_date":"\#(iso(start))","end_date":"\#(iso(end))"}"#
        let result = try await tool.execute(arguments: args)
        XCTAssertTrue(result.contains("Error:") && result.contains("90-day"))
    }

    func testListEventsMissingDates() async throws {
        let result = try await tool.execute(arguments: #"{"operation":"list_events"}"#)
        XCTAssertTrue(result.hasPrefix("Error:"))
    }

    // MARK: - search_events

    func testSearchEvents() async throws {
        mockStore.events = [
            makeCalendarEvent(title: "Doctor Appointment"),
            makeCalendarEvent(title: "Team Meeting")
        ]
        let result = try await tool.execute(arguments: #"{"operation":"search_events","query":"doctor"}"#)
        XCTAssertTrue(result.contains("Doctor Appointment"))
        XCTAssertFalse(result.contains("Team Meeting"))
    }

    func testSearchEventsNoMatch() async throws {
        mockStore.events = [makeCalendarEvent(title: "Meeting")]
        let result = try await tool.execute(arguments: #"{"operation":"search_events","query":"dentist"}"#)
        XCTAssertTrue(result.contains("No events found"))
    }

    func testSearchEventsMissingQuery() async throws {
        let result = try await tool.execute(arguments: #"{"operation":"search_events"}"#)
        XCTAssertTrue(result.hasPrefix("Error:"))
    }

    // MARK: - create_event

    func testCreateEvent() async throws {
        let now   = Date()
        let start = Calendar.current.date(byAdding: .hour, value: 1, to: now)!
        let end   = Calendar.current.date(byAdding: .hour, value: 2, to: now)!
        mockStore.createResult = "new-event-id"

        let args = """
        {"operation":"create_event","title":"New Meeting",\
        "start_date":"\(iso(start))","end_date":"\(iso(end))"}
        """
        let result = try await tool.execute(arguments: args)
        XCTAssertTrue(result.contains("new-event-id"))
        XCTAssertTrue(result.contains("New Meeting"))
        XCTAssertFalse(result.hasPrefix("Error:"))
    }

    func testCreateEventMissingTitle() async throws {
        let now   = Date()
        let start = iso(now)
        let end   = iso(Calendar.current.date(byAdding: .hour, value: 1, to: now)!)
        let args  = #"{"operation":"create_event","start_date":"\#(start)","end_date":"\#(end)"}"#
        let result = try await tool.execute(arguments: args)
        XCTAssertTrue(result.hasPrefix("Error:"))
    }

    func testCreateEventWithRecurrence() async throws {
        let now   = Date()
        let start = Calendar.current.date(byAdding: .hour, value: 1, to: now)!
        let end   = Calendar.current.date(byAdding: .hour, value: 2, to: now)!

        let args = """
        {"operation":"create_event","title":"Weekly Sync",\
        "start_date":"\(iso(start))","end_date":"\(iso(end))",\
        "recurrence":{"frequency":"weekly","interval":1}}
        """
        let result = try await tool.execute(arguments: args)
        XCTAssertFalse(result.hasPrefix("Error:"))
        XCTAssertTrue(result.contains("Weekly Sync"))
    }

    // MARK: - update_event

    func testUpdateEvent() async throws {
        let args = #"{"operation":"update_event","event_id":"evt-123","title":"Updated Title"}"#
        let result = try await tool.execute(arguments: args)
        XCTAssertTrue(result.contains("evt-123"))
        XCTAssertFalse(result.hasPrefix("Error:"))
    }

    func testUpdateEventMissingId() async throws {
        let result = try await tool.execute(arguments: #"{"operation":"update_event","title":"New"}"#)
        XCTAssertTrue(result.hasPrefix("Error:"))
    }

    func testUpdateEventFutureSpan() async throws {
        let args = #"{"operation":"update_event","event_id":"evt-abc","span":"future_events","title":"Updated"}"#
        let result = try await tool.execute(arguments: args)
        XCTAssertFalse(result.hasPrefix("Error:"))
    }

    // MARK: - delete_event

    func testDeleteEvent() async throws {
        let args = #"{"operation":"delete_event","event_id":"evt-to-delete"}"#
        let result = try await tool.execute(arguments: args)
        XCTAssertTrue(result.contains("evt-to-delete"))
        XCTAssertFalse(result.hasPrefix("Error:"))
    }

    func testDeleteEventMissingId() async throws {
        let result = try await tool.execute(arguments: #"{"operation":"delete_event"}"#)
        XCTAssertTrue(result.hasPrefix("Error:"))
    }

    // MARK: - Permission denied

    func testPermissionDenied() async throws {
        await permissionManager.setPreference(.calendar, preference: .alwaysDeny)
        let result = try await tool.execute(arguments: #"{"operation":"list_events","start_date":"2026-01-01T00:00:00Z","end_date":"2026-01-07T00:00:00Z"}"#)
        XCTAssertTrue(result.contains("Error:") && result.contains("denied"))
    }

    // MARK: - Invalid input

    func testInvalidJSON() async throws {
        let result = try await tool.execute(arguments: "not valid json at all")
        XCTAssertTrue(result.hasPrefix("Error:"))
    }

    func testInvalidDateFormat() async throws {
        let result = try await tool.execute(
            arguments: #"{"operation":"list_events","start_date":"March 1st","end_date":"March 7th"}"#
        )
        XCTAssertTrue(result.hasPrefix("Error:"))
    }

    func testUnknownOperation() async throws {
        let result = try await tool.execute(arguments: #"{"operation":"fly_to_moon"}"#)
        XCTAssertTrue(result.contains("Error:") && result.contains("Unknown operation"))
    }
}
