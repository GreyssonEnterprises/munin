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

import { MuninTool } from "@munin/tool-sdk";
import type { AgentContext, ToolManifest, ToolResult } from "@munin/tool-sdk";
import manifest from "../manifest.json";

interface DictionaryEntry {
  partOfSpeech: string;
  definition: string;
  example?: string;
}

interface ApiMeaning {
  partOfSpeech: string;
  definitions: Array<{
    definition: string;
    example?: string;
  }>;
}

interface ApiResponse {
  word: string;
  phonetic?: string;
  meanings: ApiMeaning[];
}

export class DictionaryTool extends MuninTool {
  readonly manifest: ToolManifest = manifest as ToolManifest;

  async execute(
    args: Record<string, unknown>,
    context: AgentContext,
  ): Promise<ToolResult> {
    const word = args["word"] as string;
    const language = (args["language"] as string | undefined) ?? "en";

    context.log(`Looking up: "${word}" (${language})`);

    try {
      const url = `https://api.dictionaryapi.dev/api/v2/entries/${encodeURIComponent(language)}/${encodeURIComponent(word)}`;
      const res = await context.fetch(url);

      if (res.status === 404) {
        return {
          success: false,
          data: "",
          error: `Word not found: "${word}"`,
        };
      }

      if (!res.ok) {
        return {
          success: false,
          data: "",
          error: `Dictionary API error: ${res.status}`,
        };
      }

      const entries = (await res.json()) as ApiResponse[];
      const first = entries[0];
      if (!first) {
        return { success: false, data: "", error: "No results found" };
      }

      const definitions: DictionaryEntry[] = [];
      for (const meaning of first.meanings) {
        for (const def of meaning.definitions.slice(0, 3)) {
          definitions.push({
            partOfSpeech: meaning.partOfSpeech,
            definition: def.definition,
            example: def.example,
          });
        }
      }

      return {
        success: true,
        data: JSON.stringify({
          word: first.word,
          phonetic: first.phonetic ?? "",
          definitions,
        }),
      };
    } catch (err) {
      return {
        success: false,
        data: "",
        error: `Dictionary lookup failed: ${err instanceof Error ? err.message : String(err)}`,
      };
    }
  }
}

export default new DictionaryTool();
