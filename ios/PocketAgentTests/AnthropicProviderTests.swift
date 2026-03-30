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

final class AnthropicProviderTests: XCTestCase {

    // MARK: - Message Format Conversion

    func testConvertMessagesExtractsSystemPrompt() {
        let sysMsg = Message(conversationId: "c1", role: .system, content: "Be concise.")
        let userMsg = Message(conversationId: "c1", role: .user, content: "Hi")
        let (messages, systemPrompt) = AnthropicProvider.convertMessages([sysMsg, userMsg], configSystemPrompt: nil)
        XCTAssertEqual(systemPrompt, "Be concise.")
        XCTAssertFalse(messages.contains { $0["role"] as? String == "system" },
                       "System messages should not appear in the messages array")
        XCTAssertEqual(messages.count, 1)
    }

    func testConvertMessagesConfigSystemPromptTakesPrecedence() {
        let sysMsg = Message(conversationId: "c1", role: .system, content: "Old system")
        let (_, systemPrompt) = AnthropicProvider.convertMessages([sysMsg], configSystemPrompt: "New system")
        XCTAssertEqual(systemPrompt, "New system")
    }

    func testConvertMessagesUserRole() {
        let msg = Message(conversationId: "c1", role: .user, content: "Hello")
        let (messages, _) = AnthropicProvider.convertMessages([msg], configSystemPrompt: nil)
        XCTAssertEqual(messages.count, 1)
        XCTAssertEqual(messages[0]["role"] as? String, "user")
        XCTAssertEqual(messages[0]["content"] as? String, "Hello")
    }

    func testConvertMessagesAssistantTextOnly() {
        let msg = Message(conversationId: "c1", role: .assistant, content: "Sure!")
        let (messages, _) = AnthropicProvider.convertMessages([msg], configSystemPrompt: nil)
        XCTAssertEqual(messages[0]["role"] as? String, "assistant")
        XCTAssertEqual(messages[0]["content"] as? String, "Sure!")
    }

    func testConvertMessagesAssistantWithToolCalls() throws {
        let toolCallsJSON = #"[{"id":"toolu_1","name":"search","arguments":"{\"q\":\"swift\"}"}]"#
        let msg = Message(conversationId: "c1", role: .assistant, content: "Let me search.", toolCalls: toolCallsJSON)
        let (messages, _) = AnthropicProvider.convertMessages([msg], configSystemPrompt: nil)

        let content = try XCTUnwrap(messages[0]["content"] as? [[String: Any]])
        // Should have text block + tool_use block
        XCTAssertEqual(content.count, 2)
        XCTAssertEqual(content[0]["type"] as? String, "text")
        XCTAssertEqual(content[1]["type"] as? String, "tool_use")
        XCTAssertEqual(content[1]["id"] as? String, "toolu_1")
        XCTAssertEqual(content[1]["name"] as? String, "search")
    }

    func testConvertMessagesToolResultsGroupedAsUserMessage() throws {
        let toolResult1 = Message(conversationId: "c1", role: .tool, content: "Result 1", toolCallId: "toolu_1")
        let toolResult2 = Message(conversationId: "c1", role: .tool, content: "Result 2", toolCallId: "toolu_2")
        let (messages, _) = AnthropicProvider.convertMessages([toolResult1, toolResult2], configSystemPrompt: nil)

        // Both tool results should be grouped into a single user message.
        XCTAssertEqual(messages.count, 1, "Consecutive tool results should be grouped into one user message")
        XCTAssertEqual(messages[0]["role"] as? String, "user")

        let content = try XCTUnwrap(messages[0]["content"] as? [[String: Any]])
        XCTAssertEqual(content.count, 2)
        XCTAssertEqual(content[0]["type"] as? String, "tool_result")
        XCTAssertEqual(content[0]["tool_use_id"] as? String, "toolu_1")
        XCTAssertEqual(content[1]["tool_use_id"] as? String, "toolu_2")
    }

    func testConvertMessagesAlternatingPattern() {
        let msgs: [Message] = [
            Message(conversationId: "c1", role: .user, content: "Q1"),
            Message(conversationId: "c1", role: .assistant, content: "A1"),
            Message(conversationId: "c1", role: .user, content: "Q2"),
            Message(conversationId: "c1", role: .assistant, content: "A2"),
        ]
        let (messages, _) = AnthropicProvider.convertMessages(msgs, configSystemPrompt: nil)
        XCTAssertEqual(messages.count, 4)
        XCTAssertEqual(messages[0]["role"] as? String, "user")
        XCTAssertEqual(messages[1]["role"] as? String, "assistant")
        XCTAssertEqual(messages[2]["role"] as? String, "user")
        XCTAssertEqual(messages[3]["role"] as? String, "assistant")
    }

    // MARK: - Tool Format Conversion

    func testConvertTool() throws {
        let tool = ToolDefinition(
            name: "calculator",
            description: "Performs arithmetic",
            parametersSchema: #"{"type":"object","properties":{"expression":{"type":"string"}}}"#
        )
        let converted = AnthropicProvider.convertTool(tool)
        XCTAssertEqual(converted["name"] as? String, "calculator")
        XCTAssertEqual(converted["description"] as? String, "Performs arithmetic")
        let schema = try XCTUnwrap(converted["input_schema"] as? [String: Any])
        XCTAssertEqual(schema["type"] as? String, "object")
    }

    // MARK: - List Models

    func testListModelsReturnsHardcodedList() async throws {
        let provider = AnthropicProvider(apiKey: "fake-key")
        let models = try await provider.listModels()
        XCTAssertFalse(models.isEmpty, "Should return at least one model")
        let ids = models.map(\.id)
        XCTAssertTrue(ids.contains("claude-sonnet-4-20250514"))
        XCTAssertTrue(ids.contains("claude-opus-4-20250514"))
        XCTAssertTrue(ids.contains("claude-haiku-3-5-20241022"))
    }

    func testListModelsAllHavePositiveContextWindow() async throws {
        let provider = AnthropicProvider(apiKey: "fake-key")
        let models = try await provider.listModels()
        for model in models {
            XCTAssertGreaterThan(model.contextWindow, 0, "Model \(model.id) should have a positive context window")
        }
    }
}
