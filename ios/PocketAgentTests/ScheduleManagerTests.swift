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

// MARK: - ScheduleManagerTests

final class ScheduleManagerTests: XCTestCase {

    // MARK: - checkDueTasks executes task

    func testCheckDueTasksExecutesTask() async throws {
        let dbQueue = try TestHelpers.makeDatabase()
        let store = ScheduledTaskStore(dbQueue: dbQueue)
        let manager = ScheduleManager(store: store, pollInterval: 9999) // no auto-poll

        // Insert a task that is due
        let now = Int64(Date().timeIntervalSince1970)
        var task = ScheduledTask(title: "Due Task", prompt: "Hello world", schedule: .daily(hour: 9, minute: 0))
        task.nextRun = now - 30
        try await store.create(task)

        // Wire callback
        nonisolated(unsafe) var executedPrompts: [String] = []
        await manager.setCallback { t in
            executedPrompts.append(t.prompt)
        }

        await manager.checkDueTasks()

        XCTAssertEqual(executedPrompts, ["Hello world"])
    }

    func testCheckDueTasksUpdatesNextRun() async throws {
        let dbQueue = try TestHelpers.makeDatabase()
        let store = ScheduledTaskStore(dbQueue: dbQueue)
        let manager = ScheduleManager(store: store, pollInterval: 9999)

        let now = Int64(Date().timeIntervalSince1970)
        var task = ScheduledTask(title: "Daily", prompt: "Check in", schedule: .daily(hour: 9, minute: 0))
        task.nextRun = now - 30
        try await store.create(task)

        await manager.setCallback { _ in }
        await manager.checkDueTasks()

        // nextRun should now be in the future
        let updated = try await store.fetchAll()
        XCTAssertEqual(updated.count, 1)
        XCTAssertNotNil(updated.first?.nextRun)
        XCTAssertGreaterThan(updated.first!.nextRun!, now)
    }

    func testCheckDueTasksDisablesOnceTask() async throws {
        let dbQueue = try TestHelpers.makeDatabase()
        let store = ScheduledTaskStore(dbQueue: dbQueue)
        let manager = ScheduleManager(store: store, pollInterval: 9999)

        let now = Int64(Date().timeIntervalSince1970)
        var task = ScheduledTask(
            title: "One shot",
            prompt: "Fire once",
            schedule: .once(timestamp: now - 10)
        )
        task.nextRun = now - 10
        try await store.create(task)

        await manager.setCallback { _ in }
        await manager.checkDueTasks()

        let updated = try await store.fetchAll()
        XCTAssertEqual(updated.first?.enabled, false)
        XCTAssertNil(updated.first?.nextRun)
    }

    func testDisabledTaskNotExecuted() async throws {
        let dbQueue = try TestHelpers.makeDatabase()
        let store = ScheduledTaskStore(dbQueue: dbQueue)
        let manager = ScheduleManager(store: store, pollInterval: 9999)

        let now = Int64(Date().timeIntervalSince1970)
        var task = ScheduledTask(title: "Disabled", prompt: "Skip me", schedule: .daily(hour: 9, minute: 0))
        task.nextRun = now - 30
        task.enabled = false
        try await store.create(task)

        nonisolated(unsafe) var executed = false
        await manager.setCallback { _ in executed = true }
        await manager.checkDueTasks()

        XCTAssertFalse(executed)
    }

    func testNoDueTasksNoExecution() async throws {
        let dbQueue = try TestHelpers.makeDatabase()
        let store = ScheduledTaskStore(dbQueue: dbQueue)
        let manager = ScheduleManager(store: store, pollInterval: 9999)

        var task = ScheduledTask(title: "Future", prompt: "Later", schedule: .daily(hour: 23, minute: 59))
        task.nextRun = Int64(Date().timeIntervalSince1970 + 86400)
        try await store.create(task)

        nonisolated(unsafe) var executed = false
        await manager.setCallback { _ in executed = true }
        await manager.checkDueTasks()

        XCTAssertFalse(executed)
    }

    func testCheckDueTasksSetsLastRun() async throws {
        let dbQueue = try TestHelpers.makeDatabase()
        let store = ScheduledTaskStore(dbQueue: dbQueue)
        let manager = ScheduleManager(store: store, pollInterval: 9999)

        let now = Int64(Date().timeIntervalSince1970)
        var task = ScheduledTask(title: "Track", prompt: "Record", schedule: .daily(hour: 9, minute: 0))
        task.nextRun = now - 30
        try await store.create(task)

        await manager.setCallback { _ in }
        await manager.checkDueTasks()

        let updated = try await store.fetchAll()
        XCTAssertNotNil(updated.first?.lastRun)
        XCTAssertGreaterThanOrEqual(updated.first!.lastRun!, now)
    }
}

// MARK: - ScheduleManager test helper

extension ScheduleManager {
    /// Test-only helper to set the callback from outside the actor.
    func setCallback(_ callback: @escaping @Sendable (ScheduledTask) async -> Void) {
        onExecuteTask = callback
    }
}
