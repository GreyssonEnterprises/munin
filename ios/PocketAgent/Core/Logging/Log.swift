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
import os

// MARK: - Log

/// Central logger factory providing named `os.Logger` instances for each subsystem.
///
/// Usage:
/// ```swift
/// Log.agent.info("Turn start: conversation=\(id, privacy: .public)")
/// Log.network.error("Request failed: \(error)")
/// Log.tools.debug("Arguments: \(args, privacy: .auto)")
/// ```
///
/// Filter in Console.app by subsystem `com.pocketagent` and choose a category.
/// All logging is zero-cost when the log level is disabled.
enum Log {
    static let subsystem = Bundle.main.bundleIdentifier ?? "com.pocketagent"

    static let network  = Logger(subsystem: subsystem, category: "network")
    static let tools    = Logger(subsystem: subsystem, category: "tools")
    static let agent    = Logger(subsystem: subsystem, category: "agent")
    static let storage  = Logger(subsystem: subsystem, category: "storage")
    static let ui       = Logger(subsystem: subsystem, category: "ui")
    static let memory   = Logger(subsystem: subsystem, category: "memory")
}
