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

package app.munin.android.core.tools.contacts

import app.munin.android.core.permissions.AuditStore
import app.munin.android.core.permissions.DeviceCapability
import app.munin.android.core.permissions.FakeAuditDao
import app.munin.android.core.permissions.FakePermissionChecker
import app.munin.android.core.permissions.PermissionManager
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

class ContactsToolTest {
    private lateinit var tool: ContactsTool
    private lateinit var provider: FakeContactsProvider
    private lateinit var manager: PermissionManager

    @Before
    fun setUp() {
        val auditDao = FakeAuditDao()
        val checker = FakePermissionChecker()
        checker.grantAll()
        val auditStore = AuditStore(auditDao)
        manager = PermissionManager(auditDao, checker, auditStore)
        provider = FakeContactsProvider()
        tool = ContactsTool(manager, auditStore, provider)
    }

    private suspend fun grantContacts() {
        manager.grant(DeviceCapability.CONTACTS)
    }

    @Test
    fun `search returns matching contacts`() = runTest {
        grantContacts()
        provider.contacts = listOf(
            ContactResult("1", "Alice Smith", listOf("555-1234"), listOf("alice@example.com")),
            ContactResult("2", "Alice Jones", listOf("555-5678"), emptyList()),
        )
        val result = tool.execute("""{"operation": "search", "query": "Alice"}""")
        assertTrue(result.contains("Alice Smith"))
        assertTrue(result.contains("Alice Jones"))
        assertTrue(result.contains("555-1234"))
    }

    @Test
    fun `search returns empty message when no matches`() = runTest {
        grantContacts()
        provider.contacts = emptyList()
        val result = tool.execute("""{"operation": "search", "query": "Nobody"}""")
        assertTrue(result.contains("No contacts found"))
    }

    @Test
    fun `get_by_id returns single contact`() = runTest {
        grantContacts()
        provider.singleContact = ContactResult("42", "Bob Builder", listOf("555-9999"), listOf("bob@build.com"))
        val result = tool.execute("""{"operation": "get_by_id", "id": "42"}""")
        assertTrue(result.contains("Bob Builder"))
        assertTrue(result.contains("bob@build.com"))
    }

    @Test
    fun `get_by_id returns error for unknown id`() = runTest {
        grantContacts()
        provider.singleContact = null
        val result = tool.execute("""{"operation": "get_by_id", "id": "999"}""")
        assertTrue(result.contains("No contact found"))
    }

    @Test
    fun `list returns paginated contacts`() = runTest {
        grantContacts()
        provider.contacts = listOf(
            ContactResult("1", "Contact A", emptyList(), emptyList()),
            ContactResult("2", "Contact B", emptyList(), emptyList()),
        )
        val result = tool.execute("""{"operation": "list", "limit": 10, "offset": 0}""")
        assertTrue(result.contains("Contact A"))
        assertTrue(result.contains("Contact B"))
    }

    @Test
    fun `missing operation returns error`() = runTest {
        grantContacts()
        val result = tool.execute("""{}""")
        assertTrue(result.contains("Error"))
        assertTrue(result.contains("operation"))
    }

    @Test
    fun `search without query returns error`() = runTest {
        grantContacts()
        val result = tool.execute("""{"operation": "search"}""")
        assertTrue(result.contains("Error"))
        assertTrue(result.contains("query"))
    }

    @Test
    fun `unknown operation returns error`() = runTest {
        grantContacts()
        val result = tool.execute("""{"operation": "delete"}""")
        assertTrue(result.contains("Error"))
        assertTrue(result.contains("Unknown operation"))
    }

    @Test
    fun `permission denied returns error`() = runTest {
        val result = tool.execute("""{"operation": "list"}""")
        assertTrue(result.contains("Error"))
        assertTrue(result.contains("permission"))
    }
}

class FakeContactsProvider : ContactsProvider {
    var contacts: List<ContactResult> = emptyList()
    var singleContact: ContactResult? = null

    override suspend fun search(query: String, limit: Int): List<ContactResult> = contacts
    override suspend fun getById(id: String): ContactResult? = singleContact
    override suspend fun list(limit: Int, offset: Int): List<ContactResult> = contacts
}
