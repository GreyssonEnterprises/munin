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

// MARK: - DataTransmissionConsentStore

/// Simple UserDefaults-backed store for per-tool data transmission consent.
///
/// Consent is tracked per tool name so users can consent selectively to, for
/// example, location without consenting to contacts.
enum DataTransmissionConsentStore {

    private static let keyPrefix = "dataTransmissionConsent."

    /// Returns `true` if the user has previously consented to transmitting
    /// data from the named tool to the AI provider.
    static func hasConsented(for toolName: String) -> Bool {
        UserDefaults.standard.bool(forKey: keyPrefix + toolName)
    }

    /// Persists the user's consent for the named tool.
    static func setConsented(for toolName: String) {
        UserDefaults.standard.set(true, forKey: keyPrefix + toolName)
    }

    /// Revokes all previously stored consents.
    ///
    /// Call this from the "Delete All Data" flow so the user must re-consent
    /// after a privacy wipe.
    static func revokeAll() {
        let defaults = UserDefaults.standard
        defaults.dictionaryRepresentation().keys
            .filter { $0.hasPrefix(keyPrefix) }
            .forEach { defaults.removeObject(forKey: $0) }
    }
}

// MARK: - DataTransmissionConsentView

/// A consent sheet that informs users their personal data will be sent to an
/// AI provider when they use a phone-native tool.
///
/// This view must be shown **before** the iOS system permission dialog to satisfy
/// both GDPR transparency requirements and Google Play's data safety requirements.
///
/// ## Integration
/// Present this sheet from `AppState` when `ToolRegistry.consentChecker` detects
/// that a data-consent tool is being invoked for the first time.
///
/// ```swift
/// // In AgentCoordinator.buildAgentLoop(for:using:):
/// registry.consentChecker = { [weak self] toolName in
///     guard let self else { return false }
///     if DataTransmissionConsentStore.hasConsented(for: toolName) { return true }
///     let granted = await self.requestDataTransmissionConsent(for: toolName)
///     if granted { DataTransmissionConsentStore.setConsented(for: toolName) }
///     return granted
/// }
/// ```
struct DataTransmissionConsentView: View {

    let toolName: String
    let providerName: String
    let onConsent: () -> Void
    let onDecline: () -> Void

    var body: some View {
        VStack(spacing: 20) {
            // Icon
            Image(systemName: icon)
                .font(.system(size: 44))
                .foregroundStyle(.blue)
                .accessibilityHidden(true)

            // Title
            Text("Before You Continue")
                .font(.title2)
                .fontWeight(.semibold)
                .accessibilityAddTraits(.isHeader)

            // Explanation
            VStack(spacing: 12) {
                Text("The **\(toolDisplayName)** tool will access information from your device.")
                    .multilineTextAlignment(.center)
                    .font(.body)

                Text("This information will be sent to **\(providerName)** to process your request.")
                    .multilineTextAlignment(.center)
                    .font(.body)

                Text("Munin does not store or transmit your data for any other purpose.")
                    .multilineTextAlignment(.center)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Divider()

            // What is shared
            VStack(alignment: .leading, spacing: 8) {
                Label("What will be shared", systemImage: "info.circle")
                    .font(.subheadline)
                    .fontWeight(.medium)

                Text(dataDescription)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(Color(.secondarySystemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

            // Buttons
            VStack(spacing: 10) {
                Button {
                    onConsent()
                } label: {
                    Text("I Understand, Continue")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .accessibilityHint("Grants consent for \(toolDisplayName) data to be sent to \(providerName)")

                Button(role: .cancel) {
                    onDecline()
                } label: {
                    Text("Cancel")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .accessibilityHint("Cancels the operation without sharing any data")
            }

            Text("You can review privacy settings in Settings > Privacy.")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(24)
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .shadow(radius: 16)
        .padding(.horizontal, 24)
    }

    // MARK: - Computed Properties

    private var toolDisplayName: String {
        switch toolName {
        case "location":    return "Location"
        case "contacts":    return "Contacts"
        case "reminders":   return "Reminders"
        case "calendar":    return "Calendar"
        case "camera_tool": return "Camera"
        default:            return toolName.capitalized
        }
    }

    private var icon: String {
        switch toolName {
        case "location":    return "location.fill"
        case "contacts":    return "person.crop.circle"
        case "reminders":   return "checklist"
        case "calendar":    return "calendar"
        case "camera_tool": return "camera.fill"
        default:            return "square.and.arrow.up"
        }
    }

    private var dataDescription: String {
        switch toolName {
        case "location":
            return "Your current GPS coordinates and address will be included in the request."
        case "contacts":
            return "Names and contact information you ask about will be included in the request."
        case "reminders":
            return "Your reminder titles and due dates will be included in the request."
        case "calendar":
            return "Your calendar event titles, dates, and attendees will be included in the request."
        case "camera_tool":
            return "Photos you take or select will be sent as part of the request."
        default:
            return "Information retrieved by this tool will be included in the AI request."
        }
    }
}

// MARK: - Preview

#Preview {
    ZStack {
        Color.gray.opacity(0.4).ignoresSafeArea()
        DataTransmissionConsentView(
            toolName: "location",
            providerName: "OpenAI",
            onConsent: {},
            onDecline: {}
        )
    }
}
