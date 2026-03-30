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

// MARK: - HandsFreeSessionState Tests

final class HandsFreeSessionStateTests: XCTestCase {

    func testIdleEquality() {
        XCTAssertEqual(HandsFreeSessionState.idle, HandsFreeSessionState.idle)
    }

    func testListeningEquality() {
        XCTAssertEqual(
            HandsFreeSessionState.listening(partialText: "hello"),
            HandsFreeSessionState.listening(partialText: "hello")
        )
        XCTAssertNotEqual(
            HandsFreeSessionState.listening(partialText: "hello"),
            HandsFreeSessionState.listening(partialText: "world")
        )
    }

    func testProcessingEquality() {
        XCTAssertEqual(
            HandsFreeSessionState.processing(transcription: "test"),
            HandsFreeSessionState.processing(transcription: "test")
        )
    }

    func testSpeakingEquality() {
        XCTAssertEqual(
            HandsFreeSessionState.speaking(responseText: "hi"),
            HandsFreeSessionState.speaking(responseText: "hi")
        )
    }

    func testErrorEquality() {
        XCTAssertEqual(
            HandsFreeSessionState.error("oops"),
            HandsFreeSessionState.error("oops")
        )
        XCTAssertNotEqual(
            HandsFreeSessionState.error("oops"),
            HandsFreeSessionState.error("nope")
        )
    }

    func testDifferentStatesNotEqual() {
        XCTAssertNotEqual(HandsFreeSessionState.idle, HandsFreeSessionState.awaitingWakeWord)
        XCTAssertNotEqual(
            HandsFreeSessionState.listening(partialText: ""),
            HandsFreeSessionState.processing(transcription: "")
        )
    }
}

// MARK: - ConversationTurn Tests

final class ConversationTurnTests: XCTestCase {

    func testTurnCreation() {
        let turn = ConversationTurn(role: .user, text: "hello")
        XCTAssertEqual(turn.role, .user)
        XCTAssertEqual(turn.text, "hello")
        XCTAssertFalse(turn.id.uuidString.isEmpty)
    }

    func testTurnsHaveUniqueIds() {
        let a = ConversationTurn(role: .user, text: "hello")
        let b = ConversationTurn(role: .assistant, text: "hello")
        XCTAssertNotEqual(a.id, b.id)
    }

    func testRoleRawValues() {
        XCTAssertEqual(ConversationTurn.Role.user.rawValue, "user")
        XCTAssertEqual(ConversationTurn.Role.assistant.rawValue, "assistant")
    }
}

// MARK: - WakeWordEvent Tests

final class WakeWordEventTests: XCTestCase {

    func testDetectedEvent() {
        let event = WakeWordEvent.detected(confidence: 0.85)
        if case .detected(let conf) = event {
            XCTAssertEqual(conf, 0.85, accuracy: 0.001)
        } else {
            XCTFail("Expected .detected")
        }
    }

    func testErrorEvent() {
        let event = WakeWordEvent.error("mic failed")
        if case .error(let msg) = event {
            XCTAssertEqual(msg, "mic failed")
        } else {
            XCTFail("Expected .error")
        }
    }
}

// MARK: - MockWakeWordDetector Tests

final class MockWakeWordDetectorTests: XCTestCase {

    func testInitialState() {
        let mock = MockWakeWordDetector()
        XCTAssertFalse(mock.isListening)
    }

    func testStartSetsListening() async throws {
        let mock = MockWakeWordDetector()
        let stream = try await mock.startListening()
        XCTAssertTrue(mock.isListening)

        // Clean up
        mock.stopListening()
        // Drain the stream
        for await _ in stream { break }
    }

    func testStopClearsListening() async throws {
        let mock = MockWakeWordDetector()
        _ = try await mock.startListening()
        mock.stopListening()
        XCTAssertFalse(mock.isListening)
    }

    func testTriggerEmitsEvent() async throws {
        let mock = MockWakeWordDetector()
        let stream = try await mock.startListening()

        mock.trigger(confidence: 0.95)
        mock.stopListening()

        var events: [WakeWordEvent] = []
        for await event in stream {
            events.append(event)
        }

        XCTAssertEqual(events.count, 1)
        if case .detected(let conf) = events.first {
            XCTAssertEqual(conf, 0.95, accuracy: 0.001)
        } else {
            XCTFail("Expected detected event")
        }
    }
}

// MARK: - AudioSessionCoordinator.AudioMode Tests

final class AudioModeTests: XCTestCase {

    func testModeEquality() {
        XCTAssertEqual(AudioSessionCoordinator.AudioMode.inactive, AudioSessionCoordinator.AudioMode.inactive)
        XCTAssertEqual(AudioSessionCoordinator.AudioMode.recording, AudioSessionCoordinator.AudioMode.recording)
        XCTAssertEqual(AudioSessionCoordinator.AudioMode.playback, AudioSessionCoordinator.AudioMode.playback)
        XCTAssertEqual(AudioSessionCoordinator.AudioMode.wakeWordListening, AudioSessionCoordinator.AudioMode.wakeWordListening)
    }

    func testModesNotEqual() {
        XCTAssertNotEqual(AudioSessionCoordinator.AudioMode.recording, AudioSessionCoordinator.AudioMode.playback)
        XCTAssertNotEqual(AudioSessionCoordinator.AudioMode.inactive, AudioSessionCoordinator.AudioMode.wakeWordListening)
    }
}

// MARK: - AudioSessionCoordinator Initial State Tests

final class AudioSessionCoordinatorTests: XCTestCase {

    func testInitialModeIsInactive() async {
        let coordinator = AudioSessionCoordinator()
        let mode = await coordinator.currentMode
        XCTAssertEqual(mode, .inactive)
    }
}
