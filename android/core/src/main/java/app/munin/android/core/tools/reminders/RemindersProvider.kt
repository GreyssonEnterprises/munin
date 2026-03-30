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

package app.munin.android.core.tools.reminders

/// Abstraction over Android's reminder/task storage for testability.
interface RemindersProvider {
    /// List all reminders.
    suspend fun list(): List<ReminderResult>

    /// Create a new reminder. Returns the reminder ID.
    suspend fun create(title: String, dueDate: Long? = null, notes: String? = null): String

    /// Mark a reminder as complete.
    suspend fun complete(id: String): Boolean
}

/// A reminder/task record.
data class ReminderResult(
    val id: String,
    val title: String,
    val dueDate: Long? = null,
    val notes: String? = null,
    val isCompleted: Boolean = false,
)
