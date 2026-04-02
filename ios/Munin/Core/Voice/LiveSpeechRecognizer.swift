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

/// Live implementation of `SpeechRecognizerProtocol` using Apple's Speech framework.
///
/// Uses `SFSpeechRecognizer` + `AVAudioEngine` to capture microphone input and
/// stream partial transcriptions via `AsyncThrowingStream`.
///
/// Thread safety: protected by `NSLock` — safe to call from any concurrency context.
final class LiveSpeechRecognizer: SpeechRecognizerProtocol, @unchecked Sendable {

    // MARK: - Private State

    private let recognizer: SFSpeechRecognizer?
    private var audioEngine = AVAudioEngine()
    private var recognitionTask: SFSpeechRecognitionTask?
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private let lock = NSLock()

    // MARK: - Init

    init(locale: Locale = .current) {
        self.recognizer = SFSpeechRecognizer(locale: locale)
    }

    // MARK: - SpeechRecognizerProtocol

    var isAvailable: Bool {
        recognizer?.isAvailable ?? false
    }

    func requestAuthorization() async -> SpeechAuthStatus {
        await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                switch status {
                case .authorized:      continuation.resume(returning: .authorized)
                case .denied:          continuation.resume(returning: .denied)
                case .restricted:      continuation.resume(returning: .restricted)
                case .notDetermined:   continuation.resume(returning: .notDetermined)
                @unknown default:      continuation.resume(returning: .denied)
                }
            }
        }
    }

    func startRecognizing() async throws -> AsyncThrowingStream<String, Error> {
        guard let recognizer, recognizer.isAvailable else {
            throw VoiceError.recognizerUnavailable
        }

        // Tear down any existing session before starting a new one.
        stopRecognizing()

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.requiresOnDeviceRecognition = false

        let audioSession = AVAudioSession.sharedInstance()
        do {
            try audioSession.setCategory(.record, mode: .measurement, options: .duckOthers)
            try audioSession.setActive(true, options: .notifyOthersOnDeactivation)
        } catch {
            throw VoiceError.audioSessionFailed(error.localizedDescription)
        }

        let inputNode = audioEngine.inputNode
        let recordingFormat = inputNode.outputFormat(forBus: 0)
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: recordingFormat) { [weak self] buffer, _ in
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

        lock.withLock { self.recognitionRequest = request }

        return AsyncThrowingStream { [weak self] continuation in
            guard let self else {
                continuation.finish(throwing: VoiceError.recognizerUnavailable)
                return
            }
            let task = recognizer.recognitionTask(with: request) { result, error in
                if let error {
                    continuation.finish(throwing: VoiceError.recognitionFailed(error.localizedDescription))
                    return
                }
                guard let result else { return }
                continuation.yield(result.bestTranscription.formattedString)
                if result.isFinal {
                    continuation.finish()
                }
            }
            lock.withLock { self.recognitionTask = task }
            continuation.onTermination = { @Sendable [weak self] _ in
                self?.stopRecognizing()
            }
        }
    }

    func stopRecognizing() {
        lock.withLock {
            recognitionRequest?.endAudio()
            recognitionTask?.finish()
            recognitionRequest = nil
            recognitionTask = nil
        }

        if audioEngine.isRunning {
            audioEngine.stop()
            audioEngine.inputNode.removeTap(onBus: 0)
        }

        try? AVAudioSession.sharedInstance().setActive(
            false,
            options: .notifyOthersOnDeactivation
        )
    }
}
