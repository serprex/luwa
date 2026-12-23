#!/usr/bin/env node
// Runs a bench in luwa under node's --cpu-prof & prints where the time went, as markdown tables.
// JIT modules get a name section under --cpu-prof (see rt.js), so JIT'd Lua functions show as source:line,
// prelude functions as prelude/name & rt funcs copied into JIT modules as jit/name.
//   scripts/prof.js fennel             a bench from benches.js
//   scripts/prof.js -x 2 NBody         twice the work
//   scripts/prof.js -t 40 teal         top 40 rows (default 25)
//   scripts/prof.js -- f.lua a b       any script, run from the cwd
//   scripts/prof.js --main dir/main.js  another luwa, eg a build kept elsewhere
//   scripts/prof.js --keep out.cpuprofile fennel   keep the profile, to open in devtools
//   scripts/prof.js --callers frame.retframe CD     also who calls a function: the nearest Lua function above
//   scripts/prof.js --dump /tmp/jd fennel   also write the JIT modules to /tmp/jd, see scripts/jitdump.js
// Also prints LUWA_JITTIME's stats. Tables:
//   by kind: JIT'd Lua code, prelude, copied rt funcs, eval, the other rt funcs, GC, the rest (V8 & JS).
//   self: the top functions by self time.
//   by Lua function: each sample goes to the nearest JIT'd Lua function on its stack, so a function's
//   share counts the rt funcs it calls (table lookups, calls, GC it causes), up to the next Lua function.
//   The prelude's local functions are numbered (prelude/?3), with the Lua function that calls them most.
import { spawnSync } from "node:child_process";
import path from "node:path";
import fs from "node:fs";
import os from "node:os";
import { root, priv, benches } from "./benches.js";

const argv = process.argv.slice(2);
let scale = 1,
  top = 25,
  main = path.join(root, "main.js"),
  keep = null,
  script = null;
let name = null,
  callof = null,
  dump = null;
for (let i = 0; i < argv.length; i++) {
  if (argv[i] === "-x") scale = +argv[++i];
  else if (argv[i] === "-t") top = +argv[++i];
  else if (argv[i] === "--main") main = path.resolve(argv[++i]);
  else if (argv[i] === "--keep") keep = path.resolve(argv[++i]);
  else if (argv[i] === "--callers") callof = argv[++i];
  else if (argv[i] === "--dump") dump = path.resolve(argv[++i]);
  else if (argv[i] === "--") {
    script = argv.slice(i + 1);
    break;
  } else name = argv[i];
}
let cwd, args;
if (script) {
  cwd = process.cwd();
  args = script;
  name = script.join(" ");
} else {
  const b = benches.find((b) => b[0] === name);
  if (!b) {
    console.error(
      `prof: no bench ${name}, one of: ${benches.map((b) => b[0]).join(" ")}`,
    );
    process.exit(1);
  }
  cwd = path.resolve(priv, b[1]);
  args = b[2](scale).map(String);
}

const dir = fs.mkdtempSync(path.join(os.tmpdir(), "prof-"));
process.on("exit", () => fs.rmSync(dir, { recursive: true, force: true }));
const t0 = process.hrtime.bigint();
const res = spawnSync(
  "node",
  ["--cpu-prof", "--cpu-prof-dir", dir, main, ...args],
  {
    cwd,
    encoding: "utf8",
    timeout: 600000,
    maxBuffer: 1 << 28,
    env: {
      ...process.env,
      LUWA_JITTIME: "1",
      ...(dump && { LUWA_JITDUMP: dump }),
    },
  },
);
const wall = Number(process.hrtime.bigint() - t0) / 1e9;
if (res.status !== 0) {
  console.error(`prof: exit ${res.status}\n${res.stderr}`);
  process.exit(1);
}
const file = fs.readdirSync(dir).find((f) => f.endsWith(".cpuprofile"));
if (keep) fs.copyFileSync(path.join(dir, file), keep);
const prof = JSON.parse(fs.readFileSync(path.join(dir, file), "utf8"));

const nodes = new Map(prof.nodes.map((n) => [n.id, n]));
const parent = new Map();
for (const n of prof.nodes)
  for (const c of n.children || []) parent.set(c, n.id);
// rt.wasm is the module eval is in, other wasm modules are JIT modules
const rturl = prof.nodes.find((n) => n.callFrame.functionName === "vm.eval")
  ?.callFrame.url;
const kind = (n) => {
  const { functionName: f, url } = n.callFrame;
  if (f === "(garbage collector)") return "GC";
  if (f === "(idle)") return "idle";
  if (!url.startsWith("wasm://")) return "V8 & JS";
  if (url === rturl) return f === "vm.eval" ? "eval" : "rt funcs";
  if (f.startsWith("jit/")) return "copied rt funcs";
  if (f.startsWith("prelude/")) return "JIT'd prelude";
  return "JIT'd Lua";
};
const label = (n) => {
  const k = kind(n),
    f = n.callFrame.functionName || "(anonymous)";
  return k === "V8 & JS" && n.callFrame.url
    ? `${f} (${path.basename(n.callFrame.url)})`
    : f;
};
const isLua = (n) => {
  const k = kind(n);
  return k === "JIT'd Lua" || k === "JIT'd prelude";
};

const bykind = new Map(),
  byself = new Map(),
  bylua = new Map(),
  callers = new Map(),
  callsof = new Map();
const add = (m, k, t) => m.set(k, (m.get(k) || 0) + t);
let total = 0;
for (let i = 0; i < prof.samples.length; i++) {
  const n = nodes.get(prof.samples[i]),
    t = prof.timeDeltas[i];
  const k = kind(n);
  if (k === "idle") continue;
  total += t;
  add(bykind, k, t);
  add(byself, label(n), t);
  // the nearest JIT'd Lua function on the stack, else what the sample is in
  let at = n;
  while (at && !isLua(at)) at = nodes.get(parent.get(at.id));
  add(bylua, at ? label(at) : `(${k}) ${label(n)}`, t);
  // --callers: time in callof, by the Lua function that called it
  if (callof) {
    let c = n;
    while (c && label(c) !== callof) c = nodes.get(parent.get(c.id));
    if (c) {
      let up = nodes.get(parent.get(c.id));
      while (up && !isLua(up)) up = nodes.get(parent.get(up.id));
      add(callsof, up ? label(up) : "eval", t);
    }
  }
  // who calls the prelude's local functions, the nearest Lua function above
  if (at && label(at).startsWith("prelude/?")) {
    let up = nodes.get(parent.get(at.id));
    while (up && !isLua(up)) up = nodes.get(parent.get(up.id));
    if (!callers.has(label(at))) callers.set(label(at), new Map());
    add(callers.get(label(at)), up ? label(up) : "eval", t);
  }
}
// prelude/?3 (from string.gsub) for the caller with the most time
const from = (k) => {
  const c = callers.get(k);
  return c
    ? `${k} (from ${[...c].sort((a, b) => b[1] - a[1])[0][0].replace(/^prelude\//, "")})`
    : k;
};
const pct = (t) => ((t / total) * 100).toFixed(1) + "%";
const ms = (t) => (t / 1000).toFixed(0);
const table = (title, m, n) => {
  console.log(`\n| ${title} | ms | % |\n|---|---|---|`);
  for (const [k, t] of [...m].sort((a, b) => b[1] - a[1]).slice(0, n)) {
    console.log(`| ${from(k).replace(/\|/g, "\\|")} | ${ms(t)} | ${pct(t)} |`);
  }
};
console.log(`${name}: ${wall.toFixed(2)}s wall, ${ms(total)}ms sampled`);
// LUWA_JITTIME's lines: functions & bytes compiled, compile time, functions the JIT can't handle, ones compiled again
for (const l of res.stderr.split("\n"))
  if (l.startsWith("jit: ")) console.log(`\n${l}`);
table("kind", bykind, 10);
table("self", byself, top);
table("Lua function, with what it calls", bylua, top);
if (callof) table(`${callof} called from`, callsof, top);
