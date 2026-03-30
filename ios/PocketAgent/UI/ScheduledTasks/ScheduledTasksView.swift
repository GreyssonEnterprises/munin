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

// MARK: - ScheduledTasksView

/// Lists all scheduled tasks with enable/disable toggle and swipe-to-delete.
struct ScheduledTasksView: View {

    @Environment(AppState.self) private var appState

    @State private var tasks: [ScheduledTask] = []
    @State private var isLoading: Bool = false
    @State private var showAddTask: Bool = false

    var body: some View {
        List {
            if isLoading && tasks.isEmpty {
                HStack {
                    ProgressView().controlSize(.small)
                    Text("Loading tasks…")
                        .foregroundStyle(.secondary)
                }
            } else if tasks.isEmpty {
                Label("No scheduled tasks", systemImage: "clock.badge")
                    .foregroundStyle(.secondary)
                    .font(.subheadline)
            } else {
                ForEach(tasks, id: \.id) { task in
                    ScheduledTaskRow(
                        task: task,
                        onToggle: { updated in
                            Task { await toggleTask(updated) }
                        }
                    )
                }
                .onDelete { offsets in
                    Task { await deleteTasks(at: offsets) }
                }
            }
        }
        .navigationTitle("Scheduled Tasks")
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showAddTask = true
                } label: {
                    Image(systemName: "plus")
                        .accessibilityLabel("Add scheduled task")
                }
            }
        }
        .task { await loadTasks() }
        .sheet(isPresented: $showAddTask) {
            NavigationStack {
                ScheduledTaskEditView()
                    .environment(appState)
            }
            .onDisappear { Task { await loadTasks() } }
        }
    }

    // MARK: - Data

    private func loadTasks() async {
        isLoading = true
        defer { isLoading = false }
        do {
            tasks = try await appState.scheduledTaskStore.fetchAll()
        } catch {
            Log.ui.error("ScheduledTasksView.loadTasks: \(error)")
            appState.errorMessage = "Failed to load tasks: \(error.localizedDescription)"
        }
    }

    private func toggleTask(_ task: ScheduledTask) async {
        var updated = task
        updated.enabled.toggle()
        do {
            try await appState.scheduledTaskStore.update(updated)
            tasks = try await appState.scheduledTaskStore.fetchAll()
        } catch {
            Log.ui.error("ScheduledTasksView.toggleTask: \(error)")
            appState.errorMessage = "Failed to update task: \(error.localizedDescription)"
        }
    }

    private func deleteTasks(at offsets: IndexSet) async {
        let idsToDelete = offsets.map { tasks[$0].id }
        do {
            for id in idsToDelete {
                try await appState.scheduledTaskStore.delete(id)
            }
            tasks = try await appState.scheduledTaskStore.fetchAll()
        } catch {
            Log.ui.error("ScheduledTasksView.deleteTasks: \(error)")
            appState.errorMessage = "Failed to delete task: \(error.localizedDescription)"
        }
    }
}

// MARK: - ScheduledTaskRow

private struct ScheduledTaskRow: View {

    let task: ScheduledTask
    let onToggle: (ScheduledTask) -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: scheduleIcon)
                .font(.title2)
                .foregroundStyle(task.enabled ? Color.white : Color.secondary)
                .frame(width: 40, height: 40)
                .background(task.enabled ? Color.accentColor : Color.secondary.opacity(0.2))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                Text(task.title)
                    .font(.headline)
                    .lineLimit(1)

                if let subtitle = scheduleSubtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer()

            Toggle("", isOn: Binding(
                get: { task.enabled },
                set: { _ in onToggle(task) }
            ))
            .labelsHidden()
            .accessibilityLabel(task.enabled ? "Disable \(task.title)" : "Enable \(task.title)")
            .accessibilityHint("Toggles whether this scheduled task runs automatically")
        }
        .padding(.vertical, 4)
        .accessibilityLabel("\(task.title), \(task.enabled ? "enabled" : "disabled")")
    }

    private var scheduleIcon: String {
        guard let schedule = task.schedule else { return "clock" }
        switch schedule {
        case .once:   return "clock.badge.checkmark"
        case .daily:  return "clock.arrow.circlepath"
        case .weekly: return "calendar.circle"
        }
    }

    private var scheduleSubtitle: String? {
        guard let schedule = task.schedule else { return nil }
        switch schedule {
        case .once(let ts):
            let date = Date(timeIntervalSince1970: TimeInterval(ts))
            return "Once: \(date.formatted(date: .abbreviated, time: .shortened))"
        case .daily(let hour, let minute):
            return String(format: "Daily at %02d:%02d", hour, minute)
        case .weekly(let day, let hour, let minute):
            let dayName = Calendar.current.weekdaySymbols[day - 1]
            return String(format: "Weekly on %@ at %02d:%02d", dayName, hour, minute)
        }
    }
}
