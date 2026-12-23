// Runs bench processes side by side, for bench.js & realbench.js
import { spawn } from "node:child_process";

// Runs cmd, resolves to { t: wall seconds, out: stdout then stderr, ok: exited with 0 }
// Killed after 10 minutes
export function run(cmd, args, opts = {}) {
  return new Promise((resolve) => {
    const t0 = process.hrtime.bigint();
    const p = spawn(cmd, args, { ...opts, stdio: ["ignore", "pipe", "pipe"] });
    let out = "",
      err = "",
      ended = false;
    p.stdout.setEncoding("utf8").on("data", (d) => (out += d));
    p.stderr.setEncoding("utf8").on("data", (d) => (err += d));
    const timer = setTimeout(() => p.kill(), 600000);
    const end = (code) => {
      if (ended) return;
      ended = true;
      clearTimeout(timer);
      resolve({
        t: Number(process.hrtime.bigint() - t0) / 1e9,
        out: out + err,
        ok: code === 0,
      });
    };
    p.on("error", () => end(null));
    p.on("close", end);
  });
}

// Calls job on each item, at most j at once
// done gets each item's result in item order, as soon as it & all before it are finished
export async function pool(items, j, job, done) {
  const res = [],
    have = [];
  let next = 0,
    shown = 0;
  async function worker() {
    while (next < items.length) {
      const i = next++;
      res[i] = await job(items[i]);
      have[i] = true;
      for (; have[shown]; shown++) done(res[shown]);
    }
  }
  await Promise.all(Array.from({ length: Math.min(j, items.length) }, worker));
}
