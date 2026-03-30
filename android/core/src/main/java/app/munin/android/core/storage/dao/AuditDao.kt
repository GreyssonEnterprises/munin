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
import app.munin.android.core.storage.entity.AuditLogEntity
import app.munin.android.core.storage.entity.PermissionEntity
import kotlinx.coroutines.flow.Flow

/// Data access object for permissions and audit logging.
@Dao
interface AuditDao {
    @Query("SELECT * FROM permissions WHERE capability = :capability")
    suspend fun getPermission(capability: String): PermissionEntity?

    @Query("SELECT * FROM permissions")
    suspend fun getAllPermissions(): List<PermissionEntity>

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun insertPermission(permission: PermissionEntity)

    @Query("DELETE FROM permissions WHERE capability = :capability")
    suspend fun revokePermission(capability: String)

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun insertAuditLog(entry: AuditLogEntity)

    @Query("SELECT * FROM audit_log ORDER BY created_at DESC LIMIT :limit")
    suspend fun getRecentAuditLogs(limit: Int = 50): List<AuditLogEntity>

    @Query("SELECT * FROM audit_log ORDER BY created_at DESC")
    fun observeAuditLogs(): Flow<List<AuditLogEntity>>

    @Query("DELETE FROM audit_log")
    suspend fun clearAuditLog()
}
