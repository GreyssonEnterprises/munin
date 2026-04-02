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

// MARK: - MarketplaceManager

/// Orchestrates marketplace operations: catalog fetching, tool installation,
/// uninstallation, and runtime registration with the agent's ``ToolRegistry``.
///
/// This actor is the single entry point for all marketplace state changes.
/// UI views observe ``installedTools`` and ``catalog`` for display.
actor MarketplaceManager {

    /// All installed tools (cached from SQLite for fast UI access).
    private(set) var installedTools: [InstalledTool] = []

    /// The current catalog of available tools (fetched or bundled).
    private(set) var catalog: [CatalogEntry] = []

    /// The last time the catalog was fetched.
    private var lastCatalogFetch: Date?

    /// Cache duration for catalog (1 hour).
    private let catalogCacheDuration: TimeInterval = 3600

    private let store: InstalledToolStore
    private let toolStorage: ToolStorage
    private let toolRegistry: ToolRegistry
    private let bundledProviders: [String: any ToolProvider]

    private static let logger = Logger(subsystem: "app.heymunin", category: "marketplace")

    // MARK: - Init

    init(
        store: InstalledToolStore,
        toolStorage: ToolStorage,
        toolRegistry: ToolRegistry,
        bundledProviders: [String: any ToolProvider] = [:]
    ) {
        self.store = store
        self.toolStorage = toolStorage
        self.toolRegistry = toolRegistry
        self.bundledProviders = bundledProviders
    }

    // MARK: - Catalog

    /// Loads the catalog from the bundled JSON. Network catalog is for future phases.
    func loadCatalog() {
        catalog = Self.bundledCatalog()
        Self.logger.info("Loaded bundled catalog with \(self.catalog.count) tools")
    }

    /// Returns the bundled catalog from the app's marketplace tools.
    private static func bundledCatalog() -> [CatalogEntry] {
        let tools: [(any ToolProvider, ToolCategory)] = [
            (UnitConverterTool(), .utilities),
            (RandomNumberTool(), .fun),
            (TextTransformTool(), .utilities),
        ]

        return tools.map { provider, category in
            CatalogEntry(
                manifest: provider.manifest,
                category: category
            )
        }
    }

    // MARK: - Load Installed

    /// Loads installed tools from SQLite and re-registers enabled ones with the registry.
    func loadInstalledTools() async {
        do {
            installedTools = try store.fetchAll()
            // Register all enabled tools.
            for tool in installedTools where tool.enabled {
                await registerTool(name: tool.name)
            }
            Self.logger.info("Loaded \(self.installedTools.count) installed tools")
        } catch {
            Self.logger.error("Failed to load installed tools: \(error.localizedDescription)")
        }
    }

    // MARK: - Install

    /// Installs a tool from the catalog.
    ///
    /// - Parameter name: The tool's unique identifier.
    /// - Throws: ``MarketplaceError`` if the tool is not found or already installed.
    func install(name: String) async throws {
        // Check not already installed.
        guard !installedTools.contains(where: { $0.name == name }) else {
            throw MarketplaceError.alreadyInstalled(name)
        }

        // Find in catalog.
        guard let entry = catalog.first(where: { $0.manifest.name == name }) else {
            throw MarketplaceError.toolNotFound(name)
        }

        // Validate manifest.
        try entry.manifest.validate()

        // Save to store.
        let installed = try InstalledTool(
            manifest: entry.manifest,
            category: entry.category?.rawValue
        )
        try store.save(installed)

        // Update cache.
        installedTools = try store.fetchAll()

        // Register with agent.
        await registerTool(name: name)

        Self.logger.info("Installed tool: \(name)")
    }

    // MARK: - Uninstall

    /// Uninstalls a tool, removing it from the registry and storage.
    ///
    /// - Parameter name: The tool's unique identifier.
    func uninstall(name: String) async throws {
        // Unregister from agent.
        await toolRegistry.unregister(name: name)

        // Delete from store.
        try store.delete(name: name)

        // Clean up sandbox storage.
        await toolStorage.deleteAll(toolName: name)

        // Update cache.
        installedTools = try store.fetchAll()

        Self.logger.info("Uninstalled tool: \(name)")
    }

    // MARK: - Enable/Disable

    /// Enables or disables an installed tool.
    func setEnabled(_ enabled: Bool, name: String) async throws {
        try store.setEnabled(enabled, name: name)
        if enabled {
            await registerTool(name: name)
        } else {
            await toolRegistry.unregister(name: name)
        }
        installedTools = try store.fetchAll()
    }

    // MARK: - Rating

    /// Sets the user's rating for an installed tool.
    func rate(name: String, rating: Int) throws {
        try store.setRating(rating, name: name)
        installedTools = try store.fetchAll()
    }

    // MARK: - Query

    /// Returns whether a tool is installed.
    func isInstalled(name: String) -> Bool {
        installedTools.contains { $0.name == name }
    }

    /// Returns catalog entries filtered by category.
    func catalogByCategory(_ category: ToolCategory) -> [CatalogEntry] {
        catalog.filter { $0.category == category }
    }

    /// Searches the catalog by name, description, or tags.
    func searchCatalog(query: String) -> [CatalogEntry] {
        let lowered = query.lowercased()
        return catalog.filter { entry in
            entry.manifest.name.lowercased().contains(lowered) ||
            entry.manifest.description.lowercased().contains(lowered) ||
            (entry.manifest.tags ?? []).contains { $0.lowercased().contains(lowered) }
        }
    }

    /// Returns featured tools from the catalog.
    func featuredTools() -> [CatalogEntry] {
        catalog.filter { $0.featured == true }
    }

    // MARK: - Private

    /// Registers a tool with the agent's ToolRegistry.
    private func registerTool(name: String) async {
        guard let provider = bundledProviders[name] else {
            Self.logger.warning("No provider found for tool: \(name)")
            return
        }

        let storage = self.toolStorage
        let bridged = MarketplaceTool(
            provider: provider,
            contextFactory: { toolName in
                let networkAllowed = provider.manifest.sandbox?.effectiveNetwork ?? false
                return ToolContext(
                    toolName: toolName,
                    storage: storage,
                    networkAllowed: networkAllowed
                )
            }
        )
        await toolRegistry.register(bridged)
    }
}

// MARK: - MarketplaceError

/// Errors from marketplace operations.
enum MarketplaceError: LocalizedError {
    case toolNotFound(String)
    case alreadyInstalled(String)
    case manifestInvalid(String)

    var errorDescription: String? {
        switch self {
        case .toolNotFound(let name):
            return "Tool '\(name)' not found in marketplace catalog"
        case .alreadyInstalled(let name):
            return "Tool '\(name)' is already installed"
        case .manifestInvalid(let reason):
            return "Invalid tool manifest: \(reason)"
        }
    }
}
