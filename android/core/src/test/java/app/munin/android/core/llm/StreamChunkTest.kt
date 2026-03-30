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

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class StreamChunkTest {

    @Test
    fun `Text chunk holds content`() {
        val chunk = StreamChunk.Text("hello")
        assertEquals("hello", chunk.content)
    }

    @Test
    fun `ToolCall chunk holds all fields`() {
        val chunk = StreamChunk.ToolCall(
            id = "call_123",
            name = "calculator",
            arguments = """{"expression": "2+2"}""",
        )
        assertEquals("call_123", chunk.id)
        assertEquals("calculator", chunk.name)
        assertTrue(chunk.arguments.contains("expression"))
    }

    @Test
    fun `Finished is singleton`() {
        assertTrue(StreamChunk.Finished === StreamChunk.Finished)
    }

    @Test
    fun `Error chunk holds throwable`() {
        val error = RuntimeException("test error")
        val chunk = StreamChunk.Error(error)
        assertEquals("test error", chunk.throwable.message)
    }

    @Test
    fun `sealed class exhaustive when`() {
        val chunks = listOf(
            StreamChunk.Text("hi"),
            StreamChunk.ToolCall("1", "calc", "{}"),
            StreamChunk.Finished,
            StreamChunk.Error(RuntimeException("err")),
        )
        // Verify all branches are handled
        for (chunk in chunks) {
            when (chunk) {
                is StreamChunk.Text -> assertTrue(chunk.content.isNotEmpty())
                is StreamChunk.ToolCall -> assertTrue(chunk.name.isNotEmpty())
                is StreamChunk.Finished -> {} // ok
                is StreamChunk.Error -> assertTrue(chunk.throwable.message != null)
            }
        }
    }
}
