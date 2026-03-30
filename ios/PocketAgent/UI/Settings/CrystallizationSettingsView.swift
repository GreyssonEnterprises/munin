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
import os

/// Settings screen for semantic crystallization — enable/disable toggle,
/// manual "Crystallize Now" button, and pending memory counter.
struct CrystallizationSettingsView: View {

    @Environment(AppState.self) private var appState

    @State private var config = CrystallizationConfig.load()
    @State private var isCrystallizing = false
    @State private var resultMessage: String?

    var body: some View {
        List {
            enableSection
            statusSection
            manualSection
            thresholdSection
        }
        .navigationTitle("Crystallization")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: - Sections

    private var enableSection: some View {
        Section {
            Toggle("Enable Crystallization", isOn: $config.isEnabled)
                .onChange(of: config.isEnabled) { _, newValue in
                    config.save()
                    if newValue {
                        Task { await appState.enableCrystallization() }
                    } else {
                        Task { await appState.disableCrystallization() }
                    }
                }
                .accessibilityLabel("Enable semantic crystallization")
        } footer: {
            Text("When enabled, Munin synthesizes your accumulated memories into coherent topic documents. Uses additional LLM API calls.")
                .font(.caption)
        }
    }

    private var statusSection: some View {
        Section("Status") {
            LabeledContent(
                "Pending Memories",
                value: "\(UserDefaults.standard.integer(forKey: "crystallization_pending_memory_count"))"
            )

            LabeledContent(
                "Auto-Crystallize Threshold",
                value: "\(config.autoThreshold)"
            )
        }
    }

    private var manualSection: some View {
        Section {
            Button {
                Task { await crystallizeNow() }
            } label: {
                HStack {
                    Label("Crystallize Now", systemImage: "sparkles")
                    Spacer()
                    if isCrystallizing {
                        ProgressView()
                            .controlSize(.small)
                    }
                }
            }
            .disabled(!config.isEnabled || isCrystallizing)
            .accessibilityLabel("Crystallize now")
            .accessibilityHint("Manually trigger crystallization of accumulated memories")

            if let message = resultMessage {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("Manual")
        } footer: {
            Text("Trigger an immediate crystallization pass over all memories.")
                .font(.caption)
        }
    }

    private var thresholdSection: some View {
        Section("Advanced") {
            Stepper(
                "Auto Threshold: \(config.autoThreshold)",
                value: $config.autoThreshold,
                in: 5...100,
                step: 5
            )
            .onChange(of: config.autoThreshold) { _, _ in
                config.save()
            }

            Stepper(
                "Min Cluster Size: \(config.minClusterSize)",
                value: $config.minClusterSize,
                in: 2...10
            )
            .onChange(of: config.minClusterSize) { _, _ in
                config.save()
            }
        }
    }

    // MARK: - Actions

    private func crystallizeNow() async {
        guard let service = appState.crystallizationService else {
            resultMessage = "Crystallization is not configured. Enable it first."
            return
        }

        isCrystallizing = true
        resultMessage = nil
        defer { isCrystallizing = false }

        do {
            let result = try await service.crystallize()
            resultMessage = "Created \(result.topicsCreated), updated \(result.topicsUpdated) topics (\(result.memoriesProcessed) memories processed)"
        } catch {
            Log.ui.error("CrystallizationSettingsView.crystallizeNow: \(error)")
            resultMessage = "Crystallization failed: \(error.localizedDescription)"
        }
    }
}
