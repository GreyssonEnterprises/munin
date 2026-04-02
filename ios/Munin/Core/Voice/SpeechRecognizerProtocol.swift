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

// MARK: - Auth Status

/// Authorization status for speech recognition.
enum SpeechAuthStatus: Sendable, Equatable {
    case notDetermined
    case authorized
    case denied
    case restricted
}

// MARK: - Protocol

/// Abstracts Apple's Speech framework for testability.
///
/// Conformers wrap `SFSpeechRecognizer` + `AVAudioEngine` (live) or provide
/// mock transcriptions (tests). All methods are safe to call from any context.
protocol SpeechRecognizerProtocol: Sendable {

    /// Whether speech recognition is currently available on this device/locale.
    var isAvailable: Bool { get }

    /// Requests authorization for speech recognition.
    func requestAuthorization() async -> SpeechAuthStatus

    /// Starts live audio capture and speech recognition.
    ///
    /// Yields partial transcription strings as the user speaks.
    /// The stream finishes naturally when silence is detected (isFinal),
    /// or throws on hardware/framework errors.
    func startRecognizing() async throws -> AsyncThrowingStream<String, Error>

    /// Signals end-of-speech and tears down audio capture.
    func stopRecognizing()
}
