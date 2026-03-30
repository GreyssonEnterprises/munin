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

/// User's in-app preference for a device capability.
enum class InAppPreference(val value: String) {
    /// Always allow without asking.
    ALWAYS_ALLOW("always_allow"),

    /// Ask the user each time the tool wants to use this capability.
    ASK_EACH_TIME("ask_each_time"),

    /// Always deny without asking.
    ALWAYS_DENY("always_deny");

    companion object {
        fun fromValue(value: String): InAppPreference =
            entries.firstOrNull { it.value == value } ?: ASK_EACH_TIME
    }
}
