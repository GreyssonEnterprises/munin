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

import app.munin.android.core.permissions.AuditStore
import app.munin.android.core.permissions.DeviceCapability
import app.munin.android.core.permissions.FakeAuditDao
import app.munin.android.core.permissions.FakePermissionChecker
import app.munin.android.core.permissions.PermissionManager
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

class RemindersToolTest {
    private lateinit var tool: RemindersTool
    private lateinit var provider: FakeRemindersProvider
    private lateinit var manager: PermissionManager

    @Before
    fun setUp() {
        val auditDao = FakeAuditDao()
        val checker = FakePermissionChecker()
        checker.grantAll()
        val auditStore = AuditStore(auditDao)
        manager = PermissionManager(auditDao, checker, auditStore)
        provider = FakeRemindersProvider()
        tool = RemindersTool(manager, auditStore, provider)
    }

    private suspend fun grantReminders() {
        manager.grant(DeviceCapability.REMINDERS)
    }

    @Test
    fun `list returns pending and completed reminders`() = runTest {
        grantReminders()
        provider.reminders = listOf(
            ReminderResult("1", "Buy groceries", dueDate = 1711000000000, isCompleted = false),
            ReminderResult("2", "Call dentist", isCompleted = true),
        )
        val result = tool.execute("""{"operation": "list"}""")
        assertTrue(result.contains("Buy groceries"))
        assertTrue(result.contains("Call dentist"))
        assertTrue(result.contains("Pending"))
        assertTrue(result.contains("Completed"))
    }

    @Test
    fun `list returns empty message`() = runTest {
        grantReminders()
        provider.reminders = emptyList()
        val result = tool.execute("""{"operation": "list"}""")
        assertTrue(result.contains("No reminders found"))
    }

    @Test
    fun `create returns confirmation`() = runTest {
        grantReminders()
        val result = tool.execute("""{"operation": "create", "title": "Walk the dog", "due_date": "2026-03-22T08:00:00Z", "notes": "Morning walk"}""")
        assertTrue(result.contains("Reminder created"))
        assertTrue(result.contains("Walk the dog"))
        assertTrue(result.contains("Morning walk"))
    }

    @Test
    fun `create requires title`() = runTest {
        grantReminders()
        val result = tool.execute("""{"operation": "create"}""")
        assertTrue(result.contains("Error"))
        assertTrue(result.contains("title"))
    }

    @Test
    fun `create with invalid date returns error`() = runTest {
        grantReminders()
        val result = tool.execute("""{"operation": "create", "title": "Test", "due_date": "bad-date"}""")
        assertTrue(result.contains("Error"))
        assertTrue(result.contains("Invalid"))
    }

    @Test
    fun `complete marks reminder done`() = runTest {
        grantReminders()
        provider.completeSuccess = true
        val result = tool.execute("""{"operation": "complete", "id": "1"}""")
        assertTrue(result.contains("marked as complete"))
    }

    @Test
    fun `complete with unknown id returns error`() = runTest {
        grantReminders()
        provider.completeSuccess = false
        val result = tool.execute("""{"operation": "complete", "id": "999"}""")
        assertTrue(result.contains("Error") || result.contains("Could not find"))
    }

    @Test
    fun `complete requires id`() = runTest {
        grantReminders()
        val result = tool.execute("""{"operation": "complete"}""")
        assertTrue(result.contains("Error"))
        assertTrue(result.contains("id"))
    }

    @Test
    fun `permission denied returns error`() = runTest {
        val result = tool.execute("""{"operation": "list"}""")
        assertTrue(result.contains("Error"))
        assertTrue(result.contains("permission"))
    }
}

class FakeRemindersProvider : RemindersProvider {
    var reminders: List<ReminderResult> = emptyList()
    var completeSuccess: Boolean = true

    override suspend fun list(): List<ReminderResult> = reminders

    override suspend fun create(title: String, dueDate: Long?, notes: String?): String = "new-reminder-id"

    override suspend fun complete(id: String): Boolean = completeSuccess
}
