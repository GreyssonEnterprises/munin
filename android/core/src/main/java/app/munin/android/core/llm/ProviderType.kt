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

/// Supported LLM provider types. Mirrors iOS ProviderType enum.
enum class ProviderType(val value: String) {
    OPENAI("openai"),
    ANTHROPIC("anthropic"),
    GOOGLE("google"),
    OPENROUTER("openrouter"),
    OLLAMA("ollama"),
    GROQ("groq"),
    MISTRAL("mistral"),
    CUSTOM("custom");

    /// Human-readable display name for the provider.
    val displayName: String
        get() = when (this) {
            OPENAI -> "OpenAI"
            ANTHROPIC -> "Anthropic"
            GOOGLE -> "Google (Gemini)"
            OPENROUTER -> "OpenRouter"
            OLLAMA -> "Ollama"
            GROQ -> "Groq"
            MISTRAL -> "Mistral"
            CUSTOM -> "Custom"
        }

    /// The default model identifier for this provider.
    val defaultModel: String
        get() = when (this) {
            OPENAI -> "gpt-4o"
            ANTHROPIC -> "claude-sonnet-4-20250514"
            GOOGLE -> "gemini-3.1-pro"
            OPENROUTER -> "openai/gpt-4o"
            OLLAMA -> "llama3"
            GROQ -> "llama3-70b-8192"
            MISTRAL -> "mistral-large-latest"
            CUSTOM -> "custom"
        }

    /// Available model identifiers for this provider.
    val models: List<String>
        get() = when (this) {
            OPENAI -> listOf("gpt-4o", "gpt-4o-mini", "gpt-3.5-turbo")
            ANTHROPIC -> listOf("claude-sonnet-4-20250514", "claude-opus-4-20250514", "claude-haiku-3-5-20241022")
            GOOGLE -> listOf("gemini-3.1-pro", "gemini-3.1-flash", "gemini-2.5-pro", "gemini-2.5-flash")
            OPENROUTER -> listOf("openai/gpt-4o", "anthropic/claude-sonnet-4.6", "google/gemini-3.1-pro")
            OLLAMA -> listOf("llama3", "mistral", "codellama")
            GROQ -> listOf("llama3-70b-8192", "llama3-8b-8192", "mixtral-8x7b-32768")
            MISTRAL -> listOf("mistral-large-latest", "mistral-small-latest", "open-mistral-7b")
            CUSTOM -> listOf("custom")
        }

    companion object {
        fun fromValue(value: String): ProviderType =
            entries.firstOrNull { it.value == value } ?: CUSTOM
    }
}
