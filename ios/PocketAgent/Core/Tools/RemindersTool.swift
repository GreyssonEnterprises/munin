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

// MARK: - RemindersTool

/// Agent tool for creating and managing device reminders.
///
/// All access is gated through `PermissionManager`. Dates are parsed from
/// ISO 8601 strings. Never throws — errors are returned as descriptive strings.
struct RemindersTool: AgentTool {
    let name = "reminders"
    let description = "Manage device reminders. Actions: create, list, complete, uncomplete, listLists."
    let parametersSchema = """
    {
      "type": "object",
      "properties": {
        "action": {
          "type": "string",
          "enum": ["create", "list", "complete", "uncomplete", "listLists"],
          "description": "The reminder action to perform"
        },
        "title": {
          "type": "string",
          "description": "Reminder title (required for create; substring match for complete/uncomplete)"
        },
        "dueDate": {
          "type": "string",
          "description": "ISO 8601 due date/time (optional, for create and list filtering)"
        },
        "priority": {
          "type": "integer",
          "minimum": 0,
          "maximum": 9,
          "description": "Priority 0 (none) to 9 (highest), default 0"
        },
        "notes": {
          "type": "string",
          "description": "Additional notes for the reminder"
        },
        "list": {
          "type": "string",
          "description": "Reminder list name (optional; uses default list if omitted)"
        },
        "includeCompleted": {
          "type": "boolean",
          "description": "Include completed reminders in list results (default false)"
        },
        "dueBefore": {
          "type": "string",
          "description": "ISO 8601 upper bound for due date filter (list action)"
        },
        "dueAfter": {
          "type": "string",
          "description": "ISO 8601 lower bound for due date filter (list action)"
        }
      },
      "required": ["action"]
    }
    """

    private let permissionManager: PermissionManager
    private let reminderStore: any ReminderStoreProviding

    init(
        permissionManager: PermissionManager,
        reminderStore: any ReminderStoreProviding = StubReminderStore()
    ) {
        self.permissionManager = permissionManager
        self.reminderStore = reminderStore
    }

    // MARK: - Execute

    func execute(arguments: String) async throws -> String {
        guard let data = arguments.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return "Error: Invalid JSON arguments."
        }

        guard let action = json["action"] as? String else {
            return "Error: Missing required 'action' parameter. Use 'create', 'list', 'complete', 'uncomplete', or 'listLists'."
        }

        let status = await permissionManager.requestAccess(.reminders, toolName: name, conversationId: nil)
        guard status == .allowed else {
            return "Reminders access denied. Please enable in Settings > Privacy & Security > Reminders."
        }

        Log.tools.info("RemindersTool: executing action '\(action, privacy: .public)'")

        switch action {
        case "create":
            return await handleCreate(json)
        case "list":
            return await handleList(json)
        case "complete":
            return await handleComplete(json)
        case "uncomplete":
            return await handleUncomplete(json)
        case "listLists":
            return await handleListLists()
        default:
            return "Error: Unknown action '\(action)'. Use 'create', 'list', 'complete', 'uncomplete', or 'listLists'."
        }
    }

    // MARK: - Actions

    private func handleCreate(_ json: [String: Any]) async -> String {
        guard let title = json["title"] as? String, !title.trimmingCharacters(in: .whitespaces).isEmpty else {
            return "Error: 'create' requires a non-empty 'title' string."
        }

        let dueDate = parseDate(json["dueDate"] as? String)
        let priority = json["priority"] as? Int ?? 0
        let notes = json["notes"] as? String
        let listName = json["list"] as? String

        if let rawDate = json["dueDate"] as? String, !rawDate.isEmpty, dueDate == nil {
            return "Error: Invalid 'dueDate' format. Use ISO 8601 (e.g. '2026-03-21T09:00:00Z')."
        }

        do {
            let id = try await reminderStore.createReminder(
                title: title,
                dueDate: dueDate,
                priority: min(max(priority, 0), 9),
                notes: notes,
                listName: listName
            )

            var lines = ["✅ Created reminder: \(title)"]
            if let due = dueDate { lines.append("📅 Due: \(formatDate(due))") }
            if priority > 0 { lines.append("⚡ Priority: \(priority)") }
            if let list = listName { lines.append("📋 List: \(list)") }
            lines.append("🆔 \(id)")
            return lines.joined(separator: "\n")
        } catch {
            Log.tools.error("RemindersTool: create failed: \(error.localizedDescription, privacy: .public)")
            return "Error: Could not create reminder — \(error.localizedDescription)"
        }
    }

    private func handleList(_ json: [String: Any]) async -> String {
        let listName = json["list"] as? String
        let includeCompleted = json["includeCompleted"] as? Bool ?? false
        let dueBefore = parseDate(json["dueBefore"] as? String)
        let dueAfter = parseDate(json["dueAfter"] as? String)

        if let rawBefore = json["dueBefore"] as? String, !rawBefore.isEmpty, dueBefore == nil {
            return "Error: Invalid 'dueBefore' format. Use ISO 8601 (e.g. '2026-03-21T09:00:00Z')."
        }
        if let rawAfter = json["dueAfter"] as? String, !rawAfter.isEmpty, dueAfter == nil {
            return "Error: Invalid 'dueAfter' format. Use ISO 8601 (e.g. '2026-03-21T09:00:00Z')."
        }

        do {
            let reminders = try await reminderStore.fetchReminders(
                listName: listName,
                includeCompleted: includeCompleted,
                dueBefore: dueBefore,
                dueAfter: dueAfter
            )

            if reminders.isEmpty {
                return "No reminders found\(listName.map { " in '\($0)'" } ?? "")."
            }

            let header = "\(reminders.count) reminder\(reminders.count == 1 ? "" : "s")\(listName.map { " in '\($0)'" } ?? ""):"
            let formatted = reminders.map { formatReminder($0) }.joined(separator: "\n")
            return "\(header)\n\n\(formatted)"
        } catch {
            Log.tools.error("RemindersTool: list failed: \(error.localizedDescription, privacy: .public)")
            return "Error: Could not list reminders — \(error.localizedDescription)"
        }
    }

    private func handleComplete(_ json: [String: Any]) async -> String {
        guard let title = json["title"] as? String, !title.trimmingCharacters(in: .whitespaces).isEmpty else {
            return "Error: 'complete' requires a non-empty 'title' string (substring match)."
        }

        do {
            let matched = try await reminderStore.completeReminder(matchingTitle: title)
            return "✅ Marked as complete: '\(matched)'"
        } catch let error as ReminderStoreError {
            return "Error: \(error.localizedDescription)"
        } catch {
            Log.tools.error("RemindersTool: complete failed: \(error.localizedDescription, privacy: .public)")
            return "Error: Could not complete reminder — \(error.localizedDescription)"
        }
    }

    private func handleUncomplete(_ json: [String: Any]) async -> String {
        guard let title = json["title"] as? String, !title.trimmingCharacters(in: .whitespaces).isEmpty else {
            return "Error: 'uncomplete' requires a non-empty 'title' string (substring match)."
        }

        do {
            let matched = try await reminderStore.uncompleteReminder(matchingTitle: title)
            return "🔄 Marked as incomplete: '\(matched)'"
        } catch let error as ReminderStoreError {
            return "Error: \(error.localizedDescription)"
        } catch {
            Log.tools.error("RemindersTool: uncomplete failed: \(error.localizedDescription, privacy: .public)")
            return "Error: Could not uncomplete reminder — \(error.localizedDescription)"
        }
    }

    private func handleListLists() async -> String {
        do {
            let lists = try await reminderStore.listReminderLists()
            if lists.isEmpty { return "No reminder lists found on this device." }
            let formatted = lists.map { "📋 \($0)" }.joined(separator: "\n")
            return "Reminder lists (\(lists.count)):\n\(formatted)"
        } catch {
            Log.tools.error("RemindersTool: listLists failed: \(error.localizedDescription, privacy: .public)")
            return "Error: Could not fetch reminder lists — \(error.localizedDescription)"
        }
    }

    // MARK: - Date Parsing / Formatting

    private func parseDate(_ raw: String?) -> Date? {
        guard let raw = raw, !raw.isEmpty else { return nil }
        // Try with fractional seconds first, then without
        let fmt1 = ISO8601DateFormatter()
        fmt1.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = fmt1.date(from: raw) { return date }
        let fmt2 = ISO8601DateFormatter()
        fmt2.formatOptions = [.withInternetDateTime]
        return fmt2.date(from: raw)
    }

    private func formatDate(_ date: Date) -> String {
        let fmt = DateFormatter()
        fmt.dateStyle = .medium
        fmt.timeStyle = .short
        return fmt.string(from: date)
    }

    private func formatReminder(_ r: ReminderResult) -> String {
        let status = r.isCompleted ? "☑️" : "⬜"
        var parts = ["\(status) \(r.title)"]
        if let due = r.dueDate { parts.append("  📅 \(formatDate(due))") }
        if r.priority > 0 { parts.append("  ⚡ Priority \(r.priority)") }
        parts.append("  📋 \(r.listName)")
        return parts.joined(separator: "\n")
    }
}
