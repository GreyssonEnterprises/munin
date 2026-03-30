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
import AVFoundation
import Speech

/// Settings screen for voice input configuration.
///
/// Accessible from the main Settings tab. Controls:
/// - Enable/disable voice input
/// - Hands-free auto-send toggle
/// - Read responses aloud toggle
/// - Hands-free mode settings (wake word, timeout, screen)
/// - Speech recognition permission status
struct VoiceSettingsView: View {

    @AppStorage("voiceInputEnabled") private var voiceInputEnabled = true
    @AppStorage("voiceAutoSend") private var voiceAutoSend = false
    @AppStorage("voiceReadResponses") private var voiceReadResponses = false
    @AppStorage("handsFreeEnabled") private var handsFreeEnabled = true
    @AppStorage("wakeWordEnabled") private var wakeWordEnabled = false
    @AppStorage("handsFreeTimeout") private var handsFreeTimeout = 120
    @AppStorage("keepScreenOn") private var keepScreenOn = true

    @State private var speechPermissionStatus = SpeechPermissionStatus()

    var body: some View {
        List {
            voiceInputSection
            if voiceInputEnabled {
                behaviorSection
                handsFreeSection
            }
            permissionsSection
        }
        .navigationTitle("Voice Settings")
        .navigationBarTitleDisplayMode(.inline)
        .task { await checkPermissions() }
    }

    // MARK: - Sections

    private var voiceInputSection: some View {
        Section {
            Toggle(isOn: $voiceInputEnabled) {
                Label("Enable Voice Input", systemImage: "mic.fill")
            }
            .accessibilityLabel("Enable voice input")
            .accessibilityHint("Toggles the microphone button in the chat input bar")
        } header: {
            Text("Voice Input")
        } footer: {
            Text("Shows a microphone button in the chat bar for dictating messages.")
        }
    }

    private var behaviorSection: some View {
        Section {
            Toggle(isOn: $voiceAutoSend) {
                Label("Auto-Send After Silence", systemImage: "paperplane.fill")
            }
            .accessibilityLabel("Auto-send after silence")
            .accessibilityHint("Automatically sends your message when you stop speaking")

            Toggle(isOn: $voiceReadResponses) {
                Label("Read Responses Aloud", systemImage: "speaker.wave.2.fill")
            }
            .accessibilityLabel("Read responses aloud")
            .accessibilityHint("The assistant's responses will be spoken using text-to-speech")
        } header: {
            Text("Behavior")
        }
    }

    private var handsFreeSection: some View {
        Section {
            Toggle(isOn: $handsFreeEnabled) {
                Label("Hands-Free Mode", systemImage: "hand.raised.slash.fill")
            }
            .accessibilityLabel("Enable hands-free mode")
            .accessibilityHint("Allows continuous voice conversation without touching the screen")

            if handsFreeEnabled {
                Toggle(isOn: $wakeWordEnabled) {
                    Label("Wake Word (\"Hey Munin\")", systemImage: "ear.fill")
                }
                .accessibilityLabel("Enable wake word detection")
                .accessibilityHint("Say Hey Munin to start listening")

                Picker(selection: $handsFreeTimeout) {
                    Text("1 minute").tag(60)
                    Text("2 minutes").tag(120)
                    Text("5 minutes").tag(300)
                    Text("Never").tag(0)
                } label: {
                    Label("Silence Timeout", systemImage: "clock.fill")
                }
                .accessibilityLabel("Silence timeout")

                Toggle(isOn: $keepScreenOn) {
                    Label("Keep Screen On", systemImage: "sun.max.fill")
                }
                .accessibilityLabel("Keep screen on during hands-free mode")
            }
        } header: {
            Text("Hands-Free")
        } footer: {
            Text("Hands-free mode enables continuous conversation. The session ends after the silence timeout.")
        }
    }

    private var permissionsSection: some View {
        Section {
            HStack {
                Label("Microphone", systemImage: "mic")
                Spacer()
                permissionBadge(for: speechPermissionStatus.microphone)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Microphone permission: \(speechPermissionStatus.microphone.displayText)")

            HStack {
                Label("Speech Recognition", systemImage: "waveform")
                Spacer()
                permissionBadge(for: speechPermissionStatus.speech)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Speech recognition permission: \(speechPermissionStatus.speech.displayText)")

            if speechPermissionStatus.needsSettings {
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                } label: {
                    Label("Open Settings to Grant Access", systemImage: "gear")
                        .foregroundStyle(.tint)
                }
                .accessibilityLabel("Open Settings to grant voice permissions")
            }
        } header: {
            Text("Permissions")
        } footer: {
            Text("Voice input requires both Microphone and Speech Recognition permissions.")
        }
    }

    // MARK: - Helpers

    @ViewBuilder
    private func permissionBadge(for status: PermissionDisplayStatus) -> some View {
        Text(status.displayText)
            .font(.caption.weight(.medium))
            .foregroundStyle(status.color)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(status.color.opacity(0.12))
            .clipShape(Capsule())
    }

    private func checkPermissions() async {
        speechPermissionStatus = await SpeechPermissionStatus.current()
    }
}

// MARK: - Supporting Types

enum PermissionDisplayStatus: Sendable {
    case granted, denied, notDetermined, restricted

    var displayText: String {
        switch self {
        case .granted:       return "Granted"
        case .denied:        return "Denied"
        case .notDetermined: return "Not Set"
        case .restricted:    return "Restricted"
        }
    }

    var color: Color {
        switch self {
        case .granted:       return Color.green
        case .denied:        return Color.red
        case .notDetermined: return Color.orange
        case .restricted:    return Color.orange
        }
    }
}

struct SpeechPermissionStatus: Sendable {
    var microphone: PermissionDisplayStatus = .notDetermined
    var speech: PermissionDisplayStatus = .notDetermined

    var needsSettings: Bool {
        microphone == .denied || speech == .denied ||
        microphone == .restricted || speech == .restricted
    }

    static func current() async -> SpeechPermissionStatus {
        var status = SpeechPermissionStatus()

        // Microphone status
        switch AVAudioApplication.shared.recordPermission {
        case .granted:       status.microphone = .granted
        case .denied:        status.microphone = .denied
        case .undetermined:  status.microphone = .notDetermined
        @unknown default:    status.microphone = .notDetermined
        }

        // Speech recognition status
        switch SFSpeechRecognizer.authorizationStatus() {
        case .authorized:    status.speech = .granted
        case .denied:        status.speech = .denied
        case .restricted:    status.speech = .restricted
        case .notDetermined: status.speech = .notDetermined
        @unknown default:    status.speech = .notDetermined
        }

        return status
    }
}

// MARK: - Preview

#Preview {
    NavigationStack {
        VoiceSettingsView()
    }
}
