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

// MARK: - ImageStoreTests

final class ImageStoreTests: XCTestCase {

    private var store: ImageStore!

    override func setUp() async throws {
        try await super.setUp()
        store = ImageStore(maxImages: 3)
    }

    override func tearDown() async throws {
        store = nil
        try await super.tearDown()
    }

    // MARK: - Helpers

    private func makeProcessedImage(capturedAt: Int64 = Int64(Date().timeIntervalSince1970)) -> ProcessedImage {
        ProcessedImage(
            id:            UUID().uuidString,
            originalSize:  CGSize(width: 400, height: 300),
            processedSize: CGSize(width: 400, height: 300),
            base64Data:    "dGVzdA==",  // "test" in Base64
            byteCount:     100,
            capturedAt:    capturedAt
        )
    }

    // MARK: - Tests

    func testStoreAndFetch() async {
        let image = makeProcessedImage()
        let storedId = await store.store(image)

        XCTAssertEqual(storedId, image.id)
        let fetched = await store.fetch(image.id)
        XCTAssertNotNil(fetched)
        XCTAssertEqual(fetched?.id, image.id)
    }

    func testFetchMissingReturnsNil() async {
        let fetched = await store.fetch("does-not-exist")
        XCTAssertNil(fetched)
    }

    func testMaxImagesEvictsOldest() async {
        let old    = makeProcessedImage(capturedAt: 1000)
        let middle = makeProcessedImage(capturedAt: 2000)
        let recent = makeProcessedImage(capturedAt: 3000)
        let newest = makeProcessedImage(capturedAt: 4000)  // triggers eviction

        await store.store(old)
        await store.store(middle)
        await store.store(recent)

        let countBefore = await store.count
        XCTAssertEqual(countBefore, 3)

        await store.store(newest)

        let countAfter = await store.count
        XCTAssertEqual(countAfter, 3, "Should stay at maxImages=3")

        // Oldest should have been evicted.
        let evicted = await store.fetch(old.id)
        XCTAssertNil(evicted, "Oldest image should be evicted")

        // Most recent should still be there.
        let kept = await store.fetch(newest.id)
        XCTAssertNotNil(kept)
    }

    func testClear() async {
        await store.store(makeProcessedImage())
        await store.store(makeProcessedImage())

        await store.clear()

        let count = await store.count
        XCTAssertEqual(count, 0)
    }

    func testCountAccurate() async {
        let count0 = await store.count
        XCTAssertEqual(count0, 0)
        await store.store(makeProcessedImage())
        let count1 = await store.count
        XCTAssertEqual(count1, 1)
        await store.store(makeProcessedImage())
        let count2 = await store.count
        XCTAssertEqual(count2, 2)
    }
}
