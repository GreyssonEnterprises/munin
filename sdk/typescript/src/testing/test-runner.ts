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

import type { MuninTool } from "../tool.js";
import type { ToolResult } from "../types.js";
import { MockAgentContext } from "./mock-context.js";

/** A single test case for a Munin tool. */
export interface ToolTestCase {
  /** Descriptive name for the test case. */
  name: string;
  /** Input arguments to pass to the tool. */
  args: Record<string, unknown>;
  /** Expected outcome assertions. */
  expect: {
    /** Whether the tool should succeed. */
    success: boolean;
    /** Optional: substring that must appear in `data`. */
    dataContains?: string;
    /** Optional: substring that must appear in `error`. */
    errorContains?: string;
  };
  /** Optional: seed the mock context store before execution. */
  seed?: Record<string, string>;
  /** Optional: custom fetch handler for this test case. */
  fetchHandler?: (url: string, options?: RequestInit) => Promise<Response>;
}

/** Result of running a single test case. */
export interface TestCaseResult {
  name: string;
  passed: boolean;
  error?: string;
  result?: ToolResult;
  durationMs: number;
}

/** Aggregate results from a full test run. */
export interface TestRunResult {
  tool: string;
  total: number;
  passed: number;
  failed: number;
  results: TestCaseResult[];
}

/**
 * Runs test cases against a Munin tool using `MockAgentContext`.
 *
 * @example
 * ```ts
 * const runner = new TestRunner(new MyTool());
 * const results = await runner.run([
 *   { name: "basic", args: { x: 1 }, expect: { success: true } },
 * ]);
 * console.log(`${results.passed}/${results.total} passed`);
 * ```
 */
export class TestRunner {
  constructor(private readonly tool: MuninTool) {}

  /** Run all test cases and return aggregate results. */
  async run(cases: ToolTestCase[]): Promise<TestRunResult> {
    const results: TestCaseResult[] = [];

    for (const tc of cases) {
      const start = performance.now();
      const ctx = new MockAgentContext();

      if (tc.seed) {
        ctx.seed(tc.seed);
      }

      if (tc.fetchHandler) {
        ctx.fetchHandler = tc.fetchHandler;
      }

      try {
        // Validate args first
        const validation = this.tool.validateArgs(tc.args);
        if (!validation.valid) {
          const msgs = validation.errors.map((e) => `${e.path}: ${e.message}`);
          results.push({
            name: tc.name,
            passed: !tc.expect.success, // if we expected failure, this is fine
            error: tc.expect.success
              ? `Argument validation failed: ${msgs.join(", ")}`
              : undefined,
            durationMs: performance.now() - start,
          });
          continue;
        }

        const result = await this.tool.execute(tc.args, ctx);
        const elapsed = performance.now() - start;

        const failures: string[] = [];

        if (result.success !== tc.expect.success) {
          failures.push(
            `expected success=${tc.expect.success}, got ${result.success}`,
          );
        }

        if (
          tc.expect.dataContains &&
          !result.data.includes(tc.expect.dataContains)
        ) {
          failures.push(
            `data does not contain "${tc.expect.dataContains}"`,
          );
        }

        if (
          tc.expect.errorContains &&
          (!result.error || !result.error.includes(tc.expect.errorContains))
        ) {
          failures.push(
            `error does not contain "${tc.expect.errorContains}"`,
          );
        }

        results.push({
          name: tc.name,
          passed: failures.length === 0,
          error: failures.length > 0 ? failures.join("; ") : undefined,
          result,
          durationMs: elapsed,
        });
      } catch (err) {
        results.push({
          name: tc.name,
          passed: false,
          error: `Unexpected exception: ${err instanceof Error ? err.message : String(err)}`,
          durationMs: performance.now() - start,
        });
      }
    }

    const passed = results.filter((r) => r.passed).length;
    return {
      tool: this.tool.manifest.name,
      total: results.length,
      passed,
      failed: results.length - passed,
      results,
    };
  }
}
