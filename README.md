# yUNC

a roblox executor test. one file, 106 checks. it actually runs each function and sees if the side effect lands - a stub that just returns `true` gets caught.

## run it

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/vmwritev/yUNC/main/yUNC.lua"))()
```

## stuff

🟢 works · 🟡 partial · 🔴 missing · ⚫ spoofed

## what gets tested

**closures**
- `iscclosure` / `islclosure` — checks print is C, your lambda is Lua
- `newcclosure` — wraps a Lua func and verifies args + returns forward through
- `newlclosure` — same but the other way
- `checkcaller` — must be true from the executor thread
- `clonefunction` — clone is a different ref but same behavior
- `hookfunction` — hook, call, verify swap, unhook, verify restore
- `hookmetamethod` — hook `__index` on a Part, read `.Name`, make sure the hook fired
- `restorefunction` — presence check

**metatables**
- `getrawmetatable` on `game`
- `setrawmetatable` on a fresh table
- `setreadonly` / `isreadonly` — toggle both ways, confirm writes block/allow
- `getnamecallmethod` — captured mid `game:GetService("Players")`
- `setnamecallmethod` — presence check

**gc / instances**
- `getgc` — must find a sentinel table the test just made
- `getinstances` — must find a StringValue the test just parented
- `getnilinstances` — must find a parentless Part
- `cloneref` — returns something non-nil
- `compareinstances` — same instance compares equal

**scripts & envs**
- `getgenv` — write a key, read it back
- `getrenv` — table with `game` in it
- `getsenv` — walks a module env if any exist
- `getloadedmodules` / `getrunningscripts` / `getscripts` — returns a table
- `getscriptbytecode` / `getscripthash` — pulls non-empty bytecode/hash
- `getscriptclosure` — pulls a function out of a ModuleScript
- `getcallingscript` — presence check
- `loadstring` — compiles and runs `return 1337`
- `cache.invalidate` — service ref actually changes
- `cache.iscached` — returns a bool
- `cache.replace` — doesn't throw

**identity**
- `getthreadidentity` / `setthreadidentity` — change it, confirm change
- `identifyexecutor` — grabs the name for the footer

**filesystem**
- `writefile` / `readfile` — round-trip a random string
- `appendfile` — "aa" + "bb" reads back as "aabb"
- `isfile` — true before delete, false after
- `makefolder` / `isfolder` / `delfolder` — round-trip
- `delfile` — file actually gone after
- `listfiles` — returns ≥ 2 after writing 2 files
- `loadfile` — compiles and runs a script from disk
- `dofile` — presence check
- `getcustomasset` — returns an `rbxasset://` string

**crypto**
- `crypt.base64encode` / `decode` — verified against `b2xsaWU=`
- `crypt.generatebytes` — two calls never equal
- `crypt.generatekey` — non-empty string
- `crypt.encrypt` / `crypt.decrypt` — AES-CBC round-trip
- `crypt.hash` — `sha256("abc")` matches the published vector

**debug**
- `debug.getupvalue` / `setupvalue` — read + write an upvalue
- `debug.getupvalues` — returns table
- `debug.getconstant` / `getconstants` / `setconstant` — rewrite a const, verify return value changed
- `debug.getproto` / `getprotos` — pulls inner functions
- `debug.getstack` — returns table
- `debug.setstack` — presence check
- `debug.getinfo` — returns info table with source
- `debug.getregistry` — returns table

**drawing**
- `Drawing.new` — makes a Square, size reads back
- `Drawing.Fonts` — table exists
- `isrenderobj` — true on a Drawing object
- `getrenderproperty` / `setrenderproperty` — read + write Visible

**hidden properties**
- `gethiddenproperty` — reads `DataCost` on a Part
- `sethiddenproperty` — writes without throwing
- `isscriptable` — returns bool
- `setscriptable` — doesn't throw

**signals & callbacks**
- `getconnections` — returns ≥ 1 connection on a BindableEvent
- `firesignal` — handler actually fires
- `getcallbackvalue` — pulls the callback back as a function
- `fireclickdetector` — connected handler fires
- `fireproximityprompt` — connected handler fires (parented, enabled, HoldDuration 0)
- `setproximitypromptduration` — presence check

**input**
- `mouse1click` / `mouse1press` / `mouse1release` / `mouse2click` — presence
- `mousemoverel` / `mousemoveabs` / `mousescroll` — presence
- `keypress` / `keyrelease` — presence

**network**
- `request` — POSTs a random body to httpbin and checks the server echoes it back
- `WebSocket.connect` — presence
- `queue_on_teleport` — call doesn't throw
- `setfflag` — accepts a value without throwing

**ui & misc**
- `gethui` — same ref across calls, ScreenGui parent sticks
- `setclipboard` — doesn't throw
- `messagebox` — presence
- `lz4compress` / `lz4decompress` — round-trip on a repeated string
- `saveinstance` — presence
- `decompile` — presence

**console**
- `rconsoleprint` / `rconsolecreate` / `rconsoleclear` / `rconsolename` — all call without throwing

**task**
- `setfpscap` — doesn't throw
- `getactors` — returns table
- `task.spawn` / `task.defer` — the scheduled function actually runs
- `pcall` — catches a thrown error

## verdict

- 90% or more → amazing
- 65% or more → good
- below → garbage

## license

MIT
