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

/// Abstraction for image processing operations (resize, compress) for testability.
interface ImageProcessor {
    /// Resize an image to fit within maxWidth x maxHeight while maintaining aspect ratio.
    suspend fun resize(data: ByteArray, maxWidth: Int, maxHeight: Int): ByteArray

    /// Compress an image to the target quality (0-100).
    suspend fun compress(data: ByteArray, quality: Int = 80): ByteArray

    /// Prepare an image for LLM context: resize + compress to a reasonable size.
    suspend fun prepareForLLM(data: ByteArray, maxDimension: Int = 1024): ByteArray {
        val resized = resize(data, maxDimension, maxDimension)
        return compress(resized, quality = 75)
    }
}
