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

package app.munin.android.di

import android.content.Context
import app.munin.android.core.agent.AgentLoop
import app.munin.android.core.agent.memory.MemoryFormatter
import app.munin.android.core.agent.memory.MemoryRetriever
import app.munin.android.core.contentfilter.ContentFilterService
import app.munin.android.core.llm.ApiKeyStore
import app.munin.android.core.llm.AnthropicProvider
import app.munin.android.core.llm.LLMProvider
import app.munin.android.core.llm.OpenAIProvider
import app.munin.android.core.llm.ProviderType
import app.munin.android.core.routing.ModelRouter
import app.munin.android.core.routing.SubscriptionTier
import app.munin.android.core.spendingguard.SpendingGuard
import app.munin.android.core.storage.dao.ConversationDao
import app.munin.android.core.storage.dao.MemoryDao
import app.munin.android.core.storage.dao.MessageDao
import app.munin.android.core.storage.dao.ProviderDao
import app.munin.android.core.tools.ToolRegistry
import app.munin.android.core.tools.calculator.CalculatorTool
import app.munin.android.ui.chat.AgentLoopProvider
import dagger.Module
import io.ktor.client.HttpClient
import io.ktor.client.engine.okhttp.OkHttp
import dagger.Provides
import dagger.hilt.InstallIn
import dagger.hilt.android.qualifiers.ApplicationContext
import dagger.hilt.components.SingletonComponent
import javax.inject.Singleton

/// Hilt module providing agent-related dependencies.
@Module
@InstallIn(SingletonComponent::class)
object AgentModule {

    @Provides
    @Singleton
    fun provideToolRegistry(): ToolRegistry {
        val registry = ToolRegistry()
        registry.register(CalculatorTool())
        return registry
    }

    @Provides
    @Singleton
    fun provideMemoryRetriever(memoryDao: MemoryDao): MemoryRetriever =
        MemoryRetriever(memoryDao)

    @Provides
    @Singleton
    fun provideMemoryFormatter(): MemoryFormatter = MemoryFormatter()

    @Provides
    @Singleton
    fun provideHttpClient(): HttpClient = HttpClient(OkHttp)

    @Provides
    @Singleton
    fun provideAgentLoopProvider(
        conversationDao: ConversationDao,
        messageDao: MessageDao,
        toolRegistry: ToolRegistry,
        spendingGuard: SpendingGuard,
        contentFilter: ContentFilterService,
        memoryRetriever: MemoryRetriever,
        memoryFormatter: MemoryFormatter,
        providerDao: ProviderDao,
        httpClient: HttpClient,
        @ApplicationContext context: Context,
    ): AgentLoopProvider {
        return object : AgentLoopProvider {
            override suspend fun get(): AgentLoop {
                val apiKeyStore = ApiKeyStore(context)
                val configuredProvider = providerDao.getAll().firstOrNull()
                val providerType = configuredProvider?.type
                    ?.let { ProviderType.fromValue(it) }
                    ?: ProviderType.OPENAI
                val apiKey = apiKeyStore.retrieve(providerType.value)
                if (apiKey.isNullOrBlank()) {
                    throw IllegalStateException(
                        "No API key configured for ${providerType.displayName}. " +
                        "Please add your API key in Settings."
                    )
                }
                val provider: LLMProvider = when (providerType) {
                    ProviderType.ANTHROPIC -> AnthropicProvider(
                        httpClient = httpClient,
                        apiKey = apiKey,
                    )
                    else -> OpenAIProvider(
                        httpClient = httpClient,
                        apiKey = apiKey,
                    )
                }
                val modelRouter = ModelRouter()
                return AgentLoop(
                    provider = provider,
                    conversationDao = conversationDao,
                    messageDao = messageDao,
                    toolRegistry = toolRegistry,
                    spendingGuard = spendingGuard,
                    contentFilter = contentFilter,
                    memoryRetriever = memoryRetriever,
                    memoryFormatter = memoryFormatter,
                    modelRouter = modelRouter,
                    subscriptionTier = SubscriptionTier.BYOK,
                    providerType = providerType,
                )
            }
        }
    }
}
