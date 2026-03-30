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
import AVFoundation

/// Centralizes AVAudioSession management to prevent conflicts between
/// speech recognition and text-to-speech playback.
///
/// All transitions go through this coordinator so that the audio session
/// category, mode, and activation state are always consistent.
actor AudioSessionCoordinator {

    // MARK: - Audio Mode

    /// The desired audio configuration.
    enum AudioMode: Sendable, Equatable {
        /// No audio session active.
        case inactive
        /// Microphone recording for speech recognition.
        case recording
        /// Speaker output for text-to-speech.
        case playback
        /// Low-power recording for wake word detection.
        case wakeWordListening
    }

    // MARK: - State

    private(set) var currentMode: AudioMode = .inactive
    private var isInterrupted = false
    private var modeBeforeInterruption: AudioMode = .inactive

    private let audioSession = AVAudioSession.sharedInstance()

    // MARK: - Public API

    /// Configures and activates the audio session for the given mode.
    ///
    /// - Parameter mode: The desired audio configuration.
    /// - Throws: `VoiceError.audioSessionFailed` if configuration fails.
    func activate(for mode: AudioMode) throws {
        guard mode != .inactive else {
            try deactivate()
            return
        }

        let (category, sessionMode, options) = configuration(for: mode)

        do {
            try audioSession.setCategory(category, mode: sessionMode, options: options)
            try audioSession.setActive(true, options: .notifyOthersOnDeactivation)
            currentMode = mode
        } catch {
            throw VoiceError.audioSessionFailed(error.localizedDescription)
        }
    }

    /// Deactivates the audio session and resets to inactive.
    func deactivate() throws {
        do {
            try audioSession.setActive(false, options: .notifyOthersOnDeactivation)
        } catch {
            // Deactivation can fail if another session is active — not fatal.
        }
        currentMode = .inactive
    }

    /// Handles an audio session interruption notification.
    ///
    /// Called from the main thread via `NotificationCenter`; the coordinator
    /// saves the current mode so it can resume after the interruption ends.
    func handleInterruption(began: Bool, shouldResume: Bool) {
        if began {
            isInterrupted = true
            modeBeforeInterruption = currentMode
            currentMode = .inactive
        } else {
            isInterrupted = false
            if shouldResume, modeBeforeInterruption != .inactive {
                try? activate(for: modeBeforeInterruption)
            }
            modeBeforeInterruption = .inactive
        }
    }

    // MARK: - Private

    private func configuration(
        for mode: AudioMode
    ) -> (AVAudioSession.Category, AVAudioSession.Mode, AVAudioSession.CategoryOptions) {
        switch mode {
        case .inactive:
            return (.ambient, .default, [])
        case .recording:
            return (.record, .measurement, .duckOthers)
        case .playback:
            return (.playback, .spokenAudio, .duckOthers)
        case .wakeWordListening:
            return (.record, .measurement, [.duckOthers, .allowBluetooth])
        }
    }
}
