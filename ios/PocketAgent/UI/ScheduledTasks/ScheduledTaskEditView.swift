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

import SwiftUI
import os

// MARK: - ScheduledTaskEditView

/// Form for creating a new scheduled task.
struct ScheduledTaskEditView: View {

    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    // MARK: - Form State

    @State private var title: String = ""
    @State private var prompt: String = ""
    @State private var scheduleType: ScheduleType = .daily
    @State private var onceDate: Date = Date().addingTimeInterval(3600)
    @State private var dailyTime: Date = defaultDailyTime()
    @State private var weeklyDay: Int = 2  // Monday (1=Sunday)
    @State private var weeklyTime: Date = defaultDailyTime()
    @State private var isSaving: Bool = false

    var body: some View {
        Form {
            basicSection
            scheduleSection
            scheduleDetailSection
        }
        .navigationTitle("New Scheduled Task")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbarContent }
        .disabled(isSaving)
    }

    // MARK: - Sections

    private var basicSection: some View {
        Section("Task") {
            TextField("Title", text: $title)
                .autocorrectionDisabled()

            VStack(alignment: .leading, spacing: 4) {
                Text("Prompt")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextEditor(text: $prompt)
                    .frame(minHeight: 80)
            }
        }
    }

    private var scheduleSection: some View {
        Section("Schedule Type") {
            Picker("Type", selection: $scheduleType) {
                ForEach(ScheduleType.allCases) { type in
                    Text(type.label).tag(type)
                }
            }
            .pickerStyle(.segmented)
        }
    }

    @ViewBuilder
    private var scheduleDetailSection: some View {
        switch scheduleType {
        case .once:
            Section("Run At") {
                DatePicker("Date & Time", selection: $onceDate, displayedComponents: [.date, .hourAndMinute])
            }
        case .daily:
            Section("Daily Time") {
                DatePicker("Time", selection: $dailyTime, displayedComponents: .hourAndMinute)
            }
        case .weekly:
            Section("Weekly Schedule") {
                Picker("Day of Week", selection: $weeklyDay) {
                    ForEach(1...7, id: \.self) { day in
                        Text(Calendar.current.weekdaySymbols[day - 1]).tag(day)
                    }
                }
                DatePicker("Time", selection: $weeklyTime, displayedComponents: .hourAndMinute)
            }
        }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button("Cancel") { dismiss() }
        }
        ToolbarItem(placement: .confirmationAction) {
            Button("Save") { Task { await saveTask() } }
                .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty ||
                          prompt.trimmingCharacters(in: .whitespaces).isEmpty ||
                          isSaving)
        }
    }

    // MARK: - Save

    private func saveTask() async {
        isSaving = true
        defer { isSaving = false }

        let schedule = buildSchedule()
        let task = ScheduledTask(
            title: title.trimmingCharacters(in: .whitespaces),
            prompt: prompt.trimmingCharacters(in: .whitespaces),
            schedule: schedule
        )

        do {
            try await appState.scheduledTaskStore.create(task)
            dismiss()
        } catch {
            Log.ui.error("ScheduledTaskEditView.saveTask: \(error)")
            appState.errorMessage = "Failed to save task: \(error.localizedDescription)"
        }
    }

    private func buildSchedule() -> TaskSchedule {
        switch scheduleType {
        case .once:
            return .once(timestamp: Int64(onceDate.timeIntervalSince1970))
        case .daily:
            let comps = Calendar.current.dateComponents([.hour, .minute], from: dailyTime)
            return .daily(hour: comps.hour ?? 9, minute: comps.minute ?? 0)
        case .weekly:
            let comps = Calendar.current.dateComponents([.hour, .minute], from: weeklyTime)
            return .weekly(dayOfWeek: weeklyDay, hour: comps.hour ?? 9, minute: comps.minute ?? 0)
        }
    }

    // MARK: - Helpers

    private static func defaultDailyTime() -> Date {
        var comps = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        comps.hour = 9
        comps.minute = 0
        comps.second = 0
        return Calendar.current.date(from: comps) ?? Date()
    }
}

// MARK: - ScheduleType

private enum ScheduleType: String, CaseIterable, Identifiable {
    case once, daily, weekly

    var id: String { rawValue }

    var label: String {
        switch self {
        case .once:   return "Once"
        case .daily:  return "Daily"
        case .weekly: return "Weekly"
        }
    }
}
