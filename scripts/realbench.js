#!/usr/bin/env node
// Times the real programs in bench/private (gitignored) in luwa, the reference Lua built to wasm
// & built native with musl (bench/lua, scripts/mknativelua.sh).
// Each is sized to take 1-3s in native lua, but mkrt, which builds rt.wasm once (0.2s, -x doesn't change it).
// Engines take turns each run, the median of -n runs is shown with the spread (max - min over median).
// Outputs are compared to native's, a mismatch is marked.
// Prints a markdown table.
//   scripts/realbench.js              every bench
//   scripts/realbench.js NBody teal   only these
//   scripts/realbench.js -n 5         5 runs (default 3)
//   scripts/realbench.js -x 2         twice the work
//   scripts/realbench.js --no-native  skip native lua
//   scripts/realbench.js -j 8         run 8 benches at once (default 1), rows still print in order
//   scripts/realbench.js --vs dir     also time luwa from another checkout, like a git archive of HEAD
import path from "node:path";
import fs from "node:fs";
import { root, priv, benches } from "./benches.js";
import { run, pool } from "./pool.js";

const argv = process.argv.slice(2);
let runs = 3,
  jobs = 1,
  scale = 1,
  native = true,
  vs = null;
const names = [];
for (let i = 0; i < argv.length; i++) {
  if (argv[i] === "-n") runs = +argv[++i];
  else if (argv[i] === "-j") jobs = +argv[++i];
  else if (argv[i] === "-x") scale = +argv[++i];
  else if (argv[i] === "--no-native") native = false;
  else if (argv[i] === "--vs") vs = path.resolve(argv[++i]);
  else names.push(argv[i]);
}

const engines = [
  ["luwa", (args) => ["node", [path.join(root, "main.js"), ...args]]],
  [
    "ref",
    (args) => [
      "node",
      [
        "--no-warnings",
        path.join(root, "scripts", "bench.js"),
        "--wasi",
        ...args,
      ],
    ],
  ],
];
const nativelua = path.join(root, "bench", "lua");
if (native && !fs.existsSync(nativelua)) {
  console.error("bench/lua missing, run scripts/mknativelua.sh");
  process.exit(1);
}
if (native) engines.push(["native", (args) => [nativelua, args]]);
if (vs)
  engines.push(["vs", (args) => ["node", [path.join(vs, "main.js"), ...args]]]);

// AWFY prints its own timings, drop those lines before comparing
const clean = (s) =>
  s
    .split("\n")
    .filter((l) => !/\d+us\b/.test(l))
    .join("\n")
    .trim();
const median = (a) => {
  const s = [...a].sort((x, y) => x - y),
    m = s.length >> 1;
  return s.length & 1 ? s[m] : (s[m - 1] + s[m]) / 2;
};
const fmt = (t) => (t >= 10 ? t.toFixed(1) : t.toFixed(2));

console.log(`| bench | ${engines.map((e) => e[0]).join(" | ")} | luwa/ref |`);
console.log(`|---|${engines.map(() => "---|").join("")}---|`);
const todo = benches.filter(
  ([name, dir]) =>
    (!names.length || names.includes(name)) &&
    fs.existsSync(path.resolve(priv, dir)),
);
// One bench's row
async function row([name, dir, mkargs, skip = []]) {
  const cwd = path.resolve(priv, dir);
  // vs is luwa too, so it skips what luwa skips
  if (skip.includes("luwa")) skip = [...skip, "vs"];
  const args = mkargs(scale).map(String);
  const times = engines.map(() => []),
    outs = engines.map(() => ""),
    ok = engines.map(() => true);
  for (let r = 0; r < runs; r++) {
    // rotate who goes first, so no engine always runs after the same one
    for (let k = 0; k < engines.length; k++) {
      const e = (k + r) % engines.length;
      if (skip.includes(engines[e][0])) continue;
      const [cmd, cargs] = engines[e][1](args);
      const res = await run(cmd, cargs, { cwd });
      times[e].push(res.t);
      outs[e] = clean(res.out);
      if (!res.ok) ok[e] = false;
    }
  }
  const meds = times.map(median);
  const cols = engines.map((en, e) => {
    if (skip.includes(en[0])) return "-";
    if (!ok[e]) return "err";
    const spread =
      ((Math.max(...times[e]) - Math.min(...times[e])) / meds[e]) * 100;
    return `${fmt(meds[e])}s ±${spread.toFixed(0)}%`;
  });
  const ratio =
    ok[0] && ok[1] && !skip.includes("ref")
      ? (meds[0] / meds[1]).toFixed(2) + "x"
      : "-";
  const base = native ? 2 : 1;
  const bad = engines
    .map((e, i) =>
      i !== base && !skip.includes(e[0]) && outs[i] !== outs[base]
        ? e[0]
        : null,
    )
    .filter(Boolean);
  const note = bad.length ? ` output differs: ${bad.join(", ")}` : "";
  return `| ${name} | ${cols.join(" | ")} | ${ratio}${note} |`;
}
await pool(todo, jobs, row, (line) => console.log(line));
