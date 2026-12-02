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
  T.eq(G.receive(s, msg, "Bob-Home", auth, false, 150), nil)
  T.eq(G.receive(s, msg, "Eve-Home", auth, true, 150), nil)
  T.eq(G.receive(s, msg, "Bob-Home", { guild = false }, true, 150), nil)
  T.eq(next(s.open), nil)
  T.eq(G.receive(s, msg, "Bob-Home", auth, true, 150), "created")
  T.eq(s.open.E1.enemyName, "Foe")
  T.eq(G.receive(s, msg, "Bob-Home", auth, true, 150), nil)
  T.eq(G.receive(s, packet("G", 2, nil, { count = 3, at = 108 }), "Bob-Home", auth, true, 150), "updated")
  T.eq(s.open.E1.count, 3)
  G.receive(s, packet("G", 3, nil, { count = 1, at = 101 }), "Bob-Home", auth, true, 150)
  T.eq(s.open.E1.count, 3)
end)
T.test("avenged tombstone wins in either arrival order but preserves new lineage", function()
  for _, reverse in ipairs({ false, true }) do
    local s = G.new()
    if not reverse then G.receive(s, packet("G"), "Bob-Home", auth, true, 150) end
    T.eq(G.receive(s, packet("A", 2), "Bob-Home", auth, true, 150), "avenged")
    G.receive(s, packet("G", 3), "Bob-Home", auth, true, 150)
    T.eq(s.open.E1, nil); T.eq(#s.history, 1)
    T.eq(s.history[1].enemyName, "Foe")
    G.receive(s, packet("G", 4, nil, { createdAt = 120, at = 120, count = 1 }), "Bob-Home", auth, true, 150)
    G.receive(s, packet("A", 5), "Bob-Home", auth, true, 150)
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
  G.receive(s, packet("G"), "Bob-Home", auth, true, 150)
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
  for _, file in ipairs({ "Util", "Outing", "Grudges" }) do
    setfenv(assert(loadfile("TomeOfVengeance/Core/" .. file .. ".lua")), env)("TomeOfVengeance", private)
  end
  local s = private.Grudges.new()
  local rec = private.Grudges.create(s, { guid = "E1", name = "Foe" }, "Bob-Home", 100, true)
  local text = private.Grudges.encode(private.Grudges.message(s, rec), "Bob-Home")
  T.ok(private.Grudges.decode(text, "Bob-Home"))
  local loaded, bad = private.Grudges.restore(private.Grudges.save(s))
  T.ok(not bad); T.eq(loaded.open.E1.enemyName, "Foe")
end)

T.test("review_grudge_timestamp_bounds", function()
  for _, changes in ipairs({ { at = 1001 }, { createdAt = 1001, at = 1001 },
    { at = 1, createdAt = 1 }, { avengedAt = 1001 }, { avengedAt = 1, createdAt = 1 } }) do
    local kind = changes.avengedAt and "A" or "G"
    local now = (changes.at == 1 or changes.avengedAt == 1) and 3000000 or 100
    T.eq(G.receive(G.new(), packet(kind, 1, nil, changes), "Bob-Home", auth, true, now), nil)
  end
  T.eq(G.receive(G.new(), packet("G"), "Bob-Home", auth, true, 1000), "created")
end)
T.test("review_grudge_sequence_survives_reset_and_bad_seal", function()
  local s = G.new(); local rec = G.create(s, { guid = "E1" }, "Bob-Home", 100, true)
  local first = G.message(s, rec, 100).seq
  T.ok(first >= 100000)
  local fresh = G.new(); T.ok(G.message(fresh, rec, 101).seq > first)
  local saved = G.save(s); saved.seq = 0
  local reset = G.restore(saved)
  T.ok(G.message(reset, rec, 102).seq > first)
end)
T.test("review_three_clients_converge_across_grudge_lineages", function()
  local a, b, c = G.new(), G.new(), G.new()
  local function receive(s, kind, seq, sender, changes)
    return G.receive(s, packet(kind, seq, sender, changes), sender, auth, true, 150)
  end
  receive(a, "G", 1, "Bob-Home", { createdAt = 100, at = 105 })
  receive(b, "G", 1, "Amy-Home", { createdAt = 101, at = 106 })
  receive(c, "G", 1, "Zed-Home", { createdAt = 102, at = 107 })
  G.avenge(a, "E1", "Bob-Home", 110)
  for _, s in ipairs({ b, c }) do receive(s, "A", 2, "Bob-Home", {}) end
  for _, s in ipairs({ a, b, c }) do
    T.eq(s.open.E1, nil)
    receive(s, "G", 3, "Zed-Home", { createdAt = 102, at = 107 })
    T.eq(s.open.E1, nil)
    receive(s, "G", 4, "Zed-Home", { createdAt = 100, at = 120 })
    T.eq(s.open.E1.at, 120)
  end
end)
T.test("review_sync_caps_recent_tombstones", function()
  local s = G.new()
  for i = 1, 50 do
    G.create(s, { guid = "E" .. i }, "Bob-Home", i, true)
    G.avenge(s, "E" .. i, "Bob-Home", i)
  end
  T.eq(#G.sync(s, 100), 20)
  T.eq(#G.sync(s, 700000), 0)
end)
T.test("review_fnv_known_vectors", function()
  T.eq(ns.CoreUtil.fnv("a"), "e40c292c")
  T.eq(ns.CoreUtil.fnv("foobar"), "bf9cf968")
end)
T.test("review_gossip_keys_match_truncated_wire", function()
  local s = G.new()
  local rec = G.create(s, { guid = "E1", name = string.rep("é", 200) }, "Bob-Home", 100, true)
  local received = G.decode(G.encode(G.message(s, rec, 100), "Bob-Home"), "Bob-Home")
  T.eq(G.gossipKey(rec, "Bob-Home"), G.gossipKey(received, "Bob-Home"))
end)
T.test("review_sequence_monotonic_on_same_second_reset", function()
  local rec = { kind = "A", guid = "E1", createdAt = 100, avengedAt = 110, avenger = "Bob-Home" }
  local first = G.message(G.new(), rec, 110).seq
  T.ok(G.message(G.new(), rec, 110).seq > first)
end)
T.test("review_heard_cache_bounded_to_latest_thousand", function()
  local cache = G.heardSet()
  for i = 1, 1001 do cache:add("key" .. i) end
  T.ok(not cache:has("key1")); T.ok(cache:has("key2")); T.ok(cache:has("key1001"))
  cache:add("key2"); cache:add("key1002")
  T.ok(not cache:has("key2")); T.ok(cache:has("key3"))
end)
T.test("review_local_avenge_preserves_later_grudge", function()
  local s = G.new()
  G.create(s, { guid = "E1" }, "Bob-Home", 120, true)
  T.eq(G.avenge(s, "E1", "Hero-Home", 110), nil)
  T.ok(s.open.E1); T.eq(next(s.tombstones), nil)
  T.eq(G.avenge(s, "E1", "Hero-Home", 120).kind, "A")
end)
T.test("review_avenge_time_check_uses_signed_avengedAt", function()
  local msg = packet("A", 1, nil, { avengedAt = 1001 })
  msg.at = 100
  T.eq(G.receive(G.new(), msg, "Bob-Home", auth, true, 100), nil)
end)

T.test("rereview_future_timestamps_are_clamped_to_now", function()
  local s = G.new()
  -- Avenge claimed 290 s in the future must not suppress a real grudge made after now.
  T.eq(G.receive(s, packet("A", 1, nil, { avengedAt = 390 }), "Bob-Home", auth, true, 100), "avenged")
  T.eq(G.receive(s, packet("G", 2, nil, { createdAt = 150, at = 150 }), "Bob-Home", auth, true, 150), "created")
  -- Grudge claimed in the future can still be avenged now.
  local t = G.new()
  G.receive(t, packet("G", 1, nil, { createdAt = 100, at = 390 }), "Bob-Home", auth, true, 100)
  T.ok(G.avenge(t, "E1", "Amy-Home", 101), "future-dated grudge is avengeable")
end)
