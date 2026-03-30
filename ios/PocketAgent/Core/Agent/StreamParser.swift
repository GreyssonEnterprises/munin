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

// MARK: - SSE Stream Parser

/// Parses individual lines from a Server-Sent Events (SSE) byte stream.
///
/// Both `OpenAIProvider` and `AnthropicProvider` feed raw lines through this
/// utility and then handle the resulting `SSELine` values in their own
/// provider-specific JSON parsing logic.
struct StreamParser: Sendable {

    /// The parsed form of a single SSE line.
    enum SSELine: Sendable {
        /// A `data: <payload>` line containing a JSON string.
        case data(String)
        /// An `event: <name>` line naming the event type.
        case event(String)
        /// A `data: [DONE]` terminator indicating the stream is finished.
        case done
    }

    // MARK: - Line Parsing

    /// Parses a single line from an SSE stream.
    ///
    /// - Parameter line: A UTF-8 line from the SSE byte stream, without a trailing newline.
    /// - Returns: A typed ``SSELine`` if the line is a recognised SSE field,
    ///   or `nil` for blank lines and comment lines (lines starting with `:`).
    static func parse(line: String) -> SSELine? {
        if line.hasPrefix("data: ") {
            let payload = String(line.dropFirst(6))
            return payload == "[DONE]" ? .done : .data(payload)
        }
        if line.hasPrefix("event: ") {
            return .event(String(line.dropFirst(7)))
        }
        return nil
    }

    // MARK: - JSON Helpers

    /// Shared decoder reused across all SSE chunks to avoid per-chunk allocation.
    private static let jsonDecoder = JSONDecoder()

    /// Decodes a JSON string into the specified `Decodable` type.
    ///
    /// - Parameters:
    ///   - type: The `Decodable` type to decode into.
    ///   - jsonString: A UTF-8 JSON string.
    /// - Returns: The decoded value, or `nil` if the string is not valid UTF-8
    ///   or does not match `type`'s schema.
    static func decode<T: Decodable>(_ type: T.Type, from jsonString: String) -> T? {
        guard let data = jsonString.data(using: .utf8) else { return nil }
        return try? jsonDecoder.decode(type, from: data)
    }
}
