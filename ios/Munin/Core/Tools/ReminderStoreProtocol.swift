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

// MARK: - ReminderResult

/// A Sendable snapshot of an EKReminder for tool output.
struct ReminderResult: Sendable {
    let title: String
    let isCompleted: Bool
    let dueDate: Date?
    let priority: Int
    let notes: String?
    let listName: String
}

// MARK: - ReminderStoreProviding Protocol

/// Abstraction over EKEventStore (reminders subset) for testability.
///
/// The real implementation uses EKEventStore.fetchReminders(matching:) with
/// a completion handler bridged to async/await via CheckedContinuation.
/// Tests inject `MockReminderStore` with in-memory state.
protocol ReminderStoreProviding: Sendable {
    /// Creates a new reminder and returns its EKReminder identifier.
    func createReminder(
        title: String,
        dueDate: Date?,
        priority: Int,
        notes: String?,
        listName: String?
    ) async throws -> String

    /// Fetches reminders matching the given filters.
    func fetchReminders(
        listName: String?,
        includeCompleted: Bool,
        dueBefore: Date?,
        dueAfter: Date?
    ) async throws -> [ReminderResult]

    /// Marks the first reminder whose title contains `matchingTitle` (case-insensitive) as complete.
    func completeReminder(matchingTitle: String) async throws -> String

    /// Marks the first reminder whose title contains `matchingTitle` as incomplete.
    func uncompleteReminder(matchingTitle: String) async throws -> String

    /// Returns the names of all reminder lists.
    func listReminderLists() async throws -> [String]
}

// MARK: - ReminderStoreError

enum ReminderStoreError: Error, LocalizedError {
    case notFound(String)
    case createFailed(String)

    var errorDescription: String? {
        switch self {
        case .notFound(let title): return "No reminder found matching '\(title)'."
        case .createFailed(let msg): return "Failed to create reminder: \(msg)"
        }
    }
}

// MARK: - StubReminderStore

/// In-memory stub reminder store for simulator and unit-test use.
///
/// Replace with a real EKEventStore-backed implementation for production.
final class StubReminderStore: ReminderStoreProviding, @unchecked Sendable {

    private var reminders: [String: ReminderResult] = [:]
    private var nextId: Int = 1
    private var lists: [String] = ["Reminders", "Work", "Personal"]

    func createReminder(
        title: String,
        dueDate: Date?,
        priority: Int,
        notes: String?,
        listName: String?
    ) async throws -> String {
        let id = "stub-reminder-\(nextId)"
        nextId += 1
        let list = listName ?? lists.first ?? "Reminders"
        if !lists.contains(list) { lists.append(list) }
        let reminder = ReminderResult(
            title: title,
            isCompleted: false,
            dueDate: dueDate,
            priority: min(max(priority, 0), 9),
            notes: notes,
            listName: list
        )
        reminders[id] = reminder
        return id
    }

    func fetchReminders(
        listName: String?,
        includeCompleted: Bool,
        dueBefore: Date?,
        dueAfter: Date?
    ) async throws -> [ReminderResult] {
        reminders.values.filter { reminder in
            if !includeCompleted && reminder.isCompleted { return false }
            if let list = listName, reminder.listName != list { return false }
            if let before = dueBefore, let due = reminder.dueDate, due > before { return false }
            if let after = dueAfter, let due = reminder.dueDate, due < after { return false }
            return true
        }.sorted { a, b in
            // Sort by due date, then title
            switch (a.dueDate, b.dueDate) {
            case (.some(let d1), .some(let d2)): return d1 < d2
            case (.some, .none): return true
            case (.none, .some): return false
            case (.none, .none): return a.title < b.title
            }
        }
    }

    func completeReminder(matchingTitle: String) async throws -> String {
        let lower = matchingTitle.lowercased()
        guard let (id, reminder) = reminders.first(where: { $0.value.title.lowercased().contains(lower) }) else {
            throw ReminderStoreError.notFound(matchingTitle)
        }
        reminders[id] = ReminderResult(
            title: reminder.title,
            isCompleted: true,
            dueDate: reminder.dueDate,
            priority: reminder.priority,
            notes: reminder.notes,
            listName: reminder.listName
        )
        return reminder.title
    }

    func uncompleteReminder(matchingTitle: String) async throws -> String {
        let lower = matchingTitle.lowercased()
        guard let (id, reminder) = reminders.first(where: { $0.value.title.lowercased().contains(lower) }) else {
            throw ReminderStoreError.notFound(matchingTitle)
        }
        reminders[id] = ReminderResult(
            title: reminder.title,
            isCompleted: false,
            dueDate: reminder.dueDate,
            priority: reminder.priority,
            notes: reminder.notes,
            listName: reminder.listName
        )
        return reminder.title
    }

    func listReminderLists() async throws -> [String] {
        lists
    }
}
