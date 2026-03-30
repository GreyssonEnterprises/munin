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

// MARK: - NetworkMonitorTests

final class NetworkMonitorTests: XCTestCase {

    func testInitialStateIsConnected() async {
        let monitor = NetworkMonitor()
        let connected = await monitor.isConnected
        // Default before start() should be true (optimistic).
        XCTAssertTrue(connected)
    }

    func testInitialPathStatusIsSatisfied() async {
        let monitor = NetworkMonitor()
        let status = await monitor.pathStatus
        XCTAssertEqual(status, .satisfied)
    }

    func testStartAndStopDoNotCrash() async {
        let monitor = NetworkMonitor()
        await monitor.start()
        await monitor.stop()
    }

    func testMultipleStopCallsDoNotCrash() async {
        let monitor = NetworkMonitor()
        await monitor.start()
        await monitor.stop()
        await monitor.stop()
    }
}

// MARK: - OfflineQueueTests

final class OfflineQueueTests: XCTestCase {

    private var queue: OfflineQueue!

    override func setUp() async throws {
        queue = OfflineQueue()
    }

    func testEnqueueIncrementsPendingCount() async {
        await queue.enqueue(QueuedMessage(conversationId: "c1", text: "hello"))
        let count = await queue.pendingCount
        XCTAssertEqual(count, 1)
    }

    func testEnqueueMultiple() async {
        await queue.enqueue(QueuedMessage(conversationId: "c1", text: "a"))
        await queue.enqueue(QueuedMessage(conversationId: "c1", text: "b"))
        await queue.enqueue(QueuedMessage(conversationId: "c1", text: "c"))
        let count = await queue.pendingCount
        XCTAssertEqual(count, 3)
    }

    func testDequeueReturnsFirstEnqueued() async {
        await queue.enqueue(QueuedMessage(conversationId: "c1", text: "first"))
        await queue.enqueue(QueuedMessage(conversationId: "c1", text: "second"))
        let msg = await queue.dequeue()
        XCTAssertEqual(msg?.text, "first")
    }

    func testDequeueDecrementsPendingCount() async {
        await queue.enqueue(QueuedMessage(conversationId: "c1", text: "msg"))
        _ = await queue.dequeue()
        let count = await queue.pendingCount
        XCTAssertEqual(count, 0)
    }

    func testDequeueFromEmptyQueueReturnsNil() async {
        let msg = await queue.dequeue()
        XCTAssertNil(msg)
    }

    func testHasPendingMessagesWhenNotEmpty() async {
        await queue.enqueue(QueuedMessage(conversationId: "c1", text: "msg"))
        let hasPending = await queue.hasPendingMessages
        XCTAssertTrue(hasPending)
    }

    func testHasPendingMessagesIsFalseWhenEmpty() async {
        let hasPending = await queue.hasPendingMessages
        XCTAssertFalse(hasPending)
    }

    func testPeekDoesNotRemoveMessages() async {
        await queue.enqueue(QueuedMessage(conversationId: "c1", text: "a"))
        await queue.enqueue(QueuedMessage(conversationId: "c1", text: "b"))
        let peeked = await queue.peek()
        XCTAssertEqual(peeked.count, 2)
        let count = await queue.pendingCount
        XCTAssertEqual(count, 2)
    }

    func testPeekOrderMatchesEnqueueOrder() async {
        await queue.enqueue(QueuedMessage(conversationId: "c1", text: "first"))
        await queue.enqueue(QueuedMessage(conversationId: "c1", text: "second"))
        let peeked = await queue.peek()
        XCTAssertEqual(peeked[0].text, "first")
        XCTAssertEqual(peeked[1].text, "second")
    }

    func testRemoveByIdRemovesCorrectMessage() async {
        let msg1 = QueuedMessage(id: "id-1", conversationId: "c1", text: "a")
        let msg2 = QueuedMessage(id: "id-2", conversationId: "c1", text: "b")
        await queue.enqueue(msg1)
        await queue.enqueue(msg2)
        await queue.remove(id: "id-1")
        let peeked = await queue.peek()
        XCTAssertEqual(peeked.count, 1)
        XCTAssertEqual(peeked[0].id, "id-2")
    }

    func testRemoveNonExistentIdDoesNothing() async {
        await queue.enqueue(QueuedMessage(conversationId: "c1", text: "msg"))
        await queue.remove(id: "nonexistent")
        let count = await queue.pendingCount
        XCTAssertEqual(count, 1)
    }

    func testClearRemovesAllMessages() async {
        await queue.enqueue(QueuedMessage(conversationId: "c1", text: "a"))
        await queue.enqueue(QueuedMessage(conversationId: "c1", text: "b"))
        await queue.clear()
        let count = await queue.pendingCount
        XCTAssertEqual(count, 0)
    }

    func testQueuedMessageIdIsUniqueByDefault() async {
        let msg1 = QueuedMessage(conversationId: "c1", text: "a")
        let msg2 = QueuedMessage(conversationId: "c1", text: "b")
        XCTAssertNotEqual(msg1.id, msg2.id)
    }

    func testQueuedMessageTimestampIsRecent() {
        let msg = QueuedMessage(conversationId: "c1", text: "a")
        XCTAssertLessThan(Date().timeIntervalSince(msg.queuedAt), 1.0)
    }
}

// MARK: - ToolResultCacheTests

final class ToolResultCacheTests: XCTestCase {

    private var cache: ToolResultCache!

    override func setUp() async throws {
        cache = ToolResultCache()
    }

    func testStoreAndRetrieve() async {
        await cache.store(toolName: "web_search", arguments: #"{"query":"test"}"#, result: "result1")
        let retrieved = await cache.result(for: "web_search", arguments: #"{"query":"test"}"#)
        XCTAssertEqual(retrieved, "result1")
    }

    func testMissReturnNil() async {
        let result = await cache.result(for: "web_search", arguments: #"{"query":"missing"}"#)
        XCTAssertNil(result)
    }

    func testDifferentArgumentsAreDistinct() async {
        await cache.store(toolName: "web_search", arguments: #"{"query":"a"}"#, result: "result-a")
        await cache.store(toolName: "web_search", arguments: #"{"query":"b"}"#, result: "result-b")
        let a = await cache.result(for: "web_search", arguments: #"{"query":"a"}"#)
        let b = await cache.result(for: "web_search", arguments: #"{"query":"b"}"#)
        XCTAssertEqual(a, "result-a")
        XCTAssertEqual(b, "result-b")
    }

    func testExpiredEntryReturnNil() async {
        await cache.store(toolName: "web_search", arguments: #"{"query":"old"}"#, result: "old-result")
        // Retrieve with a zero TTL — should always be expired.
        let result = await cache.result(for: "web_search", arguments: #"{"query":"old"}"#, ttl: 0)
        XCTAssertNil(result)
    }

    func testFreshEntryIsValid() async {
        await cache.store(toolName: "location", arguments: "{}", result: "lat:0,lon:0")
        let result = await cache.result(for: "location", arguments: "{}", ttl: 300)
        XCTAssertEqual(result, "lat:0,lon:0")
    }

    func testClearRemovesAllEntries() async {
        await cache.store(toolName: "web_search", arguments: "{}", result: "r")
        await cache.clear()
        let result = await cache.result(for: "web_search", arguments: "{}")
        XCTAssertNil(result)
    }

    func testIsCacheableForEligibleTool() {
        XCTAssertTrue(cache.isCacheable("web_search"))
        XCTAssertTrue(cache.isCacheable("location"))
        XCTAssertTrue(cache.isCacheable("calendar"))
        XCTAssertTrue(cache.isCacheable("contacts"))
    }

    func testIsCacheableForNonEligibleTool() {
        XCTAssertFalse(cache.isCacheable("calculator"))
        XCTAssertFalse(cache.isCacheable("reminders"))
        XCTAssertFalse(cache.isCacheable("camera_tool"))
    }

    func testEvictExpiredRemovesStaleEntries() async {
        await cache.store(toolName: "web_search", arguments: #"{"query":"stale"}"#, result: "stale")
        // Zero TTL forces eviction of this entry.
        await cache.evictExpired(ttl: 0)
        let result = await cache.result(for: "web_search", arguments: #"{"query":"stale"}"#)
        XCTAssertNil(result)
    }

    func testOverwriteExistingKey() async {
        await cache.store(toolName: "web_search", arguments: "{}", result: "v1")
        await cache.store(toolName: "web_search", arguments: "{}", result: "v2")
        let result = await cache.result(for: "web_search", arguments: "{}")
        XCTAssertEqual(result, "v2")
    }
}

// MARK: - ErrorRecoveryOfflineTests

final class ErrorRecoveryOfflineTests: XCTestCase {

    func testNotConnectedInternetReturnsQueueForRetry() {
        let error = NSError(domain: NSURLErrorDomain, code: NSURLErrorNotConnectedToInternet)
        let strategy = ErrorRecovery.strategy(for: error)
        if case .queueForRetry = strategy {
            // pass
        } else {
            XCTFail("Expected .queueForRetry, got \(strategy)")
        }
    }

    func testShouldQueueForNotConnected() {
        let error = NSError(domain: NSURLErrorDomain, code: NSURLErrorNotConnectedToInternet)
        XCTAssertTrue(ErrorRecovery.shouldQueue(error: error))
    }

    func testShouldNotQueueForOtherErrors() {
        let error = NSError(domain: NSURLErrorDomain, code: NSURLErrorTimedOut)
        XCTAssertFalse(ErrorRecovery.shouldQueue(error: error))
    }

    func testNetworkErrorStillRetriesForProviderError() {
        let error = ProviderError.networkError(NSError(domain: NSURLErrorDomain, code: NSURLErrorTimedOut))
        let strategy = ErrorRecovery.strategy(for: error)
        if case .retry(let max) = strategy {
            XCTAssertEqual(max, 2)
        } else {
            XCTFail("Expected .retry, got \(strategy)")
        }
    }

    func testRateLimitedRetries3Times() {
        let strategy = ErrorRecovery.strategy(for: ProviderError.rateLimited)
        if case .retry(let max) = strategy {
            XCTAssertEqual(max, 3)
        } else {
            XCTFail("Expected .retry(3), got \(strategy)")
        }
    }

    func testInvalidAPIKeyAborts() {
        let strategy = ErrorRecovery.strategy(for: ProviderError.invalidAPIKey)
        if case .abort = strategy {
            // pass
        } else {
            XCTFail("Expected .abort, got \(strategy)")
        }
    }

    func testBackoffDelayIsPositive() {
        for attempt in 0..<5 {
            let delay = ErrorRecovery.backoffDelay(attempt: attempt)
            XCTAssertGreaterThan(delay, .zero)
        }
    }

    func testBackoffDelayCapsAt10Seconds() {
        let delay = ErrorRecovery.backoffDelay(attempt: 20)
        // 10 seconds = 10_000_000_000 nanoseconds; with jitter max is 12s.
        XCTAssertLessThanOrEqual(delay, .seconds(12))
    }
}
