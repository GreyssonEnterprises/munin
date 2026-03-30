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

import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

class AuditStoreTest {
    private lateinit var auditStore: AuditStore
    private lateinit var auditDao: FakeAuditDao

    @Before
    fun setUp() {
        auditDao = FakeAuditDao()
        auditStore = AuditStore(auditDao)
    }

    @Test
    fun `logPermissionCheck records allowed entry`() = runTest {
        auditStore.logPermissionCheck(DeviceCapability.LOCATION, "location", granted = true)
        val logs = auditStore.getRecentLogs()
        assertEquals(1, logs.size)
        assertEquals("PERMISSION_CHECK", logs[0].action)
        assertEquals("ALLOWED", logs[0].result)
        assertEquals("location", logs[0].capability)
    }

    @Test
    fun `logPermissionCheck records denied entry`() = runTest {
        auditStore.logPermissionCheck(DeviceCapability.CAMERA, "camera_tool", granted = false, detail = "Not granted")
        val logs = auditStore.getRecentLogs()
        assertEquals("DENIED", logs[0].result)
        assertEquals("Not granted", logs[0].details)
    }

    @Test
    fun `logToolExecution records success`() = runTest {
        auditStore.logToolExecution("contacts", success = true, detail = "Searched 5 contacts")
        val logs = auditStore.getRecentLogs()
        assertEquals("TOOL_EXECUTED", logs[0].action)
        assertEquals("SUCCESS", logs[0].result)
    }

    @Test
    fun `logToolExecution records failure`() = runTest {
        auditStore.logToolExecution("calendar", success = false, detail = "Timeout")
        val logs = auditStore.getRecentLogs()
        assertEquals("FAILURE", logs[0].result)
    }

    @Test
    fun `clearLogs removes all entries`() = runTest {
        auditStore.logToolExecution("test", success = true)
        auditStore.logToolExecution("test2", success = true)
        auditStore.clearLogs()
        assertTrue(auditStore.getRecentLogs().isEmpty())
    }
}
