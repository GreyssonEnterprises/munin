// Copyright 2026 Munin Contributors
// SPDX-License-Identifier: Apache-2.0
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

import GRDB

// MARK: - AppDatabase Migrations

extension AppDatabase {

    /// Registers all database migrations on the provided migrator.
    /// Exposed as `internal` so unit tests can reuse it on an in-memory queue.
    static func registerMigrations(_ migrator: inout DatabaseMigrator) {
        migrator.registerMigration("v1_initial_schema") { db in
            // conversations table
            try db.create(table: "conversations") { t in
                t.column("id", .text).primaryKey()
                t.column("title", .text)
                t.column("created_at", .integer).notNull()
                t.column("updated_at", .integer).notNull()
                t.column("model_id", .text)
                t.column("provider_id", .text)
                t.column("metadata", .text)
            }

            // messages table (cascade-deletes with conversation)
            try db.create(table: "messages") { t in
                t.column("id", .text).primaryKey()
                t.column("conversation_id", .text)
                    .notNull()
                    .references("conversations", onDelete: .cascade)
                t.column("role", .text).notNull()
                t.column("content", .text)
                t.column("tool_calls", .text)
                t.column("tool_call_id", .text)
                t.column("created_at", .integer).notNull()
                t.column("tokens_in", .integer)
                t.column("tokens_out", .integer)
                t.column("model_id", .text)
            }

            // providers table
            try db.create(table: "providers") { t in
                t.column("id", .text).primaryKey()
                t.column("type", .text).notNull()
                t.column("name", .text).notNull()
                t.column("base_url", .text)
                t.column("default_model", .text)
                t.column("config", .text)
                t.column("created_at", .integer).notNull()
            }
        }

        migrator.registerMigration("v2_provider_health") { db in
            try db.create(table: "provider_health") { t in
                t.column("provider_id", .text).primaryKey()
                t.column("last_checked", .integer).notNull()
                t.column("success_count", .integer).notNull().defaults(to: 0)
                t.column("failure_count", .integer).notNull().defaults(to: 0)
            }
        }

        migrator.registerMigration("v3_scheduled_tasks") { db in
            try db.create(table: "scheduled_tasks") { t in
                t.column("id", .text).primaryKey()
                t.column("title", .text).notNull()
                t.column("prompt", .text).notNull()
                t.column("schedule_json", .text).notNull()
                t.column("enabled", .integer).notNull().defaults(to: 1)
                t.column("last_run", .integer)
                t.column("next_run", .integer)
                t.column("created_at", .integer).notNull()
            }
        }

        migrator.registerMigration("v4_permissions") { db in
            try db.create(table: "permissions") { t in
                t.column("id", .text).primaryKey()
                t.column("capability", .text).notNull().unique()
                t.column("in_app_preference", .text).notNull().defaults(to: "askEachTime")
                t.column("approval_count", .integer).notNull().defaults(to: 0)
                t.column("last_requested_at", .integer).notNull()
                t.column("created_at", .integer).notNull()
                t.column("updated_at", .integer).notNull()
            }

            try db.create(table: "audit_log") { t in
                t.column("id", .text).primaryKey()
                t.column("capability", .text).notNull()
                t.column("tool_name", .text).notNull()
                t.column("action", .text).notNull()
                t.column("detail", .text)
                t.column("conversation_id", .text)
                t.column("created_at", .integer).notNull()
            }
            try db.create(index: "idx_audit_log_created_at", on: "audit_log", columns: ["created_at"])
            try db.create(index: "idx_audit_log_capability", on: "audit_log", columns: ["capability"])
        }

        migrator.registerMigration("v5_memories") { db in
            try db.create(table: "memories") { t in
                t.column("id", .text).primaryKey()
                t.column("type", .text).notNull()
                t.column("content", .text).notNull()
                t.column("source_conversation_id", .text)
                    .references("conversations", onDelete: .setNull)
                t.column("source_message_id", .text)
                t.column("created_at", .integer).notNull()
                t.column("last_accessed", .integer).notNull()
                t.column("access_count", .integer).notNull().defaults(to: 0)
                t.column("importance", .double).notNull().defaults(to: 0.5)
                t.column("is_vault", .boolean).notNull().defaults(to: false)
                t.column("embedding_blob", .blob)
                t.column("metadata", .text)
            }
            try db.create(index: "idx_memories_type", on: "memories", columns: ["type"])
            try db.create(index: "idx_memories_importance", on: "memories", columns: ["importance"])
            try db.create(index: "idx_memories_vault", on: "memories", columns: ["is_vault"])
            try db.create(index: "idx_memories_source_conversation", on: "memories", columns: ["source_conversation_id"])
        }

        migrator.registerMigration("v6_knowledge_graph") { db in
            try db.create(table: "knowledge_entities") { t in
                t.column("id", .text).primaryKey()
                t.column("name", .text).notNull()
                t.column("entity_type", .text).notNull()
                t.column("properties", .text)
                t.column("created_at", .integer).notNull()
                t.column("updated_at", .integer).notNull()
            }
            try db.create(
                index: "idx_knowledge_entities_type_name",
                on: "knowledge_entities",
                columns: ["entity_type", "name"]
            )

            try db.create(table: "entity_relationships") { t in
                t.column("id", .text).primaryKey()
                t.column("source_entity_id", .text).notNull()
                    .references("knowledge_entities", onDelete: .cascade)
                t.column("target_entity_id", .text).notNull()
                    .references("knowledge_entities", onDelete: .cascade)
                t.column("relationship_type", .text).notNull()
                t.column("properties", .text)
                t.column("source_memory_id", .text)
                    .references("memories", onDelete: .setNull)
                t.column("created_at", .integer).notNull()
            }
            try db.create(
                index: "idx_entity_relationships_triple",
                on: "entity_relationships",
                columns: ["source_entity_id", "target_entity_id", "relationship_type"],
                unique: true
            )
            try db.create(
                index: "idx_entity_relationships_source",
                on: "entity_relationships",
                columns: ["source_entity_id"]
            )
            try db.create(
                index: "idx_entity_relationships_target",
                on: "entity_relationships",
                columns: ["target_entity_id"]
            )

            try db.create(table: "entity_evolution_log") { t in
                t.column("id", .text).primaryKey()
                t.column("entity_id", .text).notNull()
                    .references("knowledge_entities", onDelete: .cascade)
                t.column("field_changed", .text).notNull()
                t.column("old_value", .text)
                t.column("new_value", .text)
                t.column("reason", .text)
                t.column("source_memory_id", .text)
                    .references("memories", onDelete: .setNull)
                t.column("created_at", .integer).notNull()
            }
            try db.create(
                index: "idx_entity_evolution_entity_id",
                on: "entity_evolution_log",
                columns: ["entity_id"]
            )
        }

        migrator.registerMigration("v7_conversation_summaries") { db in
            try db.create(table: "conversation_summaries") { t in
                t.column("id", .text).primaryKey()
                t.column("conversation_id", .text).notNull()
                    .references("conversations", onDelete: .cascade)
                t.column("content", .text).notNull()
                t.column("start_message_id", .text).notNull()
                t.column("end_message_id", .text).notNull()
                t.column("message_count", .integer).notNull()
                t.column("original_tokens", .integer).notNull()
                t.column("summary_tokens", .integer).notNull()
                t.column("created_at", .integer).notNull()
            }
            try db.create(
                index: "idx_summaries_conversation",
                on: "conversation_summaries",
                columns: ["conversation_id"]
            )
        }

        migrator.registerMigration("v8_usage_records") { db in
            try db.create(table: "usage_records") { t in
                t.column("id", .text).primaryKey()
                t.column("conversation_id", .text).notNull()
                    .references("conversations", onDelete: .cascade)
                t.column("model_id", .text).notNull()
                t.column("tokens_in", .integer).notNull().defaults(to: 0)
                t.column("tokens_out", .integer).notNull().defaults(to: 0)
                t.column("estimated_cost", .double).notNull().defaults(to: 0.0)
                t.column("created_at", .integer).notNull()
            }
            try db.create(
                index: "idx_usage_records_conversation",
                on: "usage_records",
                columns: ["conversation_id"]
            )
            try db.create(
                index: "idx_usage_records_created_at",
                on: "usage_records",
                columns: ["created_at"]
            )
        }

        migrator.registerMigration("v9_personality_profile") { db in
            try db.create(table: "personality_profile") { t in
                t.column("id", .text).primaryKey()
                t.column("user_name", .text)
                t.column("primary_use_case", .text).notNull().defaults(to: "school")
                t.column("tone", .text).notNull().defaults(to: "balanced")
                t.column("custom_directives", .text)
                t.column("session_count", .integer).notNull().defaults(to: 0)
                t.column("last_check_in", .integer)
                t.column("created_at", .integer).notNull()
                t.column("updated_at", .integer).notNull()
            }
        }

        migrator.registerMigration("v10_message_conversation_index") { db in
            try db.create(
                index: "idx_messages_conversation_id",
                on: "messages",
                columns: ["conversation_id"]
            )
        }

        migrator.registerMigration("v11_installed_tools") { db in
            try db.create(table: "installed_tools") { t in
                t.column("name", .text).primaryKey()
                t.column("manifestJSON", .text).notNull()
                t.column("installedAt", .integer).notNull()
                t.column("updatedAt", .integer).notNull()
                t.column("enabled", .boolean).notNull().defaults(to: true)
                t.column("userRating", .integer)
                t.column("category", .text)
                t.column("version", .text).notNull()
            }
        }
    }
}
