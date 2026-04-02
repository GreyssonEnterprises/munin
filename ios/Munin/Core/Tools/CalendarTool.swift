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

// MARK: - CalendarTool

/// Agent tool for reading and writing the device calendar via EventKit.
///
/// Requires `DeviceCapability.calendar` permission before any operation proceeds.
/// Delegates all store access to ``CalendarStoreProviding`` for easy testability.
struct CalendarTool: AgentTool {

    let name = "calendar"
    let description = "Manage calendar events: list, search, create, update, and delete. All dates must be ISO 8601."

    let parametersSchema = """
    {
      "type": "object",
      "properties": {
        "operation": {
          "type": "string",
          "enum": ["list_events","search_events","create_event","update_event","delete_event"],
          "description": "Calendar operation to perform"
        },
        "start_date":  {"type":"string","description":"Range start (ISO 8601)"},
        "end_date":    {"type":"string","description":"Range end (ISO 8601) — max 90-day span for list_events"},
        "calendar_id": {"type":"string","description":"Optional calendar identifier"},
        "query":       {"type":"string","description":"Search text (search_events only)"},
        "title":       {"type":"string","description":"Event title (create / update)"},
        "location":    {"type":"string","description":"Event location"},
        "notes":       {"type":"string","description":"Event notes / description"},
        "is_all_day":  {"type":"boolean","description":"True for all-day events"},
        "recurrence":  {"type":"object","description":"Recurrence spec: {frequency, interval, daysOfWeek?, endDate?}"},
        "alarms":      {"type":"array","items":{"type":"integer"},"description":"Alarm offsets in minutes before start"},
        "event_id":    {"type":"string","description":"Event identifier (update / delete)"},
        "span":        {"type":"string","enum":["this_event","future_events"],"description":"Scope for update / delete"}
      },
      "required": ["operation"]
    }
    """

    private let store: any CalendarStoreProviding
    private let permissionManager: PermissionManager

    init(store: any CalendarStoreProviding = StubCalendarStore(), permissionManager: PermissionManager) {
        self.store = store
        self.permissionManager = permissionManager
    }

    // MARK: - AgentTool

    func execute(arguments: String) async throws -> String {
        guard let data = arguments.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let operation = json["operation"] as? String else {
            return "Error: Invalid arguments. Expected {\"operation\": \"...\"}"
        }

        // Gate every operation behind a permission check.
        let status = await permissionManager.requestAccess(.calendar, toolName: name, conversationId: nil)
        guard status == .allowed else {
            return "Error: Calendar access denied. Enable calendar access in the app's Settings."
        }

        Log.tools.info("calendar: operation=\(operation, privacy: .public)")

        switch operation {
        case "list_events":   return await listEvents(json: json)
        case "search_events": return await searchEvents(json: json)
        case "create_event":  return await createEvent(json: json)
        case "update_event":  return await updateEvent(json: json)
        case "delete_event":  return await deleteEvent(json: json)
        default:
            return "Error: Unknown operation '\(operation)'. Valid: list_events, search_events, create_event, update_event, delete_event."
        }
    }

    // MARK: - list_events

    private func listEvents(json: [String: Any]) async -> String {
        guard let startStr = json["start_date"] as? String,
              let endStr   = json["end_date"]   as? String,
              let startDate = parseDate(startStr),
              let endDate   = parseDate(endStr) else {
            return "Error: list_events requires valid start_date and end_date (ISO 8601)."
        }

        let daysDiff = Calendar.current.dateComponents([.day], from: startDate, to: endDate).day ?? 0
        guard daysDiff <= 90 else {
            return "Error: Date range exceeds the 90-day maximum (\(daysDiff) days). Narrow the range."
        }

        let calendarId = json["calendar_id"] as? String

        do {
            let events = try await store.listEvents(startDate: startDate, endDate: endDate, calendarId: calendarId)
            guard !events.isEmpty else {
                return "No events found between \(startStr) and \(endStr)."
            }
            return formatEvents(events, header: "Events \(startStr) → \(endStr)")
        } catch {
            Log.tools.error("calendar: list_events error: \(error)")
            return "Error: Failed to list events: \(error.localizedDescription)"
        }
    }

    // MARK: - search_events

    private func searchEvents(json: [String: Any]) async -> String {
        guard let query = json["query"] as? String, !query.isEmpty else {
            return "Error: search_events requires a non-empty query."
        }

        let now = Date()
        let startDate = parseDate(json["start_date"] as? String ?? "")
            ?? Calendar.current.date(byAdding: .day, value: -30, to: now)!
        let endDate = parseDate(json["end_date"] as? String ?? "")
            ?? Calendar.current.date(byAdding: .day, value: 30, to: now)!

        do {
            let events = try await store.searchEvents(query: query, startDate: startDate, endDate: endDate)
            guard !events.isEmpty else {
                return "No events found matching '\(query)'."
            }
            return formatEvents(events, header: "Events matching '\(query)'")
        } catch {
            Log.tools.error("calendar: search_events error: \(error)")
            return "Error: Failed to search events: \(error.localizedDescription)"
        }
    }

    // MARK: - create_event

    private func createEvent(json: [String: Any]) async -> String {
        guard let title     = json["title"]      as? String, !title.isEmpty,
              let startStr  = json["start_date"] as? String,
              let endStr    = json["end_date"]   as? String,
              let startDate = parseDate(startStr),
              let endDate   = parseDate(endStr) else {
            return "Error: create_event requires title, start_date, and end_date."
        }

        let isAllDay   = json["is_all_day"]   as? Bool   ?? false
        let location   = json["location"]     as? String
        let notes      = json["notes"]        as? String
        let calendarId = json["calendar_id"]  as? String
        let alarms     = json["alarms"]       as? [Int]

        var recurrence: RecurrenceSpec?
        if let recurrenceDict = json["recurrence"] as? [String: Any],
           let recurrenceData = try? JSONSerialization.data(withJSONObject: recurrenceDict) {
            recurrence = try? JSONDecoder().decode(RecurrenceSpec.self, from: recurrenceData)
        }

        do {
            let eventId = try await store.createEvent(
                title: title, startDate: startDate, endDate: endDate,
                location: location, notes: notes, isAllDay: isAllDay,
                calendarId: calendarId, recurrence: recurrence, alarms: alarms
            )
            return "✅ Event created\n🆔 \(eventId)\n📅 \(title)\n🕐 \(startStr) → \(endStr)"
        } catch {
            Log.tools.error("calendar: create_event error: \(error)")
            return "Error: Failed to create event: \(error.localizedDescription)"
        }
    }

    // MARK: - update_event

    private func updateEvent(json: [String: Any]) async -> String {
        guard let eventId = json["event_id"] as? String, !eventId.isEmpty else {
            return "Error: update_event requires event_id."
        }

        let span = EventSpan(rawValue: json["span"] as? String ?? "") ?? .thisEvent

        do {
            let result = try await store.updateEvent(
                eventId:   eventId,
                title:     json["title"]      as? String,
                startDate: parseDate(json["start_date"] as? String ?? ""),
                endDate:   parseDate(json["end_date"]   as? String ?? ""),
                location:  json["location"]   as? String,
                notes:     json["notes"]      as? String,
                span:      span
            )
            return "✅ \(result)"
        } catch {
            Log.tools.error("calendar: update_event error: \(error)")
            return "Error: Failed to update event: \(error.localizedDescription)"
        }
    }

    // MARK: - delete_event

    private func deleteEvent(json: [String: Any]) async -> String {
        guard let eventId = json["event_id"] as? String, !eventId.isEmpty else {
            return "Error: delete_event requires event_id."
        }

        let span = EventSpan(rawValue: json["span"] as? String ?? "") ?? .thisEvent

        do {
            let result = try await store.deleteEvent(eventId: eventId, span: span)
            return "✅ \(result)"
        } catch {
            Log.tools.error("calendar: delete_event error: \(error)")
            return "Error: Failed to delete event: \(error.localizedDescription)"
        }
    }

    // MARK: - Formatting

    private func formatEvents(_ events: [CalendarEventResult], header: String) -> String {
        let fmt = ISO8601DateFormatter()
        fmt.formatOptions = [.withFullDate, .withTime, .withDashSeparatorInDate, .withColonSeparatorInTime]

        let lines = events.map { event -> String in
            var parts: [String] = ["📅 \(event.title)"]
            if event.isAllDay {
                parts.append("🕐 All Day (\(fmt.string(from: event.startDate)))")
            } else {
                parts.append("🕐 \(fmt.string(from: event.startDate)) → \(fmt.string(from: event.endDate))")
            }
            if let loc  = event.location      { parts.append("📍 \(loc)") }
            if let rule = event.recurrenceRule { parts.append("🔁 \(rule)") }
            parts.append("🆔 \(event.eventId)")
            return parts.joined(separator: "\n")
        }

        let count = events.count
        return "\(header) (\(count) event\(count == 1 ? "" : "s")):\n\n" +
               lines.joined(separator: "\n\n")
    }

    // MARK: - Date Parsing

    /// Tries multiple ISO 8601 formats (datetime with/without timezone, date-only).
    private func parseDate(_ string: String) -> Date? {
        guard !string.isEmpty else { return nil }

        let full = ISO8601DateFormatter()

        let dateOnly = ISO8601DateFormatter()
        dateOnly.formatOptions = [.withFullDate]

        let withZone = ISO8601DateFormatter()
        withZone.formatOptions = [.withInternetDateTime]

        for formatter in [full, withZone, dateOnly] {
            if let date = formatter.date(from: string) { return date }
        }
        return nil
    }
}
