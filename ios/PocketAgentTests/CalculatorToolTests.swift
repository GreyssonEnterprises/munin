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

final class CalculatorToolTests: XCTestCase {

    private var tool: CalculatorTool!

    override func setUp() {
        super.setUp()
        tool = CalculatorTool()
    }

    override func tearDown() {
        tool = nil
        super.tearDown()
    }

    // MARK: - Helper

    private func calc(_ expression: String) async throws -> String {
        let args = "{\"expression\": \"\(expression)\"}"
        return try await tool.execute(arguments: args)
    }

    // MARK: - Basic Arithmetic

    func testBasicAddition() async throws {
        let result = try await calc("2+2")
        XCTAssertEqual(result, "4")
    }

    func testBasicSubtraction() async throws {
        let result = try await calc("10-3")
        XCTAssertEqual(result, "7")
    }

    func testMultiplication() async throws {
        let result = try await calc("4*5")
        XCTAssertEqual(result, "20")
    }

    func testDivision() async throws {
        let result = try await calc("20/4")
        XCTAssertEqual(result, "5")
    }

    // MARK: - Extended Operations

    func testPower() async throws {
        let result = try await calc("2^8")
        XCTAssertEqual(result, "256")
    }

    func testModulo() async throws {
        let result = try await calc("17%5")
        XCTAssertEqual(result, "2")
    }

    // MARK: - Parentheses

    func testParentheses() async throws {
        let result = try await calc("(2+3)*4")
        XCTAssertEqual(result, "20")
    }

    func testNestedParentheses() async throws {
        let result = try await calc("((1+2)*(3+4))")
        XCTAssertEqual(result, "21")
    }

    // MARK: - Decimal Results

    func testDecimalResult() async throws {
        let result = try await calc("10/3")
        XCTAssertTrue(result.contains("3.333"), "Expected decimal result, got: \(result)")
    }

    // MARK: - Error Cases

    func testDivisionByZero() async throws {
        let result = try await calc("1/0")
        XCTAssertTrue(result.contains("Error"), "Expected error for division by zero, got: \(result)")
    }

    func testInvalidExpression() async throws {
        let result = try await calc("abc")
        XCTAssertTrue(result.contains("Error"), "Expected error for invalid expression, got: \(result)")
    }

    func testEmptyExpression() async throws {
        let result = try await calc("")
        XCTAssertTrue(result.contains("Error"), "Expected error for empty expression, got: \(result)")
    }

    func testInvalidJSON() async throws {
        let result = try await tool.execute(arguments: "not json")
        XCTAssertTrue(result.contains("Error"), "Expected error for invalid JSON, got: \(result)")
    }
}
