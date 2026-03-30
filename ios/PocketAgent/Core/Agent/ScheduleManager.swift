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
import os

// MARK: - ScheduleManager

/// Polls for due scheduled tasks and triggers their execution.
///
/// Uses a background `Task` to wake every `pollInterval` seconds and check
/// `ScheduledTaskStore` for tasks whose `nextRun` has passed.
actor ScheduleManager {

    // MARK: - Dependencies

    private let store: ScheduledTaskStore
    private let pollInterval: TimeInterval

    // MARK: - State

    private var timerTask: Task<Void, Never>?

    /// Callback invoked on the actor when a task is due. Wired by `AppState`.
    var onExecuteTask: (@Sendable (ScheduledTask) async -> Void)?

    // MARK: - Init

    init(store: ScheduledTaskStore, pollInterval: TimeInterval = 60) {
        self.store = store
        self.pollInterval = pollInterval
    }

    // MARK: - Lifecycle

    /// Starts the polling loop. No-op if already running.
    func start() {
        guard timerTask == nil else { return }
        Log.agent.info("ScheduleManager: starting (pollInterval=\(self.pollInterval, privacy: .public)s)")
        timerTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(self?.pollInterval ?? 60))
                guard !Task.isCancelled else { break }
                await self?.checkDueTasks()
            }
        }
    }

    /// Cancels the polling loop.
    func stop() {
        timerTask?.cancel()
        timerTask = nil
        Log.agent.info("ScheduleManager: stopped")
    }

    // MARK: - Execution

    /// Checks for due tasks, executes them, and advances their schedule.
    func checkDueTasks() async {
        let now = Int64(Date().timeIntervalSince1970)
        do {
            let dueTasks = try await store.fetchDue(before: now)
            guard !dueTasks.isEmpty else { return }
            Log.agent.info("ScheduleManager: \(dueTasks.count, privacy: .public) task(s) due")

            for task in dueTasks {
                Log.agent.info("ScheduleManager: executing '\(task.title, privacy: .public)'")
                await onExecuteTask?(task)

                var updated = task
                updated.lastRun = now

                if let schedule = task.schedule {
                    switch schedule {
                    case .once:
                        // One-shot: disable after execution.
                        updated.enabled = false
                        updated.nextRun = nil
                    default:
                        updated.nextRun = schedule.nextRunTimestamp(after: Date())
                    }
                } else {
                    updated.enabled = false
                }

                try? await store.update(updated)
            }
        } catch {
            Log.agent.error("ScheduleManager.checkDueTasks: \(error)")
        }
    }
}
