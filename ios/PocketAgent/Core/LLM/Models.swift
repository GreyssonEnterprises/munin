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

// MARK: - MessageAttachment

/// An image attachment that can be embedded in a multimodal LLM request.
///
/// Produced by ``CameraTool`` (describe action) and wired into outgoing messages
/// by the agent loop in Phase 2D.
struct MessageAttachment: Codable, Sendable {
    /// JPEG image data Base64-encoded.
    let imageBase64: String
    /// MIME type — always `"image/jpeg"` for camera images.
    let mimeType: String
    /// Image width in pixels.
    let width: Int
    /// Image height in pixels.
    let height: Int
}

// MARK: - ToolDefinition

/// Describes a tool that the LLM can invoke.
///
/// Built automatically from an ``AgentTool`` conformance by ``ToolRegistry``.
struct ToolDefinition: Codable, Sendable {
    let name: String
    let description: String
    /// JSON Schema string describing the tool's input parameters.
    let parametersSchema: String

    /// Creates a tool definition.
    ///
    /// - Parameters:
    ///   - name: The stable function-call name the LLM uses to invoke this tool.
    ///   - description: A plain-English explanation of what the tool does.
    ///   - parametersSchema: JSON Schema for the tool's arguments.
    ///     Defaults to `"{}"` (no parameters).
    init(name: String, description: String, parametersSchema: String = "{}") {
        self.name = name
        self.description = description
        self.parametersSchema = parametersSchema
    }
}
