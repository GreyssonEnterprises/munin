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

/// Device capabilities that require runtime permissions.
/// Maps each capability to its required Android manifest permissions.
enum class DeviceCapability(val value: String) {
    LOCATION("location"),
    CONTACTS("contacts"),
    CALENDAR("calendar"),
    REMINDERS("reminders"),
    CAMERA("camera"),
    PHOTO_LIBRARY("photo_library"),
    MICROPHONE("microphone");

    /// The Android manifest permissions required for this capability.
    val requiredPermissions: List<String>
        get() = when (this) {
            LOCATION -> listOf(
                "android.permission.ACCESS_FINE_LOCATION",
                "android.permission.ACCESS_COARSE_LOCATION",
            )
            CONTACTS -> listOf("android.permission.READ_CONTACTS")
            CALENDAR -> listOf(
                "android.permission.READ_CALENDAR",
                "android.permission.WRITE_CALENDAR",
            )
            REMINDERS -> listOf(
                "android.permission.READ_CALENDAR",
                "android.permission.WRITE_CALENDAR",
            )
            CAMERA -> listOf("android.permission.CAMERA")
            PHOTO_LIBRARY -> listOf("android.permission.READ_MEDIA_IMAGES")
            MICROPHONE -> listOf("android.permission.RECORD_AUDIO")
        }

    companion object {
        /// Look up a capability by its string value.
        fun fromValue(value: String): DeviceCapability? =
            entries.firstOrNull { it.value == value }
    }
}
