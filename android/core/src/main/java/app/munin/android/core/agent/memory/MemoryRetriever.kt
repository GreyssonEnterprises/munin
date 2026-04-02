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

package app.munin.android.core.agent.memory

import app.munin.android.core.storage.dao.MemoryDao
import app.munin.android.core.storage.entity.MemoryEntity

/// Retrieves memories relevant to a query for injection into the system prompt.
/// Mirrors iOS SimpleMemoryRetriever.
class MemoryRetriever(private val memoryDao: MemoryDao) {

    /// Retrieve memories matching a query, ordered by importance.
    suspend fun retrieve(query: String, limit: Int = 5): List<MemoryEntity> {
        return memoryDao.search(query, limit)
    }

    /// Retrieve all vault (pinned) memories.
    suspend fun retrieveVault(): List<MemoryEntity> {
        return memoryDao.getVaultMemories()
    }
}
