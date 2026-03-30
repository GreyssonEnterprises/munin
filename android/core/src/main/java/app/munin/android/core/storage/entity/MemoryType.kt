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

package app.munin.android.core.storage.entity

/// Memory type matching iOS MemoryType enum.
enum class MemoryType(val value: String) {
    PERSONAL("personal"),
    PREFERENCE("preference"),
    RELATIONSHIP("relationship"),
    EVENT("event"),
    PROCEDURE("procedure"),
    COMMITMENT("commitment"),
    TECHNICAL("technical"),
    GENERAL("general"),
    PERSONALITY("personality");

    companion object {
        fun fromValue(value: String): MemoryType =
            entries.first { it.value == value }
    }
}
