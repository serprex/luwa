#!/usr/bin/env node
// Times bench/*.lua & bench/micro/*.lua in luwa & in the reference Lua built to wasm (scripts/mkreflua.sh), both on node.
// Each run is a fresh node process, the best of -n runs is shown (default 3).
// Outputs are compared, a mismatch is marked.
//   scripts/bench.js              every bench
//   scripts/bench.js table micro/fib   only these
//   scripts/bench.js micro        every bench in bench/micro
//   scripts/bench.js x/y.lua      a file outside bench/, from the cwd
//   scripts/bench.js -n 5         best of 5
//   scripts/bench.js --native     also time bench/lua, the reference Lua built with musl (scripts/mknativelua.sh)
//   scripts/bench.js --vs dir     also time luwa from another checkout, like a git archive of HEAD
//   scripts/bench.js -j 8         run 8 benches at once (default 1), rows still print in order
// Env vars reach luwa, so LUWA_NOJIT=1 scripts/bench.js times eval alone
//   scripts/bench.js --wasi       run bench/lua.wasm with the args after it, relative paths are from the cwd
import { fileURLToPath } from "node:url";
import path from "node:path";
import fs from "node:fs";
import { run, pool } from "./pool.js";

const here = fileURLToPath(import.meta.url);
const root = path.join(path.dirname(here), "..");
const benchdir = path.join(root, "bench");
const reflua = path.join(benchdir, "lua.wasm");
const nativelua = path.join(benchdir, "lua");

const argv = process.argv.slice(2);
if (argv[0] === "--wasi") {
  const { WASI } = await import("node:wasi");
  // The wasm's cwd is /, so map / to our cwd for relative paths & require.
  // Each absolute arg's top dir (/home of /home/x/y.lua) maps to itself.
  const preopens = { "/": process.cwd() };
  for (const a of argv.slice(1)) {
    const top = a.match(/^\/[^/]+/);
    if (top) preopens[top[0]] = top[0];
  }
  const wasi = new WASI({
    version: "preview1",
    args: ["lua", ...argv.slice(1)],
    env: {},
    preopens,
    returnOnExit: true,
  });
  const { instance } = await WebAssembly.instantiate(
    fs.readFileSync(reflua),
    wasi.getImportObject(),
  );
  process.exitCode = wasi.start(instance);
} else {
  let runs = 3,
    jobs = 1,
    native = false,
    vs = null;
  const names = [];
  for (let i = 0; i < argv.length; i++) {
    if (argv[i] === "-n") runs = +argv[++i];
    else if (argv[i] === "-j") jobs = +argv[++i];
    else if (argv[i] === "--native") native = true;
    else if (argv[i] === "--vs") vs = path.resolve(argv[++i]);
    else names.push(argv[i]);
  }
  // the .lua files in dir, as names from bench/ without .lua
  const list = (dir) =>
    fs
      .readdirSync(path.join(benchdir, dir))
      .filter((f) => f.endsWith(".lua"))
      .map((f) => path.join(dir, f.slice(0, -4)))
      .sort();
  const files = names.length
    ? names.flatMap((n) =>
        fs.existsSync(path.join(benchdir, n)) ? list(n) : [n],
      )
    : [...list(""), ...list("micro")];
  if (!fs.existsSync(reflua)) {
    console.error("bench/lua.wasm missing, run scripts/mkreflua.sh");
    process.exit(1);
  }
  if (native && !fs.existsSync(nativelua)) {
    console.error("bench/lua missing, run scripts/mknativelua.sh");
    process.exit(1);
  }
  const engines = [
    ["luwa", (f) => ["node", [path.join(root, "main.js"), f]]],
    ["ref", (f) => ["node", ["--no-warnings", here, "--wasi", f]]],
  ];
  if (native) engines.push(["native", (f) => [nativelua, [f]]]);
  if (vs) engines.push(["vs", (f) => ["node", [path.join(vs, "main.js"), f]]]);

  // Best wall time in seconds & the output of the last run
  async function time(cmd, args) {
    let best = Infinity,
      out = "",
      ok = true;
    for (let i = 0; i < runs; i++) {
      const r = await run(cmd, args);
      best = Math.min(best, r.t);
      out = r.out;
      ok = r.ok;
    }
    return { t: best, out: out.trim(), ok };
  }

  const head = ["bench", ...engines.map((e) => e[0]), "luwa/ref"];
  console.log(head.join("\t"));
  // One bench's row, its engines run one after another. A name ending in .lua is a path from the cwd
  async function row(name) {
    const file = name.endsWith(".lua")
      ? path.resolve(name)
      : path.join(benchdir, name + ".lua");
    const res = [];
    for (const [, mk] of engines) res.push(await time(...mk(file)));
    const cols = res.map((r) => (r.ok ? r.t.toFixed(3) : "err"));
    const ratio =
      res[0].ok && res[1].ok ? (res[0].t / res[1].t).toFixed(2) + "x" : "-";
    let note = "";
    if (res[0].out !== res[1].out)
      note = `\toutput differs: luwa '${res[0].out.slice(0, 60)}' ref '${res[1].out.slice(0, 60)}'`;
    return [name, ...cols, ratio].join("\t") + note;
  }
  await pool(files, jobs, row, (line) => console.log(line));
}
