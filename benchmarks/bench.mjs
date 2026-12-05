#!/usr/bin/env node
// Records the `[bench]` lines of `lest bench` and `lest memory` in `benchmarks/<version>.json`, and compares two
// recordings. Lest needs Roblox Studio, so `record` runs only on a machine that has it. See `benchmarks/README.md`.
//
//   node benchmarks/bench.mjs record [--runs 2] [--name <version>] [--only bench|memory] [--skip-build]
//   node benchmarks/bench.mjs compare <old> [<new>] [--threshold 25] [--all]
//   node benchmarks/bench.mjs list

import { spawnSync, spawn } from "node:child_process";
import { readFileSync, writeFileSync, readdirSync, existsSync, mkdirSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const BENCH_DIR = dirname(fileURLToPath(import.meta.url));
const ROOT = dirname(BENCH_DIR);
const PLACE = ".lest/superstate-bench.rbxlx";
const SUITES = ["bench", "memory"];
const IS_WINDOWS = process.platform === "win32";

function fail(message) {
    console.error(`bench: ${message}`);
    process.exit(1);
}

function parseOptions(args) {
    const positional = [];
    const options = {};
    for (let index = 0; index < args.length; index++) {
        const arg = args[index];
        if (!arg.startsWith("--")) {
            positional.push(arg);
            continue;
        }
        const name = arg.slice(2);
        const isFlag = name === "all" || name === "skip-build";
        if (isFlag) {
            options[name] = true;
            continue;
        }
        const value = args[index + 1];
        if (value === undefined) fail(`--${name} needs a value`);
        options[name] = value;
        index++;
    }
    return { positional, options };
}

function packageVersion() {
    const path = join(ROOT, "ember.toml");
    if (!existsSync(path)) fail("no ember.toml, so give the recording a name with --name");
    const match = readFileSync(path, "utf8").match(/^version\s*=\s*"([^"]+)"/m);
    if (!match) fail("no version in ember.toml, so give the recording a name with --name");
    return match[1];
}

function gitCommit() {
    const result = spawnSync("git", ["rev-parse", "--short", "HEAD"], { cwd: ROOT, encoding: "utf8" });
    if (result.status !== 0) return null;
    const commit = result.stdout.trim();
    const dirty = spawnSync("git", ["status", "--porcelain", "--", "src", "tests/bench", "tests/memory"], { cwd: ROOT, encoding: "utf8" });
    const hasChanges = dirty.status === 0 && dirty.stdout.trim() !== "";
    return hasChanges ? `${commit}-dirty` : commit;
}

// Runs a command in the repository, shows its output as it comes, and returns the output.
function run(command, args) {
    return new Promise((resolve) => {
        console.log(`> ${command} ${args.join(" ")}`);
        const child = spawn(command, args, { cwd: ROOT, shell: IS_WINDOWS });
        let output = "";
        const collect = (chunk, stream) => {
            output += chunk.toString();
            stream.write(chunk);
        };
        child.stdout.on("data", (chunk) => collect(chunk, process.stdout));
        child.stderr.on("data", (chunk) => collect(chunk, process.stderr));
        child.on("error", (error) => fail(`could not run ${command}: ${error.message}`));
        child.on("close", (code) => {
            if (code !== 0) fail(`${command} ${args.join(" ")} exited with ${code}`);
            resolve(output);
        });
    });
}

// A metric is a piece such as `median 1.23 us` or `640 bytes each (1000 made)`. The name is the text before the
// number, or the unit when there is none.
const METRIC = /^(.*?)\s*(-?\d+(?:\.\d+)?)\s*(us|µs|ms|bytes|x)\b/;

function parseLine(rawLine) {
    const line = rawLine.replace(/\x1b\[[0-9;]*m/g, "");
    const start = line.indexOf("[bench] ");
    if (start === -1) return null;
    const body = line.slice(start + "[bench] ".length).trim();
    // Names could hold `: ` themselves, and the metrics never do, so the last one splits them.
    const split = body.lastIndexOf(": ");
    if (split === -1) return null;
    const key = body.slice(0, split);
    const metrics = {};
    const pieces = body.slice(split + 2).replace(/\([^)]*\)/g, "").split(", ");
    for (const piece of pieces) {
        const match = piece.trim().match(METRIC);
        if (!match) continue;
        const unit = match[3] === "µs" ? "us" : match[3];
        const name = match[1].trim() || unit;
        metrics[name] = { unit, value: Number(match[2]) };
    }
    if (Object.keys(metrics).length === 0) return null;
    return { key, metrics };
}

function addRun(results, output) {
    for (const line of output.split(/\r?\n/)) {
        const parsed = parseLine(line);
        if (!parsed) continue;
        const entry = (results[parsed.key] ??= {});
        for (const [name, { unit, value }] of Object.entries(parsed.metrics)) {
            const metric = (entry[name] ??= { unit, values: [] });
            metric.values.push(value);
        }
    }
}

// JSON with one measurement per line, so a diff between two recordings stays readable.
function serialize(recording) {
    const { results, ...header } = recording;
    const lines = ["{"];
    for (const [field, value] of Object.entries(header)) {
        lines.push(`  ${JSON.stringify(field)}: ${JSON.stringify(value)},`);
    }
    lines.push(`  "results": {`);
    const suites = Object.keys(results);
    suites.forEach((suite, suiteIndex) => {
        lines.push(`    ${JSON.stringify(suite)}: {`);
        const keys = Object.keys(results[suite]);
        keys.forEach((key, keyIndex) => {
            const comma = keyIndex < keys.length - 1 ? "," : "";
            lines.push(`      ${JSON.stringify(key)}: ${JSON.stringify(results[suite][key])}${comma}`);
        });
        lines.push(`    }${suiteIndex < suites.length - 1 ? "," : ""}`);
    });
    lines.push("  }", "}", "");
    return lines.join("\n");
}

function recordingPath(name) {
    return join(BENCH_DIR, `${name}.json`);
}

async function record(options) {
    const runs = Number(options.runs ?? 2);
    if (!Number.isInteger(runs) || runs < 1) fail("--runs must be a whole number of at least 1");
    if (options.only && !SUITES.includes(options.only)) fail(`--only must be one of ${SUITES.join(", ")}`);
    const suites = options.only ? [options.only] : SUITES;

    const name = options.name ?? packageVersion();
    const path = recordingPath(name);

    // Lest does not rebuild its place, so a stale place would measure old code.
    if (!options["skip-build"]) {
        mkdirSync(join(ROOT, ".lest"), { recursive: true });
        await run("larvae", ["process"]);
        await run("rojo", ["build", "bench.project.json", "-o", PLACE]);
    }

    // With --only, the other suite keeps the numbers it already has in the file.
    const previous = options.only && existsSync(path) ? JSON.parse(readFileSync(path, "utf8")) : null;
    const results = { ...(previous?.results ?? {}) };
    for (const suite of suites) {
        const suiteResults = {};
        for (let index = 1; index <= runs; index++) {
            console.log(`== lest ${suite}, run ${index} of ${runs}`);
            addRun(suiteResults, await run("lest", [suite]));
        }
        if (Object.keys(suiteResults).length === 0) fail(`lest ${suite} printed no [bench] lines`);
        results[suite] = suiteResults;
    }

    const recording = {
        name,
        version: existsSync(join(ROOT, "ember.toml")) ? packageVersion() : null,
        commit: gitCommit(),
        recordedAt: new Date().toISOString().slice(0, 10),
        platform: process.platform,
        results,
    };
    writeFileSync(path, serialize(recording));
    const count = Object.values(results).reduce((total, suite) => total + Object.keys(suite).length, 0);
    console.log(`Wrote benchmarks/${name}.json with ${count} measurements.`);
}

function load(name) {
    const path = recordingPath(name);
    if (!existsSync(path)) fail(`no recording named ${name}. Run "node benchmarks/bench.mjs list" to see them.`);
    return JSON.parse(readFileSync(path, "utf8"));
}

// Every measurement of a recording as `suite / key, metric` → { unit, values }.
function flatten(recording) {
    const flat = new Map();
    for (const [suite, entries] of Object.entries(recording.results)) {
        for (const [key, metrics] of Object.entries(entries)) {
            for (const [name, metric] of Object.entries(metrics)) {
                flat.set(`${suite} / ${key}, ${name}`, metric);
            }
        }
    }
    return flat;
}

function median(values) {
    const sorted = [...values].sort((a, b) => a - b);
    const middle = Math.floor(sorted.length / 2);
    return sorted.length % 2 === 1 ? sorted[middle] : (sorted[middle - 1] + sorted[middle]) / 2;
}

function format(values, unit) {
    const low = Math.min(...values);
    const high = Math.max(...values);
    const digits = (value) => (Math.abs(value) >= 100 ? value.toFixed(0) : Math.abs(value) >= 10 ? value.toFixed(1) : value.toFixed(2));
    const range = low === high ? digits(low) : `${digits(low)}–${digits(high)}`;
    return `${range} ${unit}`;
}

// Every metric is a cost (time or bytes), so higher is worse. A change is flagged
// when the median moved by more than the threshold and the runs of the two recordings do not overlap.
function compare(positional, options) {
    const [oldName, newNameArg] = positional;
    if (!oldName) fail("compare needs the name of a recording, such as 0.1.0");
    const newName = newNameArg ?? packageVersion();
    const threshold = Number(options.threshold ?? 25);
    const before = load(oldName);
    const after = load(newName);

    const rows = [];
    const missing = [];
    let worse = 0;
    let better = 0;
    const oldFlat = flatten(before);
    const newFlat = flatten(after);
    for (const [label, metric] of newFlat) {
        const old = oldFlat.get(label);
        if (!old) {
            missing.push(`only in ${newName}: ${label}`);
            continue;
        }
        const base = median(old.values);
        const change = base === 0 ? 0 : ((median(metric.values) - base) / base) * 100;
        const isApart = Math.min(...metric.values) > Math.max(...old.values) || Math.max(...metric.values) < Math.min(...old.values);
        const isLarge = Math.abs(change) > threshold;
        const isFlagged = isApart && isLarge;
        let mark = "";
        if (isFlagged && change > 0) {
            mark = "worse";
            worse++;
        } else if (isFlagged) {
            mark = "better";
            better++;
        }
        const shouldShow = options.all || isFlagged;
        if (shouldShow) {
            const sign = change > 0 ? "+" : "";
            rows.push(`| ${label} | ${format(old.values, old.unit)} | ${format(metric.values, metric.unit)} | ${sign}${change.toFixed(0)}% | ${mark} |`);
        }
    }
    for (const label of oldFlat.keys()) {
        if (!newFlat.has(label)) missing.push(`only in ${oldName}: ${label}`);
    }

    console.log(`# ${oldName} → ${newName}\n`);
    console.log(`Recorded ${before.recordedAt} (${before.commit ?? "no commit"}) and ${after.recordedAt} (${after.commit ?? "no commit"}).`);
    console.log(`${worse} worse and ${better} better by more than ${threshold}%, with runs that do not overlap.\n`);
    if (rows.length > 0) {
        console.log("| Measurement | Before | After | Change | |");
        console.log("| --- | --- | --- | --- | --- |");
        for (const row of rows) console.log(row);
        console.log("");
    }
    if (missing.length > 0) {
        console.log("Not in both recordings:");
        for (const line of missing) console.log(`- ${line}`);
    }
}

function list() {
    const names = readdirSync(BENCH_DIR)
        .filter((file) => file.endsWith(".json"))
        .map((file) => file.slice(0, -".json".length));
    if (names.length === 0) {
        console.log("No recordings yet.");
        return;
    }
    for (const name of names) {
        const recording = load(name);
        console.log(`${name}: superstate ${recording.version ?? "unversioned"}, recorded ${recording.recordedAt} at ${recording.commit ?? "no commit"}`);
    }
}

const [command, ...rest] = process.argv.slice(2);
const { positional, options } = parseOptions(rest);
if (command === "record") {
    await record(options);
} else if (command === "compare") {
    compare(positional, options);
} else if (command === "list") {
    list();
} else {
    console.log(readFileSync(fileURLToPath(import.meta.url), "utf8").split("\n").slice(1, 7).join("\n").replace(/^\/\/ ?/gm, ""));
    process.exit(command ? 1 : 0);
}
