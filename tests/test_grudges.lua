local ns, T = ...
local G = ns.Grudges

T.test("create only during active outing and update repeat kill", function()
  local s = G.new()
  T.eq(G.create(s, { guid = "E1", name = "Foe", classFile = "MAGE" }, "Bob-Home", 100, false), nil)
  T.eq(next(s.open), nil)
  local r = G.create(s, { guid = "E1", name = "Foe", classFile = "MAGE" }, "Bob-Home", 100, true)
  T.eq(r.createdAt, 100); T.eq(r.count, 1)
  G.create(s, { guid = "E1", name = "Foe" }, "Amy-Home", 110, true)
  T.eq(s.open.E1.createdAt, 100); T.eq(s.open.E1.at, 110)
  T.eq(s.open.E1.count, 2); T.eq(s.open.E1.victim, "Amy-Home")
end)
T.test("avenge clears outside outing and fresh same-second grudge survives", function()
  local s = G.new()
  G.create(s, { guid = "E1", name = "Foe" }, "Bob-Home", 100, true)
  local a = G.avenge(s, "E1", "Hero-Home", 100)
  T.eq(a.kind, "A"); T.eq(s.open.E1, nil); T.eq(#s.history, 1)
  T.eq(G.avenge(s, "E1", "Hero-Home", 101), nil)
  G.create(s, { guid = "E1", name = "Foe" }, "Bob-Home", 100, true)
  T.eq(s.open.E1.createdAt, 101); T.eq(s.open.E1.count, 1)
end)

local function packet(kind, seq, sender, changes)
  local msg = { kind = kind, guid = "E1", createdAt = 100, at = 105, count = 2,
    victim = "Bob-Home", enemyName = "Foe", classFile = "MAGE", avengedAt = 110,
    avenger = "Amy-Home", seq = seq or 1 }
  for k, v in pairs(changes or {}) do msg[k] = v end
  return G.decode(G.encode(msg, sender or "Bob-Home"), sender or "Bob-Home")
end
local auth = { guild = true }
T.test("signed merge rejects sender forgery non guild inactive and replay", function()
  local s, msg = G.new(), packet("G")
  T.eq(G.receive(s, msg, "Bob-Home", auth, false), nil)
  T.eq(G.receive(s, msg, "Eve-Home", auth, true), nil)
  T.eq(G.receive(s, msg, "Bob-Home", { guild = false }, true), nil)
  T.eq(next(s.open), nil)
  T.eq(G.receive(s, msg, "Bob-Home", auth, true), "created")
  T.eq(s.open.E1.enemyName, "Foe")
  T.eq(G.receive(s, msg, "Bob-Home", auth, true), nil)
  T.eq(G.receive(s, packet("G", 2, nil, { count = 3, at = 108 }), "Bob-Home", auth, true), "updated")
  T.eq(s.open.E1.count, 3)
  G.receive(s, packet("G", 3, nil, { count = 1, at = 101 }), "Bob-Home", auth, true)
  T.eq(s.open.E1.count, 3)
end)
T.test("avenged tombstone wins in either arrival order but preserves new lineage", function()
  for _, reverse in ipairs({ false, true }) do
    local s = G.new()
    if not reverse then G.receive(s, packet("G"), "Bob-Home", auth, true) end
    T.eq(G.receive(s, packet("A", 2), "Bob-Home", auth, true), "avenged")
    G.receive(s, packet("G", 3), "Bob-Home", auth, true)
    T.eq(s.open.E1, nil); T.eq(#s.history, 1)
    T.eq(s.history[1].enemyName, "Foe")
    G.receive(s, packet("G", 4, nil, { createdAt = 120, at = 120, count = 1 }), "Bob-Home", auth, true)
    G.receive(s, packet("A", 5), "Bob-Home", auth, true)
    T.eq(s.open.E1.createdAt, 120); T.eq(#s.history, 1)
  end
end)
T.test("caps drop oldest open and keep 20 history 200 tombstones", function()
  local s = G.new()
  for i = 1, 51 do G.create(s, { guid = "E" .. i }, "Bob-Home", i, true) end
  local n = 0; for _ in pairs(s.open) do n = n + 1 end
  T.eq(n, 50); T.eq(s.open.E1, nil); T.ok(s.open.E51)
  for i = 52, 252 do
    G.create(s, { guid = "E" .. i }, "Bob-Home", i, true)
    G.avenge(s, "E" .. i, "Amy-Home", i + 1)
  end
  T.eq(#s.history, 20); T.eq(s.history[1].guid, "E252"); T.eq(s.history[20].guid, "E233")
  n = 0; for _ in pairs(s.tombstones) do n = n + 1 end
  T.eq(n, 200); T.eq(s.tombstones["E52:52"], nil); T.ok(s.tombstones["E53:53"])
end)
T.test("codec drops malformed pipes signatures and wrong sender within 255 bytes", function()
  for _, kind in ipairs({ "G", "A" }) do
    local msg = packet(kind)
    local wire = G.encode(msg, "Bob-Home")
    T.ok(#wire <= 255); T.eq(G.decode(wire, "Bob-Home").kind, kind)
    T.eq(G.decode(wire, "Eve-Home"), nil)
    T.eq(G.decode(wire:sub(1, -2) .. "z", "Bob-Home"), nil)
    T.eq(G.decode(wire:gsub("|1|", "|2|", 1), "Bob-Home"), nil)
    for _, field in ipairs(kind == "G" and { "guid", "victim", "enemyName", "classFile" } or { "guid", "avenger" }) do
      local original = msg[field]; msg[field] = "bad|field"
      T.eq(G.encode(msg, "Bob-Home"), nil, field); msg[field] = original
    end
    T.eq(G.encode(msg, "bad|sender"), nil)
    msg.seq = -1; T.eq(G.encode(msg, "Bob-Home"), nil)
  end
  local msg = packet("G"); msg.enemyName = string.rep("é", 250)
  local wire = G.encode(msg, "Bob-Home")
  T.ok(wire and #wire <= 255); T.ok(G.decode(wire, "Bob-Home"))
  T.ok(not G.decode(wire, "Bob-Home").enemyName:match("[\194-\244]$"), "no split UTF-8 character")
  msg.victim = string.rep("X", 256) .. "-Home"; T.eq(G.encode(msg, "Bob-Home"), nil)
  for _, value in ipairs({ "", "G|1|", string.rep("x", 256), "A|1|E1|nan|2|Amy-Home|1|12345678" }) do
    T.eq(G.decode(value, "Bob-Home"), nil)
  end
end)
T.test("seal protects state sequences history and tombstones and detaches saves", function()
  local s = G.new()
  G.receive(s, packet("G"), "Bob-Home", auth, true)
  G.avenge(s, "E1", "Amy-Home", 110)
  G.create(s, { guid = "E2", name = "Other" }, "Bob-Home", 120, true)
  G.message(s, s.open.E2)
  local saved = G.save(s)
  local restored, reset = G.restore(saved)
  T.ok(not reset); T.eq(restored.open.E2.enemyName, "Other")
  saved.open.E2.enemyName = "edited"; T.eq(restored.open.E2.enemyName, "Other")
  for _, change in ipairs({
    function(v) v.open.E2.count = 999 end,
    function(v) v.history[1].avenger = "Eve-Home" end,
    function(v) v.tombstones = {} end,
    function(v) v.seq = 0 end,
    function(v) v.sequences["Bob-Home"] = 0 end,
    function(v) v.seal = nil end,
  }) do
    local v = G.save(s); change(v)
    local cleared, bad = G.restore(v)
    T.ok(bad); T.eq(next(cleared.open), nil); T.eq(#cleared.history, 0)
  end
  T.ok(not select(2, G.restore(nil)))
end)

T.test("missing identities and invalid local fields cannot corrupt grudge state", function()
  local s = G.new()
  for _, who in ipairs({ { guid = "bad|guid" }, { guid = "E1", name = "bad|name" }, { guid = "E1", classFile = "bad|class" } }) do
    T.eq(G.create(s, who, "Bob-Home", 100, true), nil)
  end
  T.eq(G.create(s, { guid = "E1" }, nil, 100, true), nil)
  T.eq(next(s.open), nil)
  G.create(s, { guid = "E1" }, "Bob-Home", 100, true)
  T.eq(G.avenge(s, "E1", nil, 101), nil)
  T.ok(s.open.E1)
end)
T.test("arithmetic signer and grudge persistence work with no bit library", function()
  local env = setmetatable({ bit = false }, { __index = _G })
  local private = {}
  for _, file in ipairs({ "Outing", "Grudges" }) do
    setfenv(assert(loadfile("TomeOfVengeance/Core/" .. file .. ".lua")), env)("TomeOfVengeance", private)
  end
  local s = private.Grudges.new()
  local rec = private.Grudges.create(s, { guid = "E1", name = "Foe" }, "Bob-Home", 100, true)
  local text = private.Grudges.encode(private.Grudges.message(s, rec), "Bob-Home")
  T.ok(private.Grudges.decode(text, "Bob-Home"))
  local loaded, bad = private.Grudges.restore(private.Grudges.save(s))
  T.ok(not bad); T.eq(loaded.open.E1.enemyName, "Foe")
end)
