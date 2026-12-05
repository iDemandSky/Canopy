#!/usr/bin/env node
// Type-checks SuperState with luau-lsp and the new type solver, which Studio uses:
//
// - `src` and every `.luau` file directly in `tests/types` must have no type error.
// - Each file in `tests/types/invalid` holds mistakes on purpose. Every line marked `-- EXPECT` must have an error, and
//   no other line may.
//
// The Roblox type definitions come from the luau-lsp extension of VS Code when it is installed, else they are downloaded
// once into `.luau-lsp/`. Run it with `typecheck` at the root.

import { spawnSync } from "node:child_process";
import { existsSync, mkdirSync, readdirSync, readFileSync, writeFileSync } from "node:fs";
import { homedir } from "node:os";
import { dirname, join, relative } from "node:path";
import { fileURLToPath } from "node:url";

const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..", "..");
const TYPES_DIR = join(ROOT, "tests", "types");
const INVALID_DIR = join(TYPES_DIR, "invalid");
const DEFS_URL = "https://raw.githubusercontent.com/JohnnyMorganz/luau-lsp/main/scripts/globalTypes.PluginSecurity.d.luau";
const EDITOR_DEFS = join(
    homedir(),
    "AppData",
    "Roaming",
    "Code",
    "User",
    "globalStorage",
    "johnnymorganz.luau-lsp",
    "globalTypes.PluginSecurity.d.luau",
);
const CACHED_DEFS = join(ROOT, ".luau-lsp", "globalTypes.PluginSecurity.d.luau");

// `file(line,column): KindError: message`, as luau-lsp prints a type or syntax error.
const DIAGNOSTIC = /^(.+?)\((\d+),(\d+)\): (\w*Error): (.*)$/;

function fail(message) {
    console.error(`typecheck: ${message}`);
    process.exit(1);
}

async function findDefs() {
    if (existsSync(EDITOR_DEFS)) return EDITOR_DEFS;
    if (existsSync(CACHED_DEFS)) return CACHED_DEFS;

    console.log(`Downloading the Roblox type definitions into ${relative(ROOT, CACHED_DEFS)}`);
    const response = await fetch(DEFS_URL);
    if (!response.ok) fail(`could not download ${DEFS_URL}: ${response.status}`);
    mkdirSync(dirname(CACHED_DEFS), { recursive: true });
    writeFileSync(CACHED_DEFS, await response.text());
    return CACHED_DEFS;
}

// The type and syntax errors luau-lsp reports for `paths`, as { file, line, text }.
function analyze(defs, paths) {
    const result = spawnSync(
        "luau-lsp",
        ["analyze", `--defs=@roblox=${defs}`, "--flag:LuauSolverV2=true", ...paths],
        { cwd: ROOT, encoding: "utf8" },
    );
    if (result.error) fail(`could not run luau-lsp: ${result.error.message}. Run "embr install" first.`);

    const diagnostics = [];
    for (const rawLine of `${result.stdout}\n${result.stderr}`.split(/\r?\n/)) {
        const match = rawLine.match(DIAGNOSTIC);
        if (!match) continue;
        diagnostics.push({
            file: relative(ROOT, join(ROOT, match[1])).replaceAll("\\", "/"),
            line: Number(match[2]),
            text: `${match[4]}: ${match[5]}`,
        });
    }
    return diagnostics;
}

function luauFiles(directory) {
    return readdirSync(directory)
        .filter((name) => name.endsWith(".luau"))
        .map((name) => relative(ROOT, join(directory, name)).replaceAll("\\", "/"));
}

const defs = await findDefs();
const problems = [];

// Clean code: every error is a problem.
const cleanPaths = ["src", ...luauFiles(TYPES_DIR)];
for (const diagnostic of analyze(defs, cleanPaths)) {
    problems.push(`${diagnostic.file}:${diagnostic.line}: unexpected ${diagnostic.text}`);
}

// Invalid fixtures: the errors must fall exactly on the EXPECT lines.
const invalidPaths = luauFiles(INVALID_DIR);
const diagnostics = analyze(defs, invalidPaths);
for (const path of invalidPaths) {
    const lines = readFileSync(join(ROOT, path), "utf8").split(/\r?\n/);
    const reported = new Set(diagnostics.filter((diagnostic) => diagnostic.file === path).map((diagnostic) => diagnostic.line));
    lines.forEach((text, index) => {
        const line = index + 1;
        const isExpected = text.includes("-- EXPECT");
        if (isExpected && !reported.has(line)) problems.push(`${path}:${line}: expected an error here, but none was reported`);
    });
    for (const diagnostic of diagnostics.filter((entry) => entry.file === path)) {
        const isExpected = (lines[diagnostic.line - 1] ?? "").includes("-- EXPECT");
        if (!isExpected) problems.push(`${path}:${diagnostic.line}: unexpected ${diagnostic.text}`);
    }
}

const expectedCount = invalidPaths
    .map((path) => readFileSync(join(ROOT, path), "utf8").split("-- EXPECT").length - 1)
    .reduce((total, count) => total + count, 0);

if (problems.length > 0) {
    for (const problem of problems) console.log(problem);
    console.log(`\n${problems.length} problem(s).`);
    process.exit(1);
}

console.log(`Clean: ${cleanPaths.join(", ")}. All ${expectedCount} expected errors in ${invalidPaths.length} invalid file(s) were reported, and nothing else.`);
