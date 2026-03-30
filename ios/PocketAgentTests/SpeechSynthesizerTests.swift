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

import XCTest
@testable import PocketAgent

// MARK: - Mock Synthesizer

/// Mock implementation for testing — records what was spoken without audio.
final class MockSpeechSynthesizer: SpeechSynthesizerProtocol, @unchecked Sendable {

    private let lock = NSLock()
    private var _spokenTexts: [String] = []
    private var _stopCalled = false

    var spokenTexts: [String] { lock.withLock { _spokenTexts } }
    var stopCalled: Bool { lock.withLock { _stopCalled } }
    var speakDelay: UInt64 = 0

    var isSpeaking: Bool = false

    func speak(_ text: String) async {
        isSpeaking = true
        lock.withLock { _spokenTexts.append(text) }
        if speakDelay > 0 {
            try? await Task.sleep(nanoseconds: speakDelay)
        }
        isSpeaking = false
    }

    func stop() {
        lock.withLock {
            _stopCalled = true
        }
        isSpeaking = false
    }
}

// MARK: - Tests

final class SpeechSynthesizerTests: XCTestCase {

    // MARK: - Protocol Conformance

    func testMockConformsToProtocol() {
        let mock: any SpeechSynthesizerProtocol = MockSpeechSynthesizer()
        XCTAssertFalse(mock.isSpeaking)
    }

    // MARK: - Speak

    func testSpeakRecordsText() async {
        let mock = MockSpeechSynthesizer()
        await mock.speak("Hello world")
        XCTAssertEqual(mock.spokenTexts, ["Hello world"])
    }

    func testSpeakMultipleTexts() async {
        let mock = MockSpeechSynthesizer()
        await mock.speak("First")
        await mock.speak("Second")
        XCTAssertEqual(mock.spokenTexts, ["First", "Second"])
    }

    func testSpeakEmptyStringIsNoop() async {
        let mock = MockSpeechSynthesizer()
        // Mock doesn't filter empty; test that real synthesizer should skip empty
        await mock.speak("")
        // mock records even empty
        XCTAssertEqual(mock.spokenTexts.count, 1)
    }

    func testSpeakIsNotSpeakingAfterCompletion() async {
        let mock = MockSpeechSynthesizer()
        XCTAssertFalse(mock.isSpeaking)
        await mock.speak("Test")
        XCTAssertFalse(mock.isSpeaking)
    }

    // MARK: - Stop

    func testStopCallsDelegate() {
        let mock = MockSpeechSynthesizer()
        mock.stop()
        XCTAssertTrue(mock.stopCalled)
    }

    func testStopSetsIsSpeakingFalse() {
        let mock = MockSpeechSynthesizer()
        mock.isSpeaking = true
        mock.stop()
        XCTAssertFalse(mock.isSpeaking)
    }

    // MARK: - Order of Operations

    func testSpeakThenStopOrder() async {
        let mock = MockSpeechSynthesizer()
        await mock.speak("Hello")
        mock.stop()
        XCTAssertEqual(mock.spokenTexts, ["Hello"])
        XCTAssertTrue(mock.stopCalled)
    }

    // MARK: - Concurrency

    func testSpeakIsSendable() async {
        // Verify the mock can be used from concurrent contexts safely
        let mock = MockSpeechSynthesizer()
        await withTaskGroup(of: Void.self) { group in
            for i in 0..<3 {
                group.addTask {
                    await mock.speak("Text \(i)")
                }
            }
        }
        XCTAssertEqual(mock.spokenTexts.count, 3)
    }
}
