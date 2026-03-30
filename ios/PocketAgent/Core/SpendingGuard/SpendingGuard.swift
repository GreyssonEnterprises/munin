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
import Security
import os

// MARK: - SpendLimit

/// A per-period spending cap stored securely in the Keychain.
struct SpendLimit: Codable, Sendable {
    var daily: Double?
    var weekly: Double?
    var monthly: Double?

    private static let keychainKey = "com.pocketagent.spendLimits"

    /// Legacy alias used by tests to clear persisted limits.
    static let defaultsKey = keychainKey

    static func load() -> SpendLimit {
        guard let json = try? Secrets.load(key: keychainKey),
              let data = json.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(SpendLimit.self, from: data)
        else { return SpendLimit() }
        return decoded
    }

    func save() {
        guard let data = try? JSONEncoder().encode(self),
              let json = String(data: data, encoding: .utf8) else { return }
        try? Secrets.save(key: SpendLimit.keychainKey, value: json)
    }
}

// MARK: - SpendDecision

/// The result of a `SpendingGuard.canSpend()` check.
enum SpendDecision: Sendable {
    case allowed
    case blocked(reason: String)

    var isAllowed: Bool {
        if case .allowed = self { return true }
        return false
    }
}

// MARK: - SpendingGuard

/// Tracks cumulative API spending and enforces configurable daily/weekly/monthly limits.
///
/// Integration points:
/// - `AgentLoop.sendMessage(...)` calls `canSpend()` before making an LLM call.
/// - After a successful streaming turn, `recordUsage(...)` is called with actual token counts.
actor SpendingGuard {

    // MARK: - Dependencies

    private let usageStore: UsageStore

    // MARK: - State

    private var limits: SpendLimit

    // MARK: - Init

    init(usageStore: UsageStore) {
        self.usageStore = usageStore
        self.limits = SpendLimit.load()
    }

    // MARK: - Limit Management

    /// Returns the current spending limits.
    var currentLimits: SpendLimit { limits }

    /// Updates the spending limits and persists them to `UserDefaults`.
    func setLimits(_ newLimits: SpendLimit) {
        limits = newLimits
        newLimits.save()
    }

    // MARK: - Spend Check

    /// Checks whether the next request is within all active limits.
    ///
    /// - Returns: `.allowed` if all limits are satisfied (or no limits are set),
    ///   `.blocked(reason:)` with a human-readable message otherwise.
    func canSpend() async -> SpendDecision {
        do {
            let now = Date()
            let calendar = Calendar.current

            // Build ranges for all active limits, then fetch costs in a single DB read.
            var ranges: [(from: Date, to: Date)] = []
            var checks: [(label: String, cap: Double)] = []

            if let daily = limits.daily {
                ranges.append((from: calendar.startOfDay(for: now), to: now))
                checks.append((label: "Daily", cap: daily))
            }

            if let weekly = limits.weekly {
                let weekStart = calendar.date(
                    from: calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: now)
                ) ?? now.addingTimeInterval(-7 * 86400)
                ranges.append((from: weekStart, to: now))
                checks.append((label: "Weekly", cap: weekly))
            }

            if let monthly = limits.monthly {
                var comps = calendar.dateComponents([.year, .month], from: now)
                comps.day = 1
                let monthStart = calendar.date(from: comps) ?? now.addingTimeInterval(-30 * 86400)
                ranges.append((from: monthStart, to: now))
                checks.append((label: "Monthly", cap: monthly))
            }

            guard !ranges.isEmpty else { return .allowed }

            let costs = try await usageStore.sumCosts(ranges: ranges)

            for (index, check) in checks.enumerated() {
                let spent = costs[index]
                if spent >= check.cap {
                    let formatted = String(format: "$%.4f", spent)
                    let cap = String(format: "$%.2f", check.cap)
                    return .blocked(reason: "\(check.label) limit \(cap) reached (spent \(formatted)).")
                }
            }

            return .allowed

        } catch {
            Log.agent.error("SpendingGuard.canSpend failed: \(error) — allowing request")
            return .allowed
        }
    }

    // MARK: - Usage Recording

    /// Persists a usage record for a completed LLM call.
    ///
    /// - Parameters:
    ///   - conversationId: The conversation the call belonged to.
    ///   - modelId: The model that was used.
    ///   - tokensIn: Number of prompt tokens consumed.
    ///   - tokensOut: Number of completion tokens generated.
    func recordUsage(
        conversationId: String,
        modelId: String,
        tokensIn: Int,
        tokensOut: Int
    ) async {
        let cost = ModelPricing.estimateCost(
            modelId: modelId,
            tokensIn: tokensIn,
            tokensOut: tokensOut
        )
        let record = UsageRecord(
            conversationId: conversationId,
            modelId: modelId,
            tokensIn: tokensIn,
            tokensOut: tokensOut,
            estimatedCost: cost
        )
        do {
            try await usageStore.insert(record)
            Log.agent.debug("SpendingGuard: recorded $\(String(format: "%.6f", cost)) for \(modelId, privacy: .public)")
        } catch {
            Log.agent.error("SpendingGuard.recordUsage failed: \(error)")
        }
    }

    // MARK: - Spend Summaries

    /// Total cost spent today.
    func dailySpend() async -> Double {
        let now = Date()
        let start = Calendar.current.startOfDay(for: now)
        return (try? await usageStore.sumCost(from: start, to: now)) ?? 0
    }

    /// Total cost spent this calendar week.
    func weeklySpend() async -> Double {
        let now = Date()
        let calendar = Calendar.current
        let start = calendar.date(
            from: calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: now)
        ) ?? now.addingTimeInterval(-7 * 86400)
        return (try? await usageStore.sumCost(from: start, to: now)) ?? 0
    }

    /// Total cost spent this calendar month.
    func monthlySpend() async -> Double {
        let now = Date()
        let calendar = Calendar.current
        var comps = calendar.dateComponents([.year, .month], from: now)
        comps.day = 1
        let start = calendar.date(from: comps) ?? now.addingTimeInterval(-30 * 86400)
        return (try? await usageStore.sumCost(from: start, to: now)) ?? 0
    }

    /// Total cost for a specific conversation.
    func conversationSpend(conversationId: String) async -> Double {
        (try? await usageStore.sumCostForConversation(conversationId)) ?? 0
    }
}
