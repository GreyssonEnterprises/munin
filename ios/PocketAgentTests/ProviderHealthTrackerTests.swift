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
import GRDB
@testable import PocketAgent

// MARK: - HealthAware Mock Provider

/// A mock provider that can be configured to succeed or fail for health tracking tests.
private final class HealthMockProvider: LLMProvider, @unchecked Sendable {
    var chunksToEmit: [StreamChunk] = [.text("Hello"), .finished]
    var errorToThrow: Error?
    var callCount = 0
    var delayMs: UInt64 = 1

    var supportsVision: Bool { false }

    func sendMessage(
        messages: [Message],
        tools: [ToolDefinition],
        config: LLMRequestConfig
    ) -> AsyncThrowingStream<StreamChunk, Error> {
        callCount += 1
        let chunks = chunksToEmit
        let error = errorToThrow
        let delay = delayMs
        return AsyncThrowingStream { continuation in
            Task {
                if let error {
                    continuation.finish(throwing: error)
                    return
                }
                try? await Task.sleep(nanoseconds: delay * 1_000_000)
                for chunk in chunks {
                    continuation.yield(chunk)
                }
                continuation.finish()
            }
        }
    }

    func listModels() async throws -> [LLMModel] {
        [LLMModel(id: "mock-1", name: "Mock", contextWindow: 4096)]
    }
}

// MARK: - ProviderHealthTrackerTests

final class ProviderHealthTrackerTests: XCTestCase {

    private var dbQueue: DatabaseQueue!
    private var store: ProviderHealthStore!
    private var tracker: ProviderHealthTracker!

    override func setUp() async throws {
        try await super.setUp()
        dbQueue = try DatabaseQueue()
        var migrator = DatabaseMigrator()
        AppDatabase.registerMigrations(&migrator)
        try migrator.migrate(dbQueue)
        store = ProviderHealthStore(dbQueue: dbQueue)
        tracker = ProviderHealthTracker(healthStore: store)
    }

    override func tearDown() async throws {
        tracker = nil
        store = nil
        dbQueue = nil
        try await super.tearDown()
    }

    // MARK: - Health Status via Config

    func testStatus_healthyWhenAllSuccesses() {
        let health = ProviderHealth(providerId: "test", successCount: 10, failureCount: 0)
        XCTAssertEqual(health.status(config: .default), .healthy)
    }

    func testStatus_healthyWhenBelowMinSampleSize() {
        // Only 2 total requests, below default minSampleSize of 3
        let health = ProviderHealth(providerId: "test", successCount: 1, failureCount: 1)
        XCTAssertEqual(health.status(config: .default), .healthy)
    }

    func testStatus_degradedWhenBelowDegradedThreshold() {
        // 7 success, 3 failure = 70% success rate, below 80% degraded threshold
        let health = ProviderHealth(providerId: "test", successCount: 7, failureCount: 3)
        XCTAssertEqual(health.status(config: .default), .degraded)
    }

    func testStatus_unhealthyWhenBelowUnhealthyThreshold() {
        // 3 success, 4 failure = 43% success rate, below 50% unhealthy threshold
        let health = ProviderHealth(providerId: "test", successCount: 3, failureCount: 4)
        XCTAssertEqual(health.status(config: .default), .unhealthy)
    }

    func testHealthScore_perfectWhenNoRequests() {
        let health = ProviderHealth(providerId: "test")
        XCTAssertEqual(health.healthScore, 1.0)
    }

    func testHealthScore_calculatesCorrectly() {
        let health = ProviderHealth(providerId: "test", successCount: 8, failureCount: 2)
        XCTAssertEqual(health.healthScore, 0.8, accuracy: 0.001)
    }

    // MARK: - Custom Config Thresholds

    func testCustomThresholds() {
        let strict = ProviderHealthConfig(
            degradedThreshold: 0.95,
            unhealthyThreshold: 0.8,
            timeoutMs: 15_000,
            minSampleSize: 5
        )
        // 9/10 = 90%, below 95% degraded threshold
        let health = ProviderHealth(providerId: "test", successCount: 9, failureCount: 1)
        XCTAssertEqual(health.status(config: strict), .degraded)
    }

    // MARK: - Store Recording

    func testRecordSuccess_updatesMetrics() async throws {
        try await store.recordSuccess(providerId: "openai", latencyMs: 500)
        let health = try await store.fetchByProvider("openai")
        XCTAssertNotNil(health)
        XCTAssertEqual(health?.successCount, 1)
        XCTAssertEqual(health?.failureCount, 0)
    }

    func testRecordFailure_incrementsFailureCount() async throws {
        try await store.recordSuccess(providerId: "openai", latencyMs: 100)
        try await store.recordFailure(providerId: "openai", error: ProviderError.rateLimited)
        try await store.recordFailure(providerId: "openai", error: ProviderError.rateLimited)

        let health = try await store.fetchByProvider("openai")
        XCTAssertEqual(health?.failureCount, 2)
        XCTAssertEqual(health?.successCount, 1)
    }

    func testRecordAttempt_createsRecordIfNotExists() async throws {
        try await store.recordAttempt(providerId: "new-provider", success: true)
        let health = try await store.fetchByProvider("new-provider")
        XCTAssertNotNil(health)
        XCTAssertEqual(health?.successCount, 1)
        XCTAssertEqual(health?.failureCount, 0)
    }

    func testReset_clearsAllMetrics() async throws {
        try await store.recordSuccess(providerId: "openai", latencyMs: 500)
        try await store.recordFailure(providerId: "openai", error: ProviderError.rateLimited)
        await tracker.reset(providerId: "openai")
        let health = try await store.fetchByProvider("openai")
        XCTAssertNil(health)
    }

    // MARK: - Tracker Actor

    func testTracker_shouldFallback_falseWhenHealthy() async {
        try? await store.recordSuccess(providerId: "openai", latencyMs: 200)
        let should = await tracker.shouldFallback(providerId: "openai")
        XCTAssertFalse(should)
    }

    func testTracker_shouldFallback_trueWhenUnhealthy() async {
        // Create enough failures to make unhealthy (below 50% with >= 3 samples)
        for _ in 0..<3 {
            try? await store.recordFailure(providerId: "openai", error: ProviderError.serverError(500))
        }
        let should = await tracker.shouldFallback(providerId: "openai")
        XCTAssertTrue(should)
    }

    func testTracker_status_healthyByDefault() async {
        let status = await tracker.status(for: "nonexistent")
        XCTAssertEqual(status, .healthy)
    }

    // MARK: - HealthAwareLLMProvider Decorator

    func testSendMessage_tracksSuccessLatency() async throws {
        let mockProvider = HealthMockProvider()
        let decorator = HealthAwareLLMProvider(
            primary: mockProvider,
            primaryId: "test-provider",
            healthTracker: tracker
        )

        let stream = decorator.sendMessage(messages: [], tools: [], config: LLMRequestConfig())
        for try await _ in stream {}

        XCTAssertEqual(mockProvider.callCount, 1)

        // Give the fire-and-forget health recording a moment to complete
        try await Task.sleep(nanoseconds: 100_000_000)

        let health = try await store.fetchByProvider("test-provider")
        XCTAssertNotNil(health)
        XCTAssertEqual(health?.successCount, 1)
        XCTAssertEqual(health?.failureCount, 0)
    }

    func testSendMessage_tracksFailure() async throws {
        let mockProvider = HealthMockProvider()
        mockProvider.errorToThrow = ProviderError.serverError(500)

        let decorator = HealthAwareLLMProvider(
            primary: mockProvider,
            primaryId: "test-provider",
            healthTracker: tracker
        )

        let stream = decorator.sendMessage(messages: [], tools: [], config: LLMRequestConfig())
        do {
            for try await _ in stream {}
            XCTFail("Expected error")
        } catch {
            // Expected
        }

        try await Task.sleep(nanoseconds: 100_000_000)

        let health = try await store.fetchByProvider("test-provider")
        XCTAssertNotNil(health)
        XCTAssertEqual(health?.failureCount, 1)
    }

    func testSendMessage_fallbackOnUnhealthy() async throws {
        // Make primary unhealthy (0% success rate, >= 3 samples)
        for _ in 0..<3 {
            try await store.recordFailure(providerId: "primary", error: ProviderError.serverError(500))
        }

        let primaryMock = HealthMockProvider()
        let fallbackMock = HealthMockProvider()
        fallbackMock.chunksToEmit = [.text("Fallback response"), .finished]

        let decorator = HealthAwareLLMProvider(
            primary: primaryMock,
            primaryId: "primary",
            fallback: fallbackMock,
            fallbackId: "fallback",
            healthTracker: tracker
        )

        let stream = decorator.sendMessage(messages: [], tools: [], config: LLMRequestConfig())
        for try await _ in stream {}

        // Primary should NOT have been called
        XCTAssertEqual(primaryMock.callCount, 0)
        // Fallback should have been called
        XCTAssertEqual(fallbackMock.callCount, 1)
    }

    func testSendMessage_fallbackInjectsNotice() async throws {
        for _ in 0..<3 {
            try await store.recordFailure(providerId: "primary", error: ProviderError.serverError(500))
        }

        let primaryMock = HealthMockProvider()
        let fallbackMock = HealthMockProvider()

        let decorator = HealthAwareLLMProvider(
            primary: primaryMock,
            primaryId: "primary",
            fallback: fallbackMock,
            fallbackId: "fallback",
            healthTracker: tracker
        )

        let stream = decorator.sendMessage(messages: [], tools: [], config: LLMRequestConfig())
        var texts: [String] = []
        for try await chunk in stream {
            if case .text(let t) = chunk { texts.append(t) }
        }

        XCTAssertTrue(texts.first?.contains("fallback") ?? false)
    }

    func testSendMessage_noFallbackConfigured_attemptsAnyway() async throws {
        for _ in 0..<3 {
            try await store.recordFailure(providerId: "primary", error: ProviderError.serverError(500))
        }

        let primaryMock = HealthMockProvider()

        let decorator = HealthAwareLLMProvider(
            primary: primaryMock,
            primaryId: "primary",
            healthTracker: tracker
        )

        let stream = decorator.sendMessage(messages: [], tools: [], config: LLMRequestConfig())
        for try await _ in stream {}

        // Should still attempt primary when no fallback is configured
        XCTAssertEqual(primaryMock.callCount, 1)
    }

    func testListModels_delegatesToPrimary() async throws {
        let mockProvider = HealthMockProvider()
        let decorator = HealthAwareLLMProvider(
            primary: mockProvider,
            primaryId: "test",
            healthTracker: tracker
        )

        let models = try await decorator.listModels()
        XCTAssertEqual(models.count, 1)
        XCTAssertEqual(models.first?.id, "mock-1")
    }

    // MARK: - Store CRUD

    func testUpsert_createsAndUpdates() async throws {
        var health = ProviderHealth(providerId: "test", successCount: 5)
        try await store.upsert(health)

        health.successCount = 10
        try await store.upsert(health)

        let fetched = try await store.fetchByProvider("test")
        XCTAssertEqual(fetched?.successCount, 10)
    }

    func testDelete_removesRecord() async throws {
        try await store.upsert(ProviderHealth(providerId: "test"))
        try await store.delete(providerId: "test")
        let fetched = try await store.fetchByProvider("test")
        XCTAssertNil(fetched)
    }

    // MARK: - ProviderError timeout

    func testProviderError_timeout_description() {
        let error = ProviderError.timeout(30)
        XCTAssertEqual(error.errorDescription, "Request timed out after 30 seconds")
    }

    // MARK: - ProviderHealthConfig defaults

    func testHealthConfig_defaults() {
        let config = ProviderHealthConfig.default
        XCTAssertEqual(config.degradedThreshold, 0.8)
        XCTAssertEqual(config.unhealthyThreshold, 0.5)
        XCTAssertEqual(config.timeoutMs, 30_000)
        XCTAssertEqual(config.minSampleSize, 3)
    }
}
