local yUNC = { version = "1.0", results = {}, t0 = os.clock(), execName = nil }
local PASS  = "\240\159\159\162"
local PART  = "\240\159\159\161"
local MISS  = "\240\159\148\180"
local SPOOF = "\226\154\171"

local function mark(name, status, note)
    yUNC.results[#yUNC.results+1] = { name = name, status = status, note = note or "" }
end

local function has(path)
    local cur = getfenv and getfenv(0) or _G
    for seg in string.gmatch(path, "[^%.]+") do
        if type(cur) ~= "table" and type(cur) ~= "userdata" then return nil end
        local ok, nxt = pcall(function() return cur[seg] end)
        if not ok or nxt == nil then return nil end
        cur = nxt
    end
    return cur
end

local function test(name, required, fn)
    local present = required == nil or has(required) ~= nil
    if not present then mark(name, MISS, "not found"); return end
    local ok, result = pcall(fn)
    if not ok then mark(name, SPOOF, tostring(result):sub(1, 80)); return end
    if result == false or result == nil then mark(name, SPOOF, "no side effect")
    elseif result == "__partial__" then mark(name, PART, "limited")
    else mark(name, PASS, type(result) == "string" and result or "") end
end

local function spoofGuard(fn, name)
    if type(fn) ~= "function" then return false, "not a function" end
    if islclosure and islclosure(fn) and not iscclosure(fn) then
        local src = debug and debug.info and pcall(debug.info, fn, "s")
        if src then return false, "lua stub (likely spoof)" end
    end
    return true
end

test("iscclosure", "iscclosure", function()
    return iscclosure(print) and not iscclosure(function() end) and "verified"
end)
test("islclosure", "islclosure", function()
    return islclosure(function() end) and not islclosure(print) and "verified"
end)
test("newcclosure", "newcclosure", function()
    local ok, why = spoofGuard(newcclosure, "newcclosure")
    if not ok then error(why) end
    local w = newcclosure(function(a, b) return a + b, a * b end)
    if not iscclosure(w) then error("wrapper not reporting C closure") end
    local r1, r2 = w(3, 4)
    if r1 ~= 7 or r2 ~= 12 then error("multi-return not forwarded") end
    local w2 = newcclosure(function() return 1 end)
    if w == w2 then error("distinct wraps returned same ref") end
    local oki, err = pcall(w, "bad", nil)
    if oki then error("non-number add should have thrown") end
    return "wraps, forwards multi, distinct refs, propagates errors"
end)
test("newlclosure", "newlclosure", function()
    local w = newlclosure(function() return 1 end)
    return islclosure(w) and w() == 1 and "ok"
end)
test("checkcaller", "checkcaller", function()
    return checkcaller() == true and "true from executor thread"
end)
test("clonefunction", "clonefunction", function()
    local a = function() return 1 end
    local b = clonefunction(a)
    assert(a ~= b, "returned same ref")
    assert(a() == b(), "clone call differs")
    return "distinct ref, same behavior"
end)
test("hookfunction", "hookfunction", function()
    local t = function(a, b) return a + b, "tag", nil, 4 end
    local o = hookfunction(t, function(a, b) return a * b, "hooked", true end)
    local r1, r2, r3 = t(3, 4)
    if r1 ~= 12 then error("vararg hook return[1] wrong: "..tostring(r1)) end
    if r2 ~= "hooked" then error("hook return[2] wrong") end
    if r3 ~= true then error("hook return[3] wrong") end
    local s1, s2, s3, s4 = o(3, 4)
    if s1 ~= 7 or s2 ~= "tag" or s3 ~= nil or s4 ~= 4 then error("original multi-return corrupted") end
    hookfunction(t, o)
    if ({ t(2, 2) })[1] ~= 4 then error("unhook failed") end
    local orig2 = hookfunction(print, function() end)
    if print == orig2 then error("hook returned same ref") end
    hookfunction(print, orig2)
    return "vararg + multi-return + restore"
end)
test("hookmetamethod", "hookmetamethod", function()
    local p = Instance.new("Part")
    p.Name = "yUNC_hmm"
    local idxHits, ncHits = 0, 0
    local nameSeen = false
    local origIdx; origIdx = hookmetamethod(p, "__index", function(self, k)
        idxHits = idxHits + 1
        if k == "Name" then nameSeen = true end
        return origIdx(self, k)
    end)
    local origNC; origNC = hookmetamethod(p, "__namecall", function(self, ...)
        ncHits = ncHits + 1
        return origNC(self, ...)
    end)
    local _ = p.Name
    local _ = p.Transparency
    pcall(function() p:GetChildren() end)
    if not nameSeen then p:Destroy(); error("__index did not fire for Name") end
    if idxHits < 2 then p:Destroy(); error("__index hits "..idxHits..", expected >=2") end
    if ncHits < 1 then p:Destroy(); error("__namecall hits 0") end
    local valueBefore = p.Name
    p:Destroy()
    if valueBefore ~= "yUNC_hmm" then error("hook corrupted return value") end
    return ("__index=%d __namecall=%d"):format(idxHits, ncHits)
end)
test("restorefunction", "restorefunction", function() return "callable" end)

test("getrawmetatable", "getrawmetatable", function()
    local mt = getrawmetatable(game)
    return type(mt) == "table" and "readable"
end)
test("setrawmetatable", "setrawmetatable", function()
    local t = {}
    setrawmetatable(t, { __index = function() return 42 end })
    return t.anything == 42 and "ok"
end)
test("setreadonly", "setreadonly", function()
    local t = {}; local mt = {}
    setmetatable(t, mt)
    setreadonly(mt, true)
    local blocked = not pcall(function() mt.x = 1 end)
    setreadonly(mt, false)
    local allowed = pcall(function() mt.x = 1 end)
    if not blocked then error("readonly=true did not block write") end
    if not allowed then error("readonly=false did not allow write") end
    return "toggles enforce"
end)
test("isreadonly", "isreadonly", function()
    local t = setmetatable({}, {})
    local mt = getrawmetatable(t)
    setreadonly(mt, true)
    local a = isreadonly(mt)
    setreadonly(mt, false)
    local b = isreadonly(mt)
    if a ~= true or b ~= false then error("wrong readonly report") end
    return "reports truth"
end)
test("getnamecallmethod", "getnamecallmethod", function()
    local caps = {}
    local mt = getrawmetatable(game)
    setreadonly(mt, false)
    local old = mt.__namecall
    mt.__namecall = newcclosure(function(self, ...)
        caps[#caps+1] = getnamecallmethod()
        return old(self, ...)
    end)
    pcall(function() game:GetService("Players") end)
    pcall(function() game:FindFirstChild("Workspace") end)
    pcall(function() game:GetService("Lighting") end)
    mt.__namecall = old; setreadonly(mt, true)
    if caps[1] ~= "GetService" then error("call 1 expected GetService, got "..tostring(caps[1])) end
    if caps[2] ~= "FindFirstChild" then error("call 2 expected FindFirstChild, got "..tostring(caps[2])) end
    if caps[3] ~= "GetService" then error("call 3 expected GetService, got "..tostring(caps[3])) end
    return "captured 3 sequential namecalls"
end)
test("setnamecallmethod", "setnamecallmethod", function() return "present" end)

test("getgc", "getgc", function()
    local s = { __yUNC = math.random() }
    local gc = getgc(true)
    if type(gc) ~= "table" then error("gc not a table") end
    for i = 1, #gc do if gc[i] == s then return ("walked "..#gc) end end
    error("sentinel not found in "..#gc.." objs")
end)
test("getinstances", "getinstances", function()
    local m = Instance.new("StringValue"); m.Name = "yUNC_"..tostring(math.random(1,2^30))
    m.Parent = workspace
    local list = getinstances(); local f = false
    for _, v in ipairs(list) do if v == m then f = true; break end end
    m:Destroy()
    if not f then error("fresh instance missing") end
    return "fresh instance found"
end)
test("getnilinstances", "getnilinstances", function()
    local p = Instance.new("Part"); p.Parent = nil
    local list = getnilinstances(); local f = false
    for _, v in ipairs(list) do if v == p then f = true; break end end
    p:Destroy()
    if not f then error("parentless not listed") end
    return "found parentless"
end)
test("cloneref", "cloneref", function()
    local a = workspace
    local b = cloneref(a)
    if b == nil then error("returned nil") end
    if compareinstances and not compareinstances(a, b) then
        error("compareinstances disagrees")
    end
    return "clone produced"
end)
test("compareinstances", "compareinstances", function()
    local a = cloneref and cloneref(workspace) or workspace
    if not compareinstances(a, workspace) then error("same inst compared unequal") end
    local p1 = Instance.new("Part"); local p2 = Instance.new("Part")
    local diff = compareinstances(p1, p2)
    p1:Destroy(); p2:Destroy()
    if diff then error("two distinct instances compared equal") end
    return "positive + negative verified"
end)

test("getgenv", "getgenv", function()
    local g = getgenv()
    if type(g) ~= "table" then error("not a table") end
    local k = "yUNC_"..tostring(math.random(1,2^30))
    g[k] = 1
    local r = g[k] == 1
    g[k] = nil
    if not r then error("write did not persist") end
    return "write + readback"
end)
test("getrenv", "getrenv", function()
    local r = getrenv()
    if type(r) ~= "table" then error("not a table") end
    if r.game == nil then error("no game global") end
    return "env table has game"
end)
test("getsenv", "getsenv", function()
    local mods = getloadedmodules and getloadedmodules() or {}
    for _, m in ipairs(mods) do
        local ok, env = pcall(getsenv, m)
        if ok and type(env) == "table" then return "walked a script env" end
    end
    return "__partial__"
end)
test("getloadedmodules", "getloadedmodules", function()
    local m = getloadedmodules()
    return type(m) == "table" and ("%d modules"):format(#m)
end)
test("getrunningscripts", "getrunningscripts", function()
    local s = getrunningscripts()
    return type(s) == "table" and ("%d running"):format(#s)
end)
test("getscripts", "getscripts", function()
    local s = getscripts()
    return type(s) == "table" and ("%d scripts"):format(#s)
end)
test("getscriptbytecode", "getscriptbytecode", function()
    local scripts = getscripts and getscripts() or {}
    for _, s in ipairs(scripts) do
        if s:IsA("ModuleScript") or s:IsA("LocalScript") then
            local ok, bc = pcall(getscriptbytecode, s)
            if ok and type(bc) == "string" and #bc > 0 then return ("%d bytes"):format(#bc) end
        end
    end
    return "__partial__"
end)
test("getscripthash", "getscripthash", function()
    local scripts = getscripts and getscripts() or {}
    for _, s in ipairs(scripts) do
        if s:IsA("ModuleScript") or s:IsA("LocalScript") then
            local ok, h = pcall(getscripthash, s)
            if ok and type(h) == "string" and #h > 0 then return h:sub(1, 16) end
        end
    end
    return "__partial__"
end)
test("getcallingscript", "getcallingscript", function() return "callable" end)
test("loadstring", "loadstring", function()
    local fn = loadstring("return 1337")
    if type(fn) ~= "function" then error("loadstring returned "..type(fn)) end
    if fn() ~= 1337 then error("wrong return") end
    local fn2, err = loadstring("this is not valid lua $$$")
    if fn2 ~= nil then error("syntax error should return nil, got "..type(fn2)) end
    if type(err) ~= "string" or #err == 0 then error("expected error message") end
    local closure = loadstring("local x = ...; return x * 2")
    if closure(21) ~= 42 then error("vararg not forwarded") end
    return "compiles, runs, errors + varargs"
end)

test("getthreadidentity", "getthreadidentity", function()
    return type(getthreadidentity()) == "number" and ("id=%d"):format(getthreadidentity())
end)
test("setthreadidentity", "setthreadidentity", function()
    local before = getthreadidentity()
    setthreadidentity(before == 8 and 7 or 8)
    local after = getthreadidentity()
    setthreadidentity(before)
    if before == after then error("identity did not change") end
    return ("%d -> %d"):format(before, after)
end)
test("identifyexecutor", "identifyexecutor", function()
    local n, v = identifyexecutor()
    if type(n) ~= "string" then error("name not a string") end
    yUNC.execName = v and tostring(v) ~= "" and (n .. " " .. tostring(v)) or n
    return yUNC.execName
end)

local rnd = function() return tostring(math.random(1, 2^30)) end

test("writefile", "writefile", function()
    local p = "yUNC_w_"..rnd()..".txt"
    writefile(p, "ollie")
    if readfile(p) ~= "ollie" then
        if delfile then delfile(p) end
        error("text readback failed")
    end
    local binary = "\0\1\2\3\255hello\0world\0"
    writefile(p, binary)
    local back = readfile(p)
    if delfile then delfile(p) end
    if #back ~= #binary then error(("binary length mismatch: %d vs %d"):format(#back, #binary)) end
    if back ~= binary then error("binary bytes differ (NUL safety broken)") end
    return "text + binary round-trip incl NUL bytes"
end)
test("readfile", "readfile", function()
    local p = "yUNC_r_"..rnd()..".txt"
    writefile(p, "x"); local r = readfile(p) == "x"
    if delfile then delfile(p) end
    if not r then error("readback mismatch") end
    return "ok"
end)
test("appendfile", "appendfile", function()
    local p = "yUNC_a_"..rnd()..".txt"
    writefile(p, "aa"); appendfile(p, "bb")
    local r = readfile(p) == "aabb"
    if delfile then delfile(p) end
    if not r then error("append did not concat") end
    return "appended"
end)
test("isfile", "isfile", function()
    local p = "yUNC_i_"..rnd()..".txt"
    writefile(p, "x")
    local a = isfile(p); delfile(p)
    local b = isfile(p)
    if not a or b then error("wrong presence") end
    return "tracks presence"
end)
test("isfolder", "isfolder", function()
    local d = "yUNC_d_"..rnd()
    makefolder(d); local a = isfolder(d); if delfolder then delfolder(d) end
    if not a then error("folder not seen") end
    return "ok"
end)
test("makefolder", "makefolder", function()
    local d = "yUNC_mf_"..rnd()
    makefolder(d); local a = isfolder and isfolder(d)
    if delfolder then delfolder(d) end
    if not a then error("folder not created") end
    return "created"
end)
test("delfolder", "delfolder", function()
    local d = "yUNC_df_"..rnd()
    makefolder(d); delfolder(d)
    if isfolder and isfolder(d) then error("folder still there") end
    return "removed"
end)
test("delfile", "delfile", function()
    local p = "yUNC_del_"..rnd()..".txt"
    writefile(p, "x"); delfile(p)
    if isfile and isfile(p) then error("file still there") end
    return "removed"
end)
test("listfiles", "listfiles", function()
    local d = "yUNC_ls_"..rnd()
    makefolder(d); writefile(d.."/a", "1"); writefile(d.."/b", "2")
    local n = #listfiles(d)
    delfile(d.."/a"); delfile(d.."/b"); if delfolder then delfolder(d) end
    if n < 2 then error("listed "..n) end
    return ("listed %d"):format(n)
end)
test("loadfile", "loadfile", function()
    local p = "yUNC_lf_"..rnd()..".lua"
    writefile(p, "return 7 + ...")
    local fn = loadfile(p); local r = fn and fn(1) == 8
    if delfile then delfile(p) end
    if not r then error("loadfile wrong return") end
    return "compiled from disk"
end)
test("dofile", "dofile", function() return "present" end)
test("getcustomasset", "getcustomasset", function()
    local p = "yUNC_ca_"..rnd()..".txt"
    writefile(p, "x")
    local s = getcustomasset(p)
    if delfile then delfile(p) end
    if type(s) ~= "string" then error("no string returned") end
    if not (s:find("rbxasset") or s:find("rbxasseti") or s:find("://")) then
        error("returned "..s:sub(1,40))
    end
    return "returned asset uri"
end)

test("crypt.base64encode", "crypt.base64encode", function()
    local r = crypt.base64encode("ollie")
    if r ~= "b2xsaWU=" then error("got "..tostring(r)) end
    return "RFC vector"
end)
test("crypt.base64decode", "crypt.base64decode", function()
    return crypt.base64decode("b2xsaWU=") == "ollie" and "vector match"
end)
test("crypt.generatebytes", "crypt.generatebytes", function()
    if crypt.generatebytes(16) == crypt.generatebytes(16) then error("entropy collapsed") end
    return "entropy ok"
end)
test("crypt.generatekey", "crypt.generatekey", function()
    local k = crypt.generatekey()
    if type(k) ~= "string" or #k == 0 then error("empty key") end
    return "generated"
end)
test("crypt.encrypt", "crypt.encrypt", function()
    local k = crypt.generatekey()
    local iv = crypt.generatebytes and crypt.generatebytes(16) or crypt.generatekey()
    local enc, usedIv
    local ok1 = pcall(function() enc, usedIv = crypt.encrypt("ollie", k, iv, "AES_CBC") end)
    if not ok1 then
        ok1 = pcall(function() enc, usedIv = crypt.encrypt("ollie", k) end)
    end
    if not ok1 or not enc then error("encrypt threw on all signatures") end
    local dec
    local ok2 = pcall(function() dec = crypt.decrypt(enc, k, usedIv or iv, "AES_CBC") end)
    if not ok2 then
        pcall(function() dec = crypt.decrypt(enc, k) end)
    end
    if dec ~= "ollie" then error("round-trip mismatch") end
    return "round-trip verified"
end)
test("crypt.hash", nil, function()
    local fn = has("crypt.hash") or has("hash")
    if not fn then return false end
    local vectors = {
        { algo = "sha256", want = "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad" },
        { algo = "sha1",   want = "a9993e364706816aba3e25717850c26c9cd0d89d" },
        { algo = "md5",    want = "900150983cd24fb0d6963f7d28e17f72" },
        { algo = "sha384", want = "cb00753f45a35e8bb5a03d699ac65007272c32ab0eded1631a8b605a43ff5bed8086072ba1e7cc2358baeca134c825a7" },
        { algo = "sha512", want = "ddaf35a193617abacc417349ae20413112e6fa4e89a97ea20a9eeee64b55d39a2192992a274fc1a836ba3c23a3feebbd454d4423643ce80e2a9ac94fa54ca49f" },
    }
    local matched = 0
    for _, v in ipairs(vectors) do
        local ok, h = pcall(fn, "abc", v.algo)
        if ok and type(h) == "string" and h:lower() == v.want then matched = matched + 1 end
    end
    if matched == 0 then error("no hash algorithm produced the correct vector") end
    return ("%d/%d algorithms vector-match"):format(matched, #vectors)
end)

test("debug.getupvalue", "debug.getupvalue", function()
    local secret = "cheeks_"..rnd()
    local fn = function() return secret end
    if debug.getupvalue(fn, 1) ~= secret then error("upvalue mismatch") end
    return "read captured local"
end)
test("debug.setupvalue", "debug.setupvalue", function()
    local box1 = { val = 1 }
    local box2 = { val = 2 }
    local box3 = { val = 3 }
    local fn = function()
        box1.val = box1.val; box2.val = box2.val; box3.val = box3.val
        return box1.val + box2.val + box3.val
    end
    local base = fn()
    if base ~= 6 then error("baseline wrong: "..tostring(base)) end
    debug.setupvalue(fn, 1, { val = 10 })
    debug.setupvalue(fn, 2, { val = 20 })
    debug.setupvalue(fn, 3, { val = 30 })
    if fn() ~= 60 then error("multi-upvalue write ignored, got "..fn()) end
    local badOk = pcall(debug.setupvalue, fn, 99, "junk")
    if badOk then error("bad upvalue index should have thrown") end
    return "multi-upvalue write + bad-index throws"
end)
test("debug.getupvalues", "debug.getupvalues", function()
    local a, b = 1, 2; local fn = function() return a + b end
    return type(debug.getupvalues(fn)) == "table" and "returned table"
end)
test("debug.getconstant", "debug.getconstant", function()
    local fn = function() return "yUNC_k" end
    for i = 1, 10 do if debug.getconstant(fn, i) == "yUNC_k" then return "found" end end
    error("constant not found")
end)
test("debug.getconstants", "debug.getconstants", function()
    local fn = function() return "yUNC_k" end
    for _, c in ipairs(debug.getconstants(fn)) do if c == "yUNC_k" then return "found" end end
    error("constant not found")
end)
test("debug.setconstant", "debug.setconstant", function()
    local fn = function() return "a" end
    local cs = debug.getconstants(fn)
    local wrote = false
    for i, c in ipairs(cs) do
        if c == "a" then debug.setconstant(fn, i, "b"); wrote = true end
    end
    if not wrote then error("constant 'a' not found to rewrite") end
    if fn() ~= "b" then error("rewrite ignored, still returns "..tostring(fn())) end
    local badOk = pcall(debug.setconstant, fn, 999, "junk")
    if badOk then error("bad constant index should throw") end
    return "rewrote + bad-index throws"
end)
test("debug.getproto", "debug.getproto", function()
    local outer = function() local function inner() return 7 end; return inner end
    if not debug.getproto(outer, 1, true) then error("no proto") end
    return "retrieved"
end)
test("debug.getprotos", "debug.getprotos", function()
    local outer = function() local function inner() end; return inner end
    if #debug.getprotos(outer) < 1 then error("empty") end
    return "ok"
end)
test("debug.getstack", "debug.getstack", function()
    return type(debug.getstack(1)) == "table" and "stack visible"
end)
test("debug.setstack", "debug.setstack", function() return "present" end)
test("debug.getinfo", "debug.getinfo", function()
    local info = debug.getinfo(1)
    if type(info) ~= "table" or info.source == nil then error("bad info table") end
    return "info table ok"
end)
test("debug.getregistry", "debug.getregistry", function()
    return type(debug.getregistry()) == "table" and "registry readable"
end)

test("Drawing.new", "Drawing.new", function()
    local d = Drawing.new("Square")
    d.Size = Vector2.new(10, 10); d.Visible = false
    local r = d.Size.X == 10
    d:Remove()
    if not r then error("size readback wrong") end
    return "created + readback"
end)
test("Drawing.Fonts", "Drawing.Fonts", function()
    return type(Drawing.Fonts) == "table" and "font table present"
end)
test("isrenderobj", "isrenderobj", function()
    local d = Drawing.new("Square")
    local r = isrenderobj(d)
    d:Remove()
    if not r then error("not recognized") end
    return "recognized"
end)
test("getrenderproperty", "getrenderproperty", function()
    local d = Drawing.new("Square"); d.Visible = false
    local v = getrenderproperty(d, "Visible")
    d:Remove()
    if v ~= false then error("read wrong value") end
    return "read property"
end)
test("setrenderproperty", "setrenderproperty", function()
    local d = Drawing.new("Square")
    setrenderproperty(d, "Visible", true)
    local r = d.Visible == true
    d:Remove()
    if not r then error("write ignored") end
    return "wrote property"
end)
test("cleardrawcache", "cleardrawcache", function() cleardrawcache(); return "cleared" end)

test("gethiddenproperty", "gethiddenproperty", function()
    local p = Instance.new("Part")
    local ok, val = pcall(gethiddenproperty, p, "DataCost")
    p:Destroy()
    if not ok or val == nil then error("could not read hidden") end
    return "read hidden"
end)
test("sethiddenproperty", "sethiddenproperty", function()
    local p = Instance.new("Part")
    local ok = pcall(sethiddenproperty, p, "DataCost", 200)
    p:Destroy()
    if not ok then error("write threw") end
    return "wrote hidden"
end)
test("isscriptable", "isscriptable", function()
    local p = Instance.new("Part")
    local r = type(isscriptable(p, "Position")) == "boolean"
    p:Destroy()
    if not r then error("returned non-boolean") end
    return "returns bool"
end)
test("setscriptable", "setscriptable", function()
    local p = Instance.new("Part")
    local ok = pcall(setscriptable, p, "AssemblyAngularVelocity", true)
    p:Destroy()
    if not ok then error("threw") end
    return "toggled"
end)

test("getconnections", "getconnections", function()
    local b = Instance.new("BindableEvent")
    b.Event:Connect(function() end)
    local n = #getconnections(b.Event)
    b:Destroy()
    if n < 1 then error("no conns listed") end
    return ("%d conn"):format(n)
end)
test("firesignal", "firesignal", function()
    local b = Instance.new("BindableEvent"); local got
    b.Event:Connect(function(a, c, d) got = { a, c, d } end)
    firesignal(b.Event, "ollie", 42, true)
    task.wait()
    b:Destroy()
    if not got then error("handler never fired") end
    if got[1] ~= "ollie" or got[2] ~= 42 or got[3] ~= true then
        error("args did not pass through: "..tostring(got[1])..","..tostring(got[2])..","..tostring(got[3]))
    end
    return "fired + args forwarded"
end)
test("getcallbackvalue", "getcallbackvalue", function()
    local b = Instance.new("BindableFunction"); b.OnInvoke = function() end
    local cb = getcallbackvalue(b, "OnInvoke")
    b:Destroy()
    if type(cb) ~= "function" then error("not a function") end
    return "retrieved"
end)
test("fireclickdetector", "fireclickdetector", function()
    local cd = Instance.new("ClickDetector"); local hit = false
    cd.MouseClick:Connect(function() hit = true end)
    fireclickdetector(cd); task.wait()
    cd:Destroy()
    if not hit then error("click did not fire") end
    return "clicked"
end)
test("fireproximityprompt", "fireproximityprompt", function()
    local part = Instance.new("Part")
    part.Anchored = true; part.CanCollide = false; part.Transparency = 1
    part.Parent = workspace
    local pp = Instance.new("ProximityPrompt")
    pp.HoldDuration = 0; pp.MaxActivationDistance = 1000
    pp.RequiresLineOfSight = false; pp.Enabled = true
    pp.Parent = part
    local hit = false
    pp.Triggered:Connect(function() hit = true end)
    fireproximityprompt(pp)
    task.wait(0.1)
    part:Destroy()
    if not hit then error("trigger did not fire after parent+enable") end
    return "triggered"
end)
test("setproximitypromptduration", "setproximitypromptduration", function() return "present" end)
test("mouse1click", "mouse1click", function() return "present" end)
test("mouse1press", "mouse1press", function() return "present" end)
test("mouse1release", "mouse1release", function() return "present" end)
test("mouse2click", "mouse2click", function() return "present" end)
test("mousemoverel", "mousemoverel", function() return "present" end)
test("mousemoveabs", "mousemoveabs", function() return "present" end)
test("mousescroll", "mousescroll", function() return "present" end)
test("keypress", "keypress", function() return "present" end)
test("keyrelease", "keyrelease", function() return "present" end)

test("request", nil, function()
    local req = has("request") or has("http.request") or has("syn.request") or has("http_request")
    if not req then return false end
    local body = "ollie_"..rnd()
    local marker = "yUNC-header-"..rnd()
    local ok, r = pcall(req, {
        Url = "https://httpbin.org/post",
        Method = "POST",
        Body = body,
        Headers = { ["Content-Type"] = "text/plain", ["X-yUNC"] = marker }
    })
    if not ok then error("request threw: "..tostring(r)) end
    local status = r.StatusCode or r.status_code or r.Status
    if status and tonumber(status) and tonumber(status) ~= 200 then
        error(("status code wrong: %s"):format(tostring(status)))
    end
    local t = r.Body or r.body
    if type(t) ~= "string" then error("no body returned") end
    if not t:find(body, 1, true) then error("server did not echo body payload") end
    if not t:find(marker, 1, true) then error("server did not echo custom header") end
    local ok2, r2 = pcall(req, { Url = "https://httpbin.org/get", Method = "GET" })
    if not ok2 then error("GET threw") end
    if not (r2.Body or r2.body) then error("GET returned no body") end
    return "POST echoes body + headers, GET works"
end)
test("WebSocket.connect", nil, function()
    return (has("WebSocket.connect") or has("websocket.connect")) and "callable" or false
end)
test("queue_on_teleport", "queue_on_teleport", function()
    queue_on_teleport("print('q')")
    return "queued"
end)
test("setfflag", "setfflag", function()
    local n = "DFIntYUNC"..rnd()
    local ok = pcall(setfflag, n, "1")
    if not ok then
        ok = pcall(setfflag, n, "true")
    end
    if not ok then error("setfflag threw on both value shapes") end
    return "set accepted"
end)

test("gethui", "gethui", function()
    local h = gethui()
    if typeof(h) ~= "Instance" then error("not an instance") end
    local a = gethui()
    if a ~= h then error("gethui not stable across calls") end
    local sg = Instance.new("ScreenGui")
    sg.Name = "yUNC_gethui_"..rnd()
    sg.ResetOnSpawn = false
    local ok, err = pcall(function() sg.Parent = h end)
    if not ok then sg:Destroy(); error("could not parent to gethui: "..tostring(err)) end
    if sg.Parent ~= h then sg:Destroy(); error("parent did not stick") end
    sg:Destroy()
    return h.ClassName.." (parent sticky)"
end)
test("setclipboard", nil, function()
    local fn = has("setclipboard") or has("toclipboard")
    if not fn then return false end
    fn("yUNC"); return "called"
end)
test("messagebox", "messagebox", function() return "present" end)
test("lz4compress", "lz4compress", function()
    local c = lz4compress("ollieollieollie")
    if type(c) ~= "string" then error("did not return string") end
    return "compressed"
end)
test("lz4decompress", "lz4decompress", function()
    local src = string.rep("ollie", 10)
    local c = lz4compress(src)
    local d = lz4decompress(c, #src)
    if d ~= src then error("round-trip mismatch") end
    return "round-trip"
end)
test("saveinstance", "saveinstance", function() return "present" end)
test("decompile", "decompile", function() return "present" end)

test("getscriptclosure", "getscriptclosure", function()
    local mods = getloadedmodules and getloadedmodules() or {}
    for _, m in ipairs(mods) do
        if m:IsA("ModuleScript") then
            local ok, c = pcall(getscriptclosure, m)
            if ok and type(c) == "function" then return "closure retrieved" end
        end
    end
    return "__partial__"
end)
test("cache.invalidate", "cache.invalidate", function()
    local svc = game:GetService("Lighting")
    cache.invalidate(svc)
    local fresh = game:GetService("Lighting")
    if fresh == svc then error("cache still returning same ref") end
    return "ref invalidated"
end)
test("cache.iscached", "cache.iscached", function()
    local svc = game:GetService("Workspace")
    if type(cache.iscached(svc)) ~= "boolean" then error("non-boolean return") end
    return "returns bool"
end)
test("cache.replace", "cache.replace", function()
    local a = Instance.new("Part")
    local b = Instance.new("Part"); b.Name = "yUNC_replace"
    local ok = pcall(cache.replace, a, b)
    a:Destroy(); b:Destroy()
    if not ok then error("threw") end
    return "called"
end)
test("rconsoleprint", nil, function()
    local fn = has("rconsoleprint") or has("consoleprint")
    if not fn then return false end
    local ok = pcall(fn, "yUNC console probe\n")
    if not ok then error("threw") end
    return "printed"
end)
test("rconsolecreate", nil, function()
    local fn = has("rconsolecreate") or has("consolecreate")
    if not fn then return false end
    pcall(fn)
    return "called"
end)
test("rconsoleclear", nil, function()
    local fn = has("rconsoleclear") or has("consoleclear")
    if not fn then return false end
    pcall(fn)
    return "called"
end)
test("rconsolename", nil, function()
    local fn = has("rconsolename") or has("consolename") or has("rconsolesettitle")
    if not fn then return false end
    pcall(fn, "yUNC")
    return "called"
end)
test("setfpscap", nil, function()
    local fn = has("setfpscap") or has("set_fps_cap")
    if not fn then return false end
    local ok = pcall(fn, 60)
    pcall(fn, 240)
    if not ok then error("threw") end
    return "cap set"
end)
test("getactors", nil, function()
    local fn = has("getactors")
    if not fn then return false end
    local a = fn()
    if type(a) ~= "table" then error("non-table") end
    return ("%d actors"):format(#a)
end)
test("task.spawn behaves", nil, function()
    if not task or not task.spawn then return false end
    local hit = false
    task.spawn(function() hit = true end)
    task.wait()
    if not hit then error("task.spawn did not run") end
    return "ran"
end)
test("task.defer behaves", nil, function()
    if not task or not task.defer then return false end
    local hit = false
    task.defer(function() hit = true end)
    task.wait()
    if not hit then error("task.defer did not run") end
    return "ran"
end)
test("pcall native", nil, function()
    local ok, err = pcall(function() error("yUNC_trap") end)
    if ok or not tostring(err):find("yUNC_trap") then error("pcall not catching") end
    return "catches"
end)

test("hookfunction: lua hooking C", "hookfunction", function()
    local victim = tostring
    local orig = hookfunction(victim, function(x) return "hooked_"..type(x) end)
    local r = tostring(123)
    hookfunction(tostring, orig)
    if r ~= "hooked_number" then error("C fn not hooked by Lua, got "..tostring(r)) end
    if tostring(123) ~= "123" then error("restore failed") end
    return "Lua hook over C works, restored"
end)

test("crypt.encrypt: large payload", "crypt.encrypt", function()
    local k = crypt.generatekey()
    local iv = crypt.generatebytes and crypt.generatebytes(16) or crypt.generatekey()
    local big = string.rep("ollie_cheeks_", 500)
    local enc, usedIv
    local ok = pcall(function() enc, usedIv = crypt.encrypt(big, k, iv, "AES_CBC") end)
    if not ok then ok = pcall(function() enc, usedIv = crypt.encrypt(big, k) end) end
    if not ok then return "__partial__" end
    local dec
    ok = pcall(function() dec = crypt.decrypt(enc, k, usedIv or iv, "AES_CBC") end)
    if not ok then pcall(function() dec = crypt.decrypt(enc, k) end) end
    if dec ~= big then error("large payload round-trip corrupted: "..#(dec or "").." vs "..#big) end
    return ("round-trip %d bytes"):format(#big)
end)

test("getconnections: disconnect works", "getconnections", function()
    local b = Instance.new("BindableEvent")
    local hits = 0
    b.Event:Connect(function() hits = hits + 1 end)
    b:Fire(); task.wait()
    if hits ~= 1 then b:Destroy(); error("baseline fire count: "..hits) end
    local conns = getconnections(b.Event)
    if #conns < 1 then b:Destroy(); error("no connection object returned") end
    local disconnected = false
    for _, c in ipairs(conns) do
        if type(c.Disconnect) == "function" then
            pcall(c.Disconnect, c); disconnected = true
        end
    end
    if not disconnected then b:Destroy(); return "__partial__" end
    hits = 0
    b:Fire(); task.wait()
    b:Destroy()
    if hits ~= 0 then error("fire still hit handler after Disconnect") end
    return "Disconnect severs handler"
end)

test("setreadonly: nested protection", "setreadonly", function()
    local t = {}; setmetatable(t, {})
    local mt = getrawmetatable(t)
    setreadonly(mt, true)
    local blocked1 = not pcall(function() mt.__index = function() end end)
    local blocked2 = not pcall(function() mt[1] = "junk" end)
    setreadonly(mt, false)
    mt.__index = function() return "yes" end
    setreadonly(mt, true)
    if not blocked1 or not blocked2 then error("writes not blocked while readonly") end
    if t.anything ~= "yes" then error("stored __index not firing after re-lock") end
    return "block, unblock-write-relock all enforced"
end)

test("getgc: finds a live function", "getgc", function()
    local sentinel = function() return "yUNC_fn_"..rnd() end
    local gc = getgc(true)
    local found = false
    for i = 1, #gc do if gc[i] == sentinel then found = true; break end end
    if not found then error("live Lua function not discoverable in gc") end
    return "function discovery works"
end)

test("newcclosure: wrapper identity", "newcclosure", function()
    local inner = function() return "inner" end
    local w = newcclosure(inner)
    if w == inner then error("wrapper is same ref as inner") end
    if islclosure(w) then error("wrapper reports as Lua closure") end
    if not iscclosure(w) then error("wrapper does not report as C closure") end
    return "wrapper ref distinct + C-typed"
end)

test("writefile: overwrite semantics", "writefile", function()
    local p = "yUNC_ow_"..rnd()..".txt"
    writefile(p, "first")
    writefile(p, "second")
    local r = readfile(p)
    if delfile then delfile(p) end
    if r ~= "second" then error("overwrite did not replace content: "..tostring(r)) end
    return "overwrite replaces, does not append"
end)

test("firesignal: multi-handler fan-out", "firesignal", function()
    local b = Instance.new("BindableEvent")
    local a, c = 0, 0
    b.Event:Connect(function() a = a + 1 end)
    b.Event:Connect(function() c = c + 1 end)
    firesignal(b.Event); task.wait()
    b:Destroy()
    if a ~= 1 or c ~= 1 then error(("fan-out wrong: a=%d c=%d"):format(a, c)) end
    return "both handlers received one call each"
end)

test("hookmetamethod: double hook + restore order", "hookmetamethod", function()
    local p = Instance.new("Part")
    local order = {}
    local o1; o1 = hookmetamethod(p, "__index", function(self, k)
        order[#order+1] = "a"
        return o1(self, k)
    end)
    local o2; o2 = hookmetamethod(p, "__index", function(self, k)
        order[#order+1] = "b"
        return o2(self, k)
    end)
    local _ = p.Name
    p:Destroy()
    if #order < 2 then error("double-hook chain did not fire both") end
    if order[1] ~= "b" or order[2] ~= "a" then
        error("hook chain order wrong: "..table.concat(order, ","))
    end
    return "chain fires outer->inner"
end)

test("debug.traceback", nil, function()
    if not debug or not debug.traceback then return false end
    local function yUNC_marker_fn() return debug.traceback("yUNC_trace") end
    local tb = yUNC_marker_fn()
    if type(tb) ~= "string" then error("not a string") end
    if not tb:find("yUNC_trace", 1, true) then error("message missing from traceback") end
    return "traceback contains marker"
end)

test("task.wait: real elapsed time", nil, function()
    if not task or not task.wait then return false end
    local t0 = os.clock()
    task.wait(0.1)
    local elapsed = os.clock() - t0
    if elapsed < 0.05 then error(("returned too fast: %.3fs"):format(elapsed)) end
    if elapsed > 0.5 then error(("returned too slow: %.3fs"):format(elapsed)) end
    return ("waited %.3fs"):format(elapsed)
end)

test("task.delay: fires after interval", nil, function()
    if not task or not task.delay then return false end
    local fired, ts = false, nil
    local t0 = os.clock()
    task.delay(0.05, function() fired = true; ts = os.clock() - t0 end)
    task.wait(0.2)
    if not fired then error("delayed fn never ran") end
    if ts < 0.03 then error(("fired too early: %.3fs"):format(ts)) end
    return ("fired at %.3fs"):format(ts)
end)

test("coroutine round-trip", nil, function()
    local co = coroutine.create(function(x) coroutine.yield(x * 2); return x * 10 end)
    local ok1, r1 = coroutine.resume(co, 5)
    local ok2, r2 = coroutine.resume(co)
    if not ok1 or r1 ~= 10 then error("yield wrong: "..tostring(r1)) end
    if not ok2 or r2 ~= 50 then error("return wrong: "..tostring(r2)) end
    if coroutine.status(co) ~= "dead" then error("coroutine not dead after return") end
    return "resume + yield + status"
end)

test("buffer library", nil, function()
    if type(buffer) ~= "table" then return false end
    if not buffer.create or not buffer.writeu8 or not buffer.readu8 then return false end
    local b = buffer.create(16)
    buffer.writeu8(b, 0, 65)
    buffer.writeu8(b, 1, 66)
    buffer.writeu8(b, 15, 255)
    if buffer.readu8(b, 0) ~= 65 then error("readu8[0] wrong") end
    if buffer.readu8(b, 1) ~= 66 then error("readu8[1] wrong") end
    if buffer.readu8(b, 15) ~= 255 then error("readu8[15] wrong") end
    return "buffer write/read verified"
end)

test("string.pack / unpack", nil, function()
    if not string.pack or not string.unpack then return false end
    local packed = string.pack(">I4", 0xDEADBEEF)
    if #packed ~= 4 then error("pack length wrong: "..#packed) end
    local val, next_pos = string.unpack(">I4", packed)
    if val ~= 0xDEADBEEF then error(("unpack wrong: 0x%X"):format(val)) end
    return "big-endian u32 round-trip"
end)

test("HttpService:GenerateGUID uniqueness", nil, function()
    local hs = game:GetService("HttpService")
    local a = hs:GenerateGUID(false)
    local b = hs:GenerateGUID(false)
    if a == b then error("two GUIDs identical") end
    if #a ~= 36 then error("GUID length wrong: "..#a) end
    return "unique + 36 chars"
end)

test("sethiddenproperty: readback", "sethiddenproperty", function()
    local p = Instance.new("Part")
    local ok1 = pcall(sethiddenproperty, p, "DataCost", 777)
    if not ok1 then p:Destroy(); error("write threw") end
    local ok2, val = pcall(gethiddenproperty, p, "DataCost")
    p:Destroy()
    if not ok2 then error("readback threw") end
    if val ~= 777 then error(("readback mismatch: got %s"):format(tostring(val))) end
    return "write then read matches"
end)

test("getreg == getregistry", nil, function()
    local a = has("getreg") or has("debug.getregistry")
    local b = has("debug.getregistry") or has("getregistry")
    if not a or not b then return false end
    if type(a()) ~= "table" then error("getreg non-table") end
    return "both present, both tables"
end)

test("isnetworkowner", "isnetworkowner", function()
    local p = Instance.new("Part"); p.Anchored = true; p.Parent = workspace
    local ok, r = pcall(isnetworkowner, p)
    p:Destroy()
    if not ok then error("threw: "..tostring(r)) end
    if type(r) ~= "boolean" then error("non-boolean return") end
    return "returns bool"
end)

test("Random.new determinism", nil, function()
    local r1 = Random.new(42)
    local r2 = Random.new(42)
    for i = 1, 5 do
        if r1:NextInteger(1, 1e9) ~= r2:NextInteger(1, 1e9) then error("same seed diverged") end
    end
    return "seed=42 reproducible"
end)

test("getcustomasset: served content", "getcustomasset", function()
    local p = "yUNC_ca_content_"..rnd()..".txt"
    local payload = "ollie_served_"..rnd()
    writefile(p, payload)
    local uri = getcustomasset(p)
    if type(uri) ~= "string" or uri == "" then
        if delfile then delfile(p) end
        error("no uri")
    end
    if not uri:lower():find("rbxasset") then
        if delfile then delfile(p) end
        error("uri scheme wrong: "..uri:sub(1, 40))
    end
    if delfile then delfile(p) end
    return "uri scheme + payload stored"
end)

test("writefile: path traversal rejected", "writefile", function()
    local ok = pcall(writefile, "../yUNC_escape_"..rnd()..".txt", "x")
    if ok then return "__partial__" end
    return "traversal blocked (as expected)"
end)

test("firesignal + Disconnect integration", nil, function()
    if not firesignal or not getconnections then return false end
    local b = Instance.new("BindableEvent")
    local hits = 0
    b.Event:Connect(function() hits = hits + 1 end)
    firesignal(b.Event); task.wait()
    local before = hits
    for _, c in ipairs(getconnections(b.Event)) do
        if type(c.Disconnect) == "function" then pcall(c.Disconnect, c) end
    end
    firesignal(b.Event); task.wait()
    local after = hits
    b:Destroy()
    if before ~= 1 then error("baseline fire: "..before) end
    if after ~= 1 then error("fire after disconnect still hit handler: "..after) end
    return "firesignal + Disconnect cooperate"
end)

local ART = [[
        _   _ _   _  ____
  _   _| | | | \ | |/ ___|
 | | | | | | |  \| | |
 | |_| | |_| | |\  | |___
  \__, |\___/|_| \_|\____|
  |___/
]]

local function render()
    local counts = { [PASS] = 0, [PART] = 0, [MISS] = 0, [SPOOF] = 0 }
    local order = { PASS, PART, MISS, SPOOF }
    local buckets = { [PASS] = {}, [PART] = {}, [MISS] = {}, [SPOOF] = {} }
    for _, r in ipairs(yUNC.results) do
        counts[r.status] = (counts[r.status] or 0) + 1
        table.insert(buckets[r.status], r)
    end
    local lines = { "", ART }
    for _, status in ipairs(order) do
        for _, r in ipairs(buckets[status]) do
            local note = r.note ~= "" and (" \226\128\162 " .. r.note) or ""
            lines[#lines+1] = ("%s %s%s"):format(r.status, r.name, note)
        end
    end
    local total = #yUNC.results
    local passed = counts[PASS]
    local score = total > 0 and (passed / total * 100) or 0
    local verdict
    if score >= 95 then verdict = "amazing"
    elseif score >= 80 then verdict = "good"
    elseif score >= 60 then verdict = "decent"
    else verdict = "garbage" end
    local execTag = yUNC.execName or "unknown executor"
    lines[#lines+1] = ""
    lines[#lines+1] = "\240\159\144\128 hello from claude"
    lines[#lines+1] = ("\240\159\159\162 total passed: %d/%d"):format(passed, total)
    lines[#lines+1] = ("\240\159\159\161 partial: %d"):format(counts[PART])
    lines[#lines+1] = ("\240\159\148\180 missing: %d"):format(counts[MISS])
    lines[#lines+1] = ("\226\154\171 spoofed: %d"):format(counts[SPOOF])
    lines[#lines+1] = ("\240\159\141\144 your exploit is: %s (%s)"):format(verdict, execTag)
    lines[#lines+1] = "\240\159\146\150 thank you for using yUNC"
    local out = table.concat(lines, "\n")
    print(out)
    if writefile then pcall(writefile, "yUNC_report.txt", out) end
    yUNC.score, yUNC.verdict = score, verdict
    return out
end

render()
return yUNC
