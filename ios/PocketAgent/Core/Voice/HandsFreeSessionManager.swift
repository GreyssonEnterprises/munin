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
import AVFoundation
import MediaPlayer

// MARK: - Session State

/// The current state of a hands-free voice conversation.
enum HandsFreeSessionState: Equatable, Sendable {
    /// No active session.
    case idle
    /// Listening for the "Hey Munin" wake word.
    case awaitingWakeWord
    /// Actively recording user speech; `partialText` is the live transcription.
    case listening(partialText: String)
    /// User speech captured; waiting for agent response.
    case processing(transcription: String)
    /// Agent response being read aloud via TTS.
    case speaking(responseText: String)
    /// Recoverable error; user can retry.
    case error(String)
}

// MARK: - Conversation Turn

/// A single turn in the hands-free conversation transcript.
struct ConversationTurn: Identifiable, Equatable, Sendable {
    let id: UUID
    let role: Role
    let text: String

    enum Role: String, Sendable {
        case user
        case assistant
    }

    init(role: Role, text: String) {
        self.id = UUID()
        self.role = role
        self.text = text
    }
}

// MARK: - Manager

/// Orchestrates the continuous hands-free conversation loop.
///
/// State machine: idle → (awaitingWakeWord) → listening → processing → speaking → listening → …
///
/// Main-actor isolated so `@Observable` property changes drive SwiftUI on the main thread.
@MainActor
@Observable
final class HandsFreeSessionManager {

    // MARK: - Observable State

    /// Current session state — drives the UI.
    private(set) var sessionState: HandsFreeSessionState = .idle

    /// Ordered conversation transcript shown below the orb.
    private(set) var conversationHistory: [ConversationTurn] = []

    // MARK: - Dependencies

    private let recognizer: any SpeechRecognizerProtocol
    private let synthesizer: any SpeechSynthesizerProtocol
    private let wakeWordDetector: any WakeWordDetectorProtocol
    private let audioCoordinator: AudioSessionCoordinator

    /// Closure that sends a transcription to the agent and returns the full response text.
    private let onTranscriptionReady: @Sendable (String) async throws -> String

    // MARK: - Internal State

    private var sessionTask: Task<Void, Never>?
    private var wakeWordTask: Task<Void, Never>?
    private var silenceTimer: Task<Void, Never>?
    private var isPaused = false

    /// Whether to loop after TTS completes.
    private var continuousMode = true

    /// Seconds of silence before auto-stopping.
    private var silenceTimeout: TimeInterval = 120

    // MARK: - Init

    init(
        recognizer: any SpeechRecognizerProtocol,
        synthesizer: any SpeechSynthesizerProtocol,
        wakeWordDetector: any WakeWordDetectorProtocol,
        audioCoordinator: AudioSessionCoordinator = AudioSessionCoordinator(),
        onTranscriptionReady: @escaping @Sendable (String) async throws -> String
    ) {
        self.recognizer = recognizer
        self.synthesizer = synthesizer
        self.wakeWordDetector = wakeWordDetector
        self.audioCoordinator = audioCoordinator
        self.onTranscriptionReady = onTranscriptionReady

        setupInterruptionHandling()
        setupNowPlayingControls()
    }

    // MARK: - Public API

    /// Starts a hands-free session.
    ///
    /// - Parameter useWakeWord: If `true`, waits for "Hey Munin" before recording.
    ///   If `false`, starts recording immediately.
    func startSession(useWakeWord: Bool = false) {
        guard case .idle = sessionState else { return }

        continuousMode = UserDefaults.standard.object(forKey: "handsFreeEnabled") as? Bool ?? true
        silenceTimeout = UserDefaults.standard.object(forKey: "handsFreeTimeout") as? TimeInterval ?? 120

        conversationHistory = []
        isPaused = false

        if UserDefaults.standard.bool(forKey: "keepScreenOn") != false {
            UIApplication.shared.isIdleTimerDisabled = true
        }

        updateNowPlaying(state: "Starting…")

        if useWakeWord {
            startWakeWordListening()
        } else {
            startListening()
        }
    }

    /// Stops the hands-free session entirely.
    func stopSession() {
        sessionTask?.cancel()
        sessionTask = nil
        wakeWordTask?.cancel()
        wakeWordTask = nil
        silenceTimer?.cancel()
        silenceTimer = nil

        recognizer.stopRecognizing()
        synthesizer.stop()
        wakeWordDetector.stopListening()

        Task { try? await audioCoordinator.deactivate() }

        sessionState = .idle
        isPaused = false

        UIApplication.shared.isIdleTimerDisabled = false
        updateNowPlaying(state: "Stopped")
    }

    /// Interrupts TTS and returns to listening (or idle if not continuous).
    func skipSpeaking() {
        guard case .speaking = sessionState else { return }
        synthesizer.stop()
        sessionTask?.cancel()
        sessionTask = nil

        if continuousMode {
            startListening()
        } else {
            sessionState = .idle
        }
    }

    /// Pauses the session (e.g., for phone call interruption).
    func pauseSession() {
        isPaused = true
        silenceTimer?.cancel()
        recognizer.stopRecognizing()
        synthesizer.stop()
        wakeWordDetector.stopListening()
        updateNowPlaying(state: "Paused")
    }

    /// Resumes from a paused state.
    func resumeSession() {
        guard isPaused else { return }
        isPaused = false

        switch sessionState {
        case .listening:
            startListening()
        case .awaitingWakeWord:
            startWakeWordListening()
        case .speaking(let text):
            speakResponse(text)
        default:
            startListening()
        }
    }

    /// Dismisses an error and returns to idle.
    func dismissError() {
        guard case .error = sessionState else { return }
        sessionState = .idle
    }

    // MARK: - Conversation Loop Stages

    private func startWakeWordListening() {
        sessionState = .awaitingWakeWord
        updateNowPlaying(state: "Say \"Hey Munin\"")

        wakeWordTask?.cancel()
        wakeWordTask = Task { [weak self] in
            guard let self else { return }
            do {
                try await self.audioCoordinator.activate(for: .wakeWordListening)
                let events = try await self.wakeWordDetector.startListening()
                for await event in events {
                    if Task.isCancelled { break }
                    switch event {
                    case .detected:
                        self.wakeWordDetector.stopListening()
                        self.startListening()
                        return
                    case .error(let msg):
                        self.sessionState = .error(msg)
                        return
                    }
                }
            } catch {
                self.sessionState = .error(error.localizedDescription)
            }
        }
    }

    private func startListening() {
        sessionState = .listening(partialText: "")
        updateNowPlaying(state: "Listening…")
        startSilenceTimer()

        sessionTask?.cancel()
        sessionTask = Task { [weak self] in
            guard let self else { return }
            do {
                try await self.audioCoordinator.activate(for: .recording)

                let auth = await self.recognizer.requestAuthorization()
                guard auth == .authorized else {
                    self.sessionState = .error("Speech recognition permission denied.")
                    return
                }

                let stream = try await self.recognizer.startRecognizing()
                var lastText = ""

                for try await partial in stream {
                    if Task.isCancelled { break }
                    lastText = partial
                    self.sessionState = .listening(partialText: partial)
                    self.resetSilenceTimer()
                }

                // Stream ended (isFinal or silence).
                self.recognizer.stopRecognizing()
                self.silenceTimer?.cancel()

                let trimmed = lastText.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else {
                    // Nothing captured — go back to listening or idle.
                    if self.continuousMode && !self.isPaused {
                        self.startListening()
                    } else {
                        self.sessionState = .idle
                    }
                    return
                }

                await self.processTranscription(trimmed)
            } catch {
                if !Task.isCancelled {
                    self.sessionState = .error(error.localizedDescription)
                }
            }
        }
    }

    private func processTranscription(_ text: String) async {
        sessionState = .processing(transcription: text)
        updateNowPlaying(state: "Thinking…")

        conversationHistory.append(ConversationTurn(role: .user, text: text))

        do {
            try await audioCoordinator.deactivate()
            let response = try await onTranscriptionReady(text)
            let trimmedResponse = response.trimmingCharacters(in: .whitespacesAndNewlines)

            guard !trimmedResponse.isEmpty else {
                if continuousMode {
                    startListening()
                } else {
                    sessionState = .idle
                }
                return
            }

            conversationHistory.append(ConversationTurn(role: .assistant, text: trimmedResponse))
            speakResponse(trimmedResponse)
        } catch {
            if !Task.isCancelled {
                sessionState = .error(error.localizedDescription)
            }
        }
    }

    private func speakResponse(_ text: String) {
        sessionState = .speaking(responseText: text)
        updateNowPlaying(state: "Speaking…")

        sessionTask?.cancel()
        sessionTask = Task { [weak self] in
            guard let self else { return }
            do {
                try await self.audioCoordinator.activate(for: .playback)
                await self.synthesizer.speak(text)

                guard !Task.isCancelled else { return }

                try? await self.audioCoordinator.deactivate()

                if self.continuousMode && !self.isPaused {
                    self.startListening()
                } else {
                    self.sessionState = .idle
                    UIApplication.shared.isIdleTimerDisabled = false
                }
            } catch {
                if !Task.isCancelled {
                    self.sessionState = .error(error.localizedDescription)
                }
            }
        }
    }

    // MARK: - Silence Timer

    private func startSilenceTimer() {
        silenceTimer?.cancel()
        guard silenceTimeout > 0 else { return }

        silenceTimer = Task { [weak self, silenceTimeout] in
            try? await Task.sleep(for: .seconds(silenceTimeout))
            guard let self, !Task.isCancelled else { return }
            self.stopSession()
        }
    }

    private func resetSilenceTimer() {
        startSilenceTimer()
    }

    // MARK: - Interruption Handling

    private func setupInterruptionHandling() {
        NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let self else { return }
            guard let info = notification.userInfo,
                  let typeRaw = info[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: typeRaw) else { return }

            // Extract before entering MainActor task to avoid sending non-Sendable dict across isolation
            let optionsRaw = info[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0

            Task { @MainActor in
                switch type {
                case .began:
                    self.pauseSession()
                    await self.audioCoordinator.handleInterruption(began: true, shouldResume: false)
                case .ended:
                    let options = AVAudioSession.InterruptionOptions(rawValue: optionsRaw)
                    let shouldResume = options.contains(.shouldResume)
                    await self.audioCoordinator.handleInterruption(began: false, shouldResume: shouldResume)
                    if shouldResume {
                        self.resumeSession()
                    }
                @unknown default:
                    break
                }
            }
        }
    }

    // MARK: - Now Playing / Lock Screen Controls

    private func setupNowPlayingControls() {
        let center = MPRemoteCommandCenter.shared()

        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            guard let self else { return .commandFailed }
            Task { @MainActor in
                if case .idle = self.sessionState {
                    self.startSession()
                } else {
                    if self.isPaused {
                        self.resumeSession()
                    } else {
                        self.pauseSession()
                    }
                }
            }
            return .success
        }

        center.stopCommand.addTarget { [weak self] _ in
            guard let self else { return .commandFailed }
            Task { @MainActor in
                self.stopSession()
            }
            return .success
        }
    }

    private func updateNowPlaying(state: String) {
        var info = [String: Any]()
        info[MPMediaItemPropertyTitle] = "Munin — Hands-Free"
        info[MPMediaItemPropertyArtist] = state
        info[MPNowPlayingInfoPropertyIsLiveStream] = true
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }
}
