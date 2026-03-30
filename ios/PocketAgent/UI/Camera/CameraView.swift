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
import UIKit

// MARK: - CameraView

/// Minimal camera view for use on Simulator and early development.
///
/// On a real device this would host an `AVCaptureSession` preview. Here it shows a
/// placeholder and, when the user taps "Capture", delivers a solid-colour test image
/// so the tool pipeline can be exercised without hardware.
@MainActor
struct CameraView: View {

    @ObservedObject var bridge: CameraUIBridge
    let camera: String  // "front" or "back"

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 24) {
                Spacer()

                Image(systemName: "camera.fill")
                    .font(.system(size: 64))
                    .foregroundColor(.white.opacity(0.4))
                    .accessibilityHidden(true)

                Text("Camera (\(camera))")
                    .foregroundColor(.white.opacity(0.7))
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)

                Text("Simulator — real AVCaptureSession not available")
                    .foregroundColor(.white.opacity(0.4))
                    .font(.caption)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)

                Spacer()

                HStack(spacing: 20) {
                    Button("Cancel") {
                        bridge.deliver(nil)
                    }
                    .buttonStyle(.bordered)
                    .tint(.white)
                    .accessibilityHint("Dismisses the camera without capturing")

                    Button("Capture") {
                        bridge.deliver(makePlaceholderImage())
                    }
                    .buttonStyle(.borderedProminent)
                    .accessibilityHint("Captures a photo and returns it to the agent")
                }
                .padding(.bottom, 48)
            }
        }
    }

    // MARK: - Private

    /// Generates a 400×300 solid-colour image suitable for testing the downstream pipeline.
    private func makePlaceholderImage() -> UIImage {
        let size = CGSize(width: 400, height: 300)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { ctx in
            UIColor.systemBlue.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))

            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 20, weight: .medium),
                .foregroundColor: UIColor.white
            ]
            let label = "Test image (\(camera) camera)" as NSString
            let textSize = label.size(withAttributes: attrs)
            let textOrigin = CGPoint(
                x: (size.width  - textSize.width)  / 2,
                y: (size.height - textSize.height) / 2
            )
            label.draw(at: textOrigin, withAttributes: attrs)
        }
    }
}
