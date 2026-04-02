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

import app.munin.android.core.llm.LLMMessage
import app.munin.android.core.storage.entity.MessageRole
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

class ContextManagerTest {
    private lateinit var manager: ContextManager

    @Before
    fun setUp() {
        manager = ContextManager(maxTokenBudget = 100, reservedForResponse = 20)
    }

    @Test
    fun `estimateTokens returns positive for non-empty string`() {
        assertTrue(manager.estimateTokens("Hello world") > 0)
    }

    @Test
    fun `estimateTokens returns 1 minimum`() {
        assertEquals(1, manager.estimateTokens("hi"))
    }

    @Test
    fun `trimToFit keeps all messages when within budget`() {
        val messages = listOf(
            LLMMessage(role = MessageRole.USER, content = "Hi"),
            LLMMessage(role = MessageRole.ASSISTANT, content = "Hello!"),
        )
        val result = manager.trimToFit(messages)
        assertEquals(2, result.size)
    }

    @Test
    fun `trimToFit removes older messages when over budget`() {
        val longContent = "x".repeat(200) // Way over budget
        val messages = listOf(
            LLMMessage(role = MessageRole.USER, content = longContent),
            LLMMessage(role = MessageRole.ASSISTANT, content = longContent),
            LLMMessage(role = MessageRole.USER, content = "Recent"),
        )
        val result = manager.trimToFit(messages)
        assertTrue(result.size < messages.size)
        assertEquals("Recent", result.last().content)
    }

    @Test
    fun `trimToFit accounts for system prompt`() {
        val systemPrompt = "x".repeat(200)
        val messages = listOf(
            LLMMessage(role = MessageRole.USER, content = "Hi"),
        )
        val result = manager.trimToFit(messages, systemPrompt)
        // With huge system prompt, should still return at least the last message
        assertTrue(result.isNotEmpty())
    }

    @Test
    fun `trimToFit preserves recency over size`() {
        // Budget is 80 tokens (100 - 20 reserved). Each 'x'.repeat(100) ~ 25 tokens + 4 = 29
        // The old bug: a large recent msg would be skipped, and a smaller old one kept.
        val messages = listOf(
            LLMMessage(role = MessageRole.USER, content = "old small"),           // ~6 tokens
            LLMMessage(role = MessageRole.ASSISTANT, content = "x".repeat(200)),  // ~50 tokens
            LLMMessage(role = MessageRole.USER, content = "x".repeat(200)),       // ~50 tokens (most recent)
        )
        val result = manager.trimToFit(messages)
        // Most recent message must be present; old message must NOT be cherry-picked
        assertEquals("x".repeat(200), result.last().content)
        // Should not contain the old small message if the recent one consumed the budget
        if (result.size > 1) {
            // If both fit, the second-to-last should be the assistant message, not the old user one
            assertEquals(MessageRole.ASSISTANT, result[result.size - 2].role)
        }
    }

    @Test
    fun `trimToFit returns at least one message when all are over budget`() {
        val messages = listOf(
            LLMMessage(role = MessageRole.USER, content = "x".repeat(2000)),
        )
        val result = manager.trimToFit(messages)
        assertEquals(1, result.size)
    }

    @Test
    fun `estimateTokens for message list`() {
        val messages = listOf(
            LLMMessage(role = MessageRole.USER, content = "Hello"),
            LLMMessage(role = MessageRole.ASSISTANT, content = "World"),
        )
        val tokens = manager.estimateTokens(messages)
        assertTrue(tokens > 0)
    }
}
