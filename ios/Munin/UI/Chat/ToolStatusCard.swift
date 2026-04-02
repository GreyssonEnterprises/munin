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

import SwiftUI

/// Status of a tool execution for UI display.
enum ToolExecutionStatus: Sendable {
    case running
    case completed(result: String)
    case error(message: String)
}

/// Inline card showing a tool execution status with visual feedback.
struct ToolStatusCard: View {
    let toolName: String
    let status: ToolExecutionStatus

    init(toolName: String, status: ToolExecutionStatus) {
        self.toolName = toolName
        self.status = status
    }

    /// Convenience init for backward compatibility with a simple status string.
    init(toolName: String, status: String) {
        self.toolName = toolName
        if status.lowercased().contains("error") {
            self.status = .error(message: status)
        } else {
            self.status = .completed(result: status)
        }
    }

    var body: some View {
        HStack(spacing: 8) {
            statusIcon
            VStack(alignment: .leading, spacing: 2) {
                Text(toolName)
                    .font(.caption)
                    .fontWeight(.medium)
                statusText
            }
            Spacer()
        }
        .padding(10)
        .background(statusBackground)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityDescription)
    }

    private var accessibilityDescription: String {
        switch status {
        case .running:
            return "Tool \(toolName): running"
        case .completed(let result):
            return "Tool \(toolName): completed. \(result.prefix(100))"
        case .error(let message):
            return "Tool \(toolName): error. \(message)"
        }
    }

    @ViewBuilder
    private var statusIcon: some View {
        switch status {
        case .running:
            ProgressView()
                .controlSize(.small)
        case .completed:
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)
        case .error:
            Image(systemName: "xmark.circle.fill")
                .foregroundStyle(.red)
        }
    }

    @ViewBuilder
    private var statusText: some View {
        switch status {
        case .running:
            Text("Running…")
                .font(.caption2)
                .foregroundStyle(.secondary)
        case .completed(let result):
            Text(String(result.prefix(100)))
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        case .error(let message):
            Text(message)
                .font(.caption2)
                .foregroundStyle(.red)
                .lineLimit(2)
        }
    }

    private var statusBackground: Color {
        switch status {
        case .running:   return Color.blue.opacity(0.08)
        case .completed: return Color.green.opacity(0.08)
        case .error:     return Color.red.opacity(0.08)
        }
    }
}

// MARK: - Preview

#Preview {
    VStack(spacing: 12) {
        ToolStatusCard(toolName: "calculator", status: .running)
        ToolStatusCard(toolName: "web_search", status: .completed(result: "Paris is the capital of France."))
        ToolStatusCard(toolName: "calculator", status: .error(message: "Error: Division by zero"))
        ToolStatusCard(toolName: "legacy_tool", status: "42")
    }
    .padding()
}
