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

package app.munin.android.core.storage

import android.content.Context
import androidx.room.Database
import androidx.room.Room
import androidx.room.RoomDatabase
import androidx.room.TypeConverters
import androidx.room.migration.Migration
import androidx.sqlite.db.SupportSQLiteDatabase
import app.munin.android.core.storage.converter.Converters
import app.munin.android.core.storage.dao.AuditDao
import app.munin.android.core.storage.dao.ConversationDao
import app.munin.android.core.storage.dao.KnowledgeDao
import app.munin.android.core.storage.dao.MemoryDao
import app.munin.android.core.storage.dao.MessageDao
import app.munin.android.core.storage.dao.ProviderDao
import app.munin.android.core.storage.dao.ScheduledTaskDao
import app.munin.android.core.storage.dao.SummaryDao
import app.munin.android.core.storage.dao.UsageDao
import app.munin.android.core.storage.dao.PersonalityProfileDao
import app.munin.android.core.storage.entity.AuditLogEntity
import app.munin.android.core.storage.entity.ContentReportEntity
import app.munin.android.core.storage.entity.ConversationEntity
import app.munin.android.core.storage.entity.ConversationSummaryEntity
import app.munin.android.core.storage.entity.EntityEvolutionEntry
import app.munin.android.core.storage.entity.EntityRelationshipEntity
import app.munin.android.core.storage.entity.KnowledgeEntityEntity
import app.munin.android.core.storage.entity.MemoryEntity
import app.munin.android.core.storage.entity.PersonalityProfileEntity
import app.munin.android.core.storage.entity.MessageEntity
import app.munin.android.core.storage.entity.PermissionEntity
import app.munin.android.core.storage.entity.ProviderEntity
import app.munin.android.core.storage.entity.ProviderHealthEntity
import app.munin.android.core.storage.entity.ScheduledTaskEntity
import app.munin.android.core.storage.entity.UsageRecordEntity

/// Room database for Munin. Mirrors the iOS SQLite schema exactly.
/// All iOS migrations (v1-v8) are collapsed into a single schema here
/// since this is a new database with no existing users to migrate.
@Database(
    entities = [
        ConversationEntity::class,
        MessageEntity::class,
        ProviderEntity::class,
        ProviderHealthEntity::class,
        ScheduledTaskEntity::class,
        PermissionEntity::class,
        AuditLogEntity::class,
        MemoryEntity::class,
        KnowledgeEntityEntity::class,
        EntityRelationshipEntity::class,
        EntityEvolutionEntry::class,
        ConversationSummaryEntity::class,
        UsageRecordEntity::class,
        ContentReportEntity::class,
        PersonalityProfileEntity::class,
    ],
    version = 3,
    exportSchema = true,
)
@TypeConverters(Converters::class)
abstract class MuninDatabase : RoomDatabase() {
    abstract fun conversationDao(): ConversationDao
    abstract fun messageDao(): MessageDao
    abstract fun providerDao(): ProviderDao
    abstract fun memoryDao(): MemoryDao
    abstract fun knowledgeDao(): KnowledgeDao
    abstract fun usageDao(): UsageDao
    abstract fun auditDao(): AuditDao
    abstract fun scheduledTaskDao(): ScheduledTaskDao
    abstract fun summaryDao(): SummaryDao
    abstract fun personalityProfileDao(): PersonalityProfileDao

    companion object {
        private const val DATABASE_NAME = "munin.db"

        val MIGRATION_2_3 = object : Migration(2, 3) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("CREATE INDEX IF NOT EXISTS index_memories_type ON memories (type)")
                db.execSQL("CREATE INDEX IF NOT EXISTS index_memories_importance ON memories (importance)")
                db.execSQL("CREATE INDEX IF NOT EXISTS index_memories_source_conversation_id ON memories (source_conversation_id)")
            }
        }

        val MIGRATION_1_2 = object : Migration(1, 2) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("""
                    CREATE TABLE IF NOT EXISTS personality_profile (
                        id TEXT NOT NULL PRIMARY KEY,
                        user_name TEXT,
                        primary_use_case TEXT NOT NULL DEFAULT 'school',
                        tone TEXT NOT NULL DEFAULT 'balanced',
                        custom_directives TEXT,
                        session_count INTEGER NOT NULL DEFAULT 0,
                        last_check_in INTEGER,
                        created_at INTEGER NOT NULL,
                        updated_at INTEGER NOT NULL
                    )
                """.trimIndent())
            }
        }

        fun create(context: Context): MuninDatabase {
            return Room.databaseBuilder(
                context.applicationContext,
                MuninDatabase::class.java,
                DATABASE_NAME
            )
                .addMigrations(MIGRATION_1_2, MIGRATION_2_3)
                .build()
        }
    }
}
