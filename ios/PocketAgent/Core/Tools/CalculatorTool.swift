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

import Foundation

// MARK: - CalculatorTool

/// A tool that evaluates mathematical expressions.
///
/// Supports `+`, `-`, `*`, `/`, `%` (modulo), `^` (power), and parentheses.
struct CalculatorTool: AgentTool {
    let name = "calculator"
    let description = "Perform mathematical calculations. Supports +, -, *, /, % (modulo), ^ (power), and parentheses."
    let parametersSchema = """
    {"type":"object","properties":{"expression":{"type":"string","description":"Mathematical expression to evaluate"}},"required":["expression"]}
    """

    func execute(arguments: String) async throws -> String {
        guard let data = arguments.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let expression = json["expression"] as? String else {
            return "Error: Invalid arguments. Expected {\"expression\": \"...\"}"
        }
        return evaluate(expression)
    }

    // MARK: - Evaluation

    private func evaluate(_ expression: String) -> String {
        let trimmed = expression.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else {
            return "Error: Empty expression"
        }

        // Validate allowed characters
        let allowed = CharacterSet(charactersIn: "0123456789.+-*/%^() \t")
        guard trimmed.unicodeScalars.allSatisfy({ allowed.contains($0) }) else {
            return "Error: Invalid characters in expression"
        }

        var parser = ExpressionParser(input: trimmed)
        do {
            let result = try parser.parseExpression()
            guard parser.isAtEnd else {
                return "Error: Unexpected character in expression"
            }
            return format(result)
        } catch let err as CalculatorError {
            return "Error: \(err.message)"
        } catch {
            return "Error: Invalid expression"
        }
    }

    private func format(_ value: Double) -> String {
        guard value.isFinite else {
            return "Error: Division by zero or overflow"
        }
        if value.truncatingRemainder(dividingBy: 1) == 0 && abs(value) < 1e15 {
            return String(Int64(value))
        }
        return String(value)
    }
}

// MARK: - CalculatorError

private struct CalculatorError: Error {
    let message: String
}

// MARK: - ExpressionParser

/// Recursive-descent parser for arithmetic expressions.
///
/// Grammar (in precedence order, lowest to highest):
/// ```
/// expression = term   (('+' | '-') term)*
/// term       = power  (('*' | '/' | '%') power)*
/// power      = unary  ('^' unary)*
/// unary      = '-' unary | primary
/// primary    = NUMBER | '(' expression ')'
/// ```
private struct ExpressionParser {
    private let tokens: [Character]
    private var pos: Int = 0

    init(input: String) {
        tokens = Array(input.filter { $0 != " " && $0 != "\t" })
    }

    var isAtEnd: Bool { pos >= tokens.count }

    private var current: Character? { pos < tokens.count ? tokens[pos] : nil }

    mutating func parseExpression() throws -> Double {
        var result = try parseTerm()
        while let ch = current, ch == "+" || ch == "-" {
            pos += 1
            let right = try parseTerm()
            result = ch == "+" ? result + right : result - right
        }
        return result
    }

    private mutating func parseTerm() throws -> Double {
        var result = try parsePower()
        while let ch = current, ch == "*" || ch == "/" || ch == "%" {
            pos += 1
            let right = try parsePower()
            switch ch {
            case "*": result = result * right
            case "/":
                if right == 0 { throw CalculatorError(message: "Division by zero") }
                result = result / right
            case "%":
                if right == 0 { throw CalculatorError(message: "Division by zero") }
                result = result.truncatingRemainder(dividingBy: right)
            default: break
            }
        }
        return result
    }

    private mutating func parsePower() throws -> Double {
        let base = try parseUnary()
        guard let ch = current, ch == "^" else { return base }
        pos += 1
        let exponent = try parseUnary()
        return pow(base, exponent)
    }

    private mutating func parseUnary() throws -> Double {
        if let ch = current, ch == "-" {
            pos += 1
            return try -parseUnary()
        }
        return try parsePrimary()
    }

    private mutating func parsePrimary() throws -> Double {
        if let ch = current, ch == "(" {
            pos += 1
            let value = try parseExpression()
            guard let closing = current, closing == ")" else {
                throw CalculatorError(message: "Missing closing parenthesis")
            }
            pos += 1
            return value
        }

        var numStr = ""
        var hasDot = false
        while let ch = current, ch.isNumber || (ch == "." && !hasDot) {
            if ch == "." { hasDot = true }
            numStr.append(ch)
            pos += 1
        }
        guard !numStr.isEmpty, let value = Double(numStr) else {
            throw CalculatorError(message: "Expected number")
        }
        return value
    }
}
