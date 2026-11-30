#!/usr/bin/env node
// Times the real programs in bench/private (gitignored) in luwa, the reference Lua built to wasm & native lua.
// Each is sized to take 1-3s in native lua, but mkrt, which builds rt.wasm once (0.2s, -x doesn't change it).
// Engines take turns each run, the median of -n runs is shown with the spread (max - min over median).
// Outputs are compared to native's, a mismatch is marked.
// Prints a markdown table.
//   scripts/realbench.js              every bench
//   scripts/realbench.js NBody teal   only these
//   scripts/realbench.js -n 5         5 runs (default 3)
//   scripts/realbench.js -x 2         twice the work
//   scripts/realbench.js --no-native  skip native lua
import { spawnSync } from "node:child_process";
import { fileURLToPath } from "node:url";
import path from "node:path";
import fs from "node:fs";
import os from "node:os";

const root = path.join(path.dirname(fileURLToPath(import.meta.url)), "..");
const priv = path.join(root, "bench", "private");
const drivers = path.join(priv, "drivers");

// AWFY: name, outer iterations, inner size (rebench.conf's)
const awfy = [
	["DeltaBlue", 3, 12000], ["Richards", 1, 100], ["Json", 3, 100], ["CD", 2, 250],
	["Havlak", 1, 1500], ["Bounce", 3, 1500], ["List", 4, 1500], ["Mandelbrot", 10, 500],
	["NBody", 4, 250000], ["Permute", 3, 1000], ["Queens", 4, 1000], ["Sieve", 4, 3000],
	["Storage", 2, 1000], ["Towers", 3, 600],
];
// rt.wasm is built into here, so the real one is left alone
const tmp = fs.mkdtempSync(path.join(os.tmpdir(), "realbench-"));
process.on("exit", () => fs.rmSync(tmp, { recursive: true, force: true }));
// name, dir in bench/private (or absolute), args given the scale, engines to skip
const benches = [
	...awfy.map(([name, outer, inner]) =>
		[name, "awfy/benchmarks/Lua", x => ["harness.lua", name, outer * x, inner]]),
	["teal", "teal", x => [path.join(drivers, "teal.lua"), 2 * x,
		"teal/reader.tl", "teal/check/visitors.tl", "teal/check/context.tl"]],
	["lulpeg", "lulpeg", x => [path.join(drivers, "lulpeg.lua"), 4 * x, path.join(priv, "teal/tl.lua")]],
	["fennel", "fennel", x => [path.join(drivers, "fennel.lua"), 20 * x, "src/fennel/specials.fnl"]],
	["scimark-fft", "luajit-tests/bench", x => ["scimark-fft.lua", 5000 * x]],
	["ray", "luajit-tests/bench", x => ["ray.lua", 9, 2 * Math.round(64 * Math.sqrt(x))]],
	// building rt.wasm. bootrt runs scripts/luac.js with io.popen, which ref's WASI build doesn't have
	["mkrt", root, () => ["rt/mkrt.lua", path.join(tmp, "rt.wasm")], ["ref"]],
];

const argv = process.argv.slice(2);
let runs = 3, scale = 1, native = true;
const names = [];
for (let i = 0; i < argv.length; i++) {
	if (argv[i] === "-n") runs = +argv[++i];
	else if (argv[i] === "-x") scale = +argv[++i];
	else if (argv[i] === "--no-native") native = false;
	else names.push(argv[i]);
}

const engines = [
	["luwa", args => ["node", [path.join(root, "main.js"), ...args]]],
	["ref", args => ["node", ["--no-warnings", path.join(root, "scripts", "bench.js"), "--wasi", ...args]]],
];
if (native) engines.push(["native", args => ["lua", args]]);

// AWFY prints its own timings, drop those lines before comparing
const clean = s => s.split("\n").filter(l => !/\d+us\b/.test(l)).join("\n").trim();
const median = a => {
	const s = [...a].sort((x, y) => x - y), m = s.length >> 1;
	return s.length & 1 ? s[m] : (s[m - 1] + s[m]) / 2;
};
const fmt = t => t >= 10 ? t.toFixed(1) : t.toFixed(2);

console.log(`| bench | ${engines.map(e => e[0]).join(" | ")} | luwa/ref |`);
console.log(`|---|${engines.map(() => "---|").join("")}---|`);
for (const [name, dir, mkargs, skip = []] of benches) {
	if (names.length && !names.includes(name)) continue;
	const cwd = path.resolve(priv, dir);
	if (!fs.existsSync(cwd)) continue;
	const args = mkargs(scale).map(String);
	const times = engines.map(() => []), outs = engines.map(() => ""), ok = engines.map(() => true);
	for (let r = 0; r < runs; r++) {
		// rotate who goes first, so no engine always runs after the same one
		for (let k = 0; k < engines.length; k++) {
			const e = (k + r) % engines.length;
			if (skip.includes(engines[e][0])) continue;
			const [cmd, cargs] = engines[e][1](args);
			const t0 = process.hrtime.bigint();
			const res = spawnSync(cmd, cargs, { cwd, encoding: "utf8", timeout: 600000, maxBuffer: 1 << 28 });
			times[e].push(Number(process.hrtime.bigint() - t0) / 1e9);
			outs[e] = clean((res.stdout || "") + (res.stderr || ""));
			if (res.status !== 0) ok[e] = false;
		}
	}
	const meds = times.map(median);
	const cols = engines.map((en, e) => {
		if (skip.includes(en[0])) return "-";
		if (!ok[e]) return "err";
		const spread = (Math.max(...times[e]) - Math.min(...times[e])) / meds[e] * 100;
		return `${fmt(meds[e])}s ±${spread.toFixed(0)}%`;
	});
	const ratio = ok[0] && ok[1] && !skip.includes("ref") ? (meds[0] / meds[1]).toFixed(2) + "x" : "-";
	const base = native ? 2 : 1;
	const bad = engines.map((e, i) => i !== base && !skip.includes(e[0]) && outs[i] !== outs[base] ? e[0] : null)
		.filter(Boolean);
	const note = bad.length ? ` output differs: ${bad.join(", ")}` : "";
	console.log(`| ${name} | ${cols.join(" | ")} | ${ratio}${note} |`);
}
