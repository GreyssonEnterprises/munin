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

package app.munin.android.core.tools.location

import app.munin.android.core.permissions.AuditStore
import app.munin.android.core.permissions.DeviceCapability
import app.munin.android.core.permissions.FakeAuditDao
import app.munin.android.core.permissions.FakePermissionChecker
import app.munin.android.core.permissions.PermissionManager
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

class LocationToolTest {
    private lateinit var tool: LocationTool
    private lateinit var locationProvider: FakeLocationProvider
    private lateinit var checker: FakePermissionChecker
    private lateinit var manager: PermissionManager

    @Before
    fun setUp() {
        val auditDao = FakeAuditDao()
        checker = FakePermissionChecker()
        checker.grantAll()
        val auditStore = AuditStore(auditDao)
        manager = PermissionManager(auditDao, checker, auditStore)
        locationProvider = FakeLocationProvider()
        tool = LocationTool(manager, auditStore, locationProvider)
    }

    private suspend fun grantLocation() {
        manager.grant(DeviceCapability.LOCATION)
    }

    @Test
    fun `returns location with coordinates`() = runTest {
        grantLocation()
        locationProvider.result = LocationResult(37.7749, -122.4194, 10f, "San Francisco, CA")
        val result = tool.execute("""{"accuracy": "high"}""")
        assertTrue(result.contains("37.7749"))
        assertTrue(result.contains("-122.4194"))
        assertTrue(result.contains("San Francisco"))
    }

    @Test
    fun `returns error when location unavailable`() = runTest {
        grantLocation()
        locationProvider.result = null
        val result = tool.execute("""{}""")
        assertTrue(result.contains("Error"))
        assertTrue(result.contains("Unable to determine"))
    }

    @Test
    fun `returns error when permission denied`() = runTest {
        // Don't grant in-app permission
        val result = tool.execute("""{}""")
        assertTrue(result.contains("Error"))
        assertTrue(result.contains("permission"))
    }

    @Test
    fun `defaults to balanced accuracy`() = runTest {
        grantLocation()
        locationProvider.result = LocationResult(0.0, 0.0, 100f)
        tool.execute("""{}""")
        assertTrue(locationProvider.lastAccuracy == "balanced")
    }

    @Test
    fun `uses specified accuracy`() = runTest {
        grantLocation()
        locationProvider.result = LocationResult(0.0, 0.0, 5f)
        tool.execute("""{"accuracy": "high"}""")
        assertTrue(locationProvider.lastAccuracy == "high")
    }

    @Test
    fun `sanitizes invalid accuracy to balanced`() = runTest {
        grantLocation()
        locationProvider.result = LocationResult(0.0, 0.0, 50f)
        tool.execute("""{"accuracy": "ultra_precise"}""")
        assertTrue(locationProvider.lastAccuracy == "balanced")
    }

    @Test
    fun `returns error when runtime permission denied`() = runTest {
        checker.grantedPermissions.clear()
        manager.grant(DeviceCapability.LOCATION) // In-app granted but runtime not
        val result = tool.execute("""{}""")
        assertTrue(result.contains("Error"))
    }
}

class FakeLocationProvider : LocationProvider {
    var result: LocationResult? = LocationResult(0.0, 0.0, 10f)
    var lastAccuracy: String? = null

    override suspend fun getCurrentLocation(accuracy: String, timeoutMs: Long): LocationResult? {
        lastAccuracy = accuracy
        return result
    }
}
