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

package app.munin.android.core.llm

/// Streaming response chunk from an LLM provider.
/// Mirrors iOS StreamChunk enum.
sealed class StreamChunk {
    /// A text fragment from the assistant's response.
    data class Text(val content: String) : StreamChunk()

    /// A tool call request from the assistant.
    data class ToolCall(
        val id: String,
        val name: String,
        val arguments: String,
    ) : StreamChunk()

    /// Stream has completed normally.
    data object Finished : StreamChunk()

    /// An error occurred during streaming.
    data class Error(val throwable: Throwable) : StreamChunk()
}
