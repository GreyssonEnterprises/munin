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

package app.munin.android.core.tools.contacts

import app.munin.android.core.permissions.AuditStore
import app.munin.android.core.permissions.DeviceCapability
import app.munin.android.core.permissions.PermissionDeniedException
import app.munin.android.core.permissions.PermissionManager
import app.munin.android.core.tools.AgentTool
import kotlinx.coroutines.CancellationException
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive

/// Tool for reading device contacts. Read-only.
/// Requires DeviceCapability.CONTACTS permission.
class ContactsTool(
    private val permissionManager: PermissionManager,
    private val auditStore: AuditStore,
    private val contactsProvider: ContactsProvider,
) : AgentTool {
    override val name = "contacts"
    override val description = "Search and read device contacts. Read-only access to names, phone numbers, and email addresses."
    override val parametersSchema = """
        {
            "type": "object",
            "properties": {
                "operation": {
                    "type": "string",
                    "enum": ["search", "get_by_id", "list"],
                    "description": "The operation to perform"
                },
                "query": {
                    "type": "string",
                    "description": "Search query for 'search' operation"
                },
                "id": {
                    "type": "string",
                    "description": "Contact ID for 'get_by_id' operation"
                },
                "limit": {
                    "type": "integer",
                    "description": "Maximum number of results (default 20)"
                },
                "offset": {
                    "type": "integer",
                    "description": "Offset for pagination in 'list' operation"
                }
            },
            "required": ["operation"]
        }
    """.trimIndent()

    private val json = Json { ignoreUnknownKeys = true }

    override suspend fun execute(arguments: String): String {
        return try {
            permissionManager.requireAuthorization(DeviceCapability.CONTACTS, name)

            val args = json.parseToJsonElement(arguments).jsonObject
            val operation = args["operation"]?.jsonPrimitive?.content
                ?: return "Error: Missing 'operation' parameter"

            val result = when (operation) {
                "search" -> {
                    val query = args["query"]?.jsonPrimitive?.content
                        ?: return "Error: Missing 'query' parameter for search"
                    val limit = args["limit"]?.jsonPrimitive?.content?.toIntOrNull() ?: 10
                    val contacts = contactsProvider.search(query.take(200).trim(), limit.coerceIn(1, 50))
                    formatContacts(contacts, "Search results for '$query'")
                }
                "get_by_id" -> {
                    val id = args["id"]?.jsonPrimitive?.content
                        ?: return "Error: Missing 'id' parameter for get_by_id"
                    val contact = contactsProvider.getById(id)
                        ?: return "No contact found with ID '$id'"
                    formatContact(contact)
                }
                "list" -> {
                    val limit = args["limit"]?.jsonPrimitive?.content?.toIntOrNull() ?: 20
                    val offset = args["offset"]?.jsonPrimitive?.content?.toIntOrNull() ?: 0
                    val contacts = contactsProvider.list(limit.coerceIn(1, 50), offset.coerceAtLeast(0))
                    formatContacts(contacts, "Contacts (offset=$offset)")
                }
                else -> "Error: Unknown operation '$operation'. Use 'search', 'get_by_id', or 'list'."
            }

            auditStore.logToolExecution(name, success = true, detail = "operation=$operation", capability = DeviceCapability.CONTACTS)
            result
        } catch (e: PermissionDeniedException) {
            "Error: Contacts permission not granted. Please enable contacts access in settings."
        } catch (e: Exception) {
            if (e is CancellationException) throw e
            auditStore.logToolExecution(name, success = false, detail = e.message, capability = DeviceCapability.CONTACTS)
            "Error: Failed to access contacts - ${e.message}"
        }
    }

    private fun formatContact(contact: ContactResult): String = buildString {
        append("Name: ${contact.displayName}\n")
        append("ID: ${contact.id}")
        if (contact.phoneNumbers.isNotEmpty()) {
            append("\nPhone: ${contact.phoneNumbers.joinToString(", ")}")
        }
        if (contact.emailAddresses.isNotEmpty()) {
            append("\nEmail: ${contact.emailAddresses.joinToString(", ")}")
        }
    }

    private fun formatContacts(contacts: List<ContactResult>, header: String): String {
        if (contacts.isEmpty()) return "$header: No contacts found."
        return buildString {
            append("$header (${contacts.size} results):\n\n")
            contacts.forEachIndexed { i, c ->
                append("${i + 1}. ${c.displayName}")
                if (c.phoneNumbers.isNotEmpty()) append(" - ${c.phoneNumbers.first()}")
                if (c.emailAddresses.isNotEmpty()) append(" - ${c.emailAddresses.first()}")
                if (i < contacts.size - 1) append("\n")
            }
        }
    }
}
