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

import Foundation

// MARK: - SyncEntityType

/// The type of entity being synced.
enum SyncEntityType: String, Codable, Sendable, CaseIterable {
    case conversation
    case message
    case memory
    case knowledgeGraphEntity
    case knowledgeGraphRelationship
}

// MARK: - SyncPayload

/// Envelope wrapping an encrypted entity for cloud sync.
///
/// Each synced record is individually encrypted with AES-256-GCM. The payload
/// contains the encrypted data plus metadata needed for conflict resolution.
struct SyncPayload: Codable, Sendable {
    /// The type of entity contained in this payload.
    let entityType: SyncEntityType
    /// The record's primary key.
    let entityId: String
    /// AES-256-GCM encrypted JSON of the entity.
    let encryptedData: Data
    /// Vector clock for conflict resolution: `[deviceId: logicalTimestamp]`.
    let vectorClock: [String: Int64]
    /// Last modification timestamp as Unix epoch seconds.
    let modifiedAt: Int64
    /// When `true`, this is a tombstone indicating the entity was deleted.
    let isDeleted: Bool
    /// The UUID of the device that last modified this record.
    let deviceId: String
    /// Schema version for forward compatibility.
    let schemaVersion: Int

    /// Current schema version for all payloads created by this app version.
    static let currentSchemaVersion = 1
}

// MARK: - SyncableEntity

/// Protocol for entities that participate in cloud sync.
///
/// Conforming types must provide their sync entity type, a unique sync ID,
/// and a modification timestamp for conflict resolution.
protocol SyncableEntity: Codable, Sendable {
    /// The sync category this entity belongs to.
    static var syncEntityType: SyncEntityType { get }
    /// The entity's primary key used as the sync record identifier.
    var syncId: String { get }
    /// The last-modified timestamp as Unix epoch seconds.
    var syncModifiedAt: Int64 { get }
}

// MARK: - Conversation + SyncableEntity

extension Conversation: SyncableEntity {
    static var syncEntityType: SyncEntityType { .conversation }
    var syncId: String { id }
    var syncModifiedAt: Int64 { updatedAt }
}

// MARK: - Message + SyncableEntity

extension Message: SyncableEntity {
    static var syncEntityType: SyncEntityType { .message }
    var syncId: String { id }
    var syncModifiedAt: Int64 { createdAt }
}

// MARK: - Memory + SyncableEntity

extension Memory: SyncableEntity {
    static var syncEntityType: SyncEntityType { .memory }
    var syncId: String { id }
    var syncModifiedAt: Int64 { lastAccessed }
}
