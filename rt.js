// rt.wasm keeps Lua values as WasmGC objects, so JS holds them directly
import { HostIO } from "./hostio.js";

const enc = new TextEncoder(),
  dec = new TextDecoder();
const wasmurl = new URL("rt.wasm", import.meta.url);
const isnode =
  typeof process !== "undefined" && process.versions && process.versions.node;
const rtwa = isnode
  ? // node has fetch too, but it can't fetch file: urls
    import("node:fs/promises").then((fs) => fs.readFile(wasmurl))
  : fetch(wasmurl, { cache: "no-cache" }).then((r) => r.arrayBuffer());
async function rtwathen(ab) {
  const ffi = new FFI();
  const host = {
    echoobj: (x) => {
      const v = ffi.obj2js(x);
      console.log(v instanceof Uint8Array ? new TextDecoder().decode(v) : v);
    },
    sin: Math.sin,
    cos: Math.cos,
    tan: Math.tan,
    asin: Math.asin,
    acos: Math.acos,
    atan: Math.atan,
    atan2: Math.atan2,
    random: Math.random,
    exp: Math.exp,
    log: Math.log,
    pow: Math.pow,
    host: (op, a, b) => ffi.host(op, a, b),
    jitreq: (fn) => ffi.jit && ffi.jit.queue.push(fn),
    // at least as many pages as rt.wasm asks for, it grows when it needs more
    jitmem: new WebAssembly.Memory({ initial: 16 }),
  };
  const inst = await WebAssembly.instantiate(ab, { "": host });
  ffi.mod = inst.instance.exports;
  const nojit = isnode && process.env.LUWA_NOJIT;
  ffi.jit = nojit ? null : new JIT(host, ffi.mod);
  // an rt.wasm from before mkrt wrote luwa.jitnames can't be named
  if (
    ffi.jit &&
    JIT.names &&
    WebAssembly.Module.customSections(inst.module, "luwa.jitnames").length
  )
    ffi.jit.names = new JITNames(ffi, inst.module);
  return ffi;
}

// Writes each JIT module to dir as jit1.wasm, jit2.wasm .. & a line in dir/index.tsv for each JIT'd function in it:
// module file, export (f0, f1 ..), function index, code size in bytes, name (source:line, see JITNames).
// scripts/jitdump.js reads them
class JITDump {
  constructor(dir) {
    this.fs = process.getBuiltinModule("node:fs");
    this.dir = dir;
    this.fs.mkdirSync(dir, { recursive: true });
    this.fs.writeFileSync(
      `${dir}/index.tsv`,
      "file\texport\tindex\tbytes\tname\n",
    );
    this.n = 0;
  }
  // The module's file name
  write(code, fns, ok, names) {
    const file = `jit${++this.n}.wasm`;
    this.fs.writeFileSync(`${this.dir}/${file}`, code);
    const sizes = JITDump.bodysizes(code);
    // the JIT'd functions are the last ones in the code section
    const at = sizes.length - fns.length;
    let lines = "";
    for (let i = 0; i < fns.length; i++) {
      if (!ok[i]) continue;
      const idx = names ? names.first + i : "?";
      lines += `${file}\tf${i}\t${idx}\t${sizes[at + i]}\t${names ? names.of(fns[i]) : "?"}\n`;
    }
    this.fs.appendFileSync(`${this.dir}/index.tsv`, lines);
    return `${this.dir}/${file}`;
  }
  // The size of each function body in a module's code section
  static bodysizes(code) {
    let p = 8;
    const uleb = () => {
      let r = 0,
        s = 0,
        b;
      do {
        b = code[p++];
        r += (b & 127) * 2 ** s;
        s += 7;
      } while (b & 128);
      return r;
    };
    while (p < code.length) {
      const id = code[p++],
        len = uleb(),
        end = p + len;
      if (id === 10) {
        const sizes = [];
        for (let n = uleb(); n > 0; n--) {
          const size = uleb();
          sizes.push(size);
          p += size;
        }
        return sizes;
      }
      p = end;
    }
    return [];
  }
}

// The JIT. rt.wasm joins the code for a batch of hot functions into a module
// in its memory (rt/jit.lua), this compiles it & gives each function its code
class JIT {
  constructor(host, mod) {
    this.imports = { "": host, rt: mod };
    this.mod = mod;
    // functions that got hot since the last flush
    this.queue = [];
  }
  // Compile what got hot into one module, creating a module has a fixed cost
  flush() {
    const m = this.mod,
      fns = this.queue;
    this.queue = [];
    if (!fns.length) return;
    const t0 = JIT.time && performance.now();
    const start = m.jitbegin(fns.length);
    // 0 for a function the JIT can't handle, its export is there but not used
    const ok = fns.map((fn) => m.jitbody(fn));
    const len = m.jitend();
    const t1 = JIT.time && performance.now();
    let inst;
    let code = new Uint8Array(m.jitmem.buffer, start, len);
    // naming reads strings, which go through the same memory
    if (this.names) code = this.names.add(code.slice(), fns, ok);
    // written before compiling, so a module that fails to compile is there to look at
    const file = JIT.dump && JIT.dump.write(code, fns, ok, this.names);
    try {
      inst = new WebAssembly.Instance(
        new WebAssembly.Module(code),
        this.imports,
      );
    } catch (e) {
      // a bug in the JIT. Keep interpreting
      console.error("jit:", e.message, file ? `(${file})` : "");
      return;
    }
    if (JIT.time) {
      JIT.time.join += t1 - t0;
      JIT.time.compile += performance.now() - t1;
      JIT.time.fns += fns.length;
      JIT.time.bytes += len;
    }
    for (let i = 0; i < fns.length; i++)
      if (ok[i]) m.jitset(fns[i], inst.exports["f" + i]);
    if (JIT.time)
      for (let i = 0; i < fns.length; i++) {
        const name = this.names ? this.names.of(fns[i]) : "?";
        if (!ok[i]) JIT.time.no.push(name);
        JIT.time.seen.set(name, (JIT.time.seen.get(name) || 0) + 1);
      }
  }
  // LUWA_JITTIME=1 prints how long joining & compiling took, the functions the JIT can't handle,
  // & the ones compiled more than once: their code was dropped after wrong guesses, or the same source was loaded again
  static time =
    isnode && process.env.LUWA_JITTIME
      ? { join: 0, compile: 0, fns: 0, bytes: 0, no: [], seen: new Map() }
      : null;
  // LUWA_JITNAMES=1, or running under node's --cpu-prof or --prof, gives JIT modules a name section,
  // so profiles show each JIT'd function as source:line & the rt funcs copied into the module by name
  static names =
    isnode &&
    !!(
      process.env.LUWA_JITNAMES ||
      process.env.LUWA_JITTIME ||
      process.env.LUWA_JITDUMP ||
      process.execArgv.some((a) => a === "--cpu-prof" || a === "--prof")
    );
  // LUWA_JITDUMP=dir writes each JIT module to dir, see JITDump
  static dump =
    isnode && process.env.LUWA_JITDUMP
      ? new JITDump(process.env.LUWA_JITDUMP)
      : null;
}
if (JIT.time)
  process.on("exit", () => {
    const t = JIT.time;
    console.error(
      `jit: ${t.fns} fns, ${t.bytes} bytes, join ${t.join.toFixed(2)}ms, compile ${t.compile.toFixed(2)}ms`,
    );
    if (t.no.length)
      console.error(`jit: can't handle ${t.no.length}: ${t.no.join(" ")}`);
    const again = [...t.seen]
      .filter((e) => e[1] > 1)
      .sort((a, b) => b[1] - a[1]);
    if (again.length)
      console.error(
        `jit: compiled again ${again.length}: ${again.map((e) => `${e[0]} x${e[1]}`).join(" ")}`,
      );
  });

// Names for JIT modules. mkrt puts the copied rt funcs' names in rt.wasm's luwa.jitnames section
class JITNames {
  constructor(ffi, rtmod) {
    this.ffi = ffi;
    const sec = WebAssembly.Module.customSections(rtmod, "luwa.jitnames")[0];
    const lines = new TextDecoder().decode(sec).split("\n");
    const [own, first] = lines[0].split(" ").map(Number);
    // the copied rt funcs, then the imported ones as index & name
    this.own = lines
      .slice(1, 1 + first - own)
      .map((name, i) => [own + i, "jit/" + name]);
    for (const l of lines.slice(1 + first - own)) {
      const sp = l.indexOf(" ");
      this.own.push([+l.slice(0, sp), l.slice(sp + 1)]);
    }
    // the name section lists funcs by index
    this.own.sort((a, b) => a[0] - b[0]);
    this.first = first;
    this.enc = new TextEncoder();
    // prelude functions have no info, they get a name from where they are in _ENV, once env is set
    this.env = null;
    this.envnames = null;
    this.keys = null;
    this.anon = new Map();
  }
  // source:linedefined, or a prelude function's name like string.gsub
  of(fn) {
    const ffi = this.ffi,
      m = ffi.mod;
    if (!this.keys) {
      const k = (s) => ffi.newstr(s);
      this.keys = { src: k("short_src"), def: k("linedefined") };
    }
    const info = m.fninfo(fn);
    if (info !== null) {
      const src = new TextDecoder().decode(
        ffi.strbytes(m.tblget(info, this.keys.src)),
      );
      return `${src}:${m.intval(m.tblget(info, this.keys.def))}`;
    }
    if (!this.envnames && this.env) this.envnames = this.walk();
    const known = this.envnames && this.envnames.get(fn);
    if (known) return "prelude/" + known;
    // a local function of the prelude: a number, in the order they got JIT'd
    if (!this.anon.has(fn)) this.anon.set(fn, this.anon.size + 1);
    return "prelude/?" + this.anon.get(fn);
  }
  // functions in _ENV & in its tables (string, table, ..), by name
  walk() {
    const m = this.ffi.mod,
      names = new Map();
    const str = (v) => new TextDecoder().decode(this.ffi.strbytes(v));
    const each = (t, f) => {
      for (
        let [k, v] = m.tblnext(t, null);
        k !== null;
        [k, v] = m.tblnext(t, k)
      )
        f(k, v);
    };
    each(this.env, (k, v) => {
      if (m.typeof(k) !== 4) return;
      const ty = m.typeof(v);
      if (ty === 7 && !names.has(v)) names.set(v, str(k));
      else if (ty === 3 && v !== this.env)
        each(v, (k2, v2) => {
          if (m.typeof(k2) === 4 && m.typeof(v2) === 7 && !names.has(v2))
            names.set(v2, str(k) + "." + str(k2));
        });
    });
    return names;
  }
  // The module with a name section added at its end
  add(code, fns, ok) {
    const out = [];
    const uleb = (n) => {
      do {
        let b = n & 127;
        n >>>= 7;
        out.push(n ? b | 128 : b);
      } while (n);
    };
    const name = (s) => {
      const b = this.enc.encode(s);
      uleb(b.length);
      for (const x of b) out.push(x);
    };
    const list = this.own.slice();
    for (let i = 0; i < fns.length; i++)
      if (ok[i]) list.push([this.first + i, this.of(fns[i])]);
    // the function names subsection
    uleb(list.length);
    for (const [i, s] of list) {
      uleb(i);
      name(s);
    }
    const sub = out.splice(0);
    name("name");
    out.push(1);
    uleb(sub.length);
    for (const x of sub) out.push(x);
    const body = out.splice(0);
    out.push(0);
    uleb(body.length);
    const r = new Uint8Array(code.length + out.length + body.length);
    r.set(code);
    r.set(out, code.length);
    r.set(body, code.length + out.length);
    return r;
  }
}
export default async function mkrt() {
  return rtwathen(await rtwa);
}

class FFI {
  constructor() {
    this.mod = null;
    // set while rawexec runs
    this.busy = false;
    // files & processes for _luwa.host
    this.io = new HostIO();
    this.hostargs = null;
    this.hoststrs = new WeakMap();
  }
  newtbl() {
    return this.mod.newtbl();
  }
  // Strings cross in bulk through jitmem, see rt/jit.lua's memroom
  newstr(s) {
    if (typeof s === "string") s = enc.encode(s);
    const m = this.mod,
      at = m.memroom(s.length);
    new Uint8Array(m.jitmem.buffer, at, s.length).set(s);
    return m.memtostr(s.length);
  }
  newf64(f) {
    return this.mod.newf64(f);
  }
  strbytes(v) {
    const m = this.mod,
      n = m.strlen(v),
      at = m.strtomem(v);
    return new Uint8Array(m.jitmem.buffer, at, n).slice();
  }
  obj2js(v, memo = new Map()) {
    if (memo.has(v)) return memo.get(v);
    const m = this.mod;
    switch (m.typeof(v)) {
      case 0: {
        // int64: a plain number when it fits, else a BigInt
        const n = m.intval(v);
        return Number.isSafeInteger(Number(n)) ? Number(n) : n;
      }
      case 1:
        return m.fltval(v);
      case 2:
        return v === null ? null : !!m.boolval(v);
      case 3: {
        const map = new Map(),
          r = { hash: map, meta: null };
        memo.set(v, r);
        for (
          let [k, val] = m.tblnext(v, null);
          k !== null;
          [k, val] = m.tblnext(v, k)
        ) {
          map.set(this.obj2js(k, memo), this.obj2js(val, memo));
        }
        r.meta = this.obj2js(m.tblmeta(v), memo);
        return r;
      }
      case 4:
        return this.strbytes(v);
      case 5: {
        const ret = [];
        memo.set(v, ret);
        for (let i = 0, n = m.veclen(v); i < n; i++) {
          ret.push(this.obj2js(m.vecget(v, i), memo));
        }
        return ret;
      }
      case 7:
        return { function: v };
      case 8:
        return { thread: v };
      default:
        return "Unknown type: " + m.typeof(v);
    }
  }
  // _luwa.host(op, a, b) from Lua, see hostio.js. Ops get Lua values & give one back
  host(op, a, b) {
    const m = this.mod;
    // Lua strings don't change, so each one's text is kept once decoded.
    // Op names & formats like 'l' are constants, the same object each call
    const strs = this.hoststrs;
    // how ops read their args, made on the first call
    const h = (this.hostargs ||= {
      bytes: (v) => this.strbytes(v),
      // a view of jitmem, good until the next call into rt.wasm
      view: (v) => {
        const at = m.strtomem(v);
        return new Uint8Array(m.jitmem.buffer, at, m.strlen(v));
      },
      str: (v) => {
        let s = strs.get(v);
        if (s === undefined) {
          // a property key is interned by V8, so ops' switch compares pointers
          s = Object.keys({ [dec.decode(this.strbytes(v))]: 0 })[0];
          strs.set(v, s);
        }
        return s;
      },
      int: (v) => m.intval(v),
      isint: (v) => m.typeof(v) === 0,
    });
    const v = this.io.run(h.str(op), a, b, h);
    if (v === null || v === undefined) return null;
    if (v === true) return m.newbool(1);
    if (v === false) return m.newbool(0);
    if (typeof v === "bigint") return m.newi64(v);
    if (typeof v === "number") return m.newf64(v);
    if (typeof v === "string" || v instanceof Uint8Array) return this.newstr(v);
    throw new Error("host: bad result " + v);
  }

  // Lua traceback of the running coro, read from its frames. For wasm traps,
  // where the Lua state is left as it was when the op trapped
  traceback() {
    const m = this.mod,
      out = [],
      n = m.framelen();
    const key = (s) => this.newstr(s);
    const kshort = key("short_src"),
      klines = key("lines"),
      kwhat = key("what"),
      kdef = key("linedefined");
    // like C Lua only the first 10 & last 11 frames, deep recursion has millions
    const skipfrom = n > 22 ? 10 : n,
      skipto = n > 22 ? n - 11 : n;
    let above = -1,
      inC = false;
    for (let i = 0; i < n; i++) {
      const ty = m.framefield(i, 0),
        pc = m.framefield(i, 1),
        base = m.framefield(i, 2);
      // a frame under a call type frame (3) is an outer call that hasn't started
      const pending = above === 3;
      above = ty;
      if (i >= skipfrom && i < skipto) {
        if (i === skipfrom)
          out.push(`...\t(skipping ${skipto - skipfrom} frames)`);
        inC = false;
        continue;
      }
      if (pending) continue;
      // the main init frame (type 1, retb 0) shows no function
      const main = ty === 1 && m.framefield(i, 4) === 0;
      const fn =
        !main && base > 0 && base <= m.stacksize()
          ? m.stackget(base - 1)
          : null;
      const info = fn === null ? null : m.fninfo(fn);
      if (info === null) {
        // builtins & prelude functions, one line for a run of them
        if (!inC) out.push("[C]: in ?");
        inC = true;
        continue;
      }
      inC = false;
      // pc is just past the frame's current op, except on top where the op hasn't finished
      const at = i === 0 ? pc + 1 : pc;
      const lines = m.tblget(info, klines);
      let line = -1;
      for (let k = 1; ; k += 2) {
        const p = m.tblget(lines, m.newi64(BigInt(k)));
        if (p === null || Number(m.intval(p)) > at - 1) break;
        line = Number(m.intval(m.tblget(lines, m.newi64(BigInt(k + 1)))));
      }
      const str = (v) => new TextDecoder().decode(this.strbytes(v));
      const src = str(m.tblget(info, kshort));
      const what = str(m.tblget(info, kwhat));
      const desc =
        what === "main"
          ? "main chunk"
          : `function <${src}:${m.intval(m.tblget(info, kdef))}>`;
      out.push(`${src}:${line > 0 ? line + ":" : ""} in ${desc}`);
    }
    return "stack traceback:\n\t" + out.join("\n\t");
  }
  evalWait() {
    return new Promise((resolve, reject) =>
      (function core(ffi, mod) {
        // run many steps per host round trip
        try {
          for (let i = 0; i < 10000; i++) {
            if (mod.eval()) return resolve();
            if (ffi.jit && ffi.jit.queue.length) ffi.jit.flush();
          }
        } catch (e) {
          // a wasm trap, like Error's unreachable. Add where Lua was
          try {
            const tb = ffi.traceback();
            e.luaTraceback = tb;
            if (typeof e.stack === "string") e.stack += "\nLua " + tb;
          } catch (e2) {}
          return reject(e);
        }
        setImmediate(core, ffi, mod);
      })(this, this.mod),
    );
  }
  async rawexec(fn, ...param) {
    // evalWait gives way between steps, a second run starting then would clobber this one's stack
    if (this.busy) throw new Error("rawexec while another run is going");
    this.busy = true;
    try {
      this.mod.tmpclear();
      for (const v of param) {
        this.mod.tmppush(v);
      }
      this.mod.init(fn);
      // Resolves to top of stack once done. With several results that's the last one
      await this.evalWait();
      return this.mod.stacklen() ? this.mod.nthtmp(1) : null;
    } finally {
      this.busy = false;
    }
  }
  async compile(env, str) {
    const loadfn = this.mod.tblget(env, this.newstr("load"));
    if (loadfn === null) throw new Error("_ENV missing 'load' function");
    const fn = await this.rawexec(loadfn, str);
    // on a syntax error load returns nil & a message, the message is on top
    if (fn !== null && this.mod.typeof(fn) !== 7) {
      throw new Error(
        this.mod.typeof(fn) === 4
          ? new TextDecoder().decode(this.strbytes(fn))
          : "Failed to compile",
      );
    }
    return fn;
  }
  async eval(env, str, ...param) {
    const fn = await this.compile(env, str);
    if (fn === null) throw new Error("Failed to compile");
    return this.obj2js(await this.rawexec(fn, ...param));
  }
}
