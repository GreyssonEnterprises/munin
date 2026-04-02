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
import Observation

// MARK: - Session State

/// The current state of a voice input session.
enum VoiceSessionState: Equatable, Sendable {
    /// No active session.
    case idle
    /// Waiting for the user to grant speech recognition permission.
    case requestingPermission
    /// Actively recording; `partialText` is the current best transcription.
    case recording(partialText: String)
    /// Session ended abnormally; `message` describes the cause.
    case error(String)
}

// MARK: - Manager

/// Coordinates speech recognition sessions and drives SwiftUI state.
///
/// Main-actor isolated so `@Observable` property changes automatically
/// publish on the main thread without manual dispatch.
@MainActor
@Observable
final class VoiceSessionManager {

    // MARK: - Observable State

    /// Current session state — observe this to drive UI.
    private(set) var sessionState: VoiceSessionState = .idle

    /// The most recent final or partial transcription.
    private(set) var lastTranscription: String = ""

    // MARK: - Dependencies

    private let recognizer: any SpeechRecognizerProtocol

    /// Active recognition streaming task, cancelled on `stopRecording()`.
    private var recognitionTask: Task<Void, Never>?

    // MARK: - Init

    init(recognizer: any SpeechRecognizerProtocol) {
        self.recognizer = recognizer
    }

    // MARK: - Public API

    /// Starts a new voice recording session.
    ///
    /// Requests authorization if needed, then begins streaming transcriptions.
    /// Does nothing if a session is already in progress.
    func startRecording() async {
        guard case .idle = sessionState else { return }

        sessionState = .requestingPermission
        let auth = await recognizer.requestAuthorization()

        guard auth == .authorized else {
            sessionState = .error("Speech recognition permission denied. Enable it in Settings.")
            return
        }

        lastTranscription = ""
        sessionState = .recording(partialText: "")

        let task = Task { [weak self] in
            guard let self else { return }
            do {
                let stream = try await self.recognizer.startRecognizing()
                for try await partial in stream {
                    if Task.isCancelled { break }
                    self.lastTranscription = partial
                    self.sessionState = .recording(partialText: partial)
                }
                self.recognizer.stopRecognizing()
                self.sessionState = .idle
            } catch {
                self.recognizer.stopRecognizing()
                self.sessionState = .error(error.localizedDescription)
            }
        }
        recognitionTask = task
        await task.value
    }

    /// Stops the current recording session and returns the transcribed text.
    ///
    /// - Returns: The last captured transcription, or an empty string if nothing was captured.
    @discardableResult
    func stopRecording() -> String {
        recognizer.stopRecognizing()
        recognitionTask?.cancel()
        recognitionTask = nil
        let text = lastTranscription
        sessionState = .idle
        return text
    }

    /// Resets an `.error` state back to `.idle`.
    func dismissError() {
        guard case .error = sessionState else { return }
        sessionState = .idle
    }

    // MARK: - Convenience

    /// `true` while actively recording.
    var isRecording: Bool {
        if case .recording = sessionState { return true }
        return false
    }

    /// Current partial transcription, or empty string when not recording.
    var currentPartialText: String {
        if case .recording(let text) = sessionState { return text }
        return ""
    }
}
