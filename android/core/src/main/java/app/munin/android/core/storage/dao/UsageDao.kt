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
import app.munin.android.core.storage.entity.UsageRecordEntity
import kotlinx.coroutines.flow.Flow

/// Data access object for usage/spending tracking.
@Dao
interface UsageDao {
    @Query("SELECT * FROM usage_records WHERE conversation_id = :conversationId ORDER BY created_at DESC")
    suspend fun getByConversation(conversationId: String): List<UsageRecordEntity>

    @Query("SELECT * FROM usage_records WHERE created_at >= :since ORDER BY created_at DESC")
    suspend fun getSince(since: Long): List<UsageRecordEntity>

    @Query("SELECT SUM(estimated_cost) FROM usage_records WHERE created_at >= :since")
    suspend fun totalCostSince(since: Long): Double?

    @Query("SELECT SUM(estimated_cost) FROM usage_records WHERE conversation_id = :conversationId")
    suspend fun totalCostForConversation(conversationId: String): Double?

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun insert(record: UsageRecordEntity)

    @Query("DELETE FROM usage_records")
    suspend fun deleteAll()

    @Query("SELECT * FROM usage_records ORDER BY created_at DESC")
    fun observeAll(): Flow<List<UsageRecordEntity>>
}
