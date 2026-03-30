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
import Vision

// MARK: - ProcessedImage

/// The result of processing a UIImage: resized, JPEG-compressed, and Base64-encoded.
struct ProcessedImage: Sendable {
    let id: String
    let originalSize: CGSize
    let processedSize: CGSize
    let base64Data: String
    let byteCount: Int
    let capturedAt: Int64
}

// MARK: - ImageProcessor

/// Stateless utility for resizing, compressing, and OCR-ing images.
struct ImageProcessor: Sendable {

    static let defaultMaxDimension: CGFloat = 1024
    static let defaultQuality: CGFloat = 0.8

    // MARK: - Process

    /// Resizes and JPEG-compresses an image, returning a `ProcessedImage` ready for storage.
    static func process(
        _ image: UIImage,
        maxDimension: CGFloat = defaultMaxDimension,
        quality: CGFloat = defaultQuality
    ) -> ProcessedImage? {
        let originalSize = image.size
        guard let resized = resize(image, maxDimension: maxDimension) else { return nil }
        guard let data = resized.jpegData(compressionQuality: quality) else { return nil }
        let processedSize = resized.size

        return ProcessedImage(
            id:            UUID().uuidString,
            originalSize:  originalSize,
            processedSize: processedSize,
            base64Data:    data.base64EncodedString(),
            byteCount:     data.count,
            capturedAt:    Int64(Date().timeIntervalSince1970)
        )
    }

    // MARK: - Resize

    /// Scales `image` down so neither dimension exceeds `maxDimension`. Never upscales.
    static func resize(_ image: UIImage, maxDimension: CGFloat) -> UIImage? {
        let w = image.size.width
        let h = image.size.height
        let scale = min(maxDimension / w, maxDimension / h, 1.0)

        // Nothing to do — image already fits.
        guard scale < 1.0 else { return image }

        let newSize = CGSize(width: w * scale, height: h * scale)
        let renderer = UIGraphicsImageRenderer(size: newSize)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: newSize))
        }
    }

    // MARK: - OCR

    /// Runs VNRecognizeTextRequest on `image` and returns all recognised text, line-joined.
    static func performOCR(_ image: UIImage) async throws -> String {
        guard let cgImage = image.cgImage else {
            throw CameraToolError.imageProcessingFailed
        }

        return try await withCheckedThrowingContinuation { continuation in
            let request = VNRecognizeTextRequest { request, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                let observations = request.results as? [VNRecognizedTextObservation] ?? []
                let text = observations
                    .compactMap { $0.topCandidates(1).first?.string }
                    .joined(separator: "\n")
                continuation.resume(returning: text)
            }
            request.recognitionLevel  = .accurate
            request.usesLanguageCorrection = true

            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            do {
                try handler.perform([request])
            } catch {
                continuation.resume(throwing: error)
            }
        }
    }
}
