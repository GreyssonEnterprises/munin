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
import os

// MARK: - QueuedMessage

/// A user message that was enqueued while offline and is waiting to be sent.
struct QueuedMessage: Codable, Sendable, Identifiable {
    var id: String
    var conversationId: String
    var text: String
    var queuedAt: Date

    init(
        id: String = UUID().uuidString,
        conversationId: String,
        text: String,
        queuedAt: Date = Date()
    ) {
        self.id = id
        self.conversationId = conversationId
        self.text = text
        self.queuedAt = queuedAt
    }
}

// MARK: - OfflineQueue

/// Queues outgoing messages when the device is offline and replays them
/// when connectivity is restored.
///
/// Wired into `AppState` as an optional property. The full implementation is
/// provided in Phase 5 Task #3 (Error Recovery & Offline Support).
actor OfflineQueue {

    // MARK: - Persistence

    private static let persistenceKey = "offlineQueuePendingMessages"

    // MARK: - State

    private var pendingMessages: [QueuedMessage] = []

    // MARK: - Init

    /// Restores any previously persisted queue from UserDefaults.
    init() {
        if let data = UserDefaults.standard.data(forKey: Self.persistenceKey),
           let restored = try? JSONDecoder().decode([QueuedMessage].self, from: data) {
            pendingMessages = restored
            if !restored.isEmpty {
                Log.network.info("OfflineQueue: restored \(restored.count, privacy: .public) message(s) from disk")
            }
        }
    }

    // MARK: - Computed

    /// `true` when there are messages waiting to be sent.
    var hasPendingMessages: Bool { !pendingMessages.isEmpty }

    /// The number of messages currently queued.
    var pendingCount: Int { pendingMessages.count }

    // MARK: - Enqueue / Dequeue

    /// Adds a message to the offline queue and persists to disk.
    func enqueue(_ message: QueuedMessage) {
        pendingMessages.append(message)
        persist()
        Log.network.debug("OfflineQueue: enqueued \(message.id, privacy: .public) (\(self.pendingMessages.count, privacy: .public) total)")
    }

    /// Removes and returns the next pending message, or `nil` if the queue is empty.
    func dequeue() -> QueuedMessage? {
        guard !pendingMessages.isEmpty else { return nil }
        let message = pendingMessages.removeFirst()
        persist()
        return message
    }

    /// Returns all pending messages without removing them.
    func peek() -> [QueuedMessage] {
        pendingMessages
    }

    /// Removes a specific message from the queue (e.g. after successful send or permanent failure).
    func remove(id: String) {
        pendingMessages.removeAll { $0.id == id }
        persist()
        Log.network.debug("OfflineQueue: removed \(id, privacy: .public)")
    }

    /// Clears all pending messages and removes from disk.
    func clear() {
        pendingMessages.removeAll()
        persist()
        Log.network.debug("OfflineQueue: cleared")
    }

    // MARK: - Private

    private func persist() {
        if let data = try? JSONEncoder().encode(pendingMessages) {
            UserDefaults.standard.set(data, forKey: Self.persistenceKey)
        }
    }
}
