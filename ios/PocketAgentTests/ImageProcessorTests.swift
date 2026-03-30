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
import UIKit
@testable import PocketAgent

// MARK: - ImageProcessorTests

final class ImageProcessorTests: XCTestCase {

    // MARK: - Helpers

    private func makeImage(width: CGFloat, height: CGFloat, color: UIColor = .systemBlue) -> UIImage {
        let size = CGSize(width: width, height: height)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { ctx in
            color.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
        }
    }

    // MARK: - resize

    func testResizeDownscalesLargeImage() {
        let image = makeImage(width: 1200, height: 800)
        let resized = ImageProcessor.resize(image, maxDimension: 1024)

        XCTAssertNotNil(resized)
        let maxSide = max(resized!.size.width, resized!.size.height)
        XCTAssertLessThanOrEqual(maxSide, 1024, "Resized image must fit within 1024px")
    }

    func testResizeDoesNotUpscaleSmallImage() {
        let image = makeImage(width: 500, height: 300)
        let resized = ImageProcessor.resize(image, maxDimension: 1024)

        XCTAssertNotNil(resized)
        // Small image should be returned as-is (no upscaling).
        XCTAssertEqual(resized!.size.width, 500, accuracy: 1.0)
        XCTAssertEqual(resized!.size.height, 300, accuracy: 1.0)
    }

    func testResizeSquareImage() {
        let image = makeImage(width: 2000, height: 2000)
        let resized = ImageProcessor.resize(image, maxDimension: 1024)

        XCTAssertNotNil(resized)
        XCTAssertLessThanOrEqual(resized!.size.width,  1025)
        XCTAssertLessThanOrEqual(resized!.size.height, 1025)
    }

    func testResizePreservesAspectRatio() {
        let image = makeImage(width: 1200, height: 600)
        let resized = ImageProcessor.resize(image, maxDimension: 1024)!
        let ratio = resized.size.width / resized.size.height
        XCTAssertEqual(ratio, 2.0, accuracy: 0.05, "Aspect ratio must be preserved")
    }

    // MARK: - process

    func testProcessReturnsValidProcessedImage() {
        let image = makeImage(width: 800, height: 600)
        let processed = ImageProcessor.process(image)

        XCTAssertNotNil(processed)
        XCTAssertFalse(processed!.id.isEmpty)
        XCTAssertFalse(processed!.base64Data.isEmpty)
        XCTAssertGreaterThan(processed!.byteCount, 0)
        XCTAssertEqual(processed!.originalSize.width, 800, accuracy: 1.0)
    }

    func testProcessBase64IsValidJPEG() {
        let image = makeImage(width: 400, height: 300)
        let processed = ImageProcessor.process(image)!

        let data = Data(base64Encoded: processed.base64Data)
        XCTAssertNotNil(data, "Base64 must decode to valid Data")

        // JPEG magic bytes: FF D8 FF
        XCTAssertGreaterThan(data!.count, 3)
        XCTAssertEqual(data![0], 0xFF)
        XCTAssertEqual(data![1], 0xD8)
        XCTAssertEqual(data![2], 0xFF)
    }

    func testProcessDownscalesLargeImage() {
        let image = makeImage(width: 2048, height: 1536)
        let processed = ImageProcessor.process(image)!

        let maxSide = max(processed.processedSize.width, processed.processedSize.height)
        XCTAssertLessThanOrEqual(maxSide, ImageProcessor.defaultMaxDimension + 1)
    }

    func testProcessDoesNotUpscale() {
        let image = makeImage(width: 300, height: 200)
        let processed = ImageProcessor.process(image)!
        XCTAssertEqual(processed.processedSize.width, 300, accuracy: 1.0)
        XCTAssertEqual(processed.processedSize.height, 200, accuracy: 1.0)
    }
}
