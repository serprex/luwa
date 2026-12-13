-- hash, hmac, pbkdf2 & aes over a 16KB buffer n times; run from bench/private/rocks/lockbox
-- lua 5.3+ has no bit32, lockbox wants one, so build it from the native operators
package.preload.bit32 = function()
	local M = 0xffffffff
	local function band(a, b, ...) a = a & b & M; if ... then return band(a, ...) end return a end
	local function bor(a, b, ...) a = (a | b) & M; if ... then return bor(a, ...) end return a end
	local function bxor(a, b, ...) a = (a ~ b) & M; if ... then return bxor(a, ...) end return a end
	local function lshift(a, s) if s >= 32 then return 0 end return (a << s) & M end
	local function rshift(a, s) if s >= 32 then return 0 end return (a & M) >> s end
	local function lrotate(a, s) s = s & 31; a = a & M; return ((a << s) | (a >> (32 - s))) & M end
	return {
		band = band, bor = bor, bxor = bxor, bnot = function(a) return ~a & M end,
		lshift = lshift, rshift = rshift, lrotate = lrotate,
		rrotate = function(a, s) return lrotate(a, 32 - (s & 31)) end,
	}
end
require("lockbox").ALLOW_INSECURE = true
local Stream = require("lockbox.util.stream")
local Array = require("lockbox.util.array")
local HMAC = require("lockbox.mac.hmac")
local PBKDF2 = require("lockbox.kdf.pbkdf2")
local CBC = require("lockbox.cipher.mode.cbc")
local AES128 = require("lockbox.cipher.aes128")
local PKCS7 = require("lockbox.padding.pkcs7")
local digests = {
	md5 = require("lockbox.digest.md5"),
	sha1 = require("lockbox.digest.sha1"),
	sha256 = require("lockbox.digest.sha2_256"),
	ripemd160 = require("lockbox.digest.ripemd160"),
}
local function hash(d, s) return d().update(Stream.fromString(s)).finish().asHex() end

-- known answers
assert(hash(digests.md5, "abc") == "900150983cd24fb0d6963f7d28e17f72")
assert(hash(digests.sha1, "abc") == "a9993e364706816aba3e25717850c26c9cd0d89d")
assert(hash(digests.sha256, "abc") == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
assert(hash(digests.ripemd160, "abc") == "8eb208f7e05d987a9b044a8e98c6b087f15a0bfc")

local n = tonumber(arg[1])
local t = {}
for i = 1, 16384 do t[i] = string.char((i * 7 + (i >> 5)) % 256) end
local buf = table.concat(t)
local key = Array.fromHex("2b7e151628aed2a6abf7158809cf4f3c")
local iv = Array.fromHex("000102030405060708090a0b0c0d0e0f")
local out = {}
for _ = 1, n do
	for name, d in pairs(digests) do out[name] = hash(d, buf) end
	out.hmac = HMAC().setBlockSize(64).setDigest(digests.sha256).setKey(key).init()
		.update(Stream.fromString(buf)).finish().asHex()
	out.pbkdf2 = PBKDF2().setPRF(HMAC().setBlockSize(64).setDigest(digests.sha1))
		.setBlockLen(20).setDKeyLen(20).setIterations(200)
		.setPassword(Array.fromString("password")).setSalt(Array.fromString("salt"))
		.finish().asHex()
	local enc = CBC.Cipher().setKey(key).setBlockCipher(AES128).setPadding(PKCS7)
		.init().update(Stream.fromArray(iv)).update(Stream.fromString(buf:sub(1, 4096))).finish()
	-- asHex & asBytes both empty the output queue, so read it once
	local ct = enc.asBytes()
	local dec = CBC.Decipher().setKey(key).setBlockCipher(AES128).setPadding(PKCS7)
		.init().update(Stream.fromArray(iv)).update(Stream.fromArray(ct)).finish()
	assert(dec.asHex():sub(1, 8192) == Array.toHex(Array.fromString(buf:sub(1, 4096))), "aes round trip failed")
	out.aes = hash(digests.sha1, Array.toString(ct))
end
for _, k in ipairs({"md5", "sha1", "sha256", "ripemd160", "hmac", "pbkdf2", "aes"}) do print(k, out[k]) end
