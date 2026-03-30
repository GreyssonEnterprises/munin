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

import Foundation

// MARK: - CalendarEventResult

/// Describes a single calendar event returned from a store query.
struct CalendarEventResult: Sendable {
    let eventId: String
    let title: String
    let startDate: Date
    let endDate: Date
    let isAllDay: Bool
    let location: String?
    let notes: String?
    let recurrenceRule: String?
    let calendarName: String
}

// MARK: - RecurrenceSpec

/// Specifies how a new event should repeat.
struct RecurrenceSpec: Codable, Sendable {
    /// Frequency of recurrence: "daily", "weekly", "monthly", "yearly".
    let frequency: String
    /// Repeat interval (e.g. 1 = every week, 2 = every other week).
    let interval: Int
    /// Days of the week (1=Sunday … 7=Saturday). Used when frequency is "weekly".
    let daysOfWeek: [Int]?
    /// ISO 8601 end date for the recurrence rule, if any.
    let endDate: String?
}

// MARK: - EventSpan

/// Controls whether a modification applies to one occurrence or all future ones.
enum EventSpan: String, Sendable {
    case thisEvent    = "this_event"
    case futureEvents = "future_events"
}

// MARK: - CalendarStoreProviding

/// Abstracts EventKit so that CalendarTool can be tested without device calendar access.
protocol CalendarStoreProviding: Sendable {

    /// Returns events whose start falls within [startDate, endDate].
    func listEvents(
        startDate: Date,
        endDate: Date,
        calendarId: String?
    ) async throws -> [CalendarEventResult]

    /// Full-text search over event title and notes within [startDate, endDate].
    func searchEvents(
        query: String,
        startDate: Date,
        endDate: Date
    ) async throws -> [CalendarEventResult]

    /// Creates a new event and returns its identifier.
    func createEvent(
        title: String,
        startDate: Date,
        endDate: Date,
        location: String?,
        notes: String?,
        isAllDay: Bool,
        calendarId: String?,
        recurrence: RecurrenceSpec?,
        alarms: [Int]?
    ) async throws -> String

    /// Updates an existing event and returns a confirmation string.
    func updateEvent(
        eventId: String,
        title: String?,
        startDate: Date?,
        endDate: Date?,
        location: String?,
        notes: String?,
        span: EventSpan
    ) async throws -> String

    /// Deletes an event and returns a confirmation string.
    func deleteEvent(eventId: String, span: EventSpan) async throws -> String
}

// MARK: - StubCalendarStore

/// Returns hard-coded sample events so the app works in Simulator without real calendar access.
struct StubCalendarStore: CalendarStoreProviding {

    private let sampleEvents: [CalendarEventResult] = {
        let now = Date()
        let cal = Calendar.current
        return [
            CalendarEventResult(
                eventId: "stub-event-1",
                title: "Team Meeting",
                startDate: cal.date(byAdding: .hour, value: 1, to: now) ?? now,
                endDate:   cal.date(byAdding: .hour, value: 2, to: now) ?? now,
                isAllDay: false,
                location: "Conference Room A",
                notes: "Weekly sync",
                recurrenceRule: "FREQ=WEEKLY",
                calendarName: "Work"
            ),
            CalendarEventResult(
                eventId: "stub-event-2",
                title: "Doctor Appointment",
                startDate: cal.date(byAdding: .day, value: 1, to: now) ?? now,
                endDate:   cal.date(byAdding: .hour, value: 1,
                                    to: cal.date(byAdding: .day, value: 1, to: now) ?? now) ?? now,
                isAllDay: false,
                location: "123 Medical Center",
                notes: nil,
                recurrenceRule: nil,
                calendarName: "Personal"
            )
        ]
    }()

    func listEvents(startDate: Date, endDate: Date, calendarId: String?) async throws -> [CalendarEventResult] {
        sampleEvents.filter { $0.startDate >= startDate && $0.startDate <= endDate }
    }

    func searchEvents(query: String, startDate: Date, endDate: Date) async throws -> [CalendarEventResult] {
        let q = query.lowercased()
        return sampleEvents.filter {
            $0.title.lowercased().contains(q) || $0.notes?.lowercased().contains(q) == true
        }
    }

    func createEvent(
        title: String,
        startDate: Date,
        endDate: Date,
        location: String?,
        notes: String?,
        isAllDay: Bool,
        calendarId: String?,
        recurrence: RecurrenceSpec?,
        alarms: [Int]?
    ) async throws -> String {
        "stub-created-\(UUID().uuidString)"
    }

    func updateEvent(
        eventId: String,
        title: String?,
        startDate: Date?,
        endDate: Date?,
        location: String?,
        notes: String?,
        span: EventSpan
    ) async throws -> String {
        "Event \(eventId) updated"
    }

    func deleteEvent(eventId: String, span: EventSpan) async throws -> String {
        "Event \(eventId) deleted"
    }
}
