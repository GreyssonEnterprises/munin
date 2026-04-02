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
import Network
import os

// MARK: - NetworkMonitor

/// Monitors network connectivity using NWPathMonitor and publishes the current state.
///
/// Wired into `AppState` as an optional property. The full implementation is
/// provided in Phase 5 Task #3 (Error Recovery & Offline Support).
actor NetworkMonitor {

    // MARK: - Connectivity State

    /// `true` when the device has a usable network path.
    private(set) var isConnected: Bool = true

    /// The current NWPath.Status.
    private(set) var pathStatus: NWPath.Status = .satisfied

    // MARK: - Private

    private let monitor: NWPathMonitor
    private let queue = DispatchQueue(label: "app.heymunin.NetworkMonitor", qos: .utility)

    // MARK: - Init

    init() {
        monitor = NWPathMonitor()
    }

    // MARK: - Lifecycle

    /// Starts monitoring network path changes.
    func start() {
        monitor.pathUpdateHandler = { [weak self] path in
            guard let self else { return }
            Task {
                await self.update(path: path)
            }
        }
        monitor.start(queue: queue)
        Log.network.debug("NetworkMonitor started")
    }

    /// Stops network monitoring.
    func stop() {
        monitor.cancel()
        Log.network.debug("NetworkMonitor stopped")
    }

    // MARK: - AsyncStream

    /// Returns an `AsyncStream<Bool>` that emits `true` when connected and `false` when not.
    /// Replaces timer-based polling with event-driven connectivity updates.
    nonisolated func connectivityStream() -> AsyncStream<Bool> {
        AsyncStream { continuation in
            let streamMonitor = NWPathMonitor()
            let streamQueue = DispatchQueue(label: "app.heymunin.NetworkMonitor.stream", qos: .utility)
            streamMonitor.pathUpdateHandler = { path in
                continuation.yield(path.status == .satisfied)
            }
            continuation.onTermination = { _ in
                streamMonitor.cancel()
            }
            streamMonitor.start(queue: streamQueue)
        }
    }

    // MARK: - Internal

    private func update(path: NWPath) {
        pathStatus  = path.status
        isConnected = path.status == .satisfied
        Log.network.debug("Network path changed: \(String(describing: path.status), privacy: .public)")
    }
}
