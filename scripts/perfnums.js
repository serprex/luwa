#!/usr/bin/env node
// Runs bench.js, realbench.js & prof.js & prints their numbers as markdown tables, for a page of numbers.
//   scripts/perfnums.js                  every table
//   scripts/perfnums.js real prof        only these: small (bench/ & bench/micro), real, games, prof
//   scripts/perfnums.js -j 4             run 4 benches at once in the timed tables (default 1)
//   scripts/perfnums.js -o out.md real   write into out.md: the tables run replace their own sections,
//                                        the lines before the first section & the other sections stay
import { spawnSync } from "node:child_process";
import path from "node:path";
import fs from "node:fs";
import { root, benches } from "./benches.js";

const argv = process.argv.slice(2);
let jobs = "1",
  out = null;
const want = [];
for (let i = 0; i < argv.length; i++) {
  if (argv[i] === "-j") jobs = argv[++i];
  else if (argv[i] === "-o") out = argv[++i];
  else want.push(argv[i]);
}
const on = (s) => !want.length || want.includes(s);
// with -o, what's printed goes here, to merge into the file at exit
const printed = [];
if (out) console.log = (...a) => printed.push(a.join(" "));
// text split at lines starting "## ": the part before the first, & each section by its heading line
function sections(text) {
  const parts = text.split(/^(?=## )/m);
  const head = parts[0].startsWith("## ") ? "" : parts.shift();
  return { head, list: parts.map((p) => [p.slice(0, p.indexOf("\n")), p]) };
}
process.on("exit", (code) => {
  if (!out || code) return;
  const old = fs.existsSync(out)
    ? sections(fs.readFileSync(out, "utf8"))
    : { head: "", list: [] };
  const now = sections(printed.join("\n") + "\n").list;
  const list = old.list.map(([h, p]) => [
    h,
    (now.find((n) => n[0] === h) ?? [h, p])[1],
  ]);
  for (const n of now) if (!list.some((o) => o[0] === n[0])) list.push(n);
  fs.writeFileSync(out, old.head + list.map(([, p]) => p).join(""));
});
const date = new Date().toISOString().slice(0, 10);

// a script's stdout, its stderr shown as it runs
function run(script, args) {
  const r = spawnSync("node", [path.join(root, "scripts", script), ...args], {
    encoding: "utf8",
    maxBuffer: 1 << 28,
    stdio: ["ignore", "pipe", "inherit"],
  });
  if (r.status !== 0) {
    console.error(`perfnums: ${script} ${args.join(" ")} exit ${r.status}`);
    process.exit(1);
  }
  return r.stdout;
}

// bench.js's tab separated rows as a markdown table, with what each bench does from its first comment line
function benchtable(args, what) {
  const lines = run("bench.js", args).trim().split("\n");
  const head = lines[0].split("\t");
  const cols = what ? [head[0], "what", ...head.slice(1)] : head;
  console.log(`| ${cols.join(" | ")} |\n|${cols.map(() => "---|").join("")}`);
  for (const l of lines.slice(1)) {
    const [name, ...rest] = l.split("\t");
    let w = [];
    if (what) {
      const first = fs
        .readFileSync(path.join(root, "bench", name + ".lua"), "utf8")
        .split("\n")[0];
      w = [
        first.startsWith("--")
          ? first.slice(2).trim().replace(/\|/g, "\\|")
          : "",
      ];
    }
    console.log(`| ${[path.basename(name), ...w, ...rest].join(" | ")} |`);
  }
}

if (on("small")) {
  console.log(
    `## bench/ & bench/micro\n\n\`scripts/bench.js -n 5 --native -j ${jobs}\` (${date}), seconds, best of 5, startup included.\n`,
  );
  benchtable(["-n", "5", "--native", "-j", jobs], true);
  console.log();
}

if (on("real")) {
  console.log(
    `## Real programs\n\n\`scripts/realbench.js -n 3 -j ${jobs}\` (${date}), median of 3 & the spread.\n`,
  );
  console.log(run("realbench.js", ["-n", "3", "-j", jobs]).trim());
  console.log();
}

if (on("games")) {
  const dirs = ["drivers/benchgame", "drivers/plbvercel"];
  console.log(
    `## Benchmarks Game & plbvercel\n\n\`scripts/bench.js -n 3 --native -j ${jobs} ${dirs.join(" ")}\` (${date}), seconds, best of 3.\n`,
  );
  benchtable(["-n", "3", "--native", "-j", jobs, ...dirs], false);
  console.log();
}

if (on("prof")) {
  // self time of these, summed over their names in rt.wasm & copied into JIT modules
  const fns = [
    ["idxget", ["frame.idxget", "frame.idxgets"]],
    ["icmiss", ["frame.icmiss"]],
    ["idxset", ["frame.idxset", "frame.idxsets"]],
    ["dsetup", ["frame.dsetup"]],
  ];
  const kinds = [
    "JIT'd Lua",
    "copied rt funcs",
    "rt funcs",
    "JIT'd prelude",
    "eval",
    "GC",
  ];
  console.log(
    `## Where the time goes\n\n\`scripts/prof.js Name\` (${date}), share of samples in one run.\n`,
  );
  const cols = ["bench", ...kinds, ...fns.map((f) => f[0])];
  console.log(`| ${cols.join(" | ")} |\n|${cols.map(() => "---|").join("")}`);
  for (const [name] of benches) {
    const out = run("prof.js", ["-t", "1000", name]);
    const kind = new Map(),
      self = new Map();
    let at = null;
    for (const l of out.split("\n")) {
      const m = l.match(/^\| (.*) \| (\S+) \| ([\d.]+)% \|$/);
      if (!m) {
        at = l.startsWith("| kind ")
          ? kind
          : l.startsWith("| self ")
            ? self
            : l.startsWith("|")
              ? at
              : null;
        continue;
      }
      at?.set(m[1], +m[3]);
    }
    const sum = (names) =>
      names.reduce(
        (s, n) => s + (self.get(n) || 0) + (self.get("jit/" + n) || 0),
        0,
      );
    const row = [
      name,
      ...kinds.map((k) => kind.get(k) || 0),
      ...fns.map((f) => sum(f[1])),
    ];
    console.log(
      `| ${row.map((v, i) => (i ? v.toFixed(1) + "%" : v)).join(" | ")} |`,
    );
  }
}
