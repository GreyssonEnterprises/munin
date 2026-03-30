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

import { describe, expect, it } from "bun:test";
import { MockAgentContext } from "@munin/tool-sdk/testing";
import tool from "../src/index.js";

describe("dictionary_lookup", () => {
  it("has valid manifest", () => {
    expect(tool.manifest.name).toBe("dictionary_lookup");
    expect(tool.manifest.permissions).toContain("network");
  });

  it("validates args", () => {
    expect(tool.validateArgs({ word: "hello" }).valid).toBe(true);
    expect(tool.validateArgs({}).valid).toBe(false);
  });

  it("looks up a word with mocked API", async () => {
    const ctx = new MockAgentContext();
    ctx.fetchHandler = async () =>
      new Response(
        JSON.stringify([
          {
            word: "hello",
            phonetic: "/həˈloʊ/",
            meanings: [
              {
                partOfSpeech: "interjection",
                definitions: [
                  {
                    definition: "Used as a greeting",
                    example: "Hello, how are you?",
                  },
                ],
              },
            ],
          },
        ]),
      );

    const result = await tool.execute({ word: "hello" }, ctx);
    expect(result.success).toBe(true);

    const data = JSON.parse(result.data);
    expect(data.word).toBe("hello");
    expect(data.definitions).toHaveLength(1);
    expect(data.definitions[0].partOfSpeech).toBe("interjection");
  });

  it("handles word not found", async () => {
    const ctx = new MockAgentContext();
    ctx.fetchHandler = async () => new Response("", { status: 404 });

    const result = await tool.execute({ word: "asdfghjkl" }, ctx);
    expect(result.success).toBe(false);
    expect(result.error).toContain("not found");
  });
});
