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
import app.munin.android.core.storage.entity.PermissionEntity
import java.util.UUID

/// Coordinates runtime permission checks with in-app preference tracking.
/// Mirrors iOS PermissionManager behavior.
class PermissionManager(
    private val auditDao: AuditDao,
    private val permissionChecker: PermissionChecker,
    private val auditStore: AuditStore,
) {
    /// Check whether a tool may use the given capability.
    /// Returns true if both the Android runtime permission and in-app preference allow it.
    suspend fun isAuthorized(
        capability: DeviceCapability,
        toolName: String,
    ): Boolean {
        // 1. Check Android runtime permission
        val runtimeGranted = permissionChecker.isCapabilityGranted(capability)
        if (!runtimeGranted) {
            auditStore.logPermissionCheck(capability, toolName, granted = false, detail = "Runtime permission not granted")
            return false
        }

        // 2. Check in-app preference stored in DB
        val perm = auditDao.getPermission(capability.value)
        val granted = perm?.granted ?: false

        auditStore.logPermissionCheck(capability, toolName, granted = granted,
            detail = if (granted) "In-app permission granted" else "In-app permission not granted")

        return granted
    }

    /// Grant in-app permission for a capability.
    suspend fun grant(capability: DeviceCapability) {
        val now = System.currentTimeMillis()
        val existing = auditDao.getPermission(capability.value)
        val entity = PermissionEntity(
            id = existing?.id ?: UUID.randomUUID().toString(),
            capability = capability.value,
            granted = true,
            grantedAt = now,
            expiresAt = null,
        )
        auditDao.insertPermission(entity)
    }

    /// Revoke in-app permission for a capability.
    suspend fun revoke(capability: DeviceCapability) {
        auditDao.revokePermission(capability.value)
    }

    /// Get the current in-app permission state for a capability.
    suspend fun getPermission(capability: DeviceCapability): PermissionEntity? =
        auditDao.getPermission(capability.value)

    /// Get all stored permissions.
    suspend fun getAllPermissions(): List<PermissionEntity> =
        auditDao.getAllPermissions()

    /// Check if Android runtime permission is granted (does not check in-app preference).
    fun isRuntimePermissionGranted(capability: DeviceCapability): Boolean =
        permissionChecker.isCapabilityGranted(capability)

    /// Require authorization or throw PermissionDeniedException.
    suspend fun requireAuthorization(
        capability: DeviceCapability,
        toolName: String,
    ) {
        if (!isAuthorized(capability, toolName)) {
            throw PermissionDeniedException(capability)
        }
    }
}
