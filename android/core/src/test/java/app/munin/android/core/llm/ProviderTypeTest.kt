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
import org.junit.Test

class ProviderTypeTest {

    @Test
    fun `fromValue returns correct type for known values`() {
        assertEquals(ProviderType.OPENAI, ProviderType.fromValue("openai"))
        assertEquals(ProviderType.ANTHROPIC, ProviderType.fromValue("anthropic"))
        assertEquals(ProviderType.GOOGLE, ProviderType.fromValue("google"))
        assertEquals(ProviderType.OPENROUTER, ProviderType.fromValue("openrouter"))
        assertEquals(ProviderType.OLLAMA, ProviderType.fromValue("ollama"))
        assertEquals(ProviderType.GROQ, ProviderType.fromValue("groq"))
        assertEquals(ProviderType.MISTRAL, ProviderType.fromValue("mistral"))
        assertEquals(ProviderType.CUSTOM, ProviderType.fromValue("custom"))
    }

    @Test
    fun `fromValue returns CUSTOM for unknown values`() {
        assertEquals(ProviderType.CUSTOM, ProviderType.fromValue("unknown"))
        assertEquals(ProviderType.CUSTOM, ProviderType.fromValue(""))
    }

    @Test
    fun `value property returns string representation`() {
        assertEquals("openai", ProviderType.OPENAI.value)
        assertEquals("anthropic", ProviderType.ANTHROPIC.value)
    }
}
