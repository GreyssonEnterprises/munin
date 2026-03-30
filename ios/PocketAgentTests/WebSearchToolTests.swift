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
@testable import PocketAgent

// MARK: - MockURLProtocol

final class MockURLProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var requestHandler: ((URLRequest) throws -> (HTTPURLResponse, Data))?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let handler = MockURLProtocol.requestHandler else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        do {
            let (response, data) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

// MARK: - WebSearchToolTests

final class WebSearchToolTests: XCTestCase {

    var mockSession: URLSession!
    var tool: WebSearchTool!

    override func setUp() {
        super.setUp()
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        mockSession = URLSession(configuration: config)
        tool = WebSearchTool(session: mockSession)
    }

    override func tearDown() {
        MockURLProtocol.requestHandler = nil
        mockSession = nil
        tool = nil
        super.tearDown()
    }

    func testValidSearchQuery() async throws {
        let ddgJSON: [String: Any] = [
            "AbstractText": "Swift is a modern programming language.",
            "AbstractSource": "Wikipedia",
            "AbstractURL": "https://en.wikipedia.org/wiki/Swift",
            "RelatedTopics": [] as [[String: Any]]
        ]
        let data = try JSONSerialization.data(withJSONObject: ddgJSON)
        MockURLProtocol.requestHandler = { _ in
            let response = HTTPURLResponse(
                url: URL(string: "https://api.duckduckgo.com")!,
                statusCode: 200,
                httpVersion: nil,
                headerFields: nil
            )!
            return (response, data)
        }

        let result = try await tool.execute(arguments: #"{"query":"Swift programming"}"#)
        XCTAssertTrue(result.contains("Swift is a modern programming language."))
        XCTAssertTrue(result.contains("📌"))
        XCTAssertTrue(result.contains("Search results for 'Swift programming'"))
    }

    func testEmptyQuery() async throws {
        let result = try await tool.execute(arguments: #"{"query":""}"#)
        XCTAssertTrue(result.hasPrefix("Error:"))
    }

    func testInvalidJSON() async throws {
        let result = try await tool.execute(arguments: "not valid json at all")
        XCTAssertTrue(result.hasPrefix("Error:"))
    }

    func testNetworkError() async throws {
        MockURLProtocol.requestHandler = { _ in
            throw URLError(.notConnectedToInternet)
        }
        let result = try await tool.execute(arguments: #"{"query":"swift"}"#)
        XCTAssertTrue(result.contains("Error:"))
    }

    func testMaxResultsCapping() async throws {
        let topics: [[String: Any]] = (1...15).map { i in
            ["Text": "Topic \(i)", "FirstURL": "https://example.com/\(i)"]
        }
        let ddgJSON: [String: Any] = [
            "AbstractText": "",
            "RelatedTopics": topics
        ]
        let data = try JSONSerialization.data(withJSONObject: ddgJSON)
        MockURLProtocol.requestHandler = { _ in
            let response = HTTPURLResponse(
                url: URL(string: "https://api.duckduckgo.com")!,
                statusCode: 200,
                httpVersion: nil,
                headerFields: nil
            )!
            return (response, data)
        }
        // maxResults=15 in arguments should be capped to 10 inside execute()
        let result = try await tool.execute(arguments: #"{"query":"topics","maxResults":15}"#)
        let topicMatches = (1...15).filter { result.contains("Topic \($0)") }
        XCTAssertLessThanOrEqual(topicMatches.count, 10)
    }

    func testResultFormatting() {
        let json: [String: Any] = [
            "AbstractText": "Test abstract content",
            "AbstractSource": "TestSource",
            "AbstractURL": "https://test.com",
            "RelatedTopics": [
                ["Text": "Related item one", "FirstURL": "https://related.com/1"]
            ] as [[String: Any]]
        ]
        let result = tool.formatResults(json, query: "test", maxResults: 5)
        XCTAssertTrue(result.contains("📌 TestSource:"))
        XCTAssertTrue(result.contains("🔗 https://test.com"))
        XCTAssertTrue(result.contains("• Related item one"))
        XCTAssertTrue(result.contains("Search results for 'test'"))
    }

    func testNoResultsMessage() {
        let json: [String: Any] = [
            "AbstractText": "",
            "RelatedTopics": [] as [[String: Any]]
        ]
        let result = tool.formatResults(json, query: "xyzzy12345", maxResults: 5)
        XCTAssertTrue(result.contains("No results found"))
        XCTAssertTrue(result.contains("xyzzy12345"))
    }
}
