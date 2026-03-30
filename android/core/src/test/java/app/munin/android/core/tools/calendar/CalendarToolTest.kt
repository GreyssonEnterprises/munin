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

import app.munin.android.core.permissions.AuditStore
import app.munin.android.core.permissions.DeviceCapability
import app.munin.android.core.permissions.FakeAuditDao
import app.munin.android.core.permissions.FakePermissionChecker
import app.munin.android.core.permissions.PermissionManager
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

class CalendarToolTest {
    private lateinit var tool: CalendarTool
    private lateinit var provider: FakeCalendarProvider
    private lateinit var manager: PermissionManager

    @Before
    fun setUp() {
        val auditDao = FakeAuditDao()
        val checker = FakePermissionChecker()
        checker.grantAll()
        val auditStore = AuditStore(auditDao)
        manager = PermissionManager(auditDao, checker, auditStore)
        provider = FakeCalendarProvider()
        tool = CalendarTool(manager, auditStore, provider)
    }

    private suspend fun grantCalendar() {
        manager.grant(DeviceCapability.CALENDAR)
    }

    @Test
    fun `list_events returns events in range`() = runTest {
        grantCalendar()
        provider.events = listOf(
            CalendarEvent("1", "Team Meeting", 1711000000000, 1711003600000, description = "Weekly sync"),
            CalendarEvent("2", "Lunch", 1711018800000, 1711022400000, location = "Cafeteria"),
        )
        val result = tool.execute("""{"operation": "list_events", "start_date": "2026-03-21T00:00:00Z", "end_date": "2026-03-22T00:00:00Z"}""")
        assertTrue(result.contains("Team Meeting"))
        assertTrue(result.contains("Lunch"))
        assertTrue(result.contains("Cafeteria"))
    }

    @Test
    fun `list_events returns empty message when no events`() = runTest {
        grantCalendar()
        provider.events = emptyList()
        val result = tool.execute("""{"operation": "list_events", "start_date": "2026-03-21T00:00:00Z", "end_date": "2026-03-22T00:00:00Z"}""")
        assertTrue(result.contains("No events found"))
    }

    @Test
    fun `list_events requires start and end dates`() = runTest {
        grantCalendar()
        val result = tool.execute("""{"operation": "list_events"}""")
        assertTrue(result.contains("Error"))
        assertTrue(result.contains("start_date"))
    }

    @Test
    fun `list_events rejects end before start`() = runTest {
        grantCalendar()
        val result = tool.execute("""{"operation": "list_events", "start_date": "2026-03-22T00:00:00Z", "end_date": "2026-03-21T00:00:00Z"}""")
        assertTrue(result.contains("Error"))
        assertTrue(result.contains("after"))
    }

    @Test
    fun `create_event creates and returns confirmation`() = runTest {
        grantCalendar()
        val result = tool.execute("""{"operation": "create_event", "title": "Standup", "start": "2026-03-21T09:00:00Z", "end": "2026-03-21T09:30:00Z", "description": "Daily standup"}""")
        assertTrue(result.contains("Event created"))
        assertTrue(result.contains("Standup"))
        assertTrue(provider.lastCreatedTitle == "Standup")
    }

    @Test
    fun `create_event requires title`() = runTest {
        grantCalendar()
        val result = tool.execute("""{"operation": "create_event", "start": "2026-03-21T09:00:00Z", "end": "2026-03-21T09:30:00Z"}""")
        assertTrue(result.contains("Error"))
        assertTrue(result.contains("title"))
    }

    @Test
    fun `get_calendars returns calendar list`() = runTest {
        grantCalendar()
        provider.calendars = listOf(
            CalendarInfo("1", "Personal", "user@gmail.com"),
            CalendarInfo("2", "Work", "user@company.com"),
        )
        val result = tool.execute("""{"operation": "get_calendars"}""")
        assertTrue(result.contains("Personal"))
        assertTrue(result.contains("Work"))
    }

    @Test
    fun `permission denied returns error`() = runTest {
        val result = tool.execute("""{"operation": "get_calendars"}""")
        assertTrue(result.contains("Error"))
        assertTrue(result.contains("permission"))
    }

    @Test
    fun `missing operation returns error`() = runTest {
        grantCalendar()
        val result = tool.execute("""{}""")
        assertTrue(result.contains("Error"))
    }

    @Test
    fun `invalid date format returns error`() = runTest {
        grantCalendar()
        val result = tool.execute("""{"operation": "list_events", "start_date": "not-a-date", "end_date": "2026-03-22T00:00:00Z"}""")
        assertTrue(result.contains("Error"))
        assertTrue(result.contains("Invalid"))
    }
}

class FakeCalendarProvider : CalendarProvider {
    var events: List<CalendarEvent> = emptyList()
    var calendars: List<CalendarInfo> = emptyList()
    var lastCreatedTitle: String? = null

    override suspend fun listEvents(startMillis: Long, endMillis: Long): List<CalendarEvent> = events

    override suspend fun createEvent(
        title: String,
        startMillis: Long,
        endMillis: Long,
        description: String?,
        location: String?,
    ): String {
        lastCreatedTitle = title
        return "new-event-id"
    }

    override suspend fun getCalendars(): List<CalendarInfo> = calendars
}
