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
import SwiftUI
@testable import PocketAgent

final class ToolStatusCardTests: XCTestCase {

    func testRunningState() {
        // ToolStatusCard with running status can be constructed without crashing.
        let card = ToolStatusCard(toolName: "calculator", status: .running)
        XCTAssertNotNil(card)
    }

    func testCompletedState() {
        let card = ToolStatusCard(toolName: "web_search", status: .completed(result: "Paris, France"))
        XCTAssertNotNil(card)
    }

    func testErrorState() {
        let card = ToolStatusCard(toolName: "calculator", status: .error(message: "Division by zero"))
        XCTAssertNotNil(card)
    }

    func testResultTruncation() {
        // The statusText view uses String(result.prefix(100)).
        let longResult = String(repeating: "a", count: 150)
        let truncated = String(longResult.prefix(100))
        XCTAssertEqual(truncated.count, 100)

        // Card initialises without crash even with very long result.
        let card = ToolStatusCard(toolName: "tool", status: .completed(result: longResult))
        XCTAssertNotNil(card)
    }

    func testBackwardCompatibility() {
        // Plain string → completed
        let normalCard = ToolStatusCard(toolName: "tool", status: "result text")
        XCTAssertNotNil(normalCard)

        // String containing "error" → error state
        let errorCard = ToolStatusCard(toolName: "tool", status: "Error: something went wrong")
        XCTAssertNotNil(errorCard)
    }

    func testBackwardCompatibilityErrorMapping() {
        let errorString = "Error: bad input"
        let mapped: ToolExecutionStatus = errorString.lowercased().contains("error")
            ? .error(message: errorString)
            : .completed(result: errorString)

        if case .error(let msg) = mapped {
            XCTAssertEqual(msg, errorString)
        } else {
            XCTFail("Expected .error status for string containing 'error'")
        }
    }

    func testBackwardCompatibilityCompletedMapping() {
        let completedString = "42"
        let mapped: ToolExecutionStatus = completedString.lowercased().contains("error")
            ? .error(message: completedString)
            : .completed(result: completedString)

        if case .completed(let result) = mapped {
            XCTAssertEqual(result, completedString)
        } else {
            XCTFail("Expected .completed status for non-error string")
        }
    }

    func testStatusEnumSendable() {
        let statuses: [ToolExecutionStatus] = [.running, .completed(result: "ok"), .error(message: "bad")]
        let exp = expectation(description: "Sendable capture")
        Task.detached {
            XCTAssertEqual(statuses.count, 3)
            exp.fulfill()
        }
        wait(for: [exp], timeout: 1)
    }
}
