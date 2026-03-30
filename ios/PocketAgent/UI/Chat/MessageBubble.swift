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

/// Renders a single message as a styled chat bubble.
///
/// Alignment and colour are determined by the message's `role`:
/// - **user**: right-aligned with a blue tinted background.
/// - **assistant**: left-aligned with a secondary grey background.
/// - **system**: centred, italic, muted appearance.
/// - **tool**: left-aligned with a distinct tint for tool results.
///
/// Long-pressing the bubble or using the context menu reveals timestamp and
/// report options. Assistant messages display a small "AI" badge.
struct MessageBubble: View {

    let message: Message

    /// Optional store for submitting content reports on assistant messages.
    /// Pass `nil` to hide the report option.
    var reportStore: ContentReportStore?

    @State private var showTimestamp: Bool = false
    @State private var showReportSheet: Bool = false

    var body: some View {
        VStack(alignment: bubbleAlignment, spacing: 4) {
            HStack(alignment: .bottom, spacing: 0) {
                if isUserMessage { Spacer(minLength: 60) }

                bubbleContent

                if !isUserMessage { Spacer(minLength: 60) }
            }

            if showTimestamp {
                timestampView
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .contextMenu { contextMenuItems }
        .accessibilityHint("Long press for options")
        .sheet(isPresented: $showReportSheet) {
            ContentReportView(
                messageId: message.id,
                conversationId: message.conversationId,
                store: reportStore
            )
        }
    }

    // MARK: - Bubble Content

    @ViewBuilder
    private var bubbleContent: some View {
        switch messageRole {
        case .system:
            systemMessageView
        case .tool:
            toolBubble
        default:
            standardBubble
        }
    }

    private var toolBubble: some View {
        HStack(alignment: .top, spacing: 0) {
            ToolStatusCard(
                toolName: message.toolCallId ?? "Tool",
                status: .completed(result: message.content ?? "")
            )
            Spacer(minLength: 60)
        }
    }

    private var standardBubble: some View {
        VStack(alignment: isUserMessage ? .trailing : .leading, spacing: 2) {
            if isAssistantMessage {
                aiBadge
                    .padding(.leading, 6)
            }
            Text(message.content ?? "")
                .font(.body)
                .foregroundStyle(bubbleForegroundColor)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(bubbleBackgroundColor)
                .clipShape(bubbleShape)
        }
        .accessibilityLabel(isAssistantMessage
            ? "AI-generated response: \(message.content ?? "")"
            : "\(roleLabel): \(message.content ?? "")")
    }

    /// A compact "AI" label displayed above assistant message bubbles.
    private var aiBadge: some View {
        Label("AI", systemImage: "sparkles")
            .font(.caption2.weight(.medium))
            .foregroundStyle(.tertiary)
            .accessibilityLabel("AI-generated response")
            .accessibilityAddTraits(.isStaticText)
    }

    /// Context menu items for the bubble (timestamp toggle + report for assistant).
    @ViewBuilder
    private var contextMenuItems: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.2)) {
                showTimestamp.toggle()
            }
        } label: {
            Label(
                showTimestamp ? "Hide Timestamp" : "Show Timestamp",
                systemImage: showTimestamp ? "clock.fill" : "clock"
            )
        }

        if isAssistantMessage {
            Divider()
            Button(role: .destructive) {
                showReportSheet = true
            } label: {
                Label("Report Content", systemImage: "flag")
            }
        }
    }

    private var systemMessageView: some View {
        Text(message.content ?? "")
            .font(.caption)
            .italic()
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity)
            .accessibilityLabel("System: \(message.content ?? "")")
    }

    private var timestampView: some View {
        Text(message.createdDate, style: .time)
            .font(.caption2)
            .foregroundStyle(.tertiary)
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, alignment: isUserMessage ? .trailing : .leading)
    }

    // MARK: - Helpers

    private var messageRole: Message.Role {
        message.role
    }

    private var isUserMessage: Bool {
        messageRole == .user
    }

    private var isAssistantMessage: Bool {
        messageRole == .assistant
    }

    private var bubbleAlignment: HorizontalAlignment {
        switch messageRole {
        case .user:   return .trailing
        case .system: return .center
        default:      return .leading
        }
    }

    private var bubbleBackgroundColor: Color {
        switch messageRole {
        case .user:      return .blue
        case .assistant: return Color(.systemGray5)
        case .tool:      return Color(.systemGray4)
        default:         return .clear
        }
    }

    private var bubbleForegroundColor: Color {
        switch messageRole {
        case .user: return .white
        default:    return .primary
        }
    }

    private var roleLabel: String {
        switch messageRole {
        case .user:      return "You"
        case .assistant: return "Assistant"
        case .system:    return "System"
        case .tool:      return "Tool"
        }
    }

    private var bubbleShape: some Shape {
        BubbleShape(isUser: isUserMessage)
    }
}

// MARK: - BubbleShape

/// A rounded rectangle with a small pointer on the appropriate corner.
private struct BubbleShape: Shape {
    let isUser: Bool
    let cornerRadius: CGFloat = 18

    func path(in rect: CGRect) -> Path {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).path(in: rect)
    }
}

// MARK: - Preview

#Preview {
    ScrollView {
        VStack(spacing: 8) {
            MessageBubble(message: Message(
                conversationId: "c1",
                role: Message.Role.user,
                content: "Hey, can you help me with something?"
            ), reportStore: ContentReportStore.shared)

            MessageBubble(message: Message(
                conversationId: "c1",
                role: Message.Role.assistant,
                content: "Of course! I'd be happy to help. What do you need?"
            ), reportStore: ContentReportStore.shared)

            MessageBubble(message: Message(
                conversationId: "c1",
                role: Message.Role.user,
                content: "Can you write me a haiku about Swift programming?"
            ), reportStore: ContentReportStore.shared)

            MessageBubble(message: Message(
                conversationId: "c1",
                role: Message.Role.assistant,
                content: "Swift code flows like streams,\nActors guard each shared state—\nConcurrency dreams."
            ), reportStore: ContentReportStore.shared)

            MessageBubble(message: Message(
                conversationId: "c1",
                role: Message.Role.system,
                content: "Conversation started"
            ), reportStore: ContentReportStore.shared)

            MessageBubble(message: Message(
                conversationId: "c1",
                role: Message.Role.tool,
                content: "42",
                toolCallId: "calculator"
            ), reportStore: ContentReportStore.shared)
        }
        .padding()
    }
}
