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

import UIKit
import Combine

// MARK: - CameraUIBridge

/// Bridges between the camera tool (running off the main actor) and SwiftUI sheets
/// (which must present on the main actor).
///
/// The tool calls ``requestCapture(camera:)`` or ``requestPick()``, which suspends
/// until the sheet dismisses and calls ``deliver(_:)``.
@MainActor
final class CameraUIBridge: ObservableObject, @unchecked Sendable {

    @Published var presentCamera = false
    @Published var presentPicker = false

    private var continuation: CheckedContinuation<UIImage?, Never>?

    // MARK: - Tool-facing API

    /// Suspends until the camera sheet delivers an image (or `nil` on cancel).
    /// - Parameter camera: `"front"` or `"back"` — passed to the UI layer for display.
    func requestCapture(camera: String = "back") async -> UIImage? {
        await withCheckedContinuation { cont in
            self.continuation = cont
            self.presentCamera = true
        }
    }

    /// Suspends until the photo-picker sheet delivers an image (or `nil` on cancel).
    func requestPick() async -> UIImage? {
        await withCheckedContinuation { cont in
            self.continuation = cont
            self.presentPicker = true
        }
    }

    // MARK: - UI-facing API

    /// Called by the camera/picker view when the user either captures a photo or cancels.
    func deliver(_ image: UIImage?) {
        continuation?.resume(returning: image)
        continuation  = nil
        presentCamera = false
        presentPicker = false
    }
}
