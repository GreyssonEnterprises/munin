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

final class OpenAIProviderTests: XCTestCase {

    // MARK: - Message Format Conversion

    func testConvertMessagesUserRole() {
        let msg = Message(conversationId: "c1", role: .user, content: "Hello")
        let converted = OpenAIProvider.convertMessages([msg], systemPrompt: nil)
        XCTAssertEqual(converted.count, 1)
        XCTAssertEqual(converted[0]["role"] as? String, "user")
        XCTAssertEqual(converted[0]["content"] as? String, "Hello")
    }

    func testConvertMessagesSystemPromptPrepended() {
        let msg = Message(conversationId: "c1", role: .user, content: "Hi")
        let converted = OpenAIProvider.convertMessages([msg], systemPrompt: "Be helpful.")
        XCTAssertEqual(converted.count, 2)
        XCTAssertEqual(converted[0]["role"] as? String, "system")
        XCTAssertEqual(converted[0]["content"] as? String, "Be helpful.")
        XCTAssertEqual(converted[1]["role"] as? String, "user")
    }

    func testConvertMessagesAssistantTextOnly() {
        let msg = Message(conversationId: "c1", role: .assistant, content: "Sure!")
        let converted = OpenAIProvider.convertMessages([msg], systemPrompt: nil)
        XCTAssertEqual(converted[0]["role"] as? String, "assistant")
        XCTAssertEqual(converted[0]["content"] as? String, "Sure!")
    }

    func testConvertMessagesAssistantWithToolCalls() throws {
        let toolCallsJSON = #"[{"id":"call_1","name":"get_weather","arguments":"{\"location\":\"SF\"}"}]"#
        let msg = Message(conversationId: "c1", role: .assistant, content: nil, toolCalls: toolCallsJSON)
        let converted = OpenAIProvider.convertMessages([msg], systemPrompt: nil)

        XCTAssertEqual(converted[0]["role"] as? String, "assistant")
        let toolCalls = converted[0]["tool_calls"] as? [[String: Any]]
        XCTAssertNotNil(toolCalls)
        XCTAssertEqual(toolCalls?.count, 1)
        let first = try XCTUnwrap(toolCalls?.first)
        XCTAssertEqual(first["id"] as? String, "call_1")
        XCTAssertEqual(first["type"] as? String, "function")
        let fn = try XCTUnwrap(first["function"] as? [String: Any])
        XCTAssertEqual(fn["name"] as? String, "get_weather")
    }

    func testConvertMessagesToolRole() {
        let msg = Message(conversationId: "c1", role: .tool, content: "{\"temp\":72}", toolCallId: "call_1")
        let converted = OpenAIProvider.convertMessages([msg], systemPrompt: nil)
        XCTAssertEqual(converted[0]["role"] as? String, "tool")
        XCTAssertEqual(converted[0]["tool_call_id"] as? String, "call_1")
        XCTAssertEqual(converted[0]["content"] as? String, "{\"temp\":72}")
    }

    func testConvertMessagesSystemRoleSkippedWhenConfigSystemPresent() {
        let sysMsg = Message(conversationId: "c1", role: .system, content: "Old system")
        let userMsg = Message(conversationId: "c1", role: .user, content: "Hi")
        let converted = OpenAIProvider.convertMessages([sysMsg, userMsg], systemPrompt: "New system")
        // Should have: config system prompt + user message only (no duplicate system)
        XCTAssertEqual(converted.count, 2)
        XCTAssertEqual(converted[0]["content"] as? String, "New system")
        XCTAssertEqual(converted[1]["role"] as? String, "user")
    }

    // MARK: - Tool Format Conversion

    func testConvertTool() throws {
        let tool = ToolDefinition(
            name: "get_weather",
            description: "Gets weather for a location",
            parametersSchema: #"{"type":"object","properties":{"location":{"type":"string"}}}"#
        )
        let converted = OpenAIProvider.convertTool(tool)
        XCTAssertEqual(converted["type"] as? String, "function")
        let fn = try XCTUnwrap(converted["function"] as? [String: Any])
        XCTAssertEqual(fn["name"] as? String, "get_weather")
        XCTAssertEqual(fn["description"] as? String, "Gets weather for a location")
        let params = fn["parameters"] as? [String: Any]
        XCTAssertNotNil(params)
        XCTAssertEqual(params?["type"] as? String, "object")
    }

    // MARK: - SSE Parsing (via StreamParser)

    func testStreamParserExtractsDataLine() {
        let line = #"data: {"choices":[{"delta":{"content":"Hello"}}]}"#
        let result = StreamParser.parse(line: line)
        if case .data(let json) = result {
            XCTAssertTrue(json.contains("Hello"))
        } else {
            XCTFail("Expected .data case")
        }
    }

    func testStreamParserDetectsDone() {
        let result = StreamParser.parse(line: "data: [DONE]")
        if case .done = result {
            // Success
        } else {
            XCTFail("Expected .done case")
        }
    }

    func testStreamParserIgnoresBlankLines() {
        XCTAssertNil(StreamParser.parse(line: ""))
        XCTAssertNil(StreamParser.parse(line: "   "))
    }

    func testStreamParserExtractsEventLine() {
        let result = StreamParser.parse(line: "event: message_start")
        if case .event(let name) = result {
            XCTAssertEqual(name, "message_start")
        } else {
            XCTFail("Expected .event case")
        }
    }

    // MARK: - Error Handling

    func testProviderErrorDescriptions() {
        XCTAssertNotNil(ProviderError.invalidAPIKey.errorDescription)
        XCTAssertNotNil(ProviderError.rateLimited.errorDescription)
        XCTAssertNotNil(ProviderError.serverError(500).errorDescription)
        XCTAssertTrue(ProviderError.serverError(503).errorDescription?.contains("503") ?? false)
    }
}
