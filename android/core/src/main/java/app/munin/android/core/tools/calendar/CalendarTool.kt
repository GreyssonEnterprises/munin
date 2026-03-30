/*
 * Copyright 2026 Munin Contributors
 * SPDX-License-Identifier: Apache-2.0
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 */

package app.munin.android.core.tools.calendar

import app.munin.android.core.permissions.AuditStore
import app.munin.android.core.permissions.DeviceCapability
import app.munin.android.core.permissions.PermissionDeniedException
import app.munin.android.core.permissions.PermissionManager
import app.munin.android.core.tools.AgentTool
import kotlinx.coroutines.CancellationException
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone

/// Tool for reading and creating calendar events.
/// Requires DeviceCapability.CALENDAR permission.
class CalendarTool(
    private val permissionManager: PermissionManager,
    private val auditStore: AuditStore,
    private val calendarProvider: CalendarProvider,
) : AgentTool {
    override val name = "calendar"
    override val description = "Read and create calendar events. Can list events in a date range, create new events, and show available calendars."
    override val parametersSchema = """
        {
            "type": "object",
            "properties": {
                "operation": {
                    "type": "string",
                    "enum": ["list_events", "create_event", "get_calendars"],
                    "description": "The operation to perform"
                },
                "start_date": {
                    "type": "string",
                    "description": "Start date in ISO 8601 format (e.g. '2026-03-21T00:00:00Z') for list_events"
                },
                "end_date": {
                    "type": "string",
                    "description": "End date in ISO 8601 format for list_events"
                },
                "title": {
                    "type": "string",
                    "description": "Event title for create_event"
                },
                "start": {
                    "type": "string",
                    "description": "Event start time in ISO 8601 format for create_event"
                },
                "end": {
                    "type": "string",
                    "description": "Event end time in ISO 8601 format for create_event"
                },
                "description": {
                    "type": "string",
                    "description": "Event description for create_event"
                },
                "location": {
                    "type": "string",
                    "description": "Event location for create_event"
                }
            },
            "required": ["operation"]
        }
    """.trimIndent()

    private val json = Json { ignoreUnknownKeys = true }
    private val isoFormat = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss'Z'", Locale.US).apply {
        timeZone = TimeZone.getTimeZone("UTC")
    }
    private val displayFormat = SimpleDateFormat("MMM d, yyyy h:mm a", Locale.US)

    override suspend fun execute(arguments: String): String {
        return try {
            permissionManager.requireAuthorization(DeviceCapability.CALENDAR, name)

            val args = json.parseToJsonElement(arguments).jsonObject
            val operation = args["operation"]?.jsonPrimitive?.content
                ?: return "Error: Missing 'operation' parameter"

            val result = when (operation) {
                "list_events" -> listEvents(args)
                "create_event" -> createEvent(args)
                "get_calendars" -> getCalendars()
                else -> "Error: Unknown operation '$operation'. Use 'list_events', 'create_event', or 'get_calendars'."
            }

            auditStore.logToolExecution(name, success = true, detail = "operation=$operation", capability = DeviceCapability.CALENDAR)
            result
        } catch (e: PermissionDeniedException) {
            "Error: Calendar permission not granted. Please enable calendar access in settings."
        } catch (e: Exception) {
            if (e is CancellationException) throw e
            auditStore.logToolExecution(name, success = false, detail = e.message, capability = DeviceCapability.CALENDAR)
            "Error: Calendar operation failed - ${e.message}"
        }
    }

    private suspend fun listEvents(args: kotlinx.serialization.json.JsonObject): String {
        val startStr = args["start_date"]?.jsonPrimitive?.content
            ?: return "Error: Missing 'start_date' parameter"
        val endStr = args["end_date"]?.jsonPrimitive?.content
            ?: return "Error: Missing 'end_date' parameter"

        val startMillis = parseDate(startStr) ?: return "Error: Invalid start_date format. Use ISO 8601 (e.g. '2026-03-21T00:00:00Z')"
        val endMillis = parseDate(endStr) ?: return "Error: Invalid end_date format. Use ISO 8601 (e.g. '2026-03-22T00:00:00Z')"

        if (endMillis <= startMillis) return "Error: end_date must be after start_date"

        val events = calendarProvider.listEvents(startMillis, endMillis)
        if (events.isEmpty()) return "No events found in the specified date range."

        return buildString {
            append("Events (${events.size}):\n\n")
            events.forEachIndexed { i, event ->
                append("${i + 1}. ${event.title}\n")
                append("   Start: ${displayFormat.format(Date(event.startMillis))}\n")
                append("   End: ${displayFormat.format(Date(event.endMillis))}")
                if (event.location != null) append("\n   Location: ${event.location}")
                if (event.description != null) append("\n   Description: ${event.description}")
                if (i < events.size - 1) append("\n\n")
            }
        }
    }

    private suspend fun createEvent(args: kotlinx.serialization.json.JsonObject): String {
        val title = args["title"]?.jsonPrimitive?.content
            ?: return "Error: Missing 'title' parameter"
        val startStr = args["start"]?.jsonPrimitive?.content
            ?: return "Error: Missing 'start' parameter"
        val endStr = args["end"]?.jsonPrimitive?.content
            ?: return "Error: Missing 'end' parameter"

        val startMillis = parseDate(startStr) ?: return "Error: Invalid start time format"
        val endMillis = parseDate(endStr) ?: return "Error: Invalid end time format"

        if (endMillis <= startMillis) return "Error: End time must be after start time"

        val description = args["description"]?.jsonPrimitive?.content
        val location = args["location"]?.jsonPrimitive?.content

        val eventId = calendarProvider.createEvent(
            title = title.take(500),
            startMillis = startMillis,
            endMillis = endMillis,
            description = description?.take(2000),
            location = location?.take(500),
        )

        return "Event created successfully:\n  Title: $title\n  Start: ${displayFormat.format(Date(startMillis))}\n  End: ${displayFormat.format(Date(endMillis))}\n  ID: $eventId"
    }

    private suspend fun getCalendars(): String {
        val calendars = calendarProvider.getCalendars()
        if (calendars.isEmpty()) return "No calendars found on this device."

        return buildString {
            append("Available calendars (${calendars.size}):\n\n")
            calendars.forEachIndexed { i, cal ->
                append("${i + 1}. ${cal.name} (${cal.accountName})\n   ID: ${cal.id}")
                if (i < calendars.size - 1) append("\n")
            }
        }
    }

    private fun parseDate(dateStr: String): Long? {
        return try {
            isoFormat.parse(dateStr)?.time
        } catch (_: Exception) {
            null
        }
    }
}
