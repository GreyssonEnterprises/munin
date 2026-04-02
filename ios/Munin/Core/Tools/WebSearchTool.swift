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

/// Web search tool using DuckDuckGo Instant Answer API (no API key required).
struct WebSearchTool: AgentTool {
    let name = "web_search"
    let description = "Search the web for current information. Returns relevant search results with titles and snippets."
    let parametersSchema = """
    {"type":"object","properties":{"query":{"type":"string","description":"Search query"},"maxResults":{"type":"integer","description":"Maximum results to return (1-10, default 5)"}},"required":["query"]}
    """

    /// URLSession used for network requests. Inject a custom session for testing.
    let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    func execute(arguments: String) async throws -> String {
        guard let data = arguments.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let query = json["query"] as? String, !query.isEmpty else {
            return "Error: Invalid arguments. Expected {\"query\": \"search terms\"}"
        }
        let maxResults = min(json["maxResults"] as? Int ?? 5, 10)

        guard let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "https://api.duckduckgo.com/?q=\(encoded)&format=json&no_html=1") else {
            return "Error: Failed to encode search query."
        }

        Log.tools.info("web_search: querying DDG for '\(query, privacy: .public)'")

        do {
            let (responseData, response) = try await session.data(for: URLRequest(url: url))
            guard let httpResponse = response as? HTTPURLResponse,
                  (200..<300).contains(httpResponse.statusCode) else {
                return "Error: Search request failed."
            }

            guard let result = try? JSONSerialization.jsonObject(with: responseData) as? [String: Any] else {
                return "Error: Failed to parse search results."
            }

            return formatResults(result, query: query, maxResults: maxResults)
        } catch {
            Log.tools.error("web_search: network error: \(error)")
            return "Error: Network request failed: \(error.localizedDescription)"
        }
    }

    /// Formats DuckDuckGo JSON response into a readable string.
    /// Internal (not private) to allow direct testing of formatting logic.
    func formatResults(_ json: [String: Any], query: String, maxResults: Int) -> String {
        var results: [String] = []

        // Abstract (main answer from DDG Instant Answer)
        if let abstract = json["AbstractText"] as? String, !abstract.isEmpty {
            let source = json["AbstractSource"] as? String ?? ""
            let url = json["AbstractURL"] as? String ?? ""
            results.append("📌 \(source): \(abstract)\n   🔗 \(url)")
        }

        // Related topics
        if let topics = json["RelatedTopics"] as? [[String: Any]] {
            for topic in topics.prefix(maxResults - results.count) {
                if let text = topic["Text"] as? String, !text.isEmpty {
                    let url = topic["FirstURL"] as? String ?? ""
                    results.append("• \(text)\n   🔗 \(url)")
                }
            }
        }

        if results.isEmpty {
            return "No results found for '\(query)'. Try a different search term."
        }

        return "Search results for '\(query)':\n\n" + results.prefix(maxResults).joined(separator: "\n\n")
    }
}
