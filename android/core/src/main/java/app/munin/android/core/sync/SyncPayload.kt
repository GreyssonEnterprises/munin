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

package app.munin.android.core.sync

/**
 * The type of entity being synced.
 */
enum class SyncEntityType {
    CONVERSATION,
    MESSAGE,
    MEMORY,
    KNOWLEDGE_GRAPH_ENTITY,
    KNOWLEDGE_GRAPH_RELATIONSHIP;

    companion object {
        fun fromString(value: String): SyncEntityType? = entries.find {
            it.name.equals(value, ignoreCase = true)
        }
    }
}

/**
 * Envelope wrapping an encrypted entity for cloud sync.
 *
 * Each synced record is individually encrypted with AES-256-GCM. The payload
 * contains the encrypted data plus metadata needed for conflict resolution.
 */
data class SyncPayload(
    /** The type of entity contained in this payload. */
    val entityType: SyncEntityType,
    /** The record's primary key. */
    val entityId: String,
    /** AES-256-GCM encrypted JSON of the entity. */
    val encryptedData: ByteArray,
    /** Vector clock for conflict resolution: deviceId → logicalTimestamp. */
    val vectorClock: Map<String, Long>,
    /** Last modification timestamp as Unix epoch seconds. */
    val modifiedAt: Long,
    /** When true, this is a tombstone indicating the entity was deleted. */
    val isDeleted: Boolean,
    /** The UUID of the device that last modified this record. */
    val deviceId: String,
    /** Schema version for forward compatibility. */
    val schemaVersion: Int
) {
    companion object {
        /** Current schema version for all payloads created by this app version. */
        const val CURRENT_SCHEMA_VERSION = 1
    }

    override fun equals(other: Any?): Boolean {
        if (this === other) return true
        if (other !is SyncPayload) return false
        return entityType == other.entityType &&
            entityId == other.entityId &&
            encryptedData.contentEquals(other.encryptedData) &&
            vectorClock == other.vectorClock &&
            modifiedAt == other.modifiedAt &&
            isDeleted == other.isDeleted &&
            deviceId == other.deviceId &&
            schemaVersion == other.schemaVersion
    }

    override fun hashCode(): Int {
        var result = entityType.hashCode()
        result = 31 * result + entityId.hashCode()
        result = 31 * result + encryptedData.contentHashCode()
        result = 31 * result + vectorClock.hashCode()
        result = 31 * result + modifiedAt.hashCode()
        result = 31 * result + isDeleted.hashCode()
        result = 31 * result + deviceId.hashCode()
        result = 31 * result + schemaVersion
        return result
    }
}

/**
 * Interface for entities that participate in cloud sync.
 */
interface SyncableEntity {
    /** The sync category this entity belongs to. */
    val syncEntityType: SyncEntityType
    /** The entity's primary key used as the sync record identifier. */
    val syncId: String
    /** The last-modified timestamp as Unix epoch seconds. */
    val syncModifiedAt: Long
}
