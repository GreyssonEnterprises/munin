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

package app.munin.android.core.storage

import app.munin.android.core.storage.dao.ConversationDao
import app.munin.android.core.storage.dao.MemoryDao
import app.munin.android.core.storage.dao.MessageDao
import app.munin.android.core.storage.dao.ProviderDao
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.buildJsonArray
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put

/// Exports all user data as JSON for GDPR compliance.
/// Mirrors iOS DataExporter.
class DataExporter(
    private val conversationDao: ConversationDao,
    private val messageDao: MessageDao,
    private val memoryDao: MemoryDao,
    private val providerDao: ProviderDao,
) {
    /// Export all user data as a JSON string.
    suspend fun exportAll(): String {
        val conversations = conversationDao.getAll()
        val providers = providerDao.getAll()

        val json = buildJsonObject {
            put("export_date", System.currentTimeMillis())
            put("app_version", "1.0.0")

            put("conversations", buildJsonArray {
                for (conv in conversations) {
                    add(buildJsonObject {
                        put("id", conv.id)
                        put("title", conv.title)
                        put("created_at", conv.createdAt)
                        put("updated_at", conv.updatedAt)

                        val messages = messageDao.getByConversation(conv.id)
                        put("messages", buildJsonArray {
                            for (msg in messages) {
                                add(buildJsonObject {
                                    put("id", msg.id)
                                    put("role", msg.role)
                                    put("content", msg.content)
                                    put("created_at", msg.createdAt)
                                })
                            }
                        })
                    })
                }
            })

            put("providers", buildJsonArray {
                for (prov in providers) {
                    add(buildJsonObject {
                        put("id", prov.id)
                        put("type", prov.type)
                        put("name", prov.name)
                        // API keys NOT exported for security
                    })
                }
            })
        }

        return Json { prettyPrint = true }.encodeToString(
            kotlinx.serialization.json.JsonObject.serializer(),
            json
        )
    }

    /// Delete all user data (nuclear option).
    suspend fun deleteAllData() {
        conversationDao.deleteAll()
        messageDao.deleteAll()
        memoryDao.deleteAll()
    }
}
