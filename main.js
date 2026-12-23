#!/usr/bin/env node
import readline from "node:readline";
import fs from "node:fs";
import rt from "./rt.js";
const pjson = JSON.parse(
  fs.readFileSync(new URL("package.json", import.meta.url)),
);
// --c-lua-compat checks C Lua's limits, like its 200 locals per function & 200 nested C calls
const args = process.argv.slice(2);
const clua = args[0] === "--c-lua-compat";
if (clua) args.shift();

rt()
  .then(async (runt) => {
    if (clua) runt.mod.clua.value = 1;
    runt.mod.genesis();
    const env = runt.mod.initPrelude();
    // so JIT names can name prelude functions
    if (runt.jit && runt.jit.names) runt.jit.names.env = env;
    await runt.evalWait();
    if (args.length === 0) {
      if (process.stdin.isTTY) {
        console.log(`Luwa ${pjson.version} https://github.com/serprex/luwa`);
        const rl = readline.createInterface({
          input: process.stdin,
          output: process.stdout,
          prompt: "> ",
        });
        // the vm has one stack, so run lines one at a time
        let pending = Promise.resolve();
        rl.on("line", (ioline) => {
          pending = pending.then(async () => {
            const line = runt.newstr(ioline.replace(/^\s*=/, "return "));
            try {
              const v = await runt.eval(env, line);
              // io.write's output without a newline is still in stdout's buffer
              runt.io.files[1].flush();
              console.log(v);
            } catch (e) {
              console.log(e);
            }
            rl.prompt();
          });
        }).on("close", () => pending.then(() => process.exit(0)));
        rl.prompt();
      } else {
        const result = [];
        process.stdin.resume();
        process.stdin.on("data", (buf) => result.push(buf));
        process.stdin.on("end", () => {
          const src = Buffer.concat(result);
          runt.eval(env, runt.newstr(src.toString()));
        });
      }
    } else {
      // luwa script.lua args...: like lua, arg[0] is the script & the rest are also its ...
      const m = runt.mod,
        argt = runt.newtbl();
      args.forEach((a, i) =>
        m.tblset(argt, m.newi64(BigInt(i)), runt.newstr(a)),
      );
      m.tblset(env, runt.newstr("arg"), argt);
      // like lua, an error prints its message & a traceback to stderr & exits with 1
      const run = runt.newstr(`local f, e = loadfile(arg[0])
if not f then io.stderr:write('luwa: ', tostring(e), '\\n') os.exit(1) end
local r = table.pack(xpcall(f, debug.traceback, table.unpack(arg, 1, #arg)))
if not r[1] then io.stderr:write('luwa: ', tostring(r[2]), '\\n') os.exit(1) end
return table.unpack(r, 2, r.n)`);
      await runt.eval(env, run);
    }
  })
  .catch((e) =>
    setImmediate(() => {
      throw e;
    }),
  );
