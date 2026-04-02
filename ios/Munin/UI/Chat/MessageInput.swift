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

/// Text input bar at the bottom of the chat interface.
///
/// Features a multi-line text field that expands up to four lines,
/// a send button that activates when text is non-empty, and a microphone
/// button that starts voice dictation via `VoiceSessionManager`.
///
/// The `onSend` closure is called when the user taps Send or submits the field.
/// The caller is responsible for clearing `text` after processing the send.
struct MessageInput: View {

    /// The current input text, bound to the parent view's state.
    @Binding var text: String

    /// When true, disables sending (e.g., while the agent is streaming a response).
    var isStreaming: Bool = false

    /// Optional voice session manager. When provided, the mic button is enabled.
    var voiceManager: VoiceSessionManager? = nil

    /// Called when the user taps the send button or submits via keyboard.
    let onSend: () -> Void

    // Controls whether the send button is showing a tap animation
    @State private var isSendPressed: Bool = false
    @State private var isShowingHandsFree: Bool = false

    private var canSend: Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isStreaming
    }

    var body: some View {
        VStack(spacing: 0) {
            // Voice indicator shown above the input bar while recording
            if let vm = voiceManager, vm.sessionState != .idle {
                VoiceInputIndicator(state: vm.sessionState) {
                    let transcribed = vm.stopRecording()
                    if !transcribed.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        text = transcribed
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 8)
                .transition(.move(edge: .top).combined(with: .opacity))
            }

            HStack(alignment: .bottom, spacing: 10) {
                inputField
                sendButton
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .background(Color(.systemBackground))
        .animation(.spring(duration: 0.25), value: voiceManager?.sessionState == .idle)
        .sheet(isPresented: $isShowingHandsFree) {
            if let vm = voiceManager {
                HandsFreeView(voiceManager: vm) { transcription in
                    text = transcription
                    onSend()
                }
            }
        }
    }

    // MARK: - Subviews

    private var inputField: some View {
        HStack(alignment: .bottom, spacing: 8) {
            TextField("Ask anything...", text: $text, axis: .vertical)
                .lineLimit(1...4)
                .font(.body)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .onSubmit {
                    if canSend { onSend() }
                }
                .submitLabel(.send)
                .accessibilityLabel("Message input")

            micButton
                .padding(.bottom, 8)
                .padding(.trailing, 6)
        }
        .background(Color(.systemGray6))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private var sendButton: some View {
        Button(action: sendAction) {
            Image(systemName: "paperplane.fill")
                .font(.body.weight(.semibold))
                .foregroundStyle(canSend ? .white : Color(.systemGray3))
                .frame(width: 44, height: 44)
                .background(canSend ? Color.accentColor : Color(.systemGray5))
                .clipShape(Circle())
                .scaleEffect(isSendPressed ? 0.92 : 1.0)
                .animation(.spring(duration: 0.15), value: isSendPressed)
        }
        .disabled(!canSend)
        .accessibilityLabel("Send message")
        .accessibilityHint("Sends your message to the assistant")
        ._onButtonGesture(pressing: { pressing in
            isSendPressed = pressing
        }, perform: {})
    }

    private var micButton: some View {
        Group {
            if let vm = voiceManager {
                Button {
                    if vm.isRecording {
                        let transcribed = vm.stopRecording()
                        if !transcribed.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            text = transcribed
                        }
                    } else {
                        Task { await vm.startRecording() }
                    }
                } label: {
                    Image(systemName: vm.isRecording ? "stop.circle.fill" : "mic.fill")
                        .font(.system(size: 15))
                        .foregroundStyle(vm.isRecording ? Color.red : Color.accentColor)
                }
                .accessibilityLabel(vm.isRecording ? "Stop voice recording" : "Start voice input")
                .contextMenu {
                    Button {
                        isShowingHandsFree = true
                    } label: {
                        Label("Hands-Free Mode", systemImage: "mic.badge.plus")
                    }
                }
            } else {
                Image(systemName: "mic.fill")
                    .font(.system(size: 15))
                    .foregroundStyle(Color(.systemGray3))
                    .accessibilityLabel("Voice input not available")
            }
        }
    }

    // MARK: - Actions

    private func sendAction() {
        guard canSend else { return }
        onSend()
    }
}

// MARK: - Preview

#Preview {
    VStack {
        Spacer()
        Divider()

        MessageInput(
            text: .constant(""),
            onSend: { }
        )

        MessageInput(
            text: .constant("Hello, can you help me write a SwiftUI view?"),
            onSend: { }
        )
    }
    .background(Color(.systemBackground))
}
