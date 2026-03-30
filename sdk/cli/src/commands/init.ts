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

import { existsSync, mkdirSync, writeFileSync } from "node:fs";
import { join, resolve } from "node:path";

interface InitOptions {
  directory?: string;
  description?: string;
  permissions?: string;
}

const MANIFEST_TEMPLATE = (name: string, description: string, permissions: string[]): string =>
  JSON.stringify(
    {
      name,
      version: "0.1.0",
      description,
      author: { name: "Your Name" },
      license: "MIT",
      permissions,
      parameters: {
        type: "object",
        required: ["input"],
        properties: {
          input: { type: "string", description: "Input value" },
        },
      },
      returns: {
        type: "object",
        properties: {
          result: { type: "string" },
        },
      },
      sandbox: {
        network: permissions.includes("network"),
        filesystem: false,
        maxMemoryMB: 50,
      },
      tags: [],
    },
    null,
    2,
  );

const PACKAGE_JSON_TEMPLATE = (name: string): string =>
  JSON.stringify(
    {
      name: `munin-tool-${name}`,
      version: "0.1.0",
      type: "module",
      main: "src/index.ts",
      scripts: {
        test: "bun test",
        build: "bun build src/index.ts --outdir dist --target node",
      },
      dependencies: {
        "@munin/tool-sdk": "^0.1.0",
      },
      devDependencies: {
        "@types/bun": "^1.1.0",
        typescript: "^5.5.0",
      },
    },
    null,
    2,
  );

const TSCONFIG_TEMPLATE = JSON.stringify(
  {
    compilerOptions: {
      target: "ES2022",
      module: "ESNext",
      moduleResolution: "bundler",
      strict: true,
      esModuleInterop: true,
      skipLibCheck: true,
      resolveJsonModule: true,
      declaration: true,
      outDir: "dist",
    },
    include: ["src/**/*.ts"],
    exclude: ["node_modules", "dist", "test"],
  },
  null,
  2,
);

const INDEX_TEMPLATE = (name: string): string => `// Copyright 2026 Munin Contributors
// SPDX-License-Identifier: Apache-2.0

import { MuninTool } from "@munin/tool-sdk";
import type { AgentContext, ToolManifest, ToolResult } from "@munin/tool-sdk";
import manifest from "../manifest.json";

export class ${toPascalCase(name)}Tool extends MuninTool {
  readonly manifest: ToolManifest = manifest as ToolManifest;

  async execute(
    args: Record<string, unknown>,
    context: AgentContext,
  ): Promise<ToolResult> {
    const input = args["input"] as string;
    context.log(\`Processing: \${input}\`);

    // TODO: Implement your tool logic here
    return {
      success: true,
      data: JSON.stringify({ result: input }),
    };
  }
}

export default new ${toPascalCase(name)}Tool();
`;

const TEST_TEMPLATE = (name: string): string => `// Copyright 2026 Munin Contributors
// SPDX-License-Identifier: Apache-2.0

import { describe, expect, it } from "bun:test";
import { MockAgentContext } from "@munin/tool-sdk/testing";
import tool from "../src/index.js";

describe("${name}", () => {
  it("executes successfully with valid input", async () => {
    const ctx = new MockAgentContext();
    const result = await tool.execute({ input: "test" }, ctx);
    expect(result.success).toBe(true);
  });

  it("validates arguments", () => {
    const result = tool.validateArgs({ input: "hello" });
    expect(result.valid).toBe(true);
  });

  it("rejects missing arguments", () => {
    const result = tool.validateArgs({});
    expect(result.valid).toBe(false);
  });
});
`;

function toPascalCase(str: string): string {
  return str
    .split(/[_-]/)
    .map((s) => s.charAt(0).toUpperCase() + s.slice(1))
    .join("");
}

export async function initCommand(
  name: string | undefined,
  options: InitOptions,
): Promise<void> {
  const toolName = name ?? "my_tool";

  if (!/^[a-z][a-z0-9_]{2,49}$/.test(toolName)) {
    console.error(
      `Error: Tool name must be lowercase with underscores, 3-50 chars. Got: "${toolName}"`,
    );
    process.exit(1);
  }

  const dir = resolve(options.directory ?? toolName);
  const description = options.description ?? `A Munin tool: ${toolName}`;
  const permissions = options.permissions
    ? options.permissions.split(",").map((p) => p.trim())
    : [];

  if (existsSync(dir)) {
    console.error(`Error: Directory already exists: ${dir}`);
    process.exit(1);
  }

  // Create directory structure
  mkdirSync(join(dir, "src"), { recursive: true });
  mkdirSync(join(dir, "test"), { recursive: true });

  // Write files
  writeFileSync(join(dir, "manifest.json"), MANIFEST_TEMPLATE(toolName, description, permissions));
  writeFileSync(join(dir, "package.json"), PACKAGE_JSON_TEMPLATE(toolName));
  writeFileSync(join(dir, "tsconfig.json"), TSCONFIG_TEMPLATE);
  writeFileSync(join(dir, "src", "index.ts"), INDEX_TEMPLATE(toolName));
  writeFileSync(join(dir, "test", `${toolName}.test.ts`), TEST_TEMPLATE(toolName));

  console.log(`\n  Created Munin tool project: ${toolName}\n`);
  console.log(`  ${dir}/`);
  console.log("  ├── manifest.json");
  console.log("  ├── package.json");
  console.log("  ├── tsconfig.json");
  console.log("  ├── src/");
  console.log("  │   └── index.ts");
  console.log("  └── test/");
  console.log(`  │   └── ${toolName}.test.ts`);
  console.log("");
  console.log("  Next steps:");
  console.log(`    cd ${toolName}`);
  console.log("    bun install");
  console.log("    bun test");
  console.log("");
}
