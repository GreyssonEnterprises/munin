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

package app.munin.android.core.storage.dao

import androidx.room.Dao
import androidx.room.Insert
import androidx.room.OnConflictStrategy
import androidx.room.Query
import androidx.room.Update
import app.munin.android.core.storage.entity.MemoryEntity
import kotlinx.coroutines.flow.Flow

/// Data access object for the memory system.
@Dao
interface MemoryDao {
    @Query("SELECT * FROM memories ORDER BY last_accessed DESC")
    fun observeAll(): Flow<List<MemoryEntity>>

    @Query("SELECT * FROM memories WHERE id = :id")
    suspend fun getById(id: String): MemoryEntity?

    @Query("SELECT * FROM memories WHERE type = :type ORDER BY importance DESC")
    suspend fun getByType(type: String): List<MemoryEntity>

    @Query("SELECT * FROM memories WHERE is_vault = 1 ORDER BY importance DESC")
    suspend fun getVaultMemories(): List<MemoryEntity>

    @Query("SELECT * FROM memories WHERE content LIKE '%' || :query || '%' ORDER BY importance DESC LIMIT :limit")
    suspend fun search(query: String, limit: Int = 20): List<MemoryEntity>

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun insert(memory: MemoryEntity)

    @Update
    suspend fun update(memory: MemoryEntity)

    @Query("DELETE FROM memories WHERE id = :id")
    suspend fun deleteById(id: String)

    @Query("DELETE FROM memories")
    suspend fun deleteAll()

    @Query("SELECT COUNT(*) FROM memories")
    suspend fun count(): Int

    @Query("SELECT * FROM memories WHERE embedding_blob IS NOT NULL ORDER BY importance DESC")
    suspend fun getWithEmbeddings(): List<MemoryEntity>

    @Query("SELECT * FROM memories WHERE embedding_blob IS NULL ORDER BY created_at ASC")
    suspend fun getWithoutEmbeddings(): List<MemoryEntity>

    @Query("UPDATE memories SET embedding_blob = :embedding WHERE id = :id")
    suspend fun updateEmbedding(id: String, embedding: ByteArray)
}
