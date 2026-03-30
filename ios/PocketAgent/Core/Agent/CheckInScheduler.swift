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

// MARK: - CheckInScheduler

/// Determines whether a personality check-in should happen at the start of a
/// new conversation.
///
/// Schedule:
/// - Session 5: first check-in
/// - Every 20 sessions thereafter
/// - After 3+ new unconfirmed personality traits since last check-in
struct CheckInScheduler: Sendable {

    private let profileStore: PersonalityProfileStore
    private let memoryStore: MemoryStore

    /// First check-in fires at this session number.
    private let firstCheckInAt = 5
    /// Periodic check-in interval after the first.
    private let periodicInterval = 20
    /// Trigger early check-in after this many new traits.
    private let newTraitThreshold = 3

    init(profileStore: PersonalityProfileStore, memoryStore: MemoryStore) {
        self.profileStore = profileStore
        self.memoryStore = memoryStore
    }

    // MARK: - Public API

    /// Returns `true` when a check-in should be presented at conversation start.
    func shouldCheckIn() async -> Bool {
        guard let profile = try? await profileStore.fetch() else {
            return false
        }

        let sessionCount = profile.sessionCount

        // First check-in at session 5.
        if sessionCount == firstCheckInAt && profile.lastCheckIn == nil {
            return true
        }

        // Periodic check-in every 20 sessions.
        if sessionCount > firstCheckInAt && sessionCount % periodicInterval == 0 {
            return true
        }

        // Early check-in if enough new unconfirmed traits.
        if await hasEnoughNewTraits(since: profile.lastCheckIn) {
            return true
        }

        return false
    }

    /// Builds a check-in message based on recent personality observations.
    func buildCheckInMessage() async -> String? {
        guard let profile = try? await profileStore.fetch() else { return nil }

        let recentTraits: [Memory]
        do {
            let allTraits = try await memoryStore.fetchByType(.personality)
            recentTraits = allTraits.filter { !$0.isVault }.prefix(5).map { $0 }
        } catch {
            return nil
        }

        guard !recentTraits.isEmpty else { return nil }

        let userName = profile.userName ?? "there"
        var lines = ["Hey \(userName)! Quick check-in — I've picked up a few things about how you like to work:\n"]

        for trait in recentTraits {
            lines.append("• \(trait.content)")
        }

        lines.append("\nAny of that sound right? Feel free to say \"yeah, all good\" or correct anything.")

        return lines.joined(separator: "\n")
    }

    /// Marks that a check-in just happened.
    func recordCheckIn() async {
        guard let profile = try? await profileStore.fetch() else { return }
        try? await profileStore.recordCheckIn(profile.id)
    }

    // MARK: - Private

    private func hasEnoughNewTraits(since lastCheckIn: Int64?) async -> Bool {
        do {
            let allTraits = try await memoryStore.fetchByType(.personality)
            let unconfirmedTraits: [Memory]
            if let lastCheckIn = lastCheckIn {
                unconfirmedTraits = allTraits.filter { !$0.isVault && $0.createdAt > lastCheckIn }
            } else {
                unconfirmedTraits = allTraits.filter { !$0.isVault }
            }
            return unconfirmedTraits.count >= newTraitThreshold
        } catch {
            return false
        }
    }
}
