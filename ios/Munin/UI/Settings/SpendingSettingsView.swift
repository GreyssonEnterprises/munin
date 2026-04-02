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

import SwiftUI

// MARK: - SpendingSettingsView

/// Settings screen for configuring daily/weekly/monthly API spend limits
/// and reviewing recent usage history.
struct SpendingSettingsView: View {

    @Environment(AppState.self) private var appState

    // MARK: - Local State

    @State private var dailyLimit: String = ""
    @State private var weeklyLimit: String = ""
    @State private var monthlyLimit: String = ""

    @State private var dailySpend: Double = 0
    @State private var weeklySpend: Double = 0
    @State private var monthlySpend: Double = 0

    @State private var recentRecords: [UsageRecord] = []
    @State private var isLoading = false
    @State private var saveMessage: String? = nil

    var body: some View {
        List {
            limitsSection
            currentUsageSection
            recentUsageSection
        }
        .navigationTitle("Spending Guard")
        .navigationBarTitleDisplayMode(.inline)
        .task { await loadData() }
    }

    // MARK: - Sections

    private var limitsSection: some View {
        Section {
            LabeledContent("Daily Limit (USD)") {
                TextField("No limit", text: $dailyLimit)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .accessibilityLabel("Daily spending limit in US dollars")
            }
            LabeledContent("Weekly Limit (USD)") {
                TextField("No limit", text: $weeklyLimit)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .accessibilityLabel("Weekly spending limit in US dollars")
            }
            LabeledContent("Monthly Limit (USD)") {
                TextField("No limit", text: $monthlyLimit)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .accessibilityLabel("Monthly spending limit in US dollars")
            }

            Button("Save Limits", action: saveLimits)
                .accessibilityLabel("Save spending limits")

            if let msg = saveMessage {
                Text(msg)
                    .font(.caption)
                    .foregroundStyle(.green)
            }
        } header: {
            Text("Limits")
        } footer: {
            Text("Set to 0 or leave blank to disable a limit. Requests over the limit will be blocked.")
        }
    }

    private var currentUsageSection: some View {
        Section("Current Usage") {
            UsageRow(label: "Today", amount: dailySpend, limit: parsedDouble(dailyLimit))
            UsageRow(label: "This Week", amount: weeklySpend, limit: parsedDouble(weeklyLimit))
            UsageRow(label: "This Month", amount: monthlySpend, limit: parsedDouble(monthlyLimit))
        }
    }

    private var recentUsageSection: some View {
        Section("Recent Calls") {
            if isLoading {
                ProgressView("Loading…")
            } else if recentRecords.isEmpty {
                Text("No usage recorded yet.")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(recentRecords.prefix(20), id: \.id) { record in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(record.modelId)
                            .font(.caption)
                            .fontWeight(.medium)
                        HStack {
                            Text("\(record.tokensIn) in + \(record.tokensOut) out")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(String(format: "$%.6f", record.estimatedCost))
                                .font(.caption)
                                .monospacedDigit()
                        }
                    }
                }
            }
        }
    }

    // MARK: - Data Loading

    private func loadData() async {
        guard let store = appState.usageStore,
              let guard_ = appState.spendingGuard else { return }
        isLoading = true
        defer { isLoading = false }

        async let daily = guard_.dailySpend()
        async let weekly = guard_.weeklySpend()
        async let monthly = guard_.monthlySpend()
        async let records = store.fetchAll()

        dailySpend = await daily
        weeklySpend = await weekly
        monthlySpend = await monthly
        recentRecords = (try? await records) ?? []

        // Populate limit fields from current limits
        let limits = await guard_.currentLimits
        if let d = limits.daily   { dailyLimit   = String(format: "%.2f", d) }
        if let w = limits.weekly  { weeklyLimit  = String(format: "%.2f", w) }
        if let m = limits.monthly { monthlyLimit = String(format: "%.2f", m) }
    }

    private func saveLimits() {
        guard let guard_ = appState.spendingGuard else { return }
        let limits = SpendLimit(
            daily:   parsedDouble(dailyLimit),
            weekly:  parsedDouble(weeklyLimit),
            monthly: parsedDouble(monthlyLimit)
        )
        Task {
            await guard_.setLimits(limits)
            saveMessage = "Limits saved."
            try? await Task.sleep(for: .seconds(2))
            saveMessage = nil
        }
    }

    private func parsedDouble(_ text: String) -> Double? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let v = Double(trimmed), v > 0 else { return nil }
        return v
    }
}

// MARK: - UsageRow

private struct UsageRow: View {
    let label: String
    let amount: Double
    let limit: Double?

    private var isOverLimit: Bool {
        guard let limit else { return false }
        return amount >= limit
    }

    var body: some View {
        HStack {
            Text(label)
            Spacer()
            if let limit {
                VStack(alignment: .trailing, spacing: 1) {
                    Text(String(format: "$%.4f / $%.2f", amount, limit))
                        .font(.callout)
                        .monospacedDigit()
                        .foregroundStyle(isOverLimit ? .red : .primary)
                    ProgressView(value: min(amount / limit, 1.0))
                        .frame(width: 80)
                        .tint(isOverLimit ? .red : .accentColor)
                        .accessibilityLabel("\(label) usage progress")
                }
            } else {
                Text(String(format: "$%.4f", amount))
                    .font(.callout)
                    .monospacedDigit()
            }
        }
    }
}
