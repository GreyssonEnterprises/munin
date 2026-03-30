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

package app.munin.android.core.tools.camera

/// Abstraction for storing and retrieving images by ID.
interface ImageStore {
    /// Save image data and return a unique ID.
    suspend fun save(data: ByteArray, mimeType: String = "image/jpeg"): String

    /// Retrieve image data by ID.
    suspend fun get(id: String): ByteArray?

    /// Delete an image by ID.
    suspend fun delete(id: String): Boolean

    /// Get the URI string for an image ID (for display purposes).
    fun getUri(id: String): String?
}
