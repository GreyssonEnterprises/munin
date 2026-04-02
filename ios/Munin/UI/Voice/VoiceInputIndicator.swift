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

/// Animated microphone indicator shown while voice recording is active.
///
/// Displays the current partial transcription with a pulsing mic icon.
/// Tapping the indicator stops recording and commits the transcription.
struct VoiceInputIndicator: View {

    let state: VoiceSessionState
    let onStop: () -> Void

    @State private var isPulsing = false

    var body: some View {
        switch state {
        case .idle:
            EmptyView()

        case .requestingPermission:
            requestingView

        case .recording(let partial):
            recordingView(partial: partial)

        case .error(let message):
            errorView(message: message)
        }
    }

    // MARK: - Subviews

    private var requestingView: some View {
        HStack(spacing: 10) {
            ProgressView()
                .tint(.secondary)
            Text("Requesting permission…")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.regularMaterial)
        .clipShape(Capsule())
        .accessibilityLabel("Requesting speech recognition permission")
    }

    private func recordingView(partial: String) -> some View {
        HStack(spacing: 10) {
            // Pulsing mic icon
            Image(systemName: "mic.fill")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.red)
                .scaleEffect(isPulsing ? 1.2 : 1.0)
                .animation(
                    .easeInOut(duration: 0.6).repeatForever(autoreverses: true),
                    value: isPulsing
                )
                .onAppear { isPulsing = true }
                .onDisappear { isPulsing = false }
                .accessibilityHidden(true)

            // Transcription or placeholder
            if partial.isEmpty {
                Text("Listening…")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .italic()
            } else {
                Text(partial)
                    .font(.subheadline)
                    .foregroundStyle(.primary)
                    .lineLimit(2)
            }

            Spacer(minLength: 0)

            // Stop button
            Button(action: onStop) {
                Image(systemName: "stop.circle.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(.red)
            }
            .accessibilityLabel("Stop recording")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(partial.isEmpty ? "Listening for speech" : "Transcribing: \(partial)")
        .accessibilityAddTraits(.updatesFrequently)
        .accessibilityHint("Tap stop to finish recording")
    }

    private func errorView(message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "mic.slash.fill")
                .font(.system(size: 15))
                .foregroundStyle(.red)
                .accessibilityHidden(true)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.red)
                .lineLimit(2)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Color(.systemRed).opacity(0.1))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityLabel("Voice error: \(message)")
    }
}

// MARK: - Preview

#Preview {
    VStack(spacing: 12) {
        VoiceInputIndicator(state: .requestingPermission, onStop: {})
        VoiceInputIndicator(state: .recording(partialText: ""), onStop: {})
        VoiceInputIndicator(state: .recording(partialText: "Hello, how can you help me?"), onStop: {})
        VoiceInputIndicator(state: .error("Microphone access denied."), onStop: {})
    }
    .padding()
}
