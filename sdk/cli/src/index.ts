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
#!/usr/bin/env bun
// MIT License — Copyright (c) 2026 Munin (munin.dev)

import { Command } from "commander";
import { initCommand } from "./commands/init.js";
import { validateCommand } from "./commands/validate.js";
import { testCommand } from "./commands/test.js";
import { packageCommand } from "./commands/package.js";

const program = new Command();

program
  .name("munin-tools")
  .description("CLI for building, testing, and packaging Munin tools")
  .version("0.1.0");

program
  .command("init [name]")
  .description("Scaffold a new Munin tool project")
  .option("-d, --directory <dir>", "Output directory (defaults to tool name)")
  .option("--description <desc>", "Tool description")
  .option("--permissions <perms>", "Comma-separated permissions")
  .action(initCommand);

program
  .command("validate [path]")
  .description("Validate a tool manifest against the schema")
  .action(validateCommand);

program
  .command("test [path]")
  .description("Run tool tests with MockAgentContext")
  .action(testCommand);

program
  .command("package [path]")
  .description("Bundle a tool for marketplace submission")
  .option("-o, --output <file>", "Output archive path")
  .action(packageCommand);

program.parse();
