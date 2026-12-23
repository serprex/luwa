// Files, processes & time for Lua's io & os libraries. rt.js's FFI.host calls these.
// Files work like C's stdio: each has a buffer, & position is tracked here.
// Without node there are no files, stdout & stderr go to console.log

const isnode =
  typeof process !== "undefined" && process.versions && process.versions.node;
const [fs, cp, os, path, tty] = isnode
  ? await Promise.all(
      ["node:fs", "node:child_process", "node:os", "node:path", "node:tty"].map(
        (m) => import(m),
      ),
    )
  : [null, null, null, null, null];

const BUFSIZ = 8192;
const empty = new Uint8Array(0);
// Byte arrays joined, n is their total length
function concat(list, n) {
  if (list.length === 1) return list[0];
  const r = new Uint8Array(n);
  let at = 0;
  for (const b of list) {
    r.set(b, at);
    at += b.length;
  }
  return r;
}
// Lua's numbers in files are at most this long, like liolib.c's L_MAXLENNUM
const MAXLENNUM = 200;

// strerror's text for the errors node gives
const strerror = {
  ENOENT: "No such file or directory",
  EACCES: "Permission denied",
  EPERM: "Operation not permitted",
  EISDIR: "Is a directory",
  ENOTDIR: "Not a directory",
  EBADF: "Bad file descriptor",
  ENOSPC: "No space left on device",
  EEXIST: "File exists",
  EINVAL: "Invalid argument",
  ESPIPE: "Illegal seek",
  EPIPE: "Broken pipe",
  EXDEV: "Invalid cross-device link",
  ENOTEMPTY: "Directory not empty",
  EMFILE: "Too many open files",
  EROFS: "Read-only file system",
  EBUSY: "Device or resource busy",
  ENAMETOOLONG: "File name too long",
  ELOOP: "Too many levels of symbolic links",
  EIO: "Input/output error",
};
// An error like node's, for checks done here
function syserr(code) {
  const e = new Error(code);
  e.code = code;
  return e;
}

// Files with unwritten bytes, written out when node exits
const pending = new Set();
if (isnode) process.on("exit", flushall);
function flushall() {
  for (const f of pending) {
    try {
      f.flush();
    } catch (e) {}
  }
}

class File {
  // mode is like C's without b's, which is also node's
  constructor(fd, mode) {
    this.fd = fd;
    this.r = mode[0] === "r" || mode.includes("+");
    this.w = mode[0] !== "r" || mode.includes("+");
    this.append = mode[0] === "a";
    // read & write at pos. Pipes & terminals can't, nor can the standard files as others share them
    this.seekable = fd > 2 && fs.fstatSync(fd).isFile();
    // where the next read or write goes in the file, when seekable
    this.pos = 0;
    // bytes read ahead, rbuf[rpos] is next
    this.rbuf = null;
    this.rpos = 0;
    // bytes waiting to be written are wbuf's first wlen, wbuf is made on the first write
    this.wbuf = null;
    this.wlen = 0;
    // like C's: stdout is line buffered on a terminal & full buffered otherwise, stderr has no buffer
    this.vbuf =
      fd > 2
        ? "full"
        : fd === 1 && fs
          ? tty.isatty(1)
            ? "line"
            : "full"
          : "no";
    // io.popen's: the command, & how it ended once it has. A 'w' one runs on close with input, what was written
    this.cmd = null;
    this.status = null;
    this.input = null;
  }
  // Position as Lua sees it, counting what's buffered
  tell() {
    return (
      this.pos - (this.rbuf ? this.rbuf.length - this.rpos : 0) + this.wlen
    );
  }
  // Forget read ahead bytes, moving pos back to the first of them
  dropread() {
    if (this.rbuf && this.seekable) {
      this.pos -= this.rbuf.length - this.rpos;
      this.rbuf = null;
    }
  }
  // Write out the buffer. On failure the bytes are dropped, like glibc's, & it throws
  flush() {
    if (!this.wlen) return;
    const n = this.wlen;
    this.wlen = 0;
    pending.delete(this);
    this.out(this.wbuf.subarray(0, n));
  }
  // Writes data now. It may be a view of a buffer that gets reused, so it's copied to be kept
  out(data) {
    if (this.cmd !== null) {
      this.input = this.input
        ? concat([this.input, data], this.input.length + data.length)
        : data.slice();
      return;
    }
    if (!fs) {
      console.log(new TextDecoder().decode(data));
      return;
    }
    const at = this.seekable && !this.append ? this.pos : null;
    let off = 0;
    while (off < data.length) {
      off += fs.writeSync(
        this.fd,
        data,
        off,
        data.length - off,
        at === null ? null : at + off,
      );
    }
    if (this.seekable)
      this.pos = this.append ? fs.fstatSync(this.fd).size : this.pos + off;
  }
  // bytes may be a view of wasm memory, it isn't kept
  write(bytes) {
    if (!this.w) throw syserr("EBADF");
    this.dropread();
    if (this.wlen + bytes.length > BUFSIZ) this.flush();
    if (bytes.length >= BUFSIZ) {
      this.out(bytes);
      return;
    }
    if (!this.wlen) pending.add(this);
    (this.wbuf ||= new Uint8Array(BUFSIZ)).set(bytes, this.wlen);
    this.wlen += bytes.length;
    if (this.vbuf === "no" || (this.vbuf === "line" && bytes.includes(10)))
      this.flush();
  }
  // Read more into rbuf, false at end of file
  fill() {
    if (!this.r) throw syserr("EBADF");
    this.flush();
    // like glibc, reading stdin writes out line buffered files, so a prompt shows before the read waits
    if (this.fd === 0)
      for (const f of pending) if (f.vbuf === "line") f.flush();
    if (this.fd < 0 || !fs) return false;
    const buf = new Uint8Array(BUFSIZ);
    let n;
    for (;;) {
      try {
        n = fs.readSync(
          this.fd,
          buf,
          0,
          BUFSIZ,
          this.seekable ? this.pos : null,
        );
        break;
      } catch (e) {
        // stdin can be non blocking, wait for input
        if (e.code !== "EAGAIN") throw e;
        Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, 10);
      }
    }
    if (this.seekable) this.pos += n;
    this.rbuf = buf.subarray(0, n);
    this.rpos = 0;
    return n > 0;
  }
  // Next byte, -1 at end of file
  getc() {
    if ((!this.rbuf || this.rpos >= this.rbuf.length) && !this.fill())
      return -1;
    return this.rbuf[this.rpos++];
  }
  // Puts back the byte getc just gave
  ungetc(c) {
    if (c >= 0) this.rpos--;
  }
  // Up to n bytes, null at end of file. 0 bytes gives '' unless at end of file
  readn(n) {
    if (n === 0) {
      const c = this.getc();
      this.ungetc(c);
      return c < 0 ? null : empty;
    }
    const out = [];
    let got = 0;
    while (got < n) {
      if ((!this.rbuf || this.rpos >= this.rbuf.length) && !this.fill()) break;
      const take = Math.min(n - got, this.rbuf.length - this.rpos);
      out.push(this.rbuf.subarray(this.rpos, this.rpos + take));
      this.rpos += take;
      got += take;
    }
    return got ? concat(out, got) : null;
  }
  // A line, with its newline when keep. null at end of file
  readline(keep) {
    // most lines are whole in the buffer
    if (this.rbuf) {
      const e = this.rbuf.indexOf(10, this.rpos);
      if (e >= 0) {
        const line = this.rbuf.subarray(this.rpos, keep ? e + 1 : e);
        this.rpos = e + 1;
        return line;
      }
    }
    const out = [];
    let got = 0,
      nl = false;
    while (!nl) {
      if ((!this.rbuf || this.rpos >= this.rbuf.length) && !this.fill()) break;
      let e = this.rbuf.indexOf(10, this.rpos);
      if (e >= 0) nl = true;
      else e = this.rbuf.length;
      out.push(this.rbuf.subarray(this.rpos, keep && nl ? e + 1 : e));
      got += out[out.length - 1].length;
      this.rpos = nl ? e + 1 : e;
    }
    return got || nl ? concat(out, got) : null;
  }
  readall() {
    const out = [];
    let got = 0;
    for (;;) {
      if ((!this.rbuf || this.rpos >= this.rbuf.length) && !this.fill()) break;
      out.push(this.rbuf.subarray(this.rpos));
      got += this.rbuf.length - this.rpos;
      this.rpos = this.rbuf.length;
    }
    return concat(out, got);
  }
  // The text of a number, following liolib.c's read_number. Lua converts it, so a bad one gives ''
  readnum() {
    let c,
      n = 0,
      ok = true;
    const buf = [];
    do c = this.getc();
    while (c === 32 || (c >= 9 && c <= 13));
    const next = () => {
      if (n >= MAXLENNUM) {
        ok = false;
        return false;
      }
      buf.push(c);
      n++;
      c = this.getc();
      return true;
    };
    const test2 = (s) =>
      (c === s.charCodeAt(0) || c === s.charCodeAt(1)) && next();
    const isdig = (hex) =>
      (c >= 48 && c <= 57) ||
      (hex && ((c >= 97 && c <= 102) || (c >= 65 && c <= 70)));
    const digits = (hex) => {
      let k = 0;
      while (isdig(hex) && next()) k++;
      return k;
    };
    let count = 0,
      hex = false;
    test2("-+");
    if (test2("00")) {
      if (test2("xX")) hex = true;
      else count = 1;
    }
    count += digits(hex);
    if (test2("..")) count += digits(hex);
    if (count > 0 && test2(hex ? "pP" : "eE")) {
      test2("-+");
      digits(false);
    }
    this.ungetc(c);
    return ok ? Uint8Array.from(buf) : empty;
  }
  seek(whence, off) {
    if (!this.seekable) throw syserr("ESPIPE");
    this.flush();
    const base =
      whence === "set"
        ? 0
        : whence === "cur"
          ? this.tell()
          : fs.fstatSync(this.fd).size;
    const to = base + off;
    if (to < 0) throw syserr("EINVAL");
    this.rbuf = null;
    this.pos = to;
    return to;
  }
  close() {
    pending.delete(this);
    try {
      this.flush();
    } finally {
      if (this.fd > 2) fs.closeSync(this.fd);
      this.fd = -1;
    }
    // a 'r' popen ran when opened, a 'w' one runs now with what was written
    if (this.status !== null) return this.status;
    if (this.cmd !== null) {
      return exitstatus(
        cp.spawnSync(this.cmd, {
          shell: true,
          input: this.input || empty,
          stdio: ["pipe", "inherit", "inherit"],
        }),
      );
    }
  }
}

// How a process ended, like luaL_execresult: 'exit 0', 'signal 9'
function exitstatus(r) {
  if (r.error) throw r.error;
  if (r.signal) return "signal " + (os.constants.signals[r.signal] || 0);
  return "exit " + r.status;
}

// Times are BigInt seconds, as C's 64 bit time_t reaches far past what Date can.
// Date only gives the local time zone's offset
const fdiv = (a, b) => a / b - (a % b !== 0n && a < 0n !== b < 0n ? 1n : 0n);
// The local zone at time t: its offset in seconds, dst, & a Date at a time with the same zone rules.
// Times past Date's range are moved by 400 year cycles into it, the calendar repeats every 400 years
const CYCLE = 146097n * 86400n;
function zone(t) {
  const k =
    t > 8000000000000n || t < -8000000000000n
      ? fdiv(t - 946684800n, CYCLE)
      : 0n;
  const d = new Date(Number(t - k * CYCLE) * 1000);
  const y = d.getFullYear();
  const jan = new Date(y, 0, 1).getTimezoneOffset(),
    jul = new Date(y, 6, 1).getTimezoneOffset();
  return {
    off: BigInt(-d.getTimezoneOffset() * 60),
    isdst: d.getTimezoneOffset() < Math.max(jan, jul),
    d,
  };
}
// The local zone's short name at time t
function tzname(t) {
  // en-US names American zones, en-GB European ones, else it's like GMT+2
  let name = "";
  for (const loc of ["en-US", "en-GB"]) {
    const part = new Intl.DateTimeFormat(loc, { timeZoneName: "short" })
      .formatToParts(zone(t).d)
      .find((x) => x.type === "timeZoneName");
    if (part) name = part.value;
    if (!/^(GMT|UTC)[+-]/.test(name)) break;
  }
  return name;
}

export class HostIO {
  constructor() {
    // open files by number. 0 1 2 are stdin, stdout, stderr
    this.files = [new File(0, "r"), new File(1, "w"), new File(2, "w")];
    // the last error, for errmsg & errno
    this.err = null;
  }
  add(f) {
    this.files.push(f);
    return BigInt(this.files.length - 1);
  }
  // Runs op. An error gives false, & errmsg & errno say what it was
  run(op, a, b, h) {
    try {
      if (op !== "errmsg" && op !== "errno") this.err = null;
      return this.op(op, a, b, h);
    } catch (e) {
      if (!e.code) throw e;
      this.err = {
        msg: strerror[e.code] || e.message,
        errno: os ? os.constants.errno[e.code] || 0 : 0,
      };
      return false;
    }
  }
  // h gives the args as JS: h.str(v), h.bytes(v), h.view(v), h.int(v), h.isint(v)
  op(op, a, b, h) {
    const file = () => this.files[Number(h.int(a))];
    switch (op) {
      case "open": {
        if (!fs) throw syserr("ENOENT");
        const mode = h.str(b);
        return this.add(new File(fs.openSync(h.bytes(a), mode), mode));
      }
      case "popen": {
        if (!cp) throw syserr("ENOENT");
        const cmd = h.str(a),
          mode = h.str(b);
        const f = new File(-1, mode);
        f.cmd = cmd;
        if (mode === "r") {
          const r = cp.spawnSync(cmd, {
            shell: true,
            stdio: ["inherit", "pipe", "inherit"],
            maxBuffer: 1 << 30,
          });
          f.status = exitstatus(r);
          f.rbuf = r.stdout;
        }
        return this.add(f);
      }
      case "tmpfile": {
        const name = this.tmpname();
        const f = new File(fs.openSync(name, "w+"), "w+");
        fs.unlinkSync(name);
        return this.add(f);
      }
      case "read": {
        // b is 'a', 'l', 'L', 'n', or a byte count
        const f = file();
        if (h.isint(b)) return f.readn(Number(h.int(b)));
        switch (h.str(b)) {
          case "a":
            return f.readall();
          case "l":
            return f.readline(false);
          case "L":
            return f.readline(true);
          case "n":
            return f.readnum();
        }
        return null;
      }
      case "write":
        file().write(h.view(b));
        return true;
      case "flush":
        file().flush();
        return true;
      case "close": {
        const f = file();
        this.files[Number(h.int(a))] = null;
        return f.close() || true;
      }
      case "seekset":
      case "seekcur":
      case "seekend":
        return BigInt(file().seek(op.slice(4), Number(h.int(b))));
      case "setvbuf": {
        const f = file();
        f.flush();
        f.vbuf = h.str(b);
        return true;
      }
      case "errmsg":
        return this.err ? this.err.msg : null;
      case "errno":
        return BigInt(this.err ? this.err.errno : 0);
      case "remove": {
        // like C's remove, an empty directory goes too
        const name = h.bytes(a);
        try {
          fs.unlinkSync(name);
        } catch (e) {
          if (e.code !== "EISDIR" && e.code !== "EPERM") throw e;
          fs.rmdirSync(name);
        }
        return true;
      }
      case "rename":
        fs.renameSync(h.bytes(a), h.bytes(b));
        return true;
      case "tmpname":
        return this.tmpname();
      case "execute": {
        if (a === null) return !!cp;
        if (!cp) throw syserr("ENOENT");
        return exitstatus(
          cp.spawnSync(h.str(a), { shell: true, stdio: "inherit" }),
        );
      }
      case "getenv":
        return isnode ? process.env[h.str(a)] : null;
      case "clock": {
        // CPU time of this thread alone, as V8 compiles on other threads
        if (!isnode) return performance.now() / 1000;
        const u = process.threadCpuUsage
          ? process.threadCpuUsage()
          : process.cpuUsage();
        return (u.user + u.system) / 1e6;
      }
      case "time":
        return BigInt(Math.floor(Date.now() / 1000));
      // the local zone at time a: offset from UTC in seconds, whether it's dst, its name
      case "tzoff":
        return zone(h.int(a)).off;
      case "isdst":
        return zone(h.int(a)).isdst;
      case "tzname":
        return tzname(h.int(a));
      case "exit":
        if (isnode) {
          flushall();
          process.exit(Number(h.int(a)));
        }
        return null;
    }
    throw new Error("host: unknown op " + op);
  }
  // A new empty file's name, like mkstemp gives
  tmpname() {
    const chars =
      "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789";
    for (;;) {
      let s = "lua_";
      for (let i = 0; i < 6; i++)
        s += chars[Math.floor(Math.random() * chars.length)];
      const name = path.join(os.tmpdir(), s);
      try {
        fs.closeSync(fs.openSync(name, "wx", 0o600));
        return name;
      } catch (e) {
        if (e.code !== "EEXIST") throw e;
      }
    }
  }
}
