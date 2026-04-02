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
import GRDB

// MARK: - TaskSchedule

/// Defines when a scheduled task should execute.
enum TaskSchedule: Codable, Sendable, Equatable {
    case once(timestamp: Int64)
    case daily(hour: Int, minute: Int)
    case weekly(dayOfWeek: Int, hour: Int, minute: Int) // 1=Sunday..7=Saturday

    /// Computes the next run timestamp after the given date.
    func nextRunTimestamp(after date: Date = Date()) -> Int64 {
        let calendar = Calendar.current
        switch self {
        case .once(let ts):
            return ts

        case .daily(let hour, let minute):
            var components = calendar.dateComponents([.year, .month, .day], from: date)
            components.hour = hour
            components.minute = minute
            components.second = 0
            guard let candidate = calendar.date(from: components) else {
                return Int64(date.timeIntervalSince1970) + 86400
            }
            let target = candidate <= date
                ? calendar.date(byAdding: .day, value: 1, to: candidate)!
                : candidate
            return Int64(target.timeIntervalSince1970)

        case .weekly(let dayOfWeek, let hour, let minute):
            var components = calendar.dateComponents([.year, .month, .day], from: date)
            components.hour = hour
            components.minute = minute
            components.second = 0
            components.weekday = dayOfWeek
            guard let candidate = calendar.nextDate(
                after: date,
                matching: components,
                matchingPolicy: .nextTime
            ) else {
                return Int64(date.timeIntervalSince1970) + 604800
            }
            return Int64(candidate.timeIntervalSince1970)
        }
    }
}

// MARK: - ScheduledTask

/// A persisted task that runs a prompt on a recurring schedule.
struct ScheduledTask: Codable, FetchableRecord, PersistableRecord, Sendable {

    static let databaseTableName = "scheduled_tasks"

    var id: String
    var title: String
    var prompt: String
    /// JSON-encoded `TaskSchedule` stored as text.
    var scheduleJSON: String
    var enabled: Bool
    var lastRun: Int64?
    var nextRun: Int64?
    var createdAt: Int64

    // MARK: - Init

    init(
        id: String = UUID().uuidString,
        title: String,
        prompt: String,
        schedule: TaskSchedule,
        enabled: Bool = true,
        lastRun: Int64? = nil,
        createdAt: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.id = id
        self.title = title
        self.prompt = prompt
        self.scheduleJSON = Self.encode(schedule)
        self.enabled = enabled
        self.lastRun = lastRun
        self.nextRun = schedule.nextRunTimestamp()
        self.createdAt = createdAt
    }

    // MARK: - Computed

    /// Decodes the stored JSON back to a `TaskSchedule`.
    var schedule: TaskSchedule? {
        guard let data = scheduleJSON.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(TaskSchedule.self, from: data)
    }

    // MARK: - Helpers

    private static func encode(_ schedule: TaskSchedule) -> String {
        (try? String(data: JSONEncoder().encode(schedule), encoding: .utf8)) ?? "{}"
    }

    // MARK: - CodingKeys

    enum CodingKeys: String, CodingKey {
        case id, title, prompt, enabled
        case scheduleJSON = "schedule_json"
        case lastRun = "last_run"
        case nextRun = "next_run"
        case createdAt = "created_at"
    }
}
