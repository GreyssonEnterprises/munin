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

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class AgentEventTest {

    @Test
    fun `TextDelta holds content`() {
        val event = AgentEvent.TextDelta("hello")
        assertEquals("hello", event.content)
    }

    @Test
    fun `ToolCallsDetected holds tool names`() {
        val event = AgentEvent.ToolCallsDetected(listOf("calculator", "web_search"))
        assertEquals(2, event.toolNames.size)
        assertTrue(event.toolNames.contains("calculator"))
    }

    @Test
    fun `ToolResult holds name and result`() {
        val event = AgentEvent.ToolResult("calculator", "42")
        assertEquals("calculator", event.toolName)
        assertEquals("42", event.result)
    }

    @Test
    fun `Error holds throwable`() {
        val event = AgentEvent.Error(RuntimeException("test"))
        assertEquals("test", event.throwable.message)
    }

    @Test
    fun `Completed holds message id`() {
        val event = AgentEvent.Completed("msg_123")
        assertEquals("msg_123", event.messageId)
    }

    @Test
    fun `UserMessagePersisted holds message id`() {
        val event = AgentEvent.UserMessagePersisted("msg_456")
        assertEquals("msg_456", event.messageId)
    }

    @Test
    fun `sealed class exhaustive when`() {
        val events: List<AgentEvent> = listOf(
            AgentEvent.UserMessagePersisted("1"),
            AgentEvent.TextDelta("hi"),
            AgentEvent.ToolCallsDetected(listOf("calc")),
            AgentEvent.ToolExecuting("calc"),
            AgentEvent.ToolResult("calc", "4"),
            AgentEvent.Completed("2"),
            AgentEvent.Error(RuntimeException("err")),
        )
        for (event in events) {
            when (event) {
                is AgentEvent.UserMessagePersisted -> assertTrue(event.messageId.isNotEmpty())
                is AgentEvent.TextDelta -> assertTrue(event.content.isNotEmpty())
                is AgentEvent.ToolCallsDetected -> assertTrue(event.toolNames.isNotEmpty())
                is AgentEvent.ToolExecuting -> assertTrue(event.toolName.isNotEmpty())
                is AgentEvent.ToolResult -> assertTrue(event.result.isNotEmpty())
                is AgentEvent.Completed -> assertTrue(event.messageId.isNotEmpty())
                is AgentEvent.Error -> assertTrue(event.throwable.message != null)
            }
        }
    }
}
