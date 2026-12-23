#!/usr/bin/env node
// Fetches the lua code that realbench.js & bench.js run into bench/private (gitignored).
// The drivers are in bench/drivers, bench/drivers/rocks for the luarocks packages,
// which go in bench/private/rocks.
// Each download is pinned by sha256, then a few files are edited, removed or copied,
// & some outputs are made by running lua.
// Needs curl, unzip, tar & lua.
//   scripts/setup-bench.js          fetch what isn't there yet
//   scripts/setup-bench.js dkjson   only these
//   scripts/setup-bench.js -f       fetch again, replacing what's there
import { fileURLToPath } from "node:url";
import { execFileSync } from "node:child_process";
import crypto from "node:crypto";
import path from "node:path";
import fs from "node:fs";

const root = path.join(path.dirname(fileURLToPath(import.meta.url)), "..");
const priv = path.join(root, "bench", "private");

// name: what to call it here. dir: the folder to take from the download, once unpacked.
// dest: where it goes in bench/private, rocks/name if not given.
// files: in place of one download, these files under url, each with its sha256.
// only: unzip just these patterns.
// run: once in place, lua runs args from bench/private, its output going to out if given
const list = [
  {
    name: "bint",
    url: "https://luarocks.org/bint-0.5.2-1.src.rock",
    sha256: "fecce1415c7e5c8f894ec57f2323fdbec38fea39adac4391ae788e91488ec74b",
    dir: "lua-bint",
  },
  {
    name: "dkjson",
    url: "https://luarocks.org/dkjson-2.11-1.src.rock",
    sha256: "ddf3444076d3cf9a63dd797e56cbcf764e0d121de8456bc23a7d7acb4dcb1506",
    dir: "dkjson-2.11",
    // lunajson's bench data, which the ref wasm can't open from ../lunajson
    copy: [["../lunajson/bench/decoder/data/simple.json", "data/simple.json"]],
  },
  {
    name: "dumbparser",
    url: "https://luarocks.org/dumbluaparser-2.3.0-1.src.rock",
    sha256: "8a9cf289465c7106010440187d4c7821ae509672817f897f2971ef603b7f181c",
    dir: "DumbLuaParser",
  },
  {
    name: "etlua",
    url: "https://luarocks.org/etlua-1.3.0-1.src.rock",
    sha256: "6a1a6f86f33ac629690e43be4814928b519ab1e4589fe44e713c6ef038082709",
    dir: "etlua",
  },
  {
    name: "libdeflate",
    url: "https://luarocks.org/libdeflate-1.0.2-1.src.rock",
    sha256: "e977973d521bce4d0f854681bc55071e270dd63284ab921e5785fa261140f6bb",
    dir: "LibDeflate",
  },
  {
    name: "lockbox",
    url: "https://github.com/somesocks/lua-lockbox/archive/refs/tags/0.1.0.tar.gz",
    sha256: "8cb5b1f39a80348a8d5ed0861b822b23ab5010f640ff5a2c6466b4081b1f626b",
    dir: "lua-lockbox-0.1.0",
    // script/ downloads hererocks
    remove: ["script", ".envrc"],
  },
  {
    name: "luasrcdiet",
    url: "https://luarocks.org/luasrcdiet-1.0.0-2.src.rock",
    sha256: "e9e13738b56d3ebd1237410907f1940ebc1159df47548bfac5effaac431f4fb4",
    dir: "luasrcdiet-1.0.0",
  },
  {
    name: "lunajson",
    url: "https://luarocks.org/lunajson-1.2.4-1.src.rock",
    sha256: "f19f1de80f6ea34a2dbbb3deccf88f02fb348ccfca204bc0d7c219fe4f57e325",
    dir: "lunajson",
    remove: ["bench/run.sh", "bench/plot.py"],
  },
  {
    name: "messagepack",
    url: "https://luarocks.org/lua-messagepack-0.5.4-1.src.rock",
    sha256: "86e5aedc94342f1447b3cac26dfacc69f05b0827221cd5e44d3b623087b16f37",
    dir: "lua-MessagePack-0.5.4",
  },
  {
    name: "serpent",
    url: "https://github.com/pkulchenko/serpent/archive/refs/tags/0.30.tar.gz",
    sha256: "ebc8d9121a793ae2df69ca03b7f9d2ad0e82e385d4ed0d452eedd305c1b93b22",
    dir: "serpent-0.30",
  },
  {
    name: "vstruct",
    url: "https://luarocks.org/vstruct-2.1.1-1.src.rock",
    sha256: "fcfa781a72b9372c37ee20a5863f98e07112a88efea08c8b15631e911bc2b441",
    dir: "vstruct",
    // lua 5.5 makes for loop variables const & this assigns to its own, so it's copied to a local
    edit: [
      [
        "ast/IO.lua",
        'for arg in args:gmatch("([^,]*),") do',
        'for arg0 in args:gmatch("([^,]*),") do local arg = arg0',
      ],
    ],
  },
  {
    name: "xml2lua",
    url: "https://luarocks.org/xml2lua-v1.5-0.src.rock",
    sha256: "29ad1d430793f706e5c642e3ea098e45d624c9bce6a251ee16abbb0b26a684ee",
    dir: "xml2lua",
    // same as vstruct's
    edit: [
      [
        "xml2lua.lua",
        "for k, v in pairs(tb) do",
        "for k0, v in pairs(tb) do local k = k0",
      ],
    ],
  },
  // git commits, not on luarocks
  {
    name: "teal",
    url: "https://github.com/teal-language/tl/archive/28b9e8148adf3aaec029c753c96034adcfd86c6b.tar.gz",
    sha256: "f74be2c67d131c9008b2e4d3a439b17c569a03b95edbf1715c53ff0038cd4aaa",
    dir: "tl-28b9e8148adf3aaec029c753c96034adcfd86c6b",
    dest: "teal",
  },
  // its bench reads teal/tl.lua
  {
    name: "lulpeg",
    url: "https://github.com/pygy/LuLPeg/archive/f07f5be09d0461b1e83a8f811ca2c9cb79a69ab2.tar.gz",
    sha256: "157a53c8719c0e1cbaf52d0c9479dfea49ce4ce4c5534de5b0482955576df6b0",
    dir: "LuLPeg-f07f5be09d0461b1e83a8f811ca2c9cb79a69ab2",
    dest: "lulpeg",
  },
  {
    name: "fennel",
    url: "https://git.sr.ht/~technomancy/fennel/archive/7f497bfb5ee46d52691a738f21a1dda21d9551a8.tar.gz",
    sha256: "ad25091cf623a9592efe2ee686392ba026588835e4cbcf7f998676ed58ac20ef",
    dir: "fennel-7f497bfb5ee46d52691a738f21a1dda21d9551a8",
    dest: "fennel",
  },
  {
    name: "awfy",
    url: "https://github.com/smarr/are-we-fast-yet/archive/f35aed0a61171594804a44efe9d75f1f35360700.tar.gz",
    sha256: "e95fd1bd0140c9229bc126c0698632461e7231a314ecc0b94f05d167c855cf97",
    dir: "are-we-fast-yet-f35aed0a61171594804a44efe9d75f1f35360700",
    dest: "awfy",
  },
  {
    name: "luajit-tests",
    url: "https://github.com/LuaJIT/LuaJIT-test-cleanup/archive/014708bceb70550a3ab8d539cff14d9085ca9cb8.tar.gz",
    sha256: "6003d032d74e48516526a5e81f1e40ea13072395af85c79b63aeffd415756fba",
    dir: "LuaJIT-test-cleanup-014708bceb70550a3ab8d539cff14d9085ca9cb8",
    dest: "luajit-tests",
  },
  // bench/drivers/micro.lua makes a file per case in bench/private/drivers/micro
  {
    name: "micro",
    url: "https://github.com/truemedian/lua-benchmark/archive/8880f1a16f48146df21f745d0a24d23bd484f408.tar.gz",
    sha256: "423deabcb770d20bd169d077a8d90ad3549421837a0c65d5563e52cbedfae7cc",
    dir: "lua-benchmark-8880f1a16f48146df21f745d0a24d23bd484f408",
    dest: "micro",
    run: [{ args: ["../drivers/micro.lua"] }],
  },
  // the Benchmarks Game's zip of all its programs, from which the lua ones are taken
  {
    name: "benchgame",
    url:
      "https://salsa.debian.org/benchmarksgame-team/benchmarksgame/-/raw/" +
      "40296663ed350d5fe4a6ab5e367bab61cb77c219/public/download/benchmarksgame-sourcecode.zip",
    sha256: "aabcf6726cdc14f0f45b99e5daba48584f94bbb48883fd3711a1d040474d1cb4",
    dir: ".",
    dest: "benchgame",
    only: ["*.lua*"],
    // knucleotide & revcomp read this
    run: [
      {
        args: ["benchgame/fasta/fasta.lua-2.lua", "250000"],
        out: "benchgame/fasta-250000.txt",
      },
    ],
  },
  {
    name: "plbvercel",
    url:
      "https://raw.githubusercontent.com/hanabi1224/Programming-Language-Benchmarks/" +
      "ad18b203dd1769724f4eea94fc3ac1e99f6593e0/bench/algorithm/",
    dest: "plbvercel",
    files: [
      [
        "binarytrees/1.lua",
        "e05239179bc2ee1c3dc7845d32b715c060a2ff1b864995b0c5927a0e711bcb46",
      ],
      [
        "helloworld/1.lua",
        "ea55a87ae3c104c7c9ef1854b8dcd8894741ce314dcc9125ec35e7ec49ed2351",
      ],
      [
        "merkletrees/1.lua",
        "b04fd7cb6615226203842d819ee2cd303711437d349a7f0065bf9ca291c6a781",
      ],
      [
        "nbody/4.lua",
        "1fce933642f976f75ed6020c46871ff8642249460c0d66a7ccf4a1aceca184d9",
      ],
      [
        "spectral-norm/1.lua",
        "6a243f63318fffe582e5202b0d3f471e52349489fecc38ffc4a3a0ab6ad2327d",
      ],
    ],
  },
];

const args = process.argv.slice(2);
const force = args.includes("-f");
const names = args.filter((a) => a !== "-f");
for (const n of names) {
  if (!list.some((r) => r.name === n)) {
    console.error(
      `unknown rock ${n}, the rocks are: ${list.map((r) => r.name).join(" ")}`,
    );
    process.exit(1);
  }
}
// dkjson copies a file from lunajson, so lunajson goes first
const todo = list
  .filter((r) => !names.length || names.includes(r.name))
  .sort((a, b) => (b.name === "lunajson") - (a.name === "lunajson"));

// Unpacks an archive into dir: .src.rock files are zips
function unpack(file, dir, only = []) {
  if (/\.(src\.rock|zip)$/.test(file))
    execFileSync("unzip", ["-q", "-o", file, ...only, "-d", dir]);
  else execFileSync("tar", ["xzf", file, "-C", dir]);
}

// Downloads url to file, stopping if it isn't the given sha256
function fetch(name, url, sha256, file) {
  fs.mkdirSync(path.dirname(file), { recursive: true });
  execFileSync("curl", ["-sSfL", "-o", file, url], { stdio: "inherit" });
  const sum = crypto
    .createHash("sha256")
    .update(fs.readFileSync(file))
    .digest("hex");
  if (sum !== sha256) {
    console.error(
      `${name}: ${path.basename(file)}'s sha256 is ${sum}, expected ${sha256}`,
    );
    process.exit(1);
  }
}

fs.mkdirSync(path.join(priv, "rocks"), { recursive: true });
// in bench/private, so the unpacked folder can be renamed into place
const tmp = fs.mkdtempSync(path.join(priv, ".tmp-"));
process.on("exit", () => fs.rmSync(tmp, { recursive: true, force: true }));
for (const r of todo) {
  const dest = path.join(priv, r.dest ?? path.join("rocks", r.name));
  if (fs.existsSync(dest)) {
    if (!force) {
      console.log(`${r.name}: there already, -f to fetch again`);
      continue;
    }
    fs.rmSync(dest, { recursive: true });
  }
  const work = path.join(tmp, r.name);
  fs.mkdirSync(work);
  const out = path.join(work, "out");
  fs.mkdirSync(out);
  if (r.files) {
    for (const [f, sha256] of r.files)
      fetch(r.name, r.url + f, sha256, path.join(out, f));
    fs.renameSync(out, dest);
  } else {
    const file = path.join(work, path.basename(r.url));
    fetch(r.name, r.url, r.sha256, file);
    unpack(file, out, r.only);
    // some rocks hold the source as another archive
    for (const f of fs.readdirSync(out)) {
      if (/\.(tar\.gz|zip)$/.test(f)) unpack(path.join(out, f), out);
    }
    fs.renameSync(path.join(out, r.dir), dest);
  }
  for (const f of r.remove ?? [])
    fs.rmSync(path.join(dest, f), { recursive: true });
  for (const [file, from, to] of r.edit ?? []) {
    const p = path.join(dest, file);
    const src = fs.readFileSync(p, "utf8");
    if (src.split(from).length !== 2) {
      console.error(`${r.name}: ${file} doesn't have ${from} once`);
      process.exit(1);
    }
    fs.writeFileSync(
      p,
      src.replace(from, () => to),
    );
  }
  for (const [from, to] of r.copy ?? []) {
    fs.mkdirSync(path.dirname(path.join(dest, to)), { recursive: true });
    fs.copyFileSync(path.join(dest, from), path.join(dest, to));
  }
  for (const { args, out } of r.run ?? []) {
    const res = execFileSync("lua", args, {
      cwd: priv,
      stdio: ["ignore", out ? "pipe" : "inherit", "inherit"],
      maxBuffer: 1 << 30,
    });
    if (out) fs.writeFileSync(path.join(priv, out), res);
  }
  console.log(`${r.name}: done`);
}
