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

// MARK: - Mock Recognizer

/// Mock implementation for testing — emits a canned sequence of transcriptions.
final class MockSpeechRecognizer: SpeechRecognizerProtocol, @unchecked Sendable {

    var isAvailable: Bool = true
    var authResponse: SpeechAuthStatus = .authorized
    var transcriptionSequence: [String] = ["hello", "hello world"]
    var shouldThrow: Error? = nil

    private(set) var authorizationRequested = false
    private(set) var startRecognizingCalled = false
    private(set) var stopRecognizingCalled = false

    func requestAuthorization() async -> SpeechAuthStatus {
        authorizationRequested = true
        return authResponse
    }

    func startRecognizing() async throws -> AsyncThrowingStream<String, Error> {
        startRecognizingCalled = true
        if let error = shouldThrow { throw error }
        let sequence = transcriptionSequence
        return AsyncThrowingStream { continuation in
            Task {
                for text in sequence {
                    continuation.yield(text)
                    try? await Task.sleep(nanoseconds: 1_000_000)
                }
                continuation.finish()
            }
        }
    }

    func stopRecognizing() {
        stopRecognizingCalled = true
    }
}

// MARK: - Tests

final class SpeechRecognizerTests: XCTestCase {

    // MARK: - Protocol Conformance

    func testMockConformsToProtocol() {
        let mock: any SpeechRecognizerProtocol = MockSpeechRecognizer()
        XCTAssertTrue(mock.isAvailable)
    }

    // MARK: - Authorization

    func testRequestAuthorizationReturnsAuthorized() async {
        let mock = MockSpeechRecognizer()
        mock.authResponse = .authorized
        let status = await mock.requestAuthorization()
        XCTAssertEqual(status, .authorized)
        XCTAssertTrue(mock.authorizationRequested)
    }

    func testRequestAuthorizationReturnsDenied() async {
        let mock = MockSpeechRecognizer()
        mock.authResponse = .denied
        let status = await mock.requestAuthorization()
        XCTAssertEqual(status, .denied)
    }

    func testRequestAuthorizationReturnsRestricted() async {
        let mock = MockSpeechRecognizer()
        mock.authResponse = .restricted
        let status = await mock.requestAuthorization()
        XCTAssertEqual(status, .restricted)
    }

    func testRequestAuthorizationReturnsNotDetermined() async {
        let mock = MockSpeechRecognizer()
        mock.authResponse = .notDetermined
        let status = await mock.requestAuthorization()
        XCTAssertEqual(status, .notDetermined)
    }

    // MARK: - Availability

    func testIsAvailableTrue() {
        let mock = MockSpeechRecognizer()
        mock.isAvailable = true
        XCTAssertTrue(mock.isAvailable)
    }

    func testIsAvailableFalse() {
        let mock = MockSpeechRecognizer()
        mock.isAvailable = false
        XCTAssertFalse(mock.isAvailable)
    }

    // MARK: - Start Recognizing

    func testStartRecognizingYieldsTranscriptions() async throws {
        let mock = MockSpeechRecognizer()
        mock.transcriptionSequence = ["hi", "hi there"]

        let stream = try await mock.startRecognizing()
        var received: [String] = []
        for try await text in stream {
            received.append(text)
        }

        XCTAssertEqual(received, ["hi", "hi there"])
        XCTAssertTrue(mock.startRecognizingCalled)
    }

    func testStartRecognizingThrowsWhenConfigured() async {
        let mock = MockSpeechRecognizer()
        mock.shouldThrow = VoiceError.recognizerUnavailable

        do {
            _ = try await mock.startRecognizing()
            XCTFail("Expected throw")
        } catch let error as VoiceError {
            XCTAssertEqual(error, .recognizerUnavailable)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testStartRecognizingEmptySequence() async throws {
        let mock = MockSpeechRecognizer()
        mock.transcriptionSequence = []

        let stream = try await mock.startRecognizing()
        var received: [String] = []
        for try await text in stream {
            received.append(text)
        }

        XCTAssertTrue(received.isEmpty)
    }

    // MARK: - Stop Recognizing

    func testStopRecognizingCallsDelegate() {
        let mock = MockSpeechRecognizer()
        mock.stopRecognizing()
        XCTAssertTrue(mock.stopRecognizingCalled)
    }

    // MARK: - VoiceError

    func testVoiceErrorEquality() {
        XCTAssertEqual(VoiceError.recognizerUnavailable, VoiceError.recognizerUnavailable)
        XCTAssertEqual(VoiceError.microphonePermissionDenied, VoiceError.microphonePermissionDenied)
        XCTAssertEqual(VoiceError.speechPermissionDenied, VoiceError.speechPermissionDenied)
        XCTAssertEqual(VoiceError.alreadyRecording, VoiceError.alreadyRecording)
        XCTAssertNotEqual(VoiceError.recognizerUnavailable, VoiceError.alreadyRecording)
    }

    func testVoiceErrorDescriptions() {
        XCTAssertNotNil(VoiceError.recognizerUnavailable.errorDescription)
        XCTAssertNotNil(VoiceError.microphonePermissionDenied.errorDescription)
        XCTAssertNotNil(VoiceError.speechPermissionDenied.errorDescription)
        XCTAssertNotNil(VoiceError.audioSessionFailed("test").errorDescription)
        XCTAssertNotNil(VoiceError.recognitionFailed("test").errorDescription)
        XCTAssertNotNil(VoiceError.alreadyRecording.errorDescription)
    }

    func testVoiceErrorAudioSessionContainsReason() {
        let reason = "device busy"
        let error = VoiceError.audioSessionFailed(reason)
        XCTAssertTrue(error.errorDescription?.contains(reason) == true)
    }

    func testVoiceErrorRecognitionFailedContainsReason() {
        let reason = "network error"
        let error = VoiceError.recognitionFailed(reason)
        XCTAssertTrue(error.errorDescription?.contains(reason) == true)
    }

    // MARK: - SpeechAuthStatus

    func testSpeechAuthStatusEquality() {
        XCTAssertEqual(SpeechAuthStatus.authorized, SpeechAuthStatus.authorized)
        XCTAssertEqual(SpeechAuthStatus.denied, SpeechAuthStatus.denied)
        XCTAssertNotEqual(SpeechAuthStatus.authorized, SpeechAuthStatus.denied)
    }
}
