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

// MARK: - Swift 6 Concurrency Helper

private actor CallCounter {
    private(set) var count = 0
    func increment() { count += 1 }
}

final class ErrorRecoveryTests: XCTestCase {

    // MARK: - Strategy Classification

    func testRateLimitedStrategy() {
        let strategy = ErrorRecovery.strategy(for: ProviderError.rateLimited)
        if case .retry(let maxAttempts) = strategy {
            XCTAssertEqual(maxAttempts, 3)
        } else {
            XCTFail("Expected .retry(3) for rateLimited, got \(strategy)")
        }
    }

    func testInvalidAPIKeyStrategy() {
        let strategy = ErrorRecovery.strategy(for: ProviderError.invalidAPIKey)
        if case .abort(let reason) = strategy {
            XCTAssertFalse(reason.isEmpty)
        } else {
            XCTFail("Expected .abort for invalidAPIKey, got \(strategy)")
        }
    }

    func testServerErrorStrategy() {
        let strategy = ErrorRecovery.strategy(for: ProviderError.serverError(500))
        if case .retry(let maxAttempts) = strategy {
            XCTAssertEqual(maxAttempts, 2)
        } else {
            XCTFail("Expected .retry(2) for serverError(500), got \(strategy)")
        }
    }

    func testServer502Strategy() {
        let strategy = ErrorRecovery.strategy(for: ProviderError.serverError(502))
        if case .retry(let maxAttempts) = strategy {
            XCTAssertEqual(maxAttempts, 2)
        } else {
            XCTFail("Expected .retry(2) for serverError(502), got \(strategy)")
        }
    }

    func testServer4xxAborts() {
        let strategy = ErrorRecovery.strategy(for: ProviderError.serverError(404))
        if case .abort = strategy {
            // correct — non-5xx errors abort
        } else {
            XCTFail("Expected .abort for serverError(404), got \(strategy)")
        }
    }

    func testNetworkErrorStrategy() {
        let urlError = URLError(.notConnectedToInternet)
        let strategy = ErrorRecovery.strategy(for: ProviderError.networkError(urlError))
        if case .retry(let maxAttempts) = strategy {
            XCTAssertEqual(maxAttempts, 2)
        } else {
            XCTFail("Expected .retry(2) for networkError, got \(strategy)")
        }
    }

    // MARK: - Backoff Delay

    func testBackoffDelayIncreases() {
        // Attempt 0 expected ~300ms, attempt 2 expected ~1200ms.
        // Jitter 0.8–1.2 means ranges don't overlap; compare averages.
        var attempt0Total = 0.0
        var attempt2Total = 0.0
        let samples = 100
        for _ in 0..<samples {
            let d0 = ErrorRecovery.backoffDelay(attempt: 0)
            let d2 = ErrorRecovery.backoffDelay(attempt: 2)
            let (s0, a0) = d0.components
            let (s2, a2) = d2.components
            attempt0Total += Double(s0) * 1000 + Double(a0) / 1_000_000_000_000_000
            attempt2Total += Double(s2) * 1000 + Double(a2) / 1_000_000_000_000_000
        }
        XCTAssertLessThan(attempt0Total / Double(samples), attempt2Total / Double(samples))
    }

    func testBackoffDelayMaxCap() {
        // At attempt 10, exponential = 300 * 2^10 capped at 10_000ms.
        // Max with jitter = 10_000 * 1.2 = 12_000ms.
        for _ in 0..<20 {
            let delay = ErrorRecovery.backoffDelay(attempt: 10)
            let (secs, atto) = delay.components
            let ms = Double(secs) * 1000 + Double(atto) / 1_000_000_000_000_000
            XCTAssertLessThanOrEqual(ms, 12_000)
        }
    }

    // MARK: - executeWithRetry

    func testRetrySucceedsOnSecondAttempt() async throws {
        let counter = CallCounter()
        let result = try await ErrorRecovery.executeWithRetry(maxAttempts: 3) {
            await counter.increment()
            let count = await counter.count
            if count == 1 {
                throw ProviderError.networkError(URLError(.timedOut))
            }
            return "success"
        }
        XCTAssertEqual(result, "success")
        let finalCount = await counter.count
        XCTAssertEqual(finalCount, 2)
    }

    func testAbortDoesNotRetry() async throws {
        let counter = CallCounter()
        do {
            _ = try await ErrorRecovery.executeWithRetry(maxAttempts: 3) {
                await counter.increment()
                throw ProviderError.invalidAPIKey
            }
            XCTFail("Should have thrown")
        } catch {
            // Expected — invalidAPIKey aborts immediately
        }
        let finalCount = await counter.count
        XCTAssertEqual(finalCount, 1)
    }

    func testExhaustsAllRetries() async throws {
        let counter = CallCounter()
        do {
            _ = try await ErrorRecovery.executeWithRetry(maxAttempts: 2) {
                await counter.increment()
                throw ProviderError.networkError(URLError(.timedOut))
            }
            XCTFail("Should have thrown")
        } catch {
            // Expected
        }
        let finalCount = await counter.count
        XCTAssertEqual(finalCount, 2)
    }
}
