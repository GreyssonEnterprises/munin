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

/// Manages LLM provider setup, network monitoring, and offline queue replay.
///
/// Centralises provider loading from the database, network connectivity observation,
/// and offline message queue replay so ``AppState`` stays focused on published state.
@MainActor
final class NetworkCoordinator {

    // MARK: - Dependencies

    private let providerStore: ProviderStore
    private let networkMonitor: NetworkMonitor?
    private let offlineQueue: OfflineQueue?

    // MARK: - Init

    init(
        providerStore: ProviderStore,
        networkMonitor: NetworkMonitor? = nil,
        offlineQueue: OfflineQueue? = nil
    ) {
        self.providerStore = providerStore
        self.networkMonitor = networkMonitor
        self.offlineQueue = offlineQueue
    }

    // MARK: - Provider Loading

    /// Loads the first available provider from the database.
    ///
    /// - Returns: The configured ``Provider``, or `nil` when none is saved.
    /// - Throws: Database errors from ``ProviderStore``.
    func loadProvider() async throws -> Provider? {
        let providers = try await providerStore.fetchAll()
        return providers.first
    }

    // MARK: - Network Monitoring

    /// Starts the network monitor and streams connectivity changes to the caller.
    ///
    /// Uses `NetworkMonitor.connectivityStream()` for event-driven updates
    /// instead of timer-based polling. Called once at app launch.
    ///
    /// - Parameter onConnectivityChange: Called on the main actor with `true` when
    ///   the device gains connectivity and `false` when it loses it.
    func startNetworkMonitor(onConnectivityChange: @escaping @MainActor (Bool) -> Void) {
        guard let monitor = networkMonitor else { return }
        Task { [weak self] in
            await monitor.start()
            for await connected in monitor.connectivityStream() {
                guard self != nil else { break }
                await MainActor.run {
                    onConnectivityChange(connected)
                }
            }
        }
    }

    // MARK: - Offline Queue Replay

    /// Attempts to send all queued messages now that connectivity has been restored.
    ///
    /// Should be called when `isOffline` transitions from `true` to `false`.
    ///
    /// - Parameters:
    ///   - conversationId: The conversation to replay messages into.
    ///   - agentLoop: The active agent loop to send messages through.
    ///   - config: LLM request configuration for replayed messages.
    func replayOfflineQueue(
        conversationId: String,
        agentLoop: AgentLoop,
        config: LLMRequestConfig
    ) {
        guard let queue = offlineQueue else { return }
        Task { @MainActor in
            while let message = await queue.dequeue() {
                let stream = await agentLoop.sendMessage(
                    message.text,
                    conversationId: conversationId,
                    config: config
                )
                do {
                    for try await chunk in stream {
                        if case .error(let e) = chunk { throw e }
                    }
                } catch {
                    // Re-enqueue on failure so it isn't lost.
                    await queue.enqueue(message)
                    break
                }
            }
        }
    }
}
