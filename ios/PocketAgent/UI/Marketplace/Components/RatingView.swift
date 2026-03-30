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

// MARK: - RatingView

/// Displays a star rating with optional interactive editing.
///
/// Shows filled/empty stars for the current rating. When `isEditable` is true,
/// tapping a star sets the rating to that value.
struct RatingView: View {

    /// Current rating (1–5). Zero or nil shows all empty stars.
    let rating: Int?

    /// Whether tapping stars changes the rating.
    var isEditable: Bool = false

    /// Callback when the user selects a new rating.
    var onRate: ((Int) -> Void)?

    /// Star size.
    var size: CGFloat = 16

    var body: some View {
        HStack(spacing: 2) {
            ForEach(1...5, id: \.self) { star in
                Image(systemName: star <= (rating ?? 0) ? "star.fill" : "star")
                    .font(.system(size: size))
                    .foregroundStyle(star <= (rating ?? 0) ? .yellow : .secondary.opacity(0.3))
                    .onTapGesture {
                        if isEditable {
                            onRate?(star)
                        }
                    }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(rating ?? 0) out of 5 stars")
        .accessibilityValue(isEditable ? "Double tap to rate" : "")
    }
}

// MARK: - CatalogRatingView

/// Displays catalog rating as stars plus the count of ratings.
struct CatalogRatingView: View {

    let rating: Double?
    let count: Int?

    var body: some View {
        HStack(spacing: 4) {
            RatingView(rating: rating.map { Int($0.rounded()) })
            if let count = count, count > 0 {
                Text("(\(count))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
