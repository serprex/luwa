// The real programs in bench/private (gitignored), for realbench.js & prof.js
import { fileURLToPath } from "node:url";
import path from "node:path";
import fs from "node:fs";
import os from "node:os";

export const root = path.join(path.dirname(fileURLToPath(import.meta.url)), "..");
export const priv = path.join(root, "bench", "private");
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
export const benches = [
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
