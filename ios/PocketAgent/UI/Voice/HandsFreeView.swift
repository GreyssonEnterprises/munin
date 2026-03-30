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

/// Full-screen hands-free voice interaction mode.
///
/// Allows users to interact with the agent entirely by voice —
/// speak a prompt, the agent responds, and the response is read aloud.
/// Useful for driving, cooking, or accessibility use cases.
struct HandsFreeView: View {

    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    let voiceManager: VoiceSessionManager
    let onTranscriptionCommitted: (String) -> Void

    @State private var isShowingPermissionAlert = false
    @State private var permissionAlertMessage = ""

    var body: some View {
        ZStack {
            // Background
            Color(.systemBackground)
                .ignoresSafeArea()

            VStack(spacing: 32) {
                Spacer()

                // Status icon
                statusIcon

                // Status text
                statusLabel

                // Transcription display
                if !voiceManager.lastTranscription.isEmpty {
                    transcriptionCard
                }

                Spacer()

                // Primary action button
                primaryButton

                // Dismiss button
                Button("Done") { dismiss() }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.bottom, 8)
            }
            .padding(.horizontal, 24)
        }
        .navigationBarHidden(true)
        .alert("Permission Required", isPresented: $isShowingPermissionAlert) {
            Button("Cancel", role: .cancel) { dismiss() }
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
        } message: {
            Text(permissionAlertMessage)
        }
        .onChange(of: voiceManager.sessionState) { _, newState in
            handleStateChange(newState)
        }
    }

    // MARK: - Subviews

    @ViewBuilder
    private var statusIcon: some View {
        ZStack {
            Circle()
                .fill(iconBackgroundColor)
                .frame(width: 120, height: 120)

            Image(systemName: iconName)
                .font(.system(size: 44, weight: .medium))
                .foregroundStyle(iconForegroundColor)
        }
        .animation(.spring(duration: 0.3), value: voiceManager.sessionState)
        .accessibilityHidden(true)
    }

    private var statusLabel: some View {
        VStack(spacing: 6) {
            Text(statusTitle)
                .font(.title2.weight(.semibold))
                .multilineTextAlignment(.center)

            Text(statusSubtitle)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .accessibilityElement(children: .combine)
    }

    private var transcriptionCard: some View {
        Text(voiceManager.lastTranscription)
            .font(.body)
            .foregroundStyle(.primary)
            .multilineTextAlignment(.center)
            .padding()
            .frame(maxWidth: .infinity)
            .background(Color(.secondarySystemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .accessibilityLabel("Transcribed: \(voiceManager.lastTranscription)")
    }

    @ViewBuilder
    private var primaryButton: some View {
        switch voiceManager.sessionState {
        case .idle:
            Button(action: startVoice) {
                Label("Start Speaking", systemImage: "mic.fill")
                    .font(.headline)
                    .padding(.horizontal, 32)
                    .padding(.vertical, 16)
                    .background(Color.accentColor)
                    .foregroundStyle(.white)
                    .clipShape(Capsule())
            }
            .accessibilityLabel("Start voice input")

        case .requestingPermission:
            ProgressView("Requesting permission…")
                .tint(.accentColor)

        case .recording:
            Button(action: stopVoice) {
                Label("Stop", systemImage: "stop.fill")
                    .font(.headline)
                    .padding(.horizontal, 32)
                    .padding(.vertical, 16)
                    .background(Color.red)
                    .foregroundStyle(.white)
                    .clipShape(Capsule())
            }
            .accessibilityLabel("Stop recording")

        case .error(let message):
            VStack(spacing: 12) {
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)

                Button("Try Again") {
                    voiceManager.dismissError()
                }
                .buttonStyle(.bordered)
            }
        }
    }

    // MARK: - Styling Helpers

    private var iconName: String {
        switch voiceManager.sessionState {
        case .idle:              return "mic.circle"
        case .requestingPermission: return "lock.circle"
        case .recording:         return "mic.fill"
        case .error:             return "mic.slash"
        }
    }

    private var iconBackgroundColor: Color {
        switch voiceManager.sessionState {
        case .idle:              return Color(.secondarySystemBackground)
        case .requestingPermission: return Color(.secondarySystemBackground)
        case .recording:         return Color.red.opacity(0.15)
        case .error:             return Color.red.opacity(0.1)
        }
    }

    private var iconForegroundColor: Color {
        switch voiceManager.sessionState {
        case .idle:              return .accentColor
        case .requestingPermission: return .secondary
        case .recording:         return .red
        case .error:             return .red
        }
    }

    private var statusTitle: String {
        switch voiceManager.sessionState {
        case .idle:              return "Hands-Free Mode"
        case .requestingPermission: return "Requesting Access"
        case .recording(let text): return text.isEmpty ? "Listening…" : "I heard you"
        case .error:             return "Something went wrong"
        }
    }

    private var statusSubtitle: String {
        switch voiceManager.sessionState {
        case .idle:              return "Tap the button below to start speaking"
        case .requestingPermission: return "Checking microphone and speech recognition"
        case .recording(let text): return text.isEmpty ? "Speak your message" : "Tap Stop when finished"
        case .error:             return "Check permissions and try again"
        }
    }

    // MARK: - Actions

    private func startVoice() {
        Task { await voiceManager.startRecording() }
    }

    private func stopVoice() {
        let text = voiceManager.stopRecording()
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        onTranscriptionCommitted(text)
        dismiss()
    }

    private func handleStateChange(_ state: VoiceSessionState) {
        if case .error(let message) = state {
            if message.lowercased().contains("permission") || message.lowercased().contains("denied") {
                permissionAlertMessage = message
                isShowingPermissionAlert = true
            }
        }
    }
}
