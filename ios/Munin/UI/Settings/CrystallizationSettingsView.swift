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

/// Placeholder for semantic crystallization settings.
///
/// The full crystallization feature (automatic topic synthesis from accumulated
/// memories) is provided by the product layer. This stub keeps the navigation
/// link in SettingsView compilable in the open-core build.
struct CrystallizationSettingsView: View {

    var body: some View {
        ContentUnavailableView(
            "Crystallization Not Available",
            systemImage: "diamond.fill",
            description: Text("Semantic crystallization requires the product layer.")
        )
        .navigationTitle("Crystallization")
        .navigationBarTitleDisplayMode(.inline)
    }
}
