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
import org.junit.Assert.assertNull
import org.junit.Test

class LLMRequestConfigTest {

    @Test
    fun `default values are correct`() {
        val config = LLMRequestConfig()
        assertNull(config.model)
        assertEquals(4096, config.maxTokens)
        assertEquals(0.7, config.temperature, 0.001)
        assertNull(config.systemPrompt)
    }

    @Test
    fun `custom values are preserved`() {
        val config = LLMRequestConfig(
            model = "gpt-4o",
            maxTokens = 1024,
            temperature = 0.3,
            systemPrompt = "You are helpful."
        )
        assertEquals("gpt-4o", config.model)
        assertEquals(1024, config.maxTokens)
        assertEquals(0.3, config.temperature, 0.001)
        assertEquals("You are helpful.", config.systemPrompt)
    }
}
