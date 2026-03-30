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

package app.munin.android.core.tools.reminders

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

/// Tool for managing reminders/tasks on the device.
/// Requires DeviceCapability.REMINDERS permission.
class RemindersTool(
    private val permissionManager: PermissionManager,
    private val auditStore: AuditStore,
    private val remindersProvider: RemindersProvider,
) : AgentTool {
    override val name = "reminders"
    override val description = "Create, list, and complete reminders/tasks. Manage your to-do items."
    override val parametersSchema = """
        {
            "type": "object",
            "properties": {
                "operation": {
                    "type": "string",
                    "enum": ["list", "create", "complete"],
                    "description": "The operation to perform"
                },
                "title": {
                    "type": "string",
                    "description": "Reminder title for 'create' operation"
                },
                "due_date": {
                    "type": "string",
                    "description": "Due date in ISO 8601 format for 'create' operation"
                },
                "notes": {
                    "type": "string",
                    "description": "Additional notes for 'create' operation"
                },
                "id": {
                    "type": "string",
                    "description": "Reminder ID for 'complete' operation"
                }
            },
            "required": ["operation"]
        }
    """.trimIndent()

    private val json = Json { ignoreUnknownKeys = true }
    private val isoFormat = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss'Z'", Locale.US).apply {
        timeZone = TimeZone.getTimeZone("UTC")
    }
    private val displayFormat = SimpleDateFormat("MMM d, yyyy", Locale.US)

    override suspend fun execute(arguments: String): String {
        return try {
            permissionManager.requireAuthorization(DeviceCapability.REMINDERS, name)

            val args = json.parseToJsonElement(arguments).jsonObject
            val operation = args["operation"]?.jsonPrimitive?.content
                ?: return "Error: Missing 'operation' parameter"

            val result = when (operation) {
                "list" -> listReminders()
                "create" -> createReminder(args)
                "complete" -> completeReminder(args)
                else -> "Error: Unknown operation '$operation'. Use 'list', 'create', or 'complete'."
            }

            auditStore.logToolExecution(name, success = true, detail = "operation=$operation", capability = DeviceCapability.REMINDERS)
            result
        } catch (e: PermissionDeniedException) {
            "Error: Reminders permission not granted. Please enable reminders access in settings."
        } catch (e: Exception) {
            if (e is CancellationException) throw e
            auditStore.logToolExecution(name, success = false, detail = e.message, capability = DeviceCapability.REMINDERS)
            "Error: Reminders operation failed - ${e.message}"
        }
    }

    private suspend fun listReminders(): String {
        val reminders = remindersProvider.list()
        if (reminders.isEmpty()) return "No reminders found."

        return buildString {
            val pending = reminders.filter { !it.isCompleted }
            val completed = reminders.filter { it.isCompleted }

            if (pending.isNotEmpty()) {
                append("Pending (${pending.size}):\n")
                pending.forEachIndexed { i, r ->
                    append("  ${i + 1}. ${r.title}")
                    if (r.dueDate != null) append(" (due: ${displayFormat.format(Date(r.dueDate))})")
                    append(" [ID: ${r.id}]")
                    if (i < pending.size - 1) append("\n")
                }
            }

            if (completed.isNotEmpty()) {
                if (pending.isNotEmpty()) append("\n\n")
                append("Completed (${completed.size}):\n")
                completed.take(5).forEachIndexed { i, r ->
                    append("  ${i + 1}. ${r.title} [done]")
                    if (i < completed.take(5).size - 1) append("\n")
                }
            }
        }
    }

    private suspend fun createReminder(args: kotlinx.serialization.json.JsonObject): String {
        val title = args["title"]?.jsonPrimitive?.content
            ?: return "Error: Missing 'title' parameter"
        val dueDateStr = args["due_date"]?.jsonPrimitive?.content
        val notes = args["notes"]?.jsonPrimitive?.content

        val dueMillis = dueDateStr?.let {
            try {
                isoFormat.parse(it)?.time
            } catch (_: Exception) {
                return "Error: Invalid due_date format. Use ISO 8601 (e.g. '2026-03-21T09:00:00Z')"
            }
        }

        val id = remindersProvider.create(
            title = title.take(500),
            dueDate = dueMillis,
            notes = notes?.take(2000),
        )

        return buildString {
            append("Reminder created:\n  Title: $title")
            if (dueMillis != null) append("\n  Due: ${displayFormat.format(Date(dueMillis))}")
            if (notes != null) append("\n  Notes: $notes")
            append("\n  ID: $id")
        }
    }

    private suspend fun completeReminder(args: kotlinx.serialization.json.JsonObject): String {
        val id = args["id"]?.jsonPrimitive?.content
            ?: return "Error: Missing 'id' parameter"

        val success = remindersProvider.complete(id)
        return if (success) {
            "Reminder '$id' marked as complete."
        } else {
            "Error: Could not find or complete reminder with ID '$id'."
        }
    }
}
