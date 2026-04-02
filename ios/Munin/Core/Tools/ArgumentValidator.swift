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

// MARK: - ArgumentValidationError

/// Errors thrown by ``ArgumentValidator``.
enum ArgumentValidationError: LocalizedError {
    /// The arguments string is not valid JSON or is not a JSON object.
    case invalidJSON(String)
    /// One or more fields listed in the schema's `required` array were absent from the call.
    case missingRequired([String])
    /// A property's runtime type (e.g. `"number"`) did not match the schema's declared type (e.g. `"string"`).
    case typeMismatch(property: String, expected: String, got: String)
    /// A property's value was not among the values listed in the schema's `enum` array.
    case enumViolation(property: String, value: String, allowed: [String])
    /// A key was present in the arguments that is not declared in `properties` when
    /// `additionalProperties` is `false`.
    case unknownKey(String)

    var errorDescription: String? {
        switch self {
        case .invalidJSON(let detail):
            return "Invalid JSON arguments: \(detail)"
        case .missingRequired(let fields):
            return "Missing required fields: \(fields.sorted().joined(separator: ", "))"
        case .typeMismatch(let property, let expected, let got):
            return "Type mismatch for '\(property)': expected \(expected), got \(got)"
        case .enumViolation(let property, let value, let allowed):
            return "Invalid value '\(value)' for '\(property)': must be one of [\(allowed.joined(separator: ", "))]"
        case .unknownKey(let key):
            return "Unknown argument '\(key)' (additionalProperties is false)"
        }
    }
}

// MARK: - ArgumentValidator

/// Validates tool call arguments against a JSON Schema subset.
///
/// Supported keywords:
/// - `properties`: per-property type and enum constraints
/// - `required`: list of required property names
/// - `additionalProperties: false`: rejects unknown keys
///
/// An empty or unparseable schema passes all valid JSON arguments.
struct ArgumentValidator: Sendable {

    // MARK: - Validate

    /// Validates `arguments` JSON against `schema` JSON.
    ///
    /// - Parameters:
    ///   - arguments: A JSON object string (the tool call arguments).
    ///   - schema:    A JSON Schema object string (the tool's `parametersSchema`).
    /// - Returns: The parsed arguments dictionary.
    /// - Throws: ``ArgumentValidationError`` if validation fails.
    @discardableResult
    static func validate(arguments: String, against schema: String) throws -> [String: Any] {
        // Parse arguments JSON.
        guard let argData = arguments.data(using: .utf8),
              let argObj = try? JSONSerialization.jsonObject(with: argData) as? [String: Any] else {
            throw ArgumentValidationError.invalidJSON("Arguments are not a valid JSON object")
        }

        // Empty or unparseable schema: accept any valid JSON object.
        guard let schemaData = schema.data(using: .utf8),
              let schemaObj = try? JSONSerialization.jsonObject(with: schemaData) as? [String: Any],
              !schemaObj.isEmpty else {
            return argObj
        }

        let properties = schemaObj["properties"] as? [String: Any] ?? [:]

        // 1. Required fields.
        if let required = schemaObj["required"] as? [String] {
            let missing = required.filter { argObj[$0] == nil }
            if !missing.isEmpty {
                throw ArgumentValidationError.missingRequired(missing)
            }
        }

        // 2. additionalProperties: false → reject unknown keys.
        if let addlProps = schemaObj["additionalProperties"] as? Bool, !addlProps {
            for key in argObj.keys where properties[key] == nil {
                throw ArgumentValidationError.unknownKey(key)
            }
        }

        // 3. Per-property type and enum constraints.
        for (key, propDef) in properties {
            guard let value = argObj[key],
                  let propSchema = propDef as? [String: Any] else { continue }

            // Type constraint.
            if let expectedType = propSchema["type"] as? String {
                let actualType = jsonTypeName(of: value)
                if !typeMatches(value: value, expectedType: expectedType) {
                    throw ArgumentValidationError.typeMismatch(
                        property: key,
                        expected: expectedType,
                        got: actualType
                    )
                }
            }

            // Enum constraint.
            if let allowed = propSchema["enum"] as? [Any] {
                let valueStr = jsonValueString(value)
                let allowedStrs = allowed.map { jsonValueString($0) }
                if !allowedStrs.contains(valueStr) {
                    throw ArgumentValidationError.enumViolation(
                        property: key,
                        value: valueStr,
                        allowed: allowedStrs
                    )
                }
            }
        }

        return argObj
    }

    // MARK: - Helpers

    private static func jsonTypeName(of value: Any) -> String {
        switch value {
        case is String:            return "string"
        case is Bool:              return "boolean"
        case is Int, is Int64:     return "integer"
        case is Double, is Float:  return "number"
        case is [Any]:             return "array"
        case is [String: Any]:     return "object"
        case is NSNull:            return "null"
        default:                   return "unknown"
        }
    }

    private static func typeMatches(value: Any, expectedType: String) -> Bool {
        switch expectedType {
        case "string":  return value is String
        case "boolean": return value is Bool
        case "integer": return value is Int || value is Int64 || isIntegerNumber(value)
        case "number":  return value is Double || value is Float || value is Int || value is Int64
        case "array":   return value is [Any]
        case "object":  return value is [String: Any]
        case "null":    return value is NSNull
        default:        return true  // Unknown types pass through.
        }
    }

    private static func isIntegerNumber(_ value: Any) -> Bool {
        guard let n = value as? NSNumber else { return false }
        return n.doubleValue == n.doubleValue.rounded() && !(value is Bool)
    }

    /// Converts a JSON value to a comparable string for enum validation.
    private static func jsonValueString(_ value: Any) -> String {
        switch value {
        case let s as String:  return s
        case let b as Bool:    return b ? "true" : "false"
        case let n as NSNumber: return n.stringValue
        default:               return "\(value)"
        }
    }
}
