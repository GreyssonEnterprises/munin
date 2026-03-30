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

/// Abstraction over Android's ContactsContract for testability.
interface ContactsProvider {
    /// Search contacts by name or phone number.
    suspend fun search(query: String, limit: Int = 10): List<ContactResult>

    /// Get a single contact by ID.
    suspend fun getById(id: String): ContactResult?

    /// List contacts with pagination.
    suspend fun list(limit: Int = 20, offset: Int = 0): List<ContactResult>
}

/// A contact record returned by the provider.
data class ContactResult(
    val id: String,
    val displayName: String,
    val phoneNumbers: List<String> = emptyList(),
    val emailAddresses: List<String> = emptyList(),
)
