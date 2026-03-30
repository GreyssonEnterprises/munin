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

package app.munin.android.core.agent

/// Events emitted by the AgentLoop for UI consumption.
sealed class AgentEvent {
    /// User message was persisted to the database.
    data class UserMessagePersisted(val messageId: String) : AgentEvent()

    /// A text delta from the assistant's streaming response.
    data class TextDelta(val content: String) : AgentEvent()

    /// Tool calls were detected in the assistant's response.
    data class ToolCallsDetected(val toolNames: List<String>) : AgentEvent()

    /// A tool is currently executing.
    data class ToolExecuting(val toolName: String) : AgentEvent()

    /// A tool execution completed with a result.
    data class ToolResult(val toolName: String, val result: String) : AgentEvent()

    /// The assistant's response is complete (no more tool calls).
    data class Completed(val messageId: String) : AgentEvent()

    /// The router selected a model for this query based on complexity analysis.
    data class ModelSelected(
        val model: String,
        val complexity: String,
        val reason: String,
    ) : AgentEvent()

    /// An error occurred during processing.
    data class Error(val throwable: Throwable) : AgentEvent()
}
