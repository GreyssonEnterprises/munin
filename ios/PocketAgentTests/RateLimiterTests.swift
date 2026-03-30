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

final class RateLimiterTests: XCTestCase {

    // MARK: - Within Limit

    func testCallsWithinLimitSucceed() async throws {
        let limiter = RateLimiter(defaultConfig: .init(maxCalls: 5, windowSeconds: 60))
        for _ in 0..<5 {
            try await limiter.checkAndRecord(tool: "calc")
        }
        // No throw = pass
    }

    func testFirstCallAlwaysSucceeds() async throws {
        let limiter = RateLimiter()
        try await limiter.checkAndRecord(tool: "any_tool")
    }

    // MARK: - Exceeding Limit

    func testExceedingLimitThrows() async throws {
        let limiter = RateLimiter(defaultConfig: .init(maxCalls: 3, windowSeconds: 60))
        for _ in 0..<3 {
            try await limiter.checkAndRecord(tool: "search")
        }
        do {
            try await limiter.checkAndRecord(tool: "search")
            XCTFail("Expected RateLimitError.exceeded to be thrown")
        } catch let error as RateLimitError {
            guard case .exceeded(let tool, let limit, _) = error else {
                return XCTFail("Unexpected error case: \(error)")
            }
            XCTAssertEqual(tool, "search")
            XCTAssertEqual(limit, 3)
        }
    }

    func testExceededErrorCarriesCorrectToolName() async throws {
        let limiter = RateLimiter(defaultConfig: .init(maxCalls: 1, windowSeconds: 60))
        try await limiter.checkAndRecord(tool: "web_search")
        do {
            try await limiter.checkAndRecord(tool: "web_search")
            XCTFail("Expected throw")
        } catch let error as RateLimitError {
            if case .exceeded(let tool, _, _) = error {
                XCTAssertEqual(tool, "web_search")
            } else {
                XCTFail("Wrong error case")
            }
        }
    }

    // MARK: - Reset

    func testResetClearsHistory() async throws {
        let limiter = RateLimiter(defaultConfig: .init(maxCalls: 2, windowSeconds: 60))
        try await limiter.checkAndRecord(tool: "calc")
        try await limiter.checkAndRecord(tool: "calc")
        // At limit — next call would throw.
        await limiter.reset()
        // Should succeed after reset.
        do {
            try await limiter.checkAndRecord(tool: "calc")
        } catch {
            XCTFail("Unexpected error after reset: \(error)")
        }
    }

    func testResetOnEmptyHistoryDoesNotCrash() async {
        let limiter = RateLimiter()
        await limiter.reset()
    }

    // MARK: - Per-Tool Config

    func testPerToolConfigOverridesDefault() async throws {
        let limiter = RateLimiter(
            defaultConfig: .init(maxCalls: 20, windowSeconds: 60),
            toolConfigs: ["restricted": .init(maxCalls: 2, windowSeconds: 60)]
        )
        try await limiter.checkAndRecord(tool: "restricted")
        try await limiter.checkAndRecord(tool: "restricted")
        do {
            try await limiter.checkAndRecord(tool: "restricted")
            XCTFail("Expected throw for restricted tool")
        } catch is RateLimitError {
            // Expected
        }
        // Generic tool should still have 20 calls available.
        for _ in 0..<10 {
            try await limiter.checkAndRecord(tool: "generic")
        }
    }

    func testNetworkConfigUsedForWebSearch() async throws {
        // Mimic the default ToolRegistry configuration.
        let limiter = RateLimiter(
            defaultConfig: .generic,
            toolConfigs: ["web_search": .network]
        )
        // web_search limit is 5; exhaust it.
        for _ in 0..<5 {
            try await limiter.checkAndRecord(tool: "web_search")
        }
        do {
            try await limiter.checkAndRecord(tool: "web_search")
            XCTFail("Expected RateLimitError to be thrown")
        } catch let error as RateLimitError {
            guard case RateLimitError.exceeded(_, let limit, _) = error else {
                return XCTFail("Expected RateLimitError.exceeded")
            }
            XCTAssertEqual(limit, RateLimiter.Config.network.maxCalls)
        } catch {
            XCTFail("Unexpected error type: \(error)")
        }
    }

    func testGenericConfigDefaultValues() {
        XCTAssertEqual(RateLimiter.Config.generic.maxCalls, 20)
        XCTAssertEqual(RateLimiter.Config.generic.windowSeconds, 60)
    }

    func testNetworkConfigDefaultValues() {
        XCTAssertEqual(RateLimiter.Config.network.maxCalls, 5)
        XCTAssertEqual(RateLimiter.Config.network.windowSeconds, 60)
    }

    // MARK: - Call Count

    func testCallCountReflectsRecordedCalls() async throws {
        let limiter = RateLimiter(defaultConfig: .init(maxCalls: 10, windowSeconds: 60))
        for _ in 0..<3 {
            try await limiter.checkAndRecord(tool: "counter")
        }
        let count = await limiter.callCount(for: "counter")
        XCTAssertEqual(count, 3)
    }

    func testCallCountIsZeroBeforeAnyCall() async {
        let limiter = RateLimiter()
        let count = await limiter.callCount(for: "unused")
        XCTAssertEqual(count, 0)
    }

    // MARK: - Independent Tool Tracking

    func testDifferentToolsHaveIndependentCounts() async throws {
        let limiter = RateLimiter(defaultConfig: .init(maxCalls: 2, windowSeconds: 60))
        try await limiter.checkAndRecord(tool: "tool_a")
        try await limiter.checkAndRecord(tool: "tool_a")
        // tool_a is at limit, but tool_b should still have headroom.
        try await limiter.checkAndRecord(tool: "tool_b")
    }

    // MARK: - Error Description

    func testRateLimitErrorDescription() {
        let error = RateLimitError.exceeded(tool: "my_tool", limit: 5, windowSeconds: 60)
        let desc = error.errorDescription ?? ""
        XCTAssertTrue(desc.contains("my_tool"))
        XCTAssertTrue(desc.contains("5"))
    }
}
