#!/bin/sh
# Builds the reference Lua to bench/lua with musl-gcc, the native lua for scripts/bench.js & realbench.js.
# musl like wasi-sdk's libc, so it formats numbers as bench/lua.wasm does.
#   LUA_SRC: Lua source dir, needs onelua.c. Default lua-5.5.1/ in the repo
set -e
root=$(cd "$(dirname "$0")/.." && pwd)
LUA_SRC=${LUA_SRC:-$root/lua-5.5.1}
out=$root/bench/lua
musl-gcc -static -O2 -std=c99 -DLUA_USE_POSIX -w -o "$out" "$LUA_SRC/onelua.c" -lm
echo "wrote bench/lua"
