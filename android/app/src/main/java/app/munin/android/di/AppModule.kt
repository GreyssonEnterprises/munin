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
import app.munin.android.core.agent.CheckInScheduler
import app.munin.android.core.agent.ConversationSummarizer
import app.munin.android.core.agent.PersonalityLearner
import app.munin.android.core.agent.PersonalityPromptBuilder
import app.munin.android.core.agent.ScheduleManager
import app.munin.android.core.agent.SummaryCacheManager
import app.munin.android.core.agent.memory.EmbeddingCoordinator
import app.munin.android.core.agent.memory.EmbeddingService
import app.munin.android.core.agent.memory.HashEmbeddingService
import app.munin.android.core.agent.memory.KnowledgeGraphExtractor
import app.munin.android.core.agent.memory.SemanticSearchEngine
import app.munin.android.core.contentfilter.ContentFilterService
import app.munin.android.core.network.NetworkMonitor
import app.munin.android.core.storage.knowledge.KnowledgeStorageManager
import app.munin.android.core.spendingguard.SpendingGuard
import app.munin.android.core.voice.VoiceSessionManager
import app.munin.android.core.storage.MuninDatabase
import app.munin.android.core.storage.dao.AuditDao
import app.munin.android.core.storage.dao.ConversationDao
import app.munin.android.core.storage.dao.KnowledgeDao
import app.munin.android.core.storage.dao.MemoryDao
import app.munin.android.core.storage.dao.MessageDao
import app.munin.android.core.storage.dao.PersonalityProfileDao
import app.munin.android.core.storage.dao.ProviderDao
import app.munin.android.core.storage.dao.ScheduledTaskDao
import app.munin.android.core.storage.dao.SummaryDao
import app.munin.android.core.storage.dao.UsageDao
import dagger.Module
import dagger.Provides
import dagger.hilt.InstallIn
import dagger.hilt.android.qualifiers.ApplicationContext
import dagger.hilt.components.SingletonComponent
import javax.inject.Singleton

/// Top-level Hilt module providing application-scoped dependencies.
@Module
@InstallIn(SingletonComponent::class)
object AppModule {

    @Provides
    @Singleton
    fun provideDatabase(@ApplicationContext context: Context): MuninDatabase {
        return MuninDatabase.create(context)
    }

    @Provides
    fun provideConversationDao(db: MuninDatabase): ConversationDao = db.conversationDao()

    @Provides
    fun provideMessageDao(db: MuninDatabase): MessageDao = db.messageDao()

    @Provides
    fun provideProviderDao(db: MuninDatabase): ProviderDao = db.providerDao()

    @Provides
    fun provideMemoryDao(db: MuninDatabase): MemoryDao = db.memoryDao()

    @Provides
    fun provideKnowledgeDao(db: MuninDatabase): KnowledgeDao = db.knowledgeDao()

    @Provides
    fun provideUsageDao(db: MuninDatabase): UsageDao = db.usageDao()

    @Provides
    fun provideAuditDao(db: MuninDatabase): AuditDao = db.auditDao()

    @Provides
    fun provideScheduledTaskDao(db: MuninDatabase): ScheduledTaskDao = db.scheduledTaskDao()

    @Provides
    fun providePersonalityProfileDao(db: MuninDatabase): PersonalityProfileDao = db.personalityProfileDao()

    @Provides
    fun provideSummaryDao(db: MuninDatabase): SummaryDao = db.summaryDao()

    @Provides
    @Singleton
    fun provideSpendingGuard(usageDao: UsageDao): SpendingGuard = SpendingGuard(usageDao)

    @Provides
    @Singleton
    fun provideContentFilterService(): ContentFilterService = ContentFilterService()

    @Provides
    @Singleton
    fun providePersonalityLearner(
        memoryDao: MemoryDao,
        profileDao: PersonalityProfileDao,
        spendingGuard: SpendingGuard,
    ): PersonalityLearner = PersonalityLearner(memoryDao, profileDao, spendingGuard)

    @Provides
    @Singleton
    fun provideCheckInScheduler(
        profileDao: PersonalityProfileDao,
        memoryDao: MemoryDao,
    ): CheckInScheduler = CheckInScheduler(profileDao, memoryDao)

    @Provides
    @Singleton
    fun providePersonalityPromptBuilder(
        profileDao: PersonalityProfileDao,
        memoryDao: MemoryDao,
    ): PersonalityPromptBuilder = PersonalityPromptBuilder(profileDao, memoryDao)

    @Provides
    @Singleton
    fun provideVoiceSessionManager(): VoiceSessionManager = VoiceSessionManager()

    @Provides
    @Singleton
    fun provideNetworkMonitor(): NetworkMonitor = NetworkMonitor()

    @Provides
    @Singleton
    fun provideKnowledgeStorageManager(@ApplicationContext context: Context): KnowledgeStorageManager =
        KnowledgeStorageManager(context)

    @Provides
    @Singleton
    fun provideEmbeddingService(): EmbeddingService = HashEmbeddingService()

    @Provides
    @Singleton
    fun provideSemanticSearchEngine(
        memoryDao: MemoryDao,
        embeddingService: EmbeddingService,
    ): SemanticSearchEngine = SemanticSearchEngine(memoryDao, embeddingService)

    @Provides
    @Singleton
    fun provideEmbeddingCoordinator(
        memoryDao: MemoryDao,
        embeddingService: EmbeddingService,
    ): EmbeddingCoordinator = EmbeddingCoordinator(memoryDao, embeddingService)

    @Provides
    @Singleton
    fun provideKnowledgeGraphExtractor(
        knowledgeDao: KnowledgeDao,
    ): KnowledgeGraphExtractor = KnowledgeGraphExtractor(knowledgeDao)

    @Provides
    @Singleton
    fun provideScheduleManager(
        scheduledTaskDao: ScheduledTaskDao,
        @ApplicationContext context: Context,
    ): ScheduleManager = ScheduleManager(scheduledTaskDao, context)

    @Provides
    @Singleton
    fun provideConversationSummarizer(): ConversationSummarizer = ConversationSummarizer()

    @Provides
    @Singleton
    fun provideSummaryCacheManager(
        summaryDao: SummaryDao,
    ): SummaryCacheManager = SummaryCacheManager(summaryDao)
}
