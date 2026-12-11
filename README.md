# yUNC

a roblox executor capability test. short for yarrak unc.

## run it

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/vmwritev/yUNC/main/yUNC.lua"))()
```

## stuff

🟢 works · 🟡 partial · 🔴 missing · ⚫ spoofed

## what gets tested

**closures**
- `iscclosure` / `islclosure` — print is C, your lambda is Lua
- `newcclosure` — wraps a Lua fn, multi-return forwards, distinct refs per call, errors propagate
- `newlclosure` — same the other way
- `checkcaller` — must be true from the executor thread
- `clonefunction` — different ref, same behavior
- `hookfunction` — vararg + multi-return hook, restore, Lua-over-C (`tostring` swap)
- `hookmetamethod` — `__index` and `__namecall` both fire, chain order verified
- `restorefunction` — presence check

**metatables**
- `getrawmetatable` on `game`
- `setrawmetatable` on a fresh table
- `setreadonly` / `isreadonly` — lock, unlock, relock cycle all enforce
- `getnamecallmethod` — 3 sequential captures each verified
- `setnamecallmethod` — presence check

**gc / instances**
- `getgc` — finds a sentinel table + a live Lua function
- `getinstances` — finds a freshly-parented StringValue
- `getnilinstances` — finds a parentless Part
- `cloneref` — returns a non-nil ref
- `compareinstances` — same compares equal, different compares unequal

**scripts & envs**
- `getgenv` — write + read
- `getrenv` — env table with `game`
- `getsenv` — walks a module env
- `getloadedmodules` / `getrunningscripts` / `getscripts`
- `getscriptbytecode` / `getscripthash` — non-empty output
- `getscriptclosure` — pulls a function from a ModuleScript
- `getcallingscript` — presence
- `loadstring` — runs valid, returns nil+err on syntax error, forwards varargs
- `cache.invalidate` / `iscached` / `replace`

**identity**
- `getthreadidentity` / `setthreadidentity` — change confirmed
- `identifyexecutor` — name captured for the footer

**filesystem**
- `writefile` / `readfile` — text + binary (NUL-byte safe) round-trip
- `writefile` overwrite — second write replaces, not appends
- `writefile` path traversal — rejected (or partial)
- `appendfile` — `"aa" + "bb"` = `"aabb"`
- `isfile` — true before delete, false after
- `makefolder` / `isfolder` / `delfolder`
- `delfile` — file actually gone
- `listfiles` — counts entries
- `loadfile` — compiles and runs disk content
- `dofile` — presence
- `getcustomasset` — returns `rbxasset://` uri after writing payload

**crypto**
- `crypt.base64encode` / `decode` — RFC vector
- `crypt.generatebytes` — two calls never equal
- `crypt.generatekey`
- `crypt.encrypt` / `decrypt` — AES-CBC round-trip, plus a 6500-byte payload
- `crypt.hash` — md5, sha1, sha256, sha384, sha512 all vector-matched against `"abc"`

**debug**
- `debug.getupvalue` / `setupvalue` — 3-upvalue write, bad index throws
- `debug.getupvalues`
- `debug.getconstant` / `getconstants` / `setconstant` — bad index throws
- `debug.getproto` / `getprotos`
- `debug.getstack` / `setstack`
- `debug.getinfo` — returns info table with source
- `debug.getregistry` / `getreg`
- `debug.traceback` — contains injected marker

**drawing**
- `Drawing.new` — Square with size readback
- `Drawing.Fonts`
- `isrenderobj`
- `getrenderproperty` / `setrenderproperty`
- `cleardrawcache`

**hidden properties**
- `gethiddenproperty` — reads `DataCost`
- `sethiddenproperty` — write then read matches
- `isscriptable` / `setscriptable`

**signals & callbacks**
- `getconnections` — `Disconnect` on returned connection severs handler
- `firesignal` — args pass through, fan-out hits every handler
- `firesignal + Disconnect` integration
- `getcallbackvalue`
- `fireclickdetector` — connected handler fires
- `fireproximityprompt` — parented, enabled, HoldDuration 0, handler fires
- `setproximitypromptduration` — presence

**input**
- `mouse1click` / `mouse1press` / `mouse1release` / `mouse2click`
- `mousemoverel` / `mousemoveabs` / `mousescroll`
- `keypress` / `keyrelease`

**network**
- `request` — POST echoes body + custom header, status 200, GET works
- `WebSocket.connect` — presence
- `queue_on_teleport`
- `setfflag`
- `HttpService:GenerateGUID` — unique + 36 chars

**ui & misc**
- `gethui` — stable ref, ScreenGui parent sticks
- `setclipboard`
- `messagebox` — presence
- `lz4compress` / `lz4decompress` — round-trip
- `saveinstance` — presence
- `decompile` — presence
- `isnetworkowner` — returns bool

**console**
- `rconsoleprint` / `rconsolecreate` / `rconsoleclear` / `rconsolename`

**task**
- `setfpscap`
- `getactors`
- `task.spawn` / `task.defer` — scheduled fn runs
- `task.wait` — real elapsed time matches request
- `task.delay` — fires after interval
- `coroutine` — resume + yield + status
- `pcall` — catches thrown errors

**luau stdlib**
- `buffer.create` / `writeu8` / `readu8`
- `string.pack` / `string.unpack` — big-endian u32 round-trip
- `Random.new` — same seed is reproducible

## verdict

- 95% or more — amazing
- 80% or more — good
- 60% or more — decent
- below — garbage

## license

MIT
