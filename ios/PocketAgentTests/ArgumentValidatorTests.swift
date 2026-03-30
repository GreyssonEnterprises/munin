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

final class ArgumentValidatorTests: XCTestCase {

    // MARK: - Valid JSON Object

    func testValidArgumentsPass() throws {
        let schema = """
        {"type":"object","properties":{"expression":{"type":"string"}},"required":["expression"]}
        """
        let args = "{\"expression\": \"2+2\"}"
        let result = try ArgumentValidator.validate(arguments: args, against: schema)
        XCTAssertEqual(result["expression"] as? String, "2+2")
    }

    // MARK: - Empty / Blank Schema

    func testEmptySchemaAcceptsAnyValidJSON() throws {
        let args = "{\"anything\": 42, \"other\": true}"
        XCTAssertNoThrow(try ArgumentValidator.validate(arguments: args, against: "{}"))
    }

    func testUnparseableSchemaAcceptsAnyValidJSON() throws {
        let args = "{\"foo\": \"bar\"}"
        XCTAssertNoThrow(try ArgumentValidator.validate(arguments: args, against: "not-json"))
    }

    // MARK: - Invalid JSON Arguments

    func testInvalidJSONArguments() {
        XCTAssertThrowsError(
            try ArgumentValidator.validate(arguments: "not json", against: "{}")
        ) { error in
            guard case ArgumentValidationError.invalidJSON = error else {
                return XCTFail("Expected invalidJSON, got \(error)")
            }
        }
    }

    func testArrayJSONIsNotValidObject() {
        XCTAssertThrowsError(
            try ArgumentValidator.validate(arguments: "[1,2,3]", against: "{}")
        ) { error in
            guard case ArgumentValidationError.invalidJSON = error else {
                return XCTFail("Expected invalidJSON, got \(error)")
            }
        }
    }

    // MARK: - Required Fields

    func testMissingRequiredFieldThrows() {
        let schema = """
        {"type":"object","properties":{"name":{"type":"string"}},"required":["name"]}
        """
        XCTAssertThrowsError(
            try ArgumentValidator.validate(arguments: "{}", against: schema)
        ) { error in
            guard case ArgumentValidationError.missingRequired(let fields) = error else {
                return XCTFail("Expected missingRequired, got \(error)")
            }
            XCTAssertTrue(fields.contains("name"))
        }
    }

    func testMultipleMissingRequiredFieldsReportedTogether() {
        let schema = """
        {"properties":{"a":{"type":"string"},"b":{"type":"string"}},"required":["a","b"]}
        """
        XCTAssertThrowsError(
            try ArgumentValidator.validate(arguments: "{}", against: schema)
        ) { error in
            guard case ArgumentValidationError.missingRequired(let fields) = error else {
                return XCTFail("Expected missingRequired, got \(error)")
            }
            XCTAssertTrue(fields.contains("a"))
            XCTAssertTrue(fields.contains("b"))
        }
    }

    func testOptionalFieldAbsentPasses() throws {
        let schema = """
        {"properties":{"required_field":{"type":"string"},"optional_field":{"type":"number"}},"required":["required_field"]}
        """
        let args = "{\"required_field\": \"hello\"}"
        XCTAssertNoThrow(try ArgumentValidator.validate(arguments: args, against: schema))
    }

    // MARK: - Type Constraints

    func testStringTypeMismatch() {
        let schema = """
        {"properties":{"name":{"type":"string"}},"required":["name"]}
        """
        XCTAssertThrowsError(
            try ArgumentValidator.validate(arguments: "{\"name\": 42}", against: schema)
        ) { error in
            guard case ArgumentValidationError.typeMismatch(let property, let expected, _) = error else {
                return XCTFail("Expected typeMismatch, got \(error)")
            }
            XCTAssertEqual(property, "name")
            XCTAssertEqual(expected, "string")
        }
    }

    func testBooleanTypeMismatch() {
        let schema = """
        {"properties":{"flag":{"type":"boolean"}},"required":["flag"]}
        """
        XCTAssertThrowsError(
            try ArgumentValidator.validate(arguments: "{\"flag\": \"yes\"}", against: schema)
        ) { error in
            guard case ArgumentValidationError.typeMismatch(let prop, let exp, _) = error else {
                return XCTFail("Expected typeMismatch, got \(error)")
            }
            XCTAssertEqual(prop, "flag")
            XCTAssertEqual(exp, "boolean")
        }
    }

    func testIntegerTypePasses() throws {
        let schema = """
        {"properties":{"count":{"type":"integer"}},"required":["count"]}
        """
        XCTAssertNoThrow(try ArgumentValidator.validate(arguments: "{\"count\": 5}", against: schema))
    }

    func testNumberTypeAcceptsFloat() throws {
        let schema = """
        {"properties":{"val":{"type":"number"}},"required":["val"]}
        """
        XCTAssertNoThrow(try ArgumentValidator.validate(arguments: "{\"val\": 3.14}", against: schema))
    }

    func testNumberTypeAcceptsInteger() throws {
        let schema = """
        {"properties":{"val":{"type":"number"}},"required":["val"]}
        """
        XCTAssertNoThrow(try ArgumentValidator.validate(arguments: "{\"val\": 10}", against: schema))
    }

    // MARK: - Enum Constraints

    func testEnumConstraintPassesForAllowedValue() throws {
        let schema = """
        {"properties":{"color":{"type":"string","enum":["red","green","blue"]}},"required":["color"]}
        """
        XCTAssertNoThrow(
            try ArgumentValidator.validate(arguments: "{\"color\": \"red\"}", against: schema)
        )
    }

    func testEnumConstraintFailsForDisallowedValue() {
        let schema = """
        {"properties":{"color":{"type":"string","enum":["red","green","blue"]}},"required":["color"]}
        """
        XCTAssertThrowsError(
            try ArgumentValidator.validate(arguments: "{\"color\": \"yellow\"}", against: schema)
        ) { error in
            guard case ArgumentValidationError.enumViolation(let prop, let value, let allowed) = error else {
                return XCTFail("Expected enumViolation, got \(error)")
            }
            XCTAssertEqual(prop, "color")
            XCTAssertEqual(value, "yellow")
            XCTAssertTrue(allowed.contains("red"))
            XCTAssertTrue(allowed.contains("green"))
            XCTAssertTrue(allowed.contains("blue"))
        }
    }

    // MARK: - additionalProperties: false

    func testAdditionalPropertiesFalseRejectsUnknownKey() {
        let schema = """
        {"properties":{"name":{"type":"string"}},"required":["name"],"additionalProperties":false}
        """
        let args = "{\"name\": \"Alice\", \"unknown\": 42}"
        XCTAssertThrowsError(
            try ArgumentValidator.validate(arguments: args, against: schema)
        ) { error in
            guard case ArgumentValidationError.unknownKey(let key) = error else {
                return XCTFail("Expected unknownKey, got \(error)")
            }
            XCTAssertEqual(key, "unknown")
        }
    }

    func testAdditionalPropertiesTrueAllowsUnknownKeys() throws {
        let schema = """
        {"properties":{"name":{"type":"string"}},"required":["name"],"additionalProperties":true}
        """
        let args = "{\"name\": \"Alice\", \"extra\": 42}"
        XCTAssertNoThrow(try ArgumentValidator.validate(arguments: args, against: schema))
    }

    func testAbsentAdditionalPropertiesAllowsUnknownKeys() throws {
        let schema = """
        {"properties":{"name":{"type":"string"}},"required":["name"]}
        """
        let args = "{\"name\": \"Alice\", \"bonus\": \"ok\"}"
        XCTAssertNoThrow(try ArgumentValidator.validate(arguments: args, against: schema))
    }

    // MARK: - Error Descriptions

    func testInvalidJSONErrorDescription() {
        let error = ArgumentValidationError.invalidJSON("bad input")
        XCTAssertTrue(error.errorDescription?.contains("bad input") == true)
    }

    func testMissingRequiredErrorDescription() {
        let error = ArgumentValidationError.missingRequired(["field_a"])
        XCTAssertTrue(error.errorDescription?.contains("field_a") == true)
    }

    func testEnumViolationErrorDescription() {
        let error = ArgumentValidationError.enumViolation(property: "p", value: "v", allowed: ["a", "b"])
        let desc = error.errorDescription ?? ""
        XCTAssertTrue(desc.contains("p"))
        XCTAssertTrue(desc.contains("v"))
    }

    func testUnknownKeyErrorDescription() {
        let error = ArgumentValidationError.unknownKey("surprise")
        XCTAssertTrue(error.errorDescription?.contains("surprise") == true)
    }
}
