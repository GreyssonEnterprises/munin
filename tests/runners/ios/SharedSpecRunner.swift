import XCTest
import Foundation

// MARK: - SharedSpecRunner

/// Reads shared JSON test specifications and runs them against iOS implementations.
/// Place this file in the Xcode test target alongside feature-specific test subclasses.
///
/// Usage:
/// ```swift
/// class CalculatorSharedSpecTests: XCTestCase {
///     func testSharedSpecs() throws {
///         let runner = SharedSpecRunner()
///         let results = try runner.runSpec(named: "calculator-spec", using: calculatorExecutor)
///         for result in results {
///             XCTAssertTrue(result.passed, "\(result.testName): \(result.failureReason ?? "")")
///         }
///     }
/// }
/// ```
class SharedSpecRunner {

    // MARK: - Types

    struct SpecFile: Decodable {
        let spec_name: String
        let version: String
        let description: String
        let test_cases: [TestCase]
    }

    struct TestCase: Decodable {
        let test_name: String
        let description: String
        let input: [String: AnyCodable]
        let expected_output: [String: AnyCodable]?
        let expected_output_contains: String?
        let expected_output_contains_any: [String]?
        let expected_output_approx: Double?
        let tolerance: Double?
        let expected_behavior: [String: AnyCodable]?
        let platform: String
        let note: String?
    }

    struct TestResult {
        let testName: String
        let passed: Bool
        let failureReason: String?
        let skipped: Bool
    }

    // MARK: - Spec Loading

    /// Load a spec file from the shared-specs directory.
    /// Expects the spec JSON files to be in the test bundle or at a known relative path.
    func loadSpec(named name: String) throws -> SpecFile {
        // Try bundle resource first
        if let url = Bundle(for: type(of: self)).url(forResource: name, withExtension: "json") {
            let data = try Data(contentsOf: url)
            return try JSONDecoder().decode(SpecFile.self, from: data)
        }

        // Fall back to relative path from repo root
        let repoRoot = findRepoRoot()
        let specPath = repoRoot.appendingPathComponent("tests/shared-specs/\(name).json")
        let data = try Data(contentsOf: specPath)
        return try JSONDecoder().decode(SpecFile.self, from: data)
    }

    /// Filter test cases to only those applicable to iOS.
    func iosTestCases(from spec: SpecFile) -> [TestCase] {
        spec.test_cases.filter { $0.platform == "both" || $0.platform == "ios" }
    }

    // MARK: - Calculator Spec Runner

    /// Run calculator spec test cases against the iOS CalculatorTool.
    func runCalculatorSpec() throws -> [TestResult] {
        let spec = try loadSpec(named: "calculator-spec")
        let tool = CalculatorTool()
        var results: [TestResult] = []

        for tc in iosTestCases(from: spec) {
            let expression = tc.input["expression"]?.stringValue ?? ""
            let args = "{\"expression\": \"\(expression)\"}"

            // Synchronous wrapper for async execute
            let output = runAsync { try await tool.execute(arguments: args) }

            let result: TestResult
            if let expected = tc.expected_output?.description, !expected.isEmpty {
                // Exact match
                let passed = output == expected
                result = TestResult(
                    testName: tc.test_name,
                    passed: passed,
                    failureReason: passed ? nil : "Expected '\(expected)', got '\(output)'",
                    skipped: false
                )
            } else if let contains = tc.expected_output_contains {
                let passed = output.contains(contains)
                result = TestResult(
                    testName: tc.test_name,
                    passed: passed,
                    failureReason: passed ? nil : "Expected output to contain '\(contains)', got '\(output)'",
                    skipped: false
                )
            } else if let approx = tc.expected_output_approx, let tol = tc.tolerance {
                let actual = Double(output) ?? Double.nan
                let passed = abs(actual - approx) <= tol
                result = TestResult(
                    testName: tc.test_name,
                    passed: passed,
                    failureReason: passed ? nil : "Expected ~\(approx) (±\(tol)), got \(output)",
                    skipped: false
                )
            } else {
                result = TestResult(testName: tc.test_name, passed: true, failureReason: nil, skipped: true)
            }

            results.append(result)
        }

        return results
    }

    // MARK: - Memory Decay Spec Runner

    /// Run memory decay spec test cases.
    func runMemoryDecaySpec() throws -> [TestResult] {
        let spec = try loadSpec(named: "memory-decay-spec")
        var results: [TestResult] = []

        for tc in iosTestCases(from: spec) {
            guard let approx = tc.expected_output_approx,
                  let tol = tc.tolerance else {
                results.append(TestResult(testName: tc.test_name, passed: true, failureReason: nil, skipped: true))
                continue
            }

            let importance = tc.input["importance"]?.doubleValue ?? 0
            let daysAgo = tc.input["days_since_access"]?.doubleValue ?? 0
            let accessCount = tc.input["access_count"]?.intValue ?? 0
            let typeName = tc.input["type"]?.stringValue ?? "general"
            let isVault = tc.input["is_vault"]?.boolValue ?? false
            let lambdaOverride = tc.input["lambda_override"]?.doubleValue

            let memoryType = MemoryType(rawValue: typeName) ?? .general
            let config: DecayConfig
            if let lambda = lambdaOverride {
                config = DecayConfig(lambda: lambda)
            } else {
                config = .default
            }

            // Build a mock Memory and compute effectiveRelevance
            let lastAccessed = Date().timeIntervalSince1970 - (daysAgo * 86400)
            let memory = Memory(
                importance: importance,
                accessCount: accessCount,
                lastAccessed: Int(lastAccessed),
                type: memoryType,
                isVault: isVault
            )

            let actual = memory.effectiveRelevance(config: config)
            let passed = abs(actual - approx) <= tol

            results.append(TestResult(
                testName: tc.test_name,
                passed: passed,
                failureReason: passed ? nil : "Expected ~\(approx) (±\(tol)), got \(actual)",
                skipped: false
            ))
        }

        return results
    }

    // MARK: - Content Filter Spec Runner

    /// Run content filter spec test cases.
    func runContentFilterSpec() throws -> [TestResult] {
        let spec = try loadSpec(named: "content-filter-spec")
        var results: [TestResult] = []

        for tc in iosTestCases(from: spec) {
            let text = tc.input["text"]?.stringValue ?? ""
            let sensitivityStr = tc.input["sensitivity"]?.stringValue ?? "standard"
            let sensitivity = LocalContentFilter.Sensitivity(rawValue: sensitivityStr) ?? .standard
            let filter = LocalContentFilter(sensitivity: sensitivity)

            let filterResult = runAsync { await filter.filter(text) }

            let expectedResult = tc.expected_output?["result"]?.stringValue ?? "pass"
            let actualResult: String
            switch filterResult {
            case .pass: actualResult = "pass"
            case .flagged: actualResult = "flagged"
            case .blocked: actualResult = "blocked"
            }

            let passed = actualResult == expectedResult
            results.append(TestResult(
                testName: tc.test_name,
                passed: passed,
                failureReason: passed ? nil : "Expected \(expectedResult), got \(actualResult)",
                skipped: false
            ))
        }

        return results
    }

    // MARK: - Spending Guard Spec Runner

    /// Run model pricing cost calculation test cases.
    func runSpendingGuardCostSpec() throws -> [TestResult] {
        let spec = try loadSpec(named: "spending-guard-spec")
        var results: [TestResult] = []

        for tc in iosTestCases(from: spec) {
            guard let modelId = tc.input["model_id"]?.stringValue,
                  let tokensIn = tc.input["tokens_in"]?.intValue,
                  let tokensOut = tc.input["tokens_out"]?.intValue,
                  let expectedCost = tc.expected_output?["cost_usd"]?.doubleValue else {
                // Skip non-cost-calculation tests
                if tc.input["limits"] != nil || tc.input["check_models"] != nil {
                    results.append(TestResult(testName: tc.test_name, passed: true, failureReason: nil, skipped: true))
                }
                continue
            }

            let actual = ModelPricing.estimateCost(modelId: modelId, tokensIn: tokensIn, tokensOut: tokensOut)
            let tolerance = 0.00001
            let passed = abs(actual - expectedCost) <= tolerance

            results.append(TestResult(
                testName: tc.test_name,
                passed: passed,
                failureReason: passed ? nil : "Expected $\(expectedCost), got $\(actual)",
                skipped: false
            ))
        }

        return results
    }

    // MARK: - Helpers

    private func findRepoRoot() -> URL {
        // Walk up from current file to find repo root (contains CLAUDE.md)
        var dir = URL(fileURLWithPath: #file).deletingLastPathComponent()
        for _ in 0..<10 {
            let marker = dir.appendingPathComponent("CLAUDE.md")
            if FileManager.default.fileExists(atPath: marker.path) {
                return dir
            }
            dir = dir.deletingLastPathComponent()
        }
        // Fallback
        return URL(fileURLWithPath: "/")
    }

    private func runAsync<T>(_ block: @escaping () async throws -> T) -> T {
        let semaphore = DispatchSemaphore(value: 0)
        var result: T!
        Task {
            result = try await block()
            semaphore.signal()
        }
        semaphore.wait()
        return result
    }
}

// MARK: - AnyCodable (minimal)

/// Minimal type-erased Codable wrapper for reading JSON spec values.
struct AnyCodable: Decodable, CustomStringConvertible {
    let value: Any

    var stringValue: String? { value as? String }
    var doubleValue: Double? { value as? Double }
    var intValue: Int? { (value as? Double).map { Int($0) } }
    var boolValue: Bool? { value as? Bool }

    var description: String {
        if let s = stringValue { return s }
        if let d = doubleValue { return d.truncatingRemainder(dividingBy: 1) == 0 ? "\(Int(d))" : "\(d)" }
        if let b = boolValue { return "\(b)" }
        return "\(value)"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let s = try? container.decode(String.self) { value = s; return }
        if let d = try? container.decode(Double.self) { value = d; return }
        if let b = try? container.decode(Bool.self) { value = b; return }
        if let arr = try? container.decode([AnyCodable].self) { value = arr; return }
        if let dict = try? container.decode([String: AnyCodable].self) { value = dict; return }
        value = "null"
    }
}
