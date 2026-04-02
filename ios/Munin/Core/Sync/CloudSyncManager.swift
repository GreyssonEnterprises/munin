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

import CloudKit
import CryptoKit
import Foundation
import os

// MARK: - CloudSyncError

/// Errors specific to the cloud sync system.
enum CloudSyncError: Error, Sendable {
    /// CloudKit is not available (e.g. not signed in to iCloud).
    case cloudKitUnavailable(String)
    /// No encryption passphrase has been set.
    case noPassphrase
    /// The encryption passphrase is incorrect.
    case wrongPassphrase
    /// A sync operation failed.
    case syncFailed(String)
    /// The remote record has a newer schema version than this app supports.
    case schemaVersionMismatch(remote: Int, local: Int)
}

// MARK: - CloudSyncManager

/// Orchestrates encrypted cloud sync via CloudKit.
///
/// Uses a custom record zone in the private CloudKit database with
/// `CKDatabaseSubscription` for push-based delta sync. All data is
/// encrypted with AES-256-GCM before upload.
actor CloudSyncManager {

    // MARK: - Constants

    /// The CloudKit record zone name for sync data.
    static let zoneName = "MuninSync"

    /// The CloudKit record type for sync payloads.
    static let recordType = "SyncPayload"

    /// UserDefaults key for the CKServerChangeToken.
    private static let changeTokenKey = "cloud_sync_server_change_token"

    /// UserDefaults key for the device ID.
    private static let deviceIdKey = "cloud_sync_device_id"

    /// Tombstone retention period (30 days).
    private static let tombstoneRetention: TimeInterval = 30 * 24 * 60 * 60

    // MARK: - State

    /// The current sync status.
    private(set) var syncStatus: SyncStatus = .disabled

    /// The date of the last successful sync.
    private(set) var lastSyncDate: Date?

    /// Whether sync is enabled by the user.
    private(set) var isSyncEnabled: Bool = UserDefaults.standard.bool(forKey: "cloud_sync_enabled")

    /// Enables or disables sync.
    ///
    /// - Parameter enabled: Whether to enable sync.
    func setIsSyncEnabled(_ enabled: Bool) {
        isSyncEnabled = enabled
        UserDefaults.standard.set(enabled, forKey: "cloud_sync_enabled")
        syncStatus = enabled ? .idle : .disabled
    }

    /// The set of entity types the user has chosen to sync.
    var syncCategories: Set<SyncEntityType> {
        get {
            var categories = Set<SyncEntityType>()
            if UserDefaults.standard.bool(forKey: "cloud_sync_conversations") {
                categories.insert(.conversation)
                categories.insert(.message)
            }
            if UserDefaults.standard.bool(forKey: "cloud_sync_memories") {
                categories.insert(.memory)
            }
            if UserDefaults.standard.bool(forKey: "cloud_sync_knowledge_graph") {
                categories.insert(.knowledgeGraphEntity)
                categories.insert(.knowledgeGraphRelationship)
            }
            return categories
        }
    }

    // MARK: - Dependencies

    private let container: CKContainer
    private let encryption: SyncEncryption
    private let changeTracker: SyncChangeTracker
    private let conversationStore: ConversationStore
    private let messageStore: MessageStore
    private let memoryStore: MemoryStore

    /// The derived encryption key (held in memory only).
    private var encryptionKey: SymmetricKey?

    /// The encryption salt stored in Keychain.
    private var salt: Data?

    /// The CKServerChangeToken for delta fetches.
    private var serverChangeToken: CKServerChangeToken?

    /// This device's stable UUID.
    let deviceId: String

    // MARK: - Init

    /// Creates a new CloudSyncManager.
    ///
    /// - Parameters:
    ///   - container: The CloudKit container to use.
    ///   - conversationStore: Store for conversation CRUD.
    ///   - messageStore: Store for message CRUD.
    ///   - memoryStore: Store for memory CRUD.
    init(
        container: CKContainer = .default(),
        conversationStore: ConversationStore,
        messageStore: MessageStore,
        memoryStore: MemoryStore
    ) {
        self.container = container
        self.encryption = SyncEncryption()
        self.changeTracker = SyncChangeTracker()
        self.conversationStore = conversationStore
        self.messageStore = messageStore
        self.memoryStore = memoryStore

        // Load or create stable device ID.
        if let existing = UserDefaults.standard.string(forKey: Self.deviceIdKey) {
            self.deviceId = existing
        } else {
            let newId = UUID().uuidString
            UserDefaults.standard.set(newId, forKey: Self.deviceIdKey)
            self.deviceId = newId
        }

        // Restore server change token.
        if let tokenData = UserDefaults.standard.data(forKey: Self.changeTokenKey) {
            self.serverChangeToken = try? NSKeyedUnarchiver.unarchivedObject(
                ofClass: CKServerChangeToken.self,
                from: tokenData
            )
        }

        Log.storage.info("CloudSyncManager init: deviceId=\(self.deviceId, privacy: .public)")
    }

    // MARK: - Passphrase Management

    /// Sets the encryption passphrase and derives the encryption key.
    ///
    /// If no salt exists, generates one and stores it in Keychain.
    ///
    /// - Parameter passphrase: The user-provided passphrase.
    func setPassphrase(_ passphrase: String) {
        let currentSalt: Data
        if let existing = loadSaltFromKeychain() {
            currentSalt = existing
        } else {
            currentSalt = SyncEncryption.generateSalt()
            saveSaltToKeychain(currentSalt)
        }
        self.salt = currentSalt
        self.encryptionKey = encryption.deriveKey(passphrase: passphrase, salt: currentSalt)
        Log.storage.info("CloudSyncManager: passphrase set, key derived")
    }

    /// Returns `true` if a passphrase has been set and a key is available.
    var hasPassphrase: Bool { encryptionKey != nil }

    // MARK: - Zone Setup

    /// Creates the custom record zone if it doesn't already exist.
    private func ensureZoneExists() async throws {
        let zone = CKRecordZone(zoneName: Self.zoneName)
        let database = container.privateCloudDatabase
        do {
            _ = try await database.save(zone)
            Log.storage.debug("CloudSyncManager: zone '\(Self.zoneName, privacy: .public)' created/verified")
        } catch let error as CKError where error.code == .serverRejectedRequest {
            // Zone already exists — this is fine.
            Log.storage.debug("CloudSyncManager: zone already exists")
        }
    }

    // MARK: - Subscription Setup

    /// Creates a CKDatabaseSubscription for push-based sync notifications.
    func setupSubscription() async throws {
        let database = container.privateCloudDatabase
        let subscriptionId = "MuninSyncSubscription"
        let subscription = CKDatabaseSubscription(subscriptionID: subscriptionId)

        let notificationInfo = CKSubscription.NotificationInfo()
        notificationInfo.shouldSendContentAvailable = true
        subscription.notificationInfo = notificationInfo

        do {
            _ = try await database.save(subscription)
            Log.storage.info("CloudSyncManager: subscription created")
        } catch let error as CKError where error.code == .serverRejectedRequest {
            Log.storage.debug("CloudSyncManager: subscription already exists")
        }
    }

    // MARK: - Full Sync

    /// Performs a full sync: uploads local changes, then fetches remote changes.
    func performFullSync() async throws {
        guard isSyncEnabled else { return }
        guard let key = encryptionKey else { throw CloudSyncError.noPassphrase }

        syncStatus = .syncing(progress: 0)
        Log.storage.info("CloudSyncManager: starting full sync")

        do {
            try await ensureZoneExists()
            syncStatus = .syncing(progress: 0.2)

            // Upload local changes.
            try await uploadPendingChanges(using: key)
            syncStatus = .syncing(progress: 0.5)

            // Fetch remote changes.
            try await fetchRemoteChanges(using: key)
            syncStatus = .syncing(progress: 1.0)

            lastSyncDate = Date()
            syncStatus = .lastSynced(lastSyncDate!)
            Log.storage.info("CloudSyncManager: full sync complete")
        } catch {
            syncStatus = .error(error.localizedDescription)
            Log.storage.error("CloudSyncManager: sync failed: \(error)")
            throw error
        }
    }

    /// Performs a delta sync — only fetches changes since the last sync.
    func performDeltaSync() async throws {
        guard isSyncEnabled else { return }
        guard let key = encryptionKey else { throw CloudSyncError.noPassphrase }

        syncStatus = .syncing(progress: 0)

        do {
            try await uploadPendingChanges(using: key)
            syncStatus = .syncing(progress: 0.5)

            try await fetchRemoteChanges(using: key)

            lastSyncDate = Date()
            syncStatus = .lastSynced(lastSyncDate!)
        } catch {
            syncStatus = .error(error.localizedDescription)
            throw error
        }
    }

    /// Handles a remote push notification by triggering a delta sync.
    func handleRemoteNotification() async {
        guard isSyncEnabled, encryptionKey != nil else { return }
        do {
            try await performDeltaSync()
        } catch {
            Log.storage.error("CloudSyncManager: remote notification sync failed: \(error)")
        }
    }

    // MARK: - Upload

    /// Uploads all pending local changes to CloudKit.
    private func uploadPendingChanges(using key: SymmetricKey) async throws {
        let database = container.privateCloudDatabase
        let zoneId = CKRecordZone.ID(zoneName: Self.zoneName, ownerName: CKCurrentUserDefaultName)
        var recordsToSave: [CKRecord] = []

        // Upload pending conversations.
        if syncCategories.contains(.conversation) {
            let conversations = try await conversationStore.fetchAll()
            for conversation in conversations {
                let record = try encryptAndWrap(conversation, zoneId: zoneId, using: key)
                recordsToSave.append(record)
            }
        }

        // Upload pending memories.
        if syncCategories.contains(.memory) {
            let memories = try await memoryStore.fetchAll()
            for memory in memories {
                let record = try encryptAndWrap(memory, zoneId: zoneId, using: key)
                recordsToSave.append(record)
            }
        }

        guard !recordsToSave.isEmpty else { return }

        // Save in batches of 400 (CloudKit limit).
        let batchSize = 400
        for batchStart in stride(from: 0, to: recordsToSave.count, by: batchSize) {
            let batchEnd = min(batchStart + batchSize, recordsToSave.count)
            let batch = Array(recordsToSave[batchStart..<batchEnd])

            let (savedResults, _) = try await database.modifyRecords(
                saving: batch,
                deleting: [],
                savePolicy: .changedKeys
            )

            let savedCount = savedResults.values.compactMap { try? $0.get() }.count
            Log.storage.debug("CloudSyncManager: uploaded \(savedCount, privacy: .public) records in batch")
        }
    }

    /// Encrypts a syncable entity and wraps it in a CKRecord.
    private func encryptAndWrap<T: SyncableEntity>(
        _ entity: T,
        zoneId: CKRecordZone.ID,
        using key: SymmetricKey
    ) throws -> CKRecord {
        let encoder = JSONEncoder()
        let entityData = try encoder.encode(entity)
        let encrypted = try encryption.encrypt(entityData, using: key)

        let clock = SyncVectorClock.increment([:], for: deviceId)

        let recordId = CKRecord.ID(
            recordName: "\(T.syncEntityType.rawValue)_\(entity.syncId)",
            zoneID: zoneId
        )
        let record = CKRecord(recordType: Self.recordType, recordID: recordId)
        record["entityType"] = T.syncEntityType.rawValue as CKRecordValue
        record["entityId"] = entity.syncId as CKRecordValue
        record["encryptedData"] = encrypted as CKRecordValue
        record["vectorClock"] = try JSONEncoder().encode(clock) as CKRecordValue
        record["modifiedAt"] = entity.syncModifiedAt as CKRecordValue
        record["isDeleted"] = 0 as CKRecordValue
        record["deviceId"] = deviceId as CKRecordValue
        record["schemaVersion"] = SyncPayload.currentSchemaVersion as CKRecordValue

        return record
    }

    // MARK: - Fetch

    /// Fetches remote changes from CloudKit and applies them locally.
    private func fetchRemoteChanges(using key: SymmetricKey) async throws {
        let database = container.privateCloudDatabase
        let zoneId = CKRecordZone.ID(zoneName: Self.zoneName, ownerName: CKCurrentUserDefaultName)

        let configuration = CKFetchRecordZoneChangesOperation.ZoneConfiguration()
        configuration.previousServerChangeToken = serverChangeToken

        let changes = try await database.recordZoneChanges(
            inZoneWith: zoneId,
            since: serverChangeToken
        )

        for modification in changes.modificationResultsByID {
            guard let record = try? modification.value.get().record else { continue }
            try await applyRemoteRecord(record, using: key)
        }

        // Store the new server change token.
        let newToken = changes.changeToken
        serverChangeToken = newToken
        let tokenData = try NSKeyedArchiver.archivedData(
            withRootObject: newToken,
            requiringSecureCoding: true
        )
        UserDefaults.standard.set(tokenData, forKey: Self.changeTokenKey)

        Log.storage.debug("CloudSyncManager: fetched \(changes.modificationResultsByID.count, privacy: .public) remote changes")
    }

    /// Applies a single remote CKRecord to the local database.
    private func applyRemoteRecord(_ record: CKRecord, using key: SymmetricKey) async throws {
        guard let entityTypeStr = record["entityType"] as? String,
              let entityType = SyncEntityType(rawValue: entityTypeStr),
              let encryptedData = record["encryptedData"] as? Data,
              let isDeletedInt = record["isDeleted"] as? Int64 else {
            Log.storage.warning("CloudSyncManager: skipping malformed remote record")
            return
        }

        // Check schema version.
        if let schemaVersion = record["schemaVersion"] as? Int64,
           schemaVersion > SyncPayload.currentSchemaVersion {
            Log.storage.warning("CloudSyncManager: remote schema v\(schemaVersion, privacy: .public) > local v\(SyncPayload.currentSchemaVersion, privacy: .public)")
            return
        }

        let isDeleted = isDeletedInt != 0

        guard syncCategories.contains(entityType) else { return }

        if isDeleted {
            // Handle tombstone — skip for now in V1, just log.
            Log.storage.debug("CloudSyncManager: tombstone for \(entityTypeStr, privacy: .public)")
            return
        }

        // Decrypt and apply.
        let decryptedData = try encryption.decrypt(encryptedData, using: key)

        switch entityType {
        case .conversation:
            let conversation = try JSONDecoder().decode(Conversation.self, from: decryptedData)
            let existing = try await conversationStore.fetchById(conversation.id)
            if existing == nil {
                try await conversationStore.create(conversation)
            } else {
                try await conversationStore.update(conversation)
            }

        case .message:
            let message = try JSONDecoder().decode(Message.self, from: decryptedData)
            let existing = try await messageStore.fetchById(message.id)
            if existing == nil {
                try await messageStore.create(message)
            }
            // Messages are immutable after creation — no update needed.

        case .memory:
            let memory = try JSONDecoder().decode(Memory.self, from: decryptedData)
            let existing = try await memoryStore.fetch(id: memory.id)
            if existing == nil {
                try await memoryStore.create(memory)
            } else {
                try await memoryStore.update(memory)
            }

        case .knowledgeGraphEntity, .knowledgeGraphRelationship:
            // KG sync deferred to V1.1 — entities need KnowledgeGraphStore integration.
            Log.storage.debug("CloudSyncManager: KG sync not yet implemented")
        }
    }

    // MARK: - Conflict Resolution

    /// Resolves a conflict between a local and remote sync payload.
    ///
    /// Uses vector clock comparison with last-write-wins as the tiebreaker
    /// for concurrent modifications.
    ///
    /// - Parameters:
    ///   - local: The local sync payload.
    ///   - remote: The remote sync payload.
    /// - Returns: The winning payload with merged vector clock.
    func resolveConflict(local: SyncPayload, remote: SyncPayload) -> SyncPayload {
        let relation = SyncVectorClock.compare(local.vectorClock, remote.vectorClock)
        let mergedClock = SyncVectorClock.merge(local.vectorClock, remote.vectorClock)

        switch relation {
        case .dominates, .equal:
            // Local wins — keep local data with merged clock.
            return SyncPayload(
                entityType: local.entityType,
                entityId: local.entityId,
                encryptedData: local.encryptedData,
                vectorClock: mergedClock,
                modifiedAt: local.modifiedAt,
                isDeleted: local.isDeleted,
                deviceId: local.deviceId,
                schemaVersion: local.schemaVersion
            )

        case .dominated:
            // Remote wins — use remote data with merged clock.
            return SyncPayload(
                entityType: remote.entityType,
                entityId: remote.entityId,
                encryptedData: remote.encryptedData,
                vectorClock: mergedClock,
                modifiedAt: remote.modifiedAt,
                isDeleted: remote.isDeleted,
                deviceId: remote.deviceId,
                schemaVersion: remote.schemaVersion
            )

        case .concurrent:
            // Concurrent — last-write-wins by modifiedAt, tombstones win ties.
            if remote.isDeleted && !local.isDeleted {
                return SyncPayload(
                    entityType: remote.entityType,
                    entityId: remote.entityId,
                    encryptedData: remote.encryptedData,
                    vectorClock: mergedClock,
                    modifiedAt: remote.modifiedAt,
                    isDeleted: remote.isDeleted,
                    deviceId: remote.deviceId,
                    schemaVersion: remote.schemaVersion
                )
            }
            let winner = remote.modifiedAt >= local.modifiedAt ? remote : local
            return SyncPayload(
                entityType: winner.entityType,
                entityId: winner.entityId,
                encryptedData: winner.encryptedData,
                vectorClock: mergedClock,
                modifiedAt: winner.modifiedAt,
                isDeleted: winner.isDeleted,
                deviceId: winner.deviceId,
                schemaVersion: winner.schemaVersion
            )
        }
    }

    // MARK: - Reset

    /// Deletes all cloud sync data and resets local sync state.
    ///
    /// Local data is preserved — only cloud records and sync metadata are removed.
    func resetSyncData() async throws {
        let database = container.privateCloudDatabase
        let zoneId = CKRecordZone.ID(zoneName: Self.zoneName, ownerName: CKCurrentUserDefaultName)

        do {
            try await database.deleteRecordZone(withID: zoneId)
            Log.storage.info("CloudSyncManager: deleted sync zone")
        } catch {
            Log.storage.warning("CloudSyncManager: zone deletion failed (may not exist): \(error)")
        }

        serverChangeToken = nil
        UserDefaults.standard.removeObject(forKey: Self.changeTokenKey)
        changeTracker.resetAll()
        syncStatus = isSyncEnabled ? .idle : .disabled
        Log.storage.info("CloudSyncManager: sync data reset")
    }

    // MARK: - Keychain Helpers

    /// Loads the encryption salt from the Keychain.
    private func loadSaltFromKeychain() -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "app.heymunin.sync.salt",
            kSecReturnData as String: true,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess else { return nil }
        return result as? Data
    }

    /// Saves the encryption salt to the Keychain.
    private func saveSaltToKeychain(_ salt: Data) {
        // Delete any existing entry first.
        let deleteQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "app.heymunin.sync.salt",
        ]
        SecItemDelete(deleteQuery as CFDictionary)

        let addQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "app.heymunin.sync.salt",
            kSecValueData as String: salt,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        let status = SecItemAdd(addQuery as CFDictionary, nil)
        if status != errSecSuccess {
            Log.storage.error("CloudSyncManager: failed to save salt to Keychain: \(status, privacy: .public)")
        }
    }
}
