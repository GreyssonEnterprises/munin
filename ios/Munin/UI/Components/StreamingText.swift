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

/// Displays text with an animated blinking cursor while streaming is active.
///
/// Use this component to render assistant responses as they stream in character by character.
/// When `isStreaming` is `false`, the cursor disappears and text renders statically.
///
/// ```swift
/// StreamingText(text: streamingBuffer, isStreaming: appState.isStreaming)
/// ```
struct StreamingText: View {

    /// The text content to display. Append to this string to simulate streaming.
    let text: String

    /// When `true`, a blinking cursor `▌` is shown at the end of the text.
    var isStreaming: Bool = false

    @State private var cursorVisible: Bool = true

    private let cursorCharacter: String = "▌"
    private let blinkInterval: TimeInterval = 0.5

    var body: some View {
        Text(displayText)
            .onAppear {
                cursorVisible = true
            }
            .onChange(of: isStreaming) { _, newValue in
                if !newValue {
                    cursorVisible = false
                }
            }
            .task(id: isStreaming) {
                guard isStreaming else { return }
                while !Task.isCancelled && isStreaming {
                    try? await Task.sleep(for: .seconds(blinkInterval))
                    cursorVisible.toggle()
                }
            }
            .accessibilityLabel(text.isEmpty ? "Generating response" : text)
            .accessibilityAddTraits(isStreaming ? .updatesFrequently : [])
    }

    // MARK: - Private

    private var displayText: String {
        if isStreaming && cursorVisible {
            return text + cursorCharacter
        }
        return text
    }
}

// MARK: - Preview

#Preview("Streaming") {
    VStack(alignment: .leading, spacing: 16) {
        StreamingText(text: "Hello, I am streaming right now", isStreaming: true)
            .padding()
            .background(Color(.systemGray5))
            .clipShape(RoundedRectangle(cornerRadius: 12))

        StreamingText(text: "This message has finished streaming.", isStreaming: false)
            .padding()
            .background(Color(.systemGray5))
            .clipShape(RoundedRectangle(cornerRadius: 12))
    }
    .padding()
}
