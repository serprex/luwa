#!/usr/bin/env node
// Reads what LUWA_JITDUMP=dir wrote (see rt.js' JITDump): each JIT module & index.tsv, a line per JIT'd function.
//   LUWA_JITDUMP=/tmp/jd node main.js f.lua      dump a run
//   scripts/jitdump.js /tmp/jd                   JIT'd functions by code size: versions, bytes of the last
//   scripts/jitdump.js -t 50 /tmp/jd             top 50 (default 25)
//   scripts/jitdump.js /tmp/jd f.lua:12          the wasm text of each version of a function
//   scripts/jitdump.js -v 2 /tmp/jd f.lua:12     only its 2nd version (-1 the last)
//   scripts/jitdump.js --ops /tmp/jd f.lua:12    how many of each instruction, in place of the text
// A name matches exactly, or else as part of one name. Printing needs wasm-tools (cargo install wasm-tools),
// wabt's wasm2wat can't read WasmGC
import { spawnSync } from "node:child_process";
import path from "node:path";
import fs from "node:fs";

const argv = process.argv.slice(2);
let top = 25,
  ver = null,
  ops = false,
  dir = null,
  name = null;
for (let i = 0; i < argv.length; i++) {
  if (argv[i] === "-t") top = +argv[++i];
  else if (argv[i] === "-v") ver = +argv[++i];
  else if (argv[i] === "--ops") ops = true;
  else if (dir === null) dir = argv[i];
  else name = argv[i];
}
if (dir === null) {
  console.error("jitdump: give the LUWA_JITDUMP dir");
  process.exit(1);
}
const rows = fs
  .readFileSync(path.join(dir, "index.tsv"), "utf8")
  .trim()
  .split("\n")
  .slice(1)
  .map((l) => {
    const [file, exp, index, bytes, ...rest] = l.split("\t");
    return { file, exp, index, bytes: +bytes, name: rest.join("\t") };
  });
// each function's versions, in the order they were compiled
const byname = new Map();
for (const r of rows) {
  if (!byname.has(r.name)) byname.set(r.name, []);
  byname.get(r.name).push(r);
}

if (name === null) {
  const list = [...byname]
    .map(([n, vs]) => ({
      name: n,
      n: vs.length,
      bytes: vs[vs.length - 1].bytes,
    }))
    .sort((a, b) => b.bytes - a.bytes);
  const total = rows.reduce((s, r) => s + r.bytes, 0);
  console.log(
    `${byname.size} functions, ${rows.length} compiled, ${total} bytes of code\n`,
  );
  console.log("| bytes | versions | function |\n|---:|---:|---|");
  for (const r of list.slice(0, top))
    console.log(`| ${r.bytes} | ${r.n} | ${r.name} |`);
  process.exit(0);
}

let vs = byname.get(name);
if (!vs) {
  const like = [...byname.keys()].filter((n) => n.includes(name));
  if (like.length !== 1) {
    console.error(
      like.length
        ? `jitdump: ${name} is part of ${like.join(" ")}`
        : `jitdump: no function ${name}`,
    );
    process.exit(1);
  }
  name = like[0];
  vs = byname.get(name);
}
if (ver !== null) vs = [vs.at(ver > 0 ? ver - 1 : ver)].filter(Boolean);
// wasm text of a module, once each
const texts = new Map();
function text(file) {
  if (!texts.has(file)) {
    const res = spawnSync("wasm-tools", ["print", path.join(dir, file)], {
      encoding: "utf8",
      maxBuffer: 1 << 30,
    });
    if (res.error || res.status !== 0) {
      console.error(
        `jitdump: wasm-tools print ${file} failed: ${res.error ? res.error.message : res.stderr}`,
      );
      process.exit(1);
    }
    texts.set(file, res.stdout.split("\n"));
  }
  return texts.get(file);
}
// The lines of function idx: from its (func line to the ) at the same indent
function functext(lines, idx) {
  const mark = `(;${idx};)`;
  const at = lines.findIndex(
    (l) => l.trimStart().startsWith("(func ") && l.includes(mark),
  );
  if (at < 0) return null;
  const end = lines[at].match(/^\s*/)[0] + ")";
  let to = at + 1;
  while (to < lines.length && lines[to] !== end) to++;
  return lines.slice(at, to + 1);
}
for (const v of vs) {
  const body = functext(text(v.file), v.index);
  console.log(`;; ${name}: ${v.file} ${v.exp}, ${v.bytes} bytes`);
  if (!body) {
    console.log(`;; no func (;${v.index};) in ${v.file}`);
    continue;
  }
  if (!ops) {
    console.log(body.join("\n"));
    continue;
  }
  const count = new Map();
  for (const l of body.slice(1, -1)) {
    const op = l.trim().split(/\s+/)[0];
    if (!op || op.startsWith("(") || op === ")") continue;
    count.set(op, (count.get(op) || 0) + 1);
  }
  const sorted = [...count].sort((a, b) => b[1] - a[1]);
  console.log(`;; ${sorted.reduce((s, e) => s + e[1], 0)} instructions`);
  for (const [op, n] of sorted) console.log(`${String(n).padStart(7)} ${op}`);
}
