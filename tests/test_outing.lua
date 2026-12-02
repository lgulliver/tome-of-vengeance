local ns, T = ...
local O = ns.Outing
local guild = { guild = true, leader = false }
local leader = { guild = true, leader = true }
local function packet(kind, id, at, kills, deaths, seq, sender)
  return O.decode(O.encode({ kind = kind, id = id or "Bob-Home:100", startedAt = at or 100,
    kills = kills or 0, deaths = deaths or 0, seq = seq or 1 }, sender or "Bob-Home"), sender or "Bob-Home")
end
local function startMsg(id, at) return packet("S", id, at) end
local function tally(id, at, k, d, sender)
  return packet("T", id, at, k or 3, d or 1, 2, sender)
end

T.test("roundtrip_encode_decode", function()
  for _, kind in ipairs({ "S", "E", "T" }) do
    local msg = packet(kind, nil, nil, 3, 1)
    T.eq(O.decode(O.encode(msg, "Bob-Home"), "Bob-Home"), msg)
  end
end)
T.test("decode_rejects_bad_version_and_garbage", function()
  for _, str in ipairs({ "", "S|2|Bob-Home:100|100", "garbage", "E|1|", "E|1|Bob-Home:100|extra",
    "T|1|Bob-Home:100|100|-1|0", "T|1|Bob-Home:100|100|1.5|0", "S|1|Bob-Home:100|101",
    "S|1|Bob|100", "T|1|Bob-Home:100|100|inf|0", string.rep("x", 256) }) do T.eq(O.decode(str, "Bob-Home"), nil, str) end
end)
T.test("start_sets_active", function()
  local s = {}
  T.eq(O.start(s, "Hero-Home", 100).kind, "S")
  T.ok(O.isActive(s)); T.eq(s.me, { kills = 0, deaths = 0 }); T.eq(s.lastOther, 100)
end)
T.test("join_from_start_requires_guild_leader", function()
  local s = {}
  T.eq(O.receive(s, startMsg(), "Bob-Home", guild, 121), nil)
  T.eq(O.receive(s, startMsg(), "Bob-Home", leader, 122), "started")
  T.eq(s.id, "Bob-Home:100")
end)
T.test("ignores_non_guild_start", function()
  local s = {}
  T.eq(O.receive(s, startMsg(), "Bob-Home", { guild = false, leader = true }, 121), nil)
  T.ok(not O.isActive(s))
end)
T.test("ignores_non_guild_tally", function()
  local s = {}
  T.eq(O.receive(s, tally(), "Bob-Home", { guild = false }, 121), nil)
  T.ok(not O.isActive(s))
end)
T.test("join_from_guild_tally", function()
  local s = {}
  T.eq(O.receive(s, tally(), "Bob-Home", guild, 121), "joined")
  T.eq(s.members["Bob-Home"], { kills = 3, deaths = 1, seq = 2, last = 121 })
end)
T.test("newer_outing_replaces_older", function()
  local s = {}
  O.receive(s, tally(), "Bob-Home", guild, 121); O.credit(s, "kills")
  T.eq(O.receive(s, tally("Amy-Home:200", 200, nil, nil, "Amy-Home"), "Amy-Home", guild, 221), "joined")
  T.eq(s.me.kills, 0); T.eq(s.members["Bob-Home"], nil)
  T.eq(O.receive(s, tally(), "Bob-Home", guild, 222), nil)
  T.eq(s.id, "Amy-Home:200")
end)
T.test("stop_requires_authority", function()
  local s = {}; O.start(s, "Hero-Home", 100)
  local e = packet("E", s.id, 100)
  T.eq(O.receive(s, e, "Bob-Home", guild, 121), nil)
  T.eq(O.receive(s, e, "Bob-Home", { guild = false, leader = true }, 121), nil)
  T.eq(O.receive(s, e, "Bob-Home", leader, 122), "ended")
  T.eq(s.endedAt, 122)
end)
T.test("stop_is_final", function()
  local s = {}; O.receive(s, tally(), "Bob-Home", guild, 121)
  T.eq(O.stop(s, 130).kind, "E")
  T.eq(O.stop(s, 131), nil)
  T.eq(O.receive(s, startMsg(), "Bob-Home", leader, 132), nil)
  T.eq(O.receive(s, tally(), "Bob-Home", guild, 133), nil)
  T.ok(not O.isActive(s)); T.eq(s.endedAt, 130)
end)
T.test("rejoin_same_id_keeps_tally", function()
  local s = {}; O.receive(s, tally(), "Bob-Home", guild, 121); O.credit(s, "kills")
  O.leaveGroup(s, 122); T.ok(not O.isActive(s))
  T.eq(O.receive(s, tally(), "Bob-Home", guild, 123), "joined")
  T.eq(s.me.kills, 1); T.ok(O.isActive(s))
end)
T.test("credit_only_when_active", function()
  local s = {}; O.credit(s, "kills"); T.eq(s, {})
  O.start(s, "Hero-Home", 100); O.credit(s, "kills"); O.credit(s, "deaths"); O.credit(s, "bad")
  T.eq(s.me, { kills = 1, deaths = 1 }); O.stop(s, 101); O.credit(s, "kills"); T.eq(s.me.kills, 1)
end)
T.test("timeout_ignores_own_heartbeats", function()
  local s = {}; O.start(s, "Hero-Home", 100)
  O.receive(s, tally(s.id, 100), "Hero-Home", leader, 1899)
  T.eq(O.tick(s, 1899), nil); T.eq(O.tick(s, 1900), "ended")
  T.eq(s.endedAt, 1900)
end)
T.test("board_sorted_with_me", function()
  local s = {}; O.start(s, "Hero-Home", 100)
  O.credit(s, "kills")
  O.receive(s, tally(s.id, 100, 3, 2, "Zed-Home"), "Zed-Home", guild, 121)
  O.receive(s, tally(s.id, 100, 3, 1, "Bob-Home"), "Bob-Home", guild, 122)
  O.receive(s, tally(s.id, 100, 3, 1, "Amy-Home"), "Amy-Home", guild, 123)
  local rows = O.board(s, "Hero-Home")
  T.eq(#rows, 4); T.eq(rows[1].name, "Amy-Home"); T.eq(rows[2].name, "Bob-Home")
  T.eq(rows[3].name, "Zed-Home"); T.eq(rows[4].name, "Hero-Home"); T.ok(rows[4].me)
  T.eq(rows[4].kills, 1)
end)

T.test("restore_active_outing", function()
  local state = { id = "Hero-Home:100", startedAt = 100, starter = "Hero-Home", lastOther = 100,
    me = { kills = 7, deaths = 2 }, members = {} }
  local db = ns.Store.migrate({ outing = state, settings = { outingBoardEnabled = false, outingSummary = true } })
  T.ok(rawequal(db.outing, state)); T.ok(O.isActive(db.outing))
  T.eq(O.board(db.outing, "Hero-Home")[1].kills, 7)
  T.eq(db.settings.outingBoardEnabled, false); T.eq(db.settings.outingSummary, true)
end)

T.test("simultaneous_starts_converge", function()
  local a, b = {}, {}
  local am = O.start(a, "Amy-Home", 100)
  local bm = O.start(b, "Bob-Home", 100)
  O.receive(a, O.decode(O.encode(bm, "Bob-Home"), "Bob-Home"), "Bob-Home", leader, 121)
  O.receive(b, O.decode(O.encode(am, "Amy-Home"), "Amy-Home"), "Amy-Home", leader, 121)
  T.eq(a.id, "Bob-Home:100"); T.eq(b.id, "Bob-Home:100")
end)
T.test("reordered_tallies_never_reduce_counters", function()
  local s = {}; O.start(s, "Hero-Home", 100)
  O.receive(s, tally(s.id, 100, 7, 2), "Bob-Home", guild, 121)
  O.receive(s, tally(s.id, 100, 3, 1, "Bob-Home"), "Bob-Home", guild, 122)
  T.eq(s.members["Bob-Home"], { kills = 7, deaths = 2, seq = 2, last = 121 })
end)

local function signed(kills, deaths, seq, sender)
  return O.decode(O.encode({ kind = "T", id = "Bob-Home:100", startedAt = 100,
    kills = kills, deaths = deaths, seq = seq }, sender or "Bob-Home"), sender or "Bob-Home")
end
T.test("tampered_signature_rejected", function()
  for _, kind in ipairs({ "S", "E", "T" }) do
    local text = O.encode({ kind = kind, id = "Bob-Home:100", startedAt = 100, kills = 1, deaths = 0, seq = 1 }, "Bob-Home")
    local tampered, count = text:gsub("|1|0|1|", "|9|0|1|")
    T.eq(count, 1); T.eq(O.decode(tampered, "Bob-Home"), nil)
    T.eq(O.decode(text:match("^(.*)|[^|]+$"), "Bob-Home"), nil)
  end
end)
T.test("wrong_sender_rejected", function()
  for _, kind in ipairs({ "S", "E", "T" }) do
    local text = O.encode({ kind = kind, id = "Bob-Home:100", startedAt = 100, kills = 1, deaths = 0, seq = 1 }, "Bob-Home")
    T.eq(O.decode(text, "Amy-Home"), nil)
    local s = {}; O.start(s, "Hero-Home", 100)
    T.eq(O.receive(s, O.decode(text, "Bob-Home"), "Amy-Home", leader, 102), nil)
    T.eq(s.id, "Hero-Home:100"); T.ok(O.isActive(s))
  end
end)
T.test("decreasing_tally_rejected", function()
  for _, values in ipairs({ { 1, 2, 3 }, { 2, 1, 3 }, { 2, 2, 1 } }) do
    local s = {}; O.receive(s, signed(2, 2, 2), "Bob-Home", guild, 104)
    local before = s.members["Bob-Home"]
    T.eq(O.receive(s, signed(unpack(values)), "Bob-Home", guild, 110), nil)
    T.ok(rawequal(before, s.members["Bob-Home"]))
  end
end)
T.test("implausible_jump_rejected", function()
  local s = {}; O.receive(s, signed(1, 0, 1), "Bob-Home", guild, 102)
  T.eq(O.receive(s, signed(999, 0, 2), "Bob-Home", guild, 104), nil)
  T.eq(s.members["Bob-Home"].kills, 1)
  local fresh = {}; T.eq(O.receive(fresh, signed(999, 0, 1), "Bob-Home", guild, 102), nil)
  T.eq(fresh.id, nil)
end)
T.test("valid_sequence_accepted", function()
  local s = {}; O.receive(s, signed(1, 0, 1), "Bob-Home", guild, 102)
  T.eq(O.receive(s, signed(3, 1, 2), "Bob-Home", guild, 104), "updated")
  T.eq(s.members["Bob-Home"].seq, 2)
end)
T.test("tampered_seal_resets_tally", function()
  local s = {}; O.start(s, "Hero-Home", 100); O.credit(s, "kills")
  local saved = O.save(s); saved.me.kills = 999
  local restored, reset = O.restore(saved)
  T.ok(reset); T.eq(restored.me.kills, 0); T.eq(restored.me.deaths, 0)
end)
T.test("intact_seal_restores_tally", function()
  local s = {}; O.start(s, "Hero-Home", 100); O.credit(s, "kills")
  local saved = O.save(s)
  local restored, reset = O.restore(saved)
  T.ok(not reset); T.eq(restored.me.kills, 1)
  saved.me.kills = 999; T.eq(restored.me.kills, 1)
end)

T.test("seal_covers_all_score_fields", function()
  for _, field in ipairs({ "id", "startedAt", "kills", "deaths", "seq", "seal" }) do
    local s = {}; O.start(s, "Hero-Home", 100); O.credit(s, "kills"); O.credit(s, "deaths")
    local saved = O.save(s)
    if field == "kills" or field == "deaths" then saved.me[field] = 999
    elseif field == "id" then saved.id = "Hero-Home:200"
    elseif field == "seal" then saved.seal = nil
    else saved[field] = 999 end
    local restored, reset = O.restore(saved)
    T.ok(reset, field); T.eq(restored.me, { kills = 0, deaths = 0 })
  end
end)
T.test("signature_normalizes_realm_spaces", function()
  local text = O.encode({ kind = "T", id = "Bob-HomeRealm:100", startedAt = 100,
    kills = 1, deaths = 0, seq = 1 }, "Bob-Home Realm")
  T.ok(O.decode(text, "Bob-HomeRealm"))
end)

T.test("loads_without_bit_library", function()
  -- Forever's bit library lacks functions LuaJIT has; Outing must not need it.
  local saved = bit
  bit = nil
  local isolated = {}
  local ok, err = pcall(function()
    assert(loadfile("TomeOfVengeance/Core/Outing.lua"))("TomeOfVengeance", isolated)
    local state = {}
    local msg = isolated.Outing.start(state, "Hero-Home", 1000)
    T.ok(isolated.Outing.decode(isolated.Outing.encode(msg, "Hero-Home"), "Hero-Home"))
  end)
  bit = saved
  T.ok(ok, err)
end)
