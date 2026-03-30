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

final class ContextManagerTests: XCTestCase {

    // MARK: - Token Estimation

    func testEstimateTokensEmpty() {
        XCTAssertEqual(ContextManager.estimateTokens(""), 1, "Empty string should return minimum of 1")
    }

    func testEstimateTokensSingleWord() {
        // "Hello" = 5 chars → (5+3)/4 = 2 tokens
        XCTAssertEqual(ContextManager.estimateTokens("Hello"), 2)
    }

    func testEstimateTokensApproximation() {
        // 40 chars → (40+3)/4 = 10 tokens
        let text = String(repeating: "a", count: 40)
        XCTAssertEqual(ContextManager.estimateTokens(text), 10)
    }

    func testEstimateTokensMinimumIsOne() {
        // Even a 1-char string should return at least 1
        XCTAssertGreaterThanOrEqual(ContextManager.estimateTokens("x"), 1)
    }

    // MARK: - History Trimming

    private func makeMessage(role: Message.Role = .user, content: String, conversationId: String = "conv1") -> Message {
        Message(conversationId: conversationId, role: role, content: content)
    }

    func testTrimHistoryEmptyInput() {
        let result = ContextManager.trimHistory(messages: [], maxTokens: 1000, reserveForResponse: 200)
        XCTAssertTrue(result.isEmpty)
    }

    func testTrimHistoryAlwaysKeepsLastMessage() {
        let messages = [
            makeMessage(content: "First"),
            makeMessage(content: "Second"),
            makeMessage(content: "Last")
        ]
        // Tiny budget that can only fit one message.
        let result = ContextManager.trimHistory(messages: messages, maxTokens: 5, reserveForResponse: 0)
        XCTAssertFalse(result.isEmpty, "Should always keep at least the last message")
        XCTAssertEqual(result.last?.content, "Last")
    }

    func testTrimHistoryDropsOldestFirst() {
        let messages = [
            makeMessage(content: "A"),
            makeMessage(content: "B"),
            makeMessage(content: "C"),
            makeMessage(content: "D")
        ]
        // Provide a budget that fits only the last two messages.
        let costOfOne = ContextManager.estimateTokens(for: messages[0])
        let budgetForTwo = costOfOne * 2

        let result = ContextManager.trimHistory(
            messages: messages,
            maxTokens: budgetForTwo,
            reserveForResponse: 0
        )
        // The oldest messages (A, B) should be dropped; C and D kept.
        let contents = result.compactMap(\.content)
        XCTAssertFalse(contents.contains("A"), "Oldest message A should be dropped")
        XCTAssertFalse(contents.contains("B"), "Old message B should be dropped")
        XCTAssertTrue(contents.contains("D"), "Most recent message D should be kept")
    }

    func testTrimHistoryFitsAllIfBudgetIsLarge() {
        let messages = (1...5).map { makeMessage(content: "Message \($0)") }
        let result = ContextManager.trimHistory(messages: messages, maxTokens: 10_000, reserveForResponse: 100)
        XCTAssertEqual(result.count, 5, "All messages should fit in a large budget")
    }

    func testTrimHistoryReserveReducesBudget() {
        let messages = [
            makeMessage(content: "A"),
            makeMessage(content: "B"),
            makeMessage(content: "C")
        ]
        let costPerMessage = ContextManager.estimateTokens(for: messages[0])
        // Budget enough for all three, minus a reserve that eats all but one.
        let maxTokens = costPerMessage * 3
        let reserve = costPerMessage * 2

        let result = ContextManager.trimHistory(
            messages: messages,
            maxTokens: maxTokens,
            reserveForResponse: reserve
        )
        // Only the last message should fit.
        XCTAssertEqual(result.last?.content, "C")
    }

    // MARK: - Context Building

    func testBuildContextIncludesSystemPrompt() {
        let messages = [makeMessage(role: .user, content: "Hello")]
        let context = ContextManager.buildContext(
            systemPrompt: "You are helpful.",
            conversationHistory: messages,
            tools: [],
            maxContextTokens: 10_000,
            responseReserve: 500
        )
        let roles = context.map(\.role)
        XCTAssertTrue(roles.contains(.system), "System prompt should appear as a system message")
        XCTAssertEqual(context.first?.role, .system)
        XCTAssertEqual(context.first?.content, "You are helpful.")
    }

    func testBuildContextOmitsSystemPromptWhenEmpty() {
        let messages = [makeMessage(role: .user, content: "Hello")]
        let context = ContextManager.buildContext(
            systemPrompt: "",
            conversationHistory: messages,
            tools: [],
            maxContextTokens: 10_000,
            responseReserve: 500
        )
        XCTAssertFalse(context.map(\.role).contains(.system), "No system message should appear for empty prompt")
    }

    func testBuildContextPreservesConversationOrder() {
        let messages = [
            makeMessage(role: .user, content: "Hello"),
            makeMessage(role: .assistant, content: "Hi there"),
            makeMessage(role: .user, content: "How are you?")
        ]
        let context = ContextManager.buildContext(
            systemPrompt: "Sys",
            conversationHistory: messages,
            tools: [],
            maxContextTokens: 10_000,
            responseReserve: 100
        )
        // First should be system, then user, assistant, user in order.
        XCTAssertEqual(context.first?.role, .system)
        let nonSystem = context.filter { $0.role != .system }
        XCTAssertEqual(nonSystem[0].content, "Hello")
        XCTAssertEqual(nonSystem[1].content, "Hi there")
        XCTAssertEqual(nonSystem[2].content, "How are you?")
    }

    func testBuildContextTruncatesWhenOverBudget() {
        // Create a long history that won't fit in a tiny context window.
        let messages = (1...20).map { makeMessage(content: String(repeating: "word ", count: 50) + "\($0)") }
        let context = ContextManager.buildContext(
            systemPrompt: "",
            conversationHistory: messages,
            tools: [],
            maxContextTokens: 100,
            responseReserve: 50
        )
        XCTAssertLessThan(context.count, messages.count, "Context should be truncated to fit the budget")
        // The most recent message should always be present.
        XCTAssertEqual(context.last?.content, messages.last?.content)
    }
}
