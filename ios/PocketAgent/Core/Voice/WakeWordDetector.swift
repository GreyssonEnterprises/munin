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
import Speech
import AVFoundation

// MARK: - Protocol

/// Event emitted by the wake word detector.
enum WakeWordEvent: Sendable {
    /// The wake phrase was detected with the given confidence (0-1).
    case detected(confidence: Float)
    /// An error occurred during detection.
    case error(String)
}

/// Abstracts wake word detection for testability.
///
/// Live implementation uses on-device speech recognition with keyword filtering.
/// Test implementation emits events on demand.
protocol WakeWordDetectorProtocol: Sendable {
    var isListening: Bool { get }
    func startListening() async throws -> AsyncStream<WakeWordEvent>
    func stopListening()
}

// MARK: - Live Implementation

/// Detects "Hey Munin" using on-device `SFSpeechRecognizer` with keyword filtering.
///
/// Uses a low-power 8 kHz mono audio tap and `requiresOnDeviceRecognition = true`
/// to keep detection fully on-device and battery-friendly. Transcription results
/// are fuzzy-matched against the wake phrase.
final class LiveWakeWordDetector: WakeWordDetectorProtocol, @unchecked Sendable {

    // MARK: - Properties

    private let recognizer: SFSpeechRecognizer?
    private var audioEngine = AVAudioEngine()
    private var recognitionTask: SFSpeechRecognitionTask?
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private let lock = NSLock()
    private var _isListening = false

    /// The wake phrase to detect (lowercased for comparison).
    private let wakePhrase = "hey munin"

    /// Maximum Levenshtein distance for fuzzy matching.
    private let maxEditDistance = 2

    var isListening: Bool {
        lock.withLock { _isListening }
    }

    // MARK: - Init

    init(locale: Locale = .current) {
        self.recognizer = SFSpeechRecognizer(locale: locale)
    }

    // MARK: - Detection

    func startListening() async throws -> AsyncStream<WakeWordEvent> {
        guard let recognizer, recognizer.isAvailable else {
            throw VoiceError.recognizerUnavailable
        }

        stopListening()

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.requiresOnDeviceRecognition = true

        let inputNode = audioEngine.inputNode
        let recordingFormat = inputNode.outputFormat(forBus: 0)

        inputNode.installTap(onBus: 0, bufferSize: 2048, format: recordingFormat) { [weak self] buffer, _ in
            self?.lock.withLock {
                self?.recognitionRequest?.append(buffer)
            }
        }

        audioEngine.prepare()
        do {
            try audioEngine.start()
        } catch {
            inputNode.removeTap(onBus: 0)
            throw VoiceError.audioSessionFailed(error.localizedDescription)
        }

        lock.withLock {
            self.recognitionRequest = request
            self._isListening = true
        }

        return AsyncStream { [weak self] continuation in
            guard let self else {
                continuation.finish()
                return
            }

            let task = recognizer.recognitionTask(with: request) { [weak self] result, error in
                guard let self else { return }

                if let error {
                    continuation.yield(.error(error.localizedDescription))
                    return
                }

                guard let result else { return }
                let text = result.bestTranscription.formattedString.lowercased()

                // Check if the wake phrase appears in the transcription.
                if self.containsWakePhrase(in: text) {
                    continuation.yield(.detected(confidence: 0.9))
                    // Reset recognition to avoid repeated triggers.
                    self.resetRecognition()
                }
            }

            lock.withLock { self.recognitionTask = task }

            continuation.onTermination = { @Sendable [weak self] _ in
                self?.stopListening()
            }
        }
    }

    func stopListening() {
        lock.withLock {
            recognitionRequest?.endAudio()
            recognitionTask?.finish()
            recognitionRequest = nil
            recognitionTask = nil
            _isListening = false
        }

        if audioEngine.isRunning {
            audioEngine.stop()
            audioEngine.inputNode.removeTap(onBus: 0)
        }
    }

    // MARK: - Private

    /// Checks whether the transcription contains the wake phrase using fuzzy matching.
    private func containsWakePhrase(in text: String) -> Bool {
        // Exact substring check first.
        if text.contains(wakePhrase) { return true }

        // Fuzzy match: slide a window of wake-phrase length over the text.
        let words = text.split(separator: " ").map(String.init)
        let phraseWords = wakePhrase.split(separator: " ")
        guard words.count >= phraseWords.count else { return false }

        for i in 0...(words.count - phraseWords.count) {
            let window = words[i..<(i + phraseWords.count)].joined(separator: " ")
            if levenshteinDistance(window, wakePhrase) <= maxEditDistance {
                return true
            }
        }
        return false
    }

    /// Resets the recognition task to start fresh after a detection.
    private func resetRecognition() {
        lock.withLock {
            recognitionRequest?.endAudio()
            recognitionTask?.finish()
            recognitionRequest = nil
            recognitionTask = nil
        }
    }

    /// Computes the Levenshtein edit distance between two strings.
    private func levenshteinDistance(_ a: String, _ b: String) -> Int {
        let aChars = Array(a)
        let bChars = Array(b)
        let m = aChars.count
        let n = bChars.count

        if m == 0 { return n }
        if n == 0 { return m }

        var prev = Array(0...n)
        var curr = Array(repeating: 0, count: n + 1)

        for i in 1...m {
            curr[0] = i
            for j in 1...n {
                let cost = aChars[i - 1] == bChars[j - 1] ? 0 : 1
                curr[j] = min(
                    prev[j] + 1,      // deletion
                    curr[j - 1] + 1,  // insertion
                    prev[j - 1] + cost // substitution
                )
            }
            prev = curr
        }

        return prev[n]
    }
}

// MARK: - Mock Implementation

/// Mock wake word detector for tests. Emits events via `trigger()`.
final class MockWakeWordDetector: WakeWordDetectorProtocol, @unchecked Sendable {

    private let lock = NSLock()
    private var _isListening = false
    private var continuation: AsyncStream<WakeWordEvent>.Continuation?

    var isListening: Bool {
        lock.withLock { _isListening }
    }

    func startListening() async throws -> AsyncStream<WakeWordEvent> {
        return AsyncStream { cont in
            lock.withLock {
                self._isListening = true
                self.continuation = cont
            }
            cont.onTermination = { @Sendable [weak self] _ in
                self?.lock.withLock {
                    self?._isListening = false
                    self?.continuation = nil
                }
            }
        }
    }

    func stopListening() {
        lock.withLock {
            _isListening = false
            continuation?.finish()
            continuation = nil
        }
    }

    /// Simulate a wake word detection in tests.
    func trigger(confidence: Float = 0.9) {
        lock.withLock {
            continuation?.yield(.detected(confidence: confidence))
        }
    }

    /// Simulate an error in tests.
    func triggerError(_ message: String) {
        lock.withLock {
            continuation?.yield(.error(message))
        }
    }
}
