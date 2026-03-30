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

package app.munin.android.core.permissions

import app.munin.android.core.storage.dao.AuditDao
import app.munin.android.core.storage.entity.AuditLogEntity
import java.util.UUID

/// Records permission checks and tool executions to the audit log.
class AuditStore(private val auditDao: AuditDao) {

    /// Log a permission check result.
    suspend fun logPermissionCheck(
        capability: DeviceCapability,
        toolName: String,
        granted: Boolean,
        detail: String? = null,
    ) {
        val entry = AuditLogEntity(
            id = UUID.randomUUID().toString(),
            action = "PERMISSION_CHECK",
            capability = capability.value,
            toolName = toolName,
            result = if (granted) "ALLOWED" else "DENIED",
            details = detail,
            createdAt = System.currentTimeMillis(),
        )
        auditDao.insertAuditLog(entry)
    }

    /// Log a tool execution outcome.
    suspend fun logToolExecution(
        toolName: String,
        success: Boolean,
        detail: String? = null,
        capability: DeviceCapability? = null,
    ) {
        val entry = AuditLogEntity(
            id = UUID.randomUUID().toString(),
            action = "TOOL_EXECUTED",
            capability = capability?.value,
            toolName = toolName,
            result = if (success) "SUCCESS" else "FAILURE",
            details = detail,
            createdAt = System.currentTimeMillis(),
        )
        auditDao.insertAuditLog(entry)
    }

    /// Get recent audit log entries.
    suspend fun getRecentLogs(limit: Int = 50): List<AuditLogEntity> =
        auditDao.getRecentAuditLogs(limit)

    /// Observe audit logs as a Flow.
    fun observeLogs() = auditDao.observeAuditLogs()

    /// Clear all audit log entries.
    suspend fun clearLogs() = auditDao.clearAuditLog()
}
