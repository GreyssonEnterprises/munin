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

// MARK: - MockLLMProvider

/// A controllable LLM provider for testing ``AgentLoop``.
final class MockLLMProvider: LLMProvider, @unchecked Sendable {

    /// Pre-defined chunks to emit on the next `sendMessage` call.
    var chunksToEmit: [StreamChunk] = [.text("Hello!"), .finished]

    /// Tracks the messages received on each call.
    var receivedMessages: [[Message]] = []

    /// Number of times `sendMessage` was called.
    var callCount: Int = 0

    func sendMessage(
        messages: [Message],
        tools: [ToolDefinition],
        config: LLMRequestConfig
    ) -> AsyncThrowingStream<StreamChunk, Error> {
        callCount += 1
        receivedMessages.append(messages)
        let chunks = self.chunksToEmit
        return AsyncThrowingStream { continuation in
            Task {
                for chunk in chunks {
                    try? await Task.sleep(nanoseconds: 1_000)  // yield to prevent tight loop
                    continuation.yield(chunk)
                }
                continuation.finish()
            }
        }
    }

    func listModels() async throws -> [LLMModel] {
        []
    }
}

// MARK: - MockAgentTool

/// A controllable tool implementation for testing tool execution.
final class MockAgentTool: AgentTool, @unchecked Sendable {
    let name: String
    let description: String = "Mock tool"
    let parametersSchema: String = "{}"
    var resultToReturn: String = "mock result"
    var executedWith: [String] = []

    init(name: String) {
        self.name = name
    }

    func execute(arguments: String) async throws -> String {
        executedWith.append(arguments)
        return resultToReturn
    }
}

// MARK: - AgentLoopTests

final class AgentLoopTests: XCTestCase {

    private var dbQueue: DatabaseQueue!
    private var conversationStore: ConversationStore!
    private var messageStore: MessageStore!

    override func setUp() async throws {
        try await super.setUp()
        dbQueue = try DatabaseQueue()
        var migrator = DatabaseMigrator()
        AppDatabase.registerMigrations(&migrator)
        try migrator.migrate(dbQueue)
        conversationStore = ConversationStore(dbQueue: dbQueue)
        messageStore = MessageStore(dbQueue: dbQueue)
    }

    override func tearDown() async throws {
        dbQueue = nil
        conversationStore = nil
        messageStore = nil
        try await super.tearDown()
    }

    // MARK: - Helpers

    private func makeConversation() async throws -> Conversation {
        let conv = Conversation(title: "Test")
        try await conversationStore.create(conv)
        return conv
    }

    private func makeLoop(provider: MockLLMProvider) -> AgentLoop {
        AgentLoop(
            provider: provider,
            conversationStore: conversationStore,
            messageStore: messageStore
        )
    }

    private func collectChunks(
        from stream: AsyncThrowingStream<StreamChunk, Error>
    ) async throws -> [StreamChunk] {
        var chunks: [StreamChunk] = []
        for try await chunk in stream {
            chunks.append(chunk)
        }
        return chunks
    }

    // MARK: - Basic Message Flow

    func testSendMessagePersistsUserMessage() async throws {
        let conv = try await makeConversation()
        let provider = MockLLMProvider()
        let loop = makeLoop(provider: provider)

        let stream = await loop.sendMessage("Hello", conversationId: conv.id, config: LLMRequestConfig())
        _ = try await collectChunks(from: stream)

        let messages = try await messageStore.fetchByConversation(conv.id)
        XCTAssertFalse(messages.isEmpty)
        XCTAssertEqual(messages.first?.role, .user)
        XCTAssertEqual(messages.first?.content, "Hello")
    }

    func testSendMessagePersistsAssistantResponse() async throws {
        let conv = try await makeConversation()
        let provider = MockLLMProvider()
        provider.chunksToEmit = [.text("World!"), .finished]
        let loop = makeLoop(provider: provider)

        let stream = await loop.sendMessage("Hi", conversationId: conv.id, config: LLMRequestConfig())
        _ = try await collectChunks(from: stream)

        let messages = try await messageStore.fetchByConversation(conv.id)
        let assistantMsg = messages.first { $0.role == .assistant }
        XCTAssertNotNil(assistantMsg)
        XCTAssertEqual(assistantMsg?.content, "World!")
    }

    func testSendMessageYieldsTextChunks() async throws {
        let conv = try await makeConversation()
        let provider = MockLLMProvider()
        provider.chunksToEmit = [.text("Part1"), .text("Part2"), .finished]
        let loop = makeLoop(provider: provider)

        let stream = await loop.sendMessage("Hi", conversationId: conv.id, config: LLMRequestConfig())
        let chunks = try await collectChunks(from: stream)

        let textChunks = chunks.compactMap { chunk -> String? in
            if case .text(let t) = chunk { return t }
            return nil
        }
        XCTAssertEqual(textChunks, ["Part1", "Part2"])
    }

    func testSendMessageYieldsFinishedChunk() async throws {
        let conv = try await makeConversation()
        let provider = MockLLMProvider()
        let loop = makeLoop(provider: provider)

        let stream = await loop.sendMessage("Hi", conversationId: conv.id, config: LLMRequestConfig())
        let chunks = try await collectChunks(from: stream)

        let hasFinished = chunks.contains { if case .finished = $0 { return true }; return false }
        XCTAssertTrue(hasFinished, "Stream should end with .finished chunk")
    }

    func testSendMessageUpdatesConversationTimestamp() async throws {
        let now = Int64(Date().timeIntervalSince1970)
        var conv = Conversation(title: "Test", updatedAt: now - 100)
        try await conversationStore.create(conv)
        _ = conv  // suppress warning

        let provider = MockLLMProvider()
        let loop = makeLoop(provider: provider)

        let stream = await loop.sendMessage("Hi", conversationId: conv.id, config: LLMRequestConfig())
        _ = try await collectChunks(from: stream)

        let updated = try await conversationStore.fetchById(conv.id)
        XCTAssertGreaterThanOrEqual(updated?.updatedAt ?? 0, now - 1,
                                    "Conversation updatedAt should be refreshed")
    }

    // MARK: - Tool Call Handling

    func testSendMessageExecutesToolCallAndLoops() async throws {
        let conv = try await makeConversation()
        let provider = MockLLMProvider()

        // First call returns a tool call; second returns text.
        var callIndex = 0
        provider.chunksToEmit = [.toolCall(id: "call_1", name: "mock_tool", arguments: "{}"), .finished]

        // We need a provider that returns different things on each call.
        // Use a custom mock for this.
        final class TwoPhaseProvider: LLMProvider, @unchecked Sendable {
            var phase = 0
            func sendMessage(messages: [Message], tools: [ToolDefinition], config: LLMRequestConfig) -> AsyncThrowingStream<StreamChunk, Error> {
                let p = phase
                phase += 1
                return AsyncThrowingStream { continuation in
                    Task {
                        if p == 0 {
                            continuation.yield(.toolCall(id: "call_1", name: "mock_tool", arguments: "{}"))
                        } else {
                            continuation.yield(.text("Done!"))
                        }
                        continuation.yield(.finished)
                        continuation.finish()
                    }
                }
            }
            func listModels() async throws -> [LLMModel] { [] }
        }

        let twoPhaseProvider = TwoPhaseProvider()
        let mockTool = MockAgentTool(name: "mock_tool")
        mockTool.resultToReturn = "tool_output"

        let registry = ToolRegistry()
        await registry.register(mockTool)

        let loop = AgentLoop(
            provider: twoPhaseProvider,
            conversationStore: conversationStore,
            messageStore: messageStore,
            toolRegistry: registry
        )
        _ = callIndex  // suppress unused warning

        let stream = await loop.sendMessage("Run tool", conversationId: conv.id, config: LLMRequestConfig())
        _ = try await collectChunks(from: stream)

        // Tool should have been executed.
        XCTAssertEqual(mockTool.executedWith.count, 1)
        XCTAssertEqual(mockTool.executedWith.first, "{}")

        // Tool result message should be persisted.
        let messages = try await messageStore.fetchByConversation(conv.id)
        let toolMsg = messages.first { $0.role == .tool }
        XCTAssertNotNil(toolMsg)
        XCTAssertEqual(toolMsg?.content, "tool_output")
        XCTAssertEqual(toolMsg?.toolCallId, "call_1")
    }

    // MARK: - Cancellation

    func testCancelStopsInFlightStream() async throws {
        let conv = try await makeConversation()

        final class SlowProvider: LLMProvider, @unchecked Sendable {
            func sendMessage(messages: [Message], tools: [ToolDefinition], config: LLMRequestConfig) -> AsyncThrowingStream<StreamChunk, Error> {
                AsyncThrowingStream { continuation in
                    Task {
                        // Emit a text chunk, then sleep for a long time.
                        continuation.yield(.text("started"))
                        try await Task.sleep(nanoseconds: 10_000_000_000)  // 10s
                        continuation.yield(.finished)
                        continuation.finish()
                    }
                }
            }
            func listModels() async throws -> [LLMModel] { [] }
        }

        let loop = AgentLoop(
            provider: SlowProvider(),
            conversationStore: conversationStore,
            messageStore: messageStore
        )

        let stream = await loop.sendMessage("Hi", conversationId: conv.id, config: LLMRequestConfig())

        // Consume first chunk, then cancel.
        var iterator = stream.makeAsyncIterator()
        _ = try await iterator.next()  // Get "started" text chunk

        await loop.cancel()

        // Stream should complete (not hang).
        let timeout = Task {
            try await Task.sleep(nanoseconds: 2_000_000_000)  // 2s timeout
        }
        let drainTask = Task {
            while let _ = try? await iterator.next() {}
        }
        await drainTask.value
        timeout.cancel()
    }

    // MARK: - Integration (Q-M7)

    /// Full agent loop pipeline: user message → LLM → tool call → tool execution → LLM follow-up → all persisted.
    func testFullAgentLoopIntegration() async throws {
        let conv = try await makeConversation()

        // Provider that emits a tool call on first turn, then a text response on second.
        final class IntegrationProvider: LLMProvider, @unchecked Sendable {
            var turn = 0
            var messagesPerTurn: [[Message]] = []

            func sendMessage(
                messages: [Message],
                tools: [ToolDefinition],
                config: LLMRequestConfig
            ) -> AsyncThrowingStream<StreamChunk, Error> {
                let currentTurn = turn
                turn += 1
                messagesPerTurn.append(messages)

                return AsyncThrowingStream { continuation in
                    Task {
                        if currentTurn == 0 {
                            // First turn: call the calculator tool.
                            continuation.yield(.toolCall(
                                id: "call_calc",
                                name: "test_calculator",
                                arguments: "{\"expression\":\"2+2\"}"
                            ))
                        } else {
                            // Second turn: emit final text answer.
                            continuation.yield(.text("The answer is 4"))
                        }
                        continuation.yield(.finished)
                        continuation.finish()
                    }
                }
            }

            func listModels() async throws -> [LLMModel] { [] }
        }

        let integrationProvider = IntegrationProvider()

        // Register a mock calculator tool.
        let calcTool = MockAgentTool(name: "test_calculator")
        calcTool.resultToReturn = "4"
        let registry = ToolRegistry()
        await registry.register(calcTool)

        let loop = AgentLoop(
            provider: integrationProvider,
            conversationStore: conversationStore,
            messageStore: messageStore,
            toolRegistry: registry
        )

        // Send user message and drain the stream.
        let stream = await loop.sendMessage(
            "What is 2+2?",
            conversationId: conv.id,
            config: LLMRequestConfig()
        )
        let chunks = try await collectChunks(from: stream)

        // --- Verify LLM was called twice (tool call turn + follow-up turn) ---
        XCTAssertEqual(integrationProvider.turn, 2, "LLM should be called twice: tool call + follow-up")

        // --- Verify the tool was executed ---
        XCTAssertEqual(calcTool.executedWith.count, 1, "Tool should be executed exactly once")
        XCTAssertEqual(calcTool.executedWith.first, "{\"expression\":\"2+2\"}")

        // --- Verify final text chunk was emitted ---
        let textChunks = chunks.compactMap { chunk -> String? in
            if case .text(let t) = chunk { return t }
            return nil
        }
        XCTAssertTrue(textChunks.contains("The answer is 4"), "Final answer should be in stream output")

        // --- Verify all messages are persisted ---
        let allMessages = try await messageStore.fetchByConversation(conv.id)

        // Expected message flow: user → assistant(tool_call) → tool(result) → assistant(text)
        let userMessages = allMessages.filter { $0.role == .user }
        let assistantMessages = allMessages.filter { $0.role == .assistant }
        let toolMessages = allMessages.filter { $0.role == .tool }

        XCTAssertEqual(userMessages.count, 1, "Should have 1 user message")
        XCTAssertEqual(userMessages.first?.content, "What is 2+2?")

        XCTAssertGreaterThanOrEqual(assistantMessages.count, 1, "Should have at least 1 assistant message")
        XCTAssertEqual(toolMessages.count, 1, "Should have 1 tool result message")
        XCTAssertEqual(toolMessages.first?.content, "4")
        XCTAssertEqual(toolMessages.first?.toolCallId, "call_calc")

        // --- Verify second LLM call included tool result in context ---
        let secondCallMessages = integrationProvider.messagesPerTurn[1]
        let hasToolResult = secondCallMessages.contains { $0.role == .tool && $0.content == "4" }
        XCTAssertTrue(hasToolResult, "Second LLM call should include the tool result in message history")
    }
}
