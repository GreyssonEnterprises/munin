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
import app.munin.android.core.storage.entity.PermissionEntity
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.flowOf
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

class PermissionManagerTest {
    private lateinit var manager: PermissionManager
    private lateinit var auditDao: FakeAuditDao
    private lateinit var checker: FakePermissionChecker
    private lateinit var auditStore: AuditStore

    @Before
    fun setUp() {
        auditDao = FakeAuditDao()
        checker = FakePermissionChecker()
        auditStore = AuditStore(auditDao)
        manager = PermissionManager(auditDao, checker, auditStore)
    }

    @Test
    fun `isAuthorized returns false when runtime permission not granted`() = runTest {
        checker.grantedPermissions.clear()
        assertFalse(manager.isAuthorized(DeviceCapability.LOCATION, "location"))
    }

    @Test
    fun `isAuthorized returns false when in-app permission not granted`() = runTest {
        checker.grantAll()
        // No in-app permission set
        assertFalse(manager.isAuthorized(DeviceCapability.LOCATION, "location"))
    }

    @Test
    fun `isAuthorized returns true when both runtime and in-app granted`() = runTest {
        checker.grantAll()
        manager.grant(DeviceCapability.LOCATION)
        assertTrue(manager.isAuthorized(DeviceCapability.LOCATION, "location"))
    }

    @Test
    fun `grant creates permission entity`() = runTest {
        manager.grant(DeviceCapability.CONTACTS)
        val perm = manager.getPermission(DeviceCapability.CONTACTS)
        assertNotNull(perm)
        assertTrue(perm!!.granted)
    }

    @Test
    fun `revoke removes permission`() = runTest {
        manager.grant(DeviceCapability.CAMERA)
        manager.revoke(DeviceCapability.CAMERA)
        val perm = manager.getPermission(DeviceCapability.CAMERA)
        assertNull(perm)
    }

    @Test
    fun `getAllPermissions returns all stored permissions`() = runTest {
        manager.grant(DeviceCapability.LOCATION)
        manager.grant(DeviceCapability.CONTACTS)
        val all = manager.getAllPermissions()
        assertEquals(2, all.size)
    }

    @Test
    fun `isRuntimePermissionGranted checks runtime only`() {
        checker.grantedPermissions.add("android.permission.CAMERA")
        assertTrue(manager.isRuntimePermissionGranted(DeviceCapability.CAMERA))
        assertFalse(manager.isRuntimePermissionGranted(DeviceCapability.LOCATION))
    }

    @Test(expected = PermissionDeniedException::class)
    fun `requireAuthorization throws when not authorized`() = runTest {
        checker.grantedPermissions.clear()
        manager.requireAuthorization(DeviceCapability.LOCATION, "location")
    }

    @Test
    fun `requireAuthorization succeeds when authorized`() = runTest {
        checker.grantAll()
        manager.grant(DeviceCapability.LOCATION)
        // Should not throw
        manager.requireAuthorization(DeviceCapability.LOCATION, "location")
    }

    @Test
    fun `permission check is audited`() = runTest {
        checker.grantAll()
        manager.grant(DeviceCapability.LOCATION)
        manager.isAuthorized(DeviceCapability.LOCATION, "location")
        val logs = auditDao.getRecentAuditLogs()
        assertTrue(logs.any { it.action == "PERMISSION_CHECK" && it.capability == "location" })
    }
}

// --- Test doubles ---

class FakePermissionChecker : PermissionChecker {
    val grantedPermissions = mutableSetOf<String>()

    fun grantAll() {
        DeviceCapability.entries.forEach { cap ->
            grantedPermissions.addAll(cap.requiredPermissions)
        }
    }

    override fun isGranted(permission: String): Boolean =
        permission in grantedPermissions
}

class FakeAuditDao : AuditDao {
    private val permissions = mutableMapOf<String, PermissionEntity>()
    private val auditLogs = mutableListOf<AuditLogEntity>()

    override suspend fun getPermission(capability: String): PermissionEntity? =
        permissions[capability]

    override suspend fun getAllPermissions(): List<PermissionEntity> =
        permissions.values.toList()

    override suspend fun insertPermission(permission: PermissionEntity) {
        permissions[permission.capability] = permission
    }

    override suspend fun revokePermission(capability: String) {
        permissions.remove(capability)
    }

    override suspend fun insertAuditLog(entry: AuditLogEntity) {
        auditLogs.add(entry)
    }

    override suspend fun getRecentAuditLogs(limit: Int): List<AuditLogEntity> =
        auditLogs.sortedByDescending { it.createdAt }.take(limit)

    override fun observeAuditLogs(): Flow<List<AuditLogEntity>> =
        flowOf(auditLogs.toList())

    override suspend fun clearAuditLog() {
        auditLogs.clear()
    }
}
