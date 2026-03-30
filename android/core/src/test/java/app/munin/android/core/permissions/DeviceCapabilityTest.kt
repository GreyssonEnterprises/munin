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

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class DeviceCapabilityTest {

    @Test
    fun `fromValue resolves all capabilities`() {
        assertEquals(DeviceCapability.LOCATION, DeviceCapability.fromValue("location"))
        assertEquals(DeviceCapability.CONTACTS, DeviceCapability.fromValue("contacts"))
        assertEquals(DeviceCapability.CALENDAR, DeviceCapability.fromValue("calendar"))
        assertEquals(DeviceCapability.REMINDERS, DeviceCapability.fromValue("reminders"))
        assertEquals(DeviceCapability.CAMERA, DeviceCapability.fromValue("camera"))
        assertEquals(DeviceCapability.PHOTO_LIBRARY, DeviceCapability.fromValue("photo_library"))
        assertEquals(DeviceCapability.MICROPHONE, DeviceCapability.fromValue("microphone"))
    }

    @Test
    fun `fromValue returns null for unknown`() {
        assertNull(DeviceCapability.fromValue("unknown"))
        assertNull(DeviceCapability.fromValue(""))
    }

    @Test
    fun `LOCATION requires fine and coarse permissions`() {
        val perms = DeviceCapability.LOCATION.requiredPermissions
        assertTrue(perms.contains("android.permission.ACCESS_FINE_LOCATION"))
        assertTrue(perms.contains("android.permission.ACCESS_COARSE_LOCATION"))
    }

    @Test
    fun `CAMERA requires camera permission`() {
        val perms = DeviceCapability.CAMERA.requiredPermissions
        assertEquals(1, perms.size)
        assertEquals("android.permission.CAMERA", perms[0])
    }

    @Test
    fun `all capabilities have at least one required permission`() {
        DeviceCapability.entries.forEach { cap ->
            assertTrue("${cap.name} should have required permissions", cap.requiredPermissions.isNotEmpty())
        }
    }

    @Test
    fun `value property matches expected strings`() {
        assertEquals("location", DeviceCapability.LOCATION.value)
        assertEquals("contacts", DeviceCapability.CONTACTS.value)
        assertEquals("calendar", DeviceCapability.CALENDAR.value)
        assertEquals("reminders", DeviceCapability.REMINDERS.value)
        assertEquals("camera", DeviceCapability.CAMERA.value)
        assertEquals("photo_library", DeviceCapability.PHOTO_LIBRARY.value)
        assertEquals("microphone", DeviceCapability.MICROPHONE.value)
    }
}
