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

package app.munin.android.core.tools.calendar

/// Abstraction over Android's CalendarContract for testability.
interface CalendarProvider {
    /// List events within a date range.
    suspend fun listEvents(startMillis: Long, endMillis: Long): List<CalendarEvent>

    /// Create a new calendar event. Returns the event ID.
    suspend fun createEvent(
        title: String,
        startMillis: Long,
        endMillis: Long,
        description: String? = null,
        location: String? = null,
    ): String

    /// List available calendars on the device.
    suspend fun getCalendars(): List<CalendarInfo>
}

/// A calendar event.
data class CalendarEvent(
    val id: String,
    val title: String,
    val startMillis: Long,
    val endMillis: Long,
    val description: String? = null,
    val location: String? = null,
    val calendarName: String? = null,
)

/// Basic calendar info.
data class CalendarInfo(
    val id: String,
    val name: String,
    val accountName: String,
)
