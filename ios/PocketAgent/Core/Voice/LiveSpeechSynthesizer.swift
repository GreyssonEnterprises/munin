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

/// Live implementation of `SpeechSynthesizerProtocol` using `AVSpeechSynthesizer`.
///
/// Thread safety: delegate callbacks arrive on an internal AVFoundation queue;
/// `NSLock` protects the continuation shared between `speak()` and the delegate.
final class LiveSpeechSynthesizer: NSObject, SpeechSynthesizerProtocol,
                                    AVSpeechSynthesizerDelegate, @unchecked Sendable {

    // MARK: - Private

    private let synthesizer = AVSpeechSynthesizer()
    private var completionContinuation: CheckedContinuation<Void, Never>?
    private let lock = NSLock()

    // MARK: - Init

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    // MARK: - SpeechSynthesizerProtocol

    var isSpeaking: Bool { synthesizer.isSpeaking }

    func speak(_ text: String) async {
        guard !text.isEmpty else { return }

        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            lock.withLock { self.completionContinuation = continuation }

            do {
                try AVAudioSession.sharedInstance().setCategory(
                    .playback,
                    mode: .spokenAudio,
                    options: .duckOthers
                )
                try AVAudioSession.sharedInstance().setActive(true)
            } catch {
                lock.withLock {
                    self.completionContinuation = nil
                }
                continuation.resume()
                return
            }

            let utterance = AVSpeechUtterance(string: text)
            utterance.rate = AVSpeechUtteranceDefaultSpeechRate
            utterance.pitchMultiplier = 1.0
            utterance.volume = 1.0
            utterance.voice = AVSpeechSynthesisVoice(language: Locale.current.language.languageCode?.identifier)

            synthesizer.speak(utterance)
        }
    }

    func stop() {
        synthesizer.stopSpeaking(at: .immediate)
        lock.withLock {
            completionContinuation?.resume()
            completionContinuation = nil
        }
        try? AVAudioSession.sharedInstance().setActive(
            false,
            options: .notifyOthersOnDeactivation
        )
    }

    // MARK: - AVSpeechSynthesizerDelegate

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        lock.withLock {
            completionContinuation?.resume()
            completionContinuation = nil
        }
        try? AVAudioSession.sharedInstance().setActive(
            false,
            options: .notifyOthersOnDeactivation
        )
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        lock.withLock {
            completionContinuation?.resume()
            completionContinuation = nil
        }
    }
}
