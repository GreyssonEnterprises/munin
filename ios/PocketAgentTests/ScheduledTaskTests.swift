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

// MARK: - ScheduledTaskTests

final class ScheduledTaskTests: XCTestCase {

    // MARK: - TaskSchedule.nextRunTimestamp

    func testTaskScheduleOnce() {
        let future = Int64(Date().timeIntervalSince1970 + 3600)
        let schedule = TaskSchedule.once(timestamp: future)
        XCTAssertEqual(schedule.nextRunTimestamp(), future)
    }

    func testTaskScheduleOnce_ReturnsTimestampRegardlessOfCurrentDate() {
        let past = Int64(Date().timeIntervalSince1970 - 3600)
        let schedule = TaskSchedule.once(timestamp: past)
        // once always returns the stored timestamp
        XCTAssertEqual(schedule.nextRunTimestamp(), past)
    }

    func testTaskScheduleDaily_NextOccurrenceIsInFuture() {
        let now = Date()
        let schedule = TaskSchedule.daily(hour: 9, minute: 0)
        let next = schedule.nextRunTimestamp(after: now)
        XCTAssertGreaterThan(next, Int64(now.timeIntervalSince1970))
    }

    func testTaskScheduleDaily_ProducesCorrectTimeComponents() {
        // Use a reference time so the test is deterministic
        let calendar = Calendar.current
        var comps = calendar.dateComponents([.year, .month, .day], from: Date())
        comps.hour = 0
        comps.minute = 0
        comps.second = 0
        let midnight = calendar.date(from: comps)!

        let schedule = TaskSchedule.daily(hour: 14, minute: 30)
        let next = schedule.nextRunTimestamp(after: midnight)
        let nextDate = Date(timeIntervalSince1970: TimeInterval(next))
        let nextComps = calendar.dateComponents([.hour, .minute], from: nextDate)
        XCTAssertEqual(nextComps.hour, 14)
        XCTAssertEqual(nextComps.minute, 30)
    }

    func testTaskScheduleWeekly_NextOccurrenceIsInFuture() {
        let now = Date()
        let schedule = TaskSchedule.weekly(dayOfWeek: 2, hour: 10, minute: 0) // Monday
        let next = schedule.nextRunTimestamp(after: now)
        XCTAssertGreaterThan(next, Int64(now.timeIntervalSince1970))
    }

    func testTaskScheduleWeekly_MaximumOneWeekAhead() {
        let now = Date()
        let schedule = TaskSchedule.weekly(dayOfWeek: 3, hour: 9, minute: 0) // Tuesday
        let next = schedule.nextRunTimestamp(after: now)
        let oneWeekFromNow = Int64(now.timeIntervalSince1970 + 604800)
        XCTAssertLessThanOrEqual(next, oneWeekFromNow)
    }

    // MARK: - ScheduledTask init

    func testScheduledTaskInit_StoresScheduleAsJSON() {
        let task = ScheduledTask(
            title: "Test",
            prompt: "Do something",
            schedule: .daily(hour: 9, minute: 0)
        )
        XCTAssertFalse(task.scheduleJSON.isEmpty)
        XCTAssertNotNil(task.schedule)
        if case .daily(let h, let m) = task.schedule! {
            XCTAssertEqual(h, 9)
            XCTAssertEqual(m, 0)
        } else {
            XCTFail("Wrong schedule type decoded")
        }
    }

    func testScheduledTaskInit_SetsNextRunOnCreation() {
        let task = ScheduledTask(
            title: "Test",
            prompt: "Do something",
            schedule: .daily(hour: 9, minute: 0)
        )
        XCTAssertNotNil(task.nextRun)
        XCTAssertGreaterThan(task.nextRun!, Int64(Date().timeIntervalSince1970 - 1))
    }

    // MARK: - ScheduledTaskStore CRUD

    func testScheduledTaskStore_Create() async throws {
        let dbQueue = try TestHelpers.makeDatabase()
        let store = ScheduledTaskStore(dbQueue: dbQueue)

        let task = ScheduledTask(title: "Morning", prompt: "Summarize my day", schedule: .daily(hour: 8, minute: 0))
        try await store.create(task)

        let all = try await store.fetchAll()
        XCTAssertEqual(all.count, 1)
        XCTAssertEqual(all.first?.title, "Morning")
    }

    func testScheduledTaskStore_FetchAll_OrderedByCreatedAtDesc() async throws {
        let dbQueue = try TestHelpers.makeDatabase()
        let store = ScheduledTaskStore(dbQueue: dbQueue)

        let t1 = ScheduledTask(title: "First", prompt: "A", schedule: .daily(hour: 9, minute: 0),
                               createdAt: 1000)
        let t2 = ScheduledTask(title: "Second", prompt: "B", schedule: .daily(hour: 10, minute: 0),
                               createdAt: 2000)
        try await store.create(t1)
        try await store.create(t2)

        let all = try await store.fetchAll()
        XCTAssertEqual(all.first?.title, "Second")
        XCTAssertEqual(all.last?.title, "First")
    }

    func testScheduledTaskStore_Update() async throws {
        let dbQueue = try TestHelpers.makeDatabase()
        let store = ScheduledTaskStore(dbQueue: dbQueue)

        var task = ScheduledTask(title: "Test", prompt: "X", schedule: .daily(hour: 9, minute: 0))
        try await store.create(task)

        task.enabled = false
        try await store.update(task)

        let all = try await store.fetchAll()
        XCTAssertEqual(all.first?.enabled, false)
    }

    func testScheduledTaskStore_Delete() async throws {
        let dbQueue = try TestHelpers.makeDatabase()
        let store = ScheduledTaskStore(dbQueue: dbQueue)

        let task = ScheduledTask(title: "Test", prompt: "X", schedule: .daily(hour: 9, minute: 0))
        try await store.create(task)

        let deleted = try await store.delete(task.id)
        XCTAssertTrue(deleted)

        let all = try await store.fetchAll()
        XCTAssertTrue(all.isEmpty)
    }

    func testScheduledTaskStore_Delete_ReturnsFalseForMissingId() async throws {
        let dbQueue = try TestHelpers.makeDatabase()
        let store = ScheduledTaskStore(dbQueue: dbQueue)

        let deleted = try await store.delete("nonexistent-id")
        XCTAssertFalse(deleted)
    }

    // MARK: - fetchDue

    func testFetchDueTasks_ReturnsEnabledTasksWithNextRunBeforeTimestamp() async throws {
        let dbQueue = try TestHelpers.makeDatabase()
        let store = ScheduledTaskStore(dbQueue: dbQueue)

        let now = Int64(Date().timeIntervalSince1970)
        var dueTask = ScheduledTask(title: "Due", prompt: "Go", schedule: .daily(hour: 9, minute: 0))
        dueTask.nextRun = now - 60  // 1 minute ago
        try await store.create(dueTask)

        var futureTask = ScheduledTask(title: "Future", prompt: "Later", schedule: .daily(hour: 23, minute: 59))
        futureTask.nextRun = now + 3600
        try await store.create(futureTask)

        let due = try await store.fetchDue(before: now)
        XCTAssertEqual(due.count, 1)
        XCTAssertEqual(due.first?.title, "Due")
    }

    func testFetchDueTasks_ExcludesDisabledTasks() async throws {
        let dbQueue = try TestHelpers.makeDatabase()
        let store = ScheduledTaskStore(dbQueue: dbQueue)

        let now = Int64(Date().timeIntervalSince1970)
        var disabledTask = ScheduledTask(title: "Disabled", prompt: "Nope", schedule: .daily(hour: 9, minute: 0))
        disabledTask.nextRun = now - 60
        disabledTask.enabled = false
        try await store.create(disabledTask)

        let due = try await store.fetchDue(before: now)
        XCTAssertTrue(due.isEmpty)
    }

    func testFetchDueTasks_ExcludesTasksWithNilNextRun() async throws {
        let dbQueue = try TestHelpers.makeDatabase()
        let store = ScheduledTaskStore(dbQueue: dbQueue)

        let now = Int64(Date().timeIntervalSince1970)
        var nilNextRun = ScheduledTask(title: "No next run", prompt: "Done", schedule: .once(timestamp: now - 100))
        nilNextRun.nextRun = nil
        try await store.create(nilNextRun)

        let due = try await store.fetchDue(before: now)
        XCTAssertTrue(due.isEmpty)
    }
}
