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

// MARK: - ImageStore

/// In-memory cache for processed images, bounded by ``maxImages``.
///
/// When full, the oldest image (by capture time) is evicted to make room.
actor ImageStore {

    private var images: [String: ProcessedImage] = [:]

    /// Maximum number of images retained simultaneously.
    let maxImages: Int

    init(maxImages: Int = 10) {
        self.maxImages = maxImages
    }

    // MARK: - Public API

    /// Stores a processed image, evicting the oldest if at capacity. Returns the image's ID.
    @discardableResult
    func store(_ image: ProcessedImage) -> String {
        if images.count >= maxImages {
            if let oldest = images.values.min(by: { $0.capturedAt < $1.capturedAt }) {
                images.removeValue(forKey: oldest.id)
            }
        }
        images[image.id] = image
        return image.id
    }

    /// Retrieves an image by ID, or returns `nil` if not found.
    func fetch(_ id: String) -> ProcessedImage? {
        images[id]
    }

    /// Removes all stored images.
    func clear() {
        images.removeAll()
    }

    /// Current number of stored images.
    var count: Int { images.count }
}
