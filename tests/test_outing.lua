local ns, T = ...
local O = ns.Outing
local guild = { guild = true, leader = false }
local leader = { guild = true, leader = true }
local function startMsg(id, at) return { kind = "S", id = id or "Bob-Home:100", startedAt = at or 100 } end
local function tally(id, at, k, d)
  return { kind = "T", id = id or "Bob-Home:100", startedAt = at or 100, kills = k or 3, deaths = d or 1 }
end

T.test("roundtrip_encode_decode", function()
  for _, msg in ipairs({ startMsg(), { kind = "E", id = "Bob-Home:100" }, tally() }) do
    T.eq(O.decode(O.encode(msg)), msg)
  end
  T.eq(O.encode(tally()), "T|1|Bob-Home:100|100|3|1")
end)
T.test("decode_rejects_bad_version_and_garbage", function()
  for _, str in ipairs({ "", "S|2|Bob-Home:100|100", "garbage", "E|1|", "E|1|Bob-Home:100|extra",
    "T|1|Bob-Home:100|100|-1|0", "T|1|Bob-Home:100|100|1.5|0", "S|1|Bob-Home:100|101",
    "S|1|Bob|100", "T|1|Bob-Home:100|100|inf|0", string.rep("x", 256) }) do T.eq(O.decode(str), nil, str) end
end)
T.test("start_sets_active", function()
  local s = {}
  T.eq(O.start(s, "Hero-Home", 100), startMsg("Hero-Home:100"))
  T.ok(O.isActive(s)); T.eq(s.me, { kills = 0, deaths = 0 }); T.eq(s.lastOther, 100)
end)
T.test("join_from_start_requires_guild_leader", function()
  local s = {}
  T.eq(O.receive(s, startMsg(), "Bob-Home", guild, 101), nil)
  T.eq(O.receive(s, startMsg(), "Bob-Home", leader, 102), "started")
  T.eq(s.id, "Bob-Home:100")
end)
T.test("ignores_non_guild_start", function()
  local s = {}
  T.eq(O.receive(s, startMsg(), "Bob-Home", { guild = false, leader = true }, 101), nil)
  T.ok(not O.isActive(s))
end)
T.test("ignores_non_guild_tally", function()
  local s = {}
  T.eq(O.receive(s, tally(), "Bob-Home", { guild = false }, 101), nil)
  T.ok(not O.isActive(s))
end)
T.test("join_from_guild_tally", function()
  local s = {}
  T.eq(O.receive(s, tally(), "Bob-Home", guild, 101), "joined")
  T.eq(s.members["Bob-Home"], { kills = 3, deaths = 1, last = 101 })
end)
T.test("newer_outing_replaces_older", function()
  local s = {}
  O.receive(s, tally(), "Bob-Home", guild, 101); O.credit(s, "kills")
  T.eq(O.receive(s, tally("Amy-Home:200", 200), "Amy-Home", guild, 201), "joined")
  T.eq(s.me.kills, 0); T.eq(s.members["Bob-Home"], nil)
  T.eq(O.receive(s, tally(), "Bob-Home", guild, 202), nil)
  T.eq(s.id, "Amy-Home:200")
end)
T.test("stop_requires_authority", function()
  local s = {}; O.start(s, "Hero-Home", 100)
  local e = { kind = "E", id = s.id }
  T.eq(O.receive(s, e, "Bob-Home", guild, 101), nil)
  T.eq(O.receive(s, e, "Bob-Home", { guild = false, leader = true }, 101), nil)
  T.eq(O.receive(s, e, "Bob-Home", leader, 102), "ended")
  T.eq(s.endedAt, 102)
end)
T.test("stop_is_final", function()
  local s = {}; O.receive(s, tally(), "Bob-Home", guild, 101)
  T.eq(O.stop(s, 110), { kind = "E", id = "Bob-Home:100" })
  T.eq(O.stop(s, 111), nil)
  T.eq(O.receive(s, startMsg(), "Bob-Home", leader, 112), nil)
  T.eq(O.receive(s, tally(), "Bob-Home", guild, 113), nil)
  T.ok(not O.isActive(s)); T.eq(s.endedAt, 110)
end)
T.test("rejoin_same_id_keeps_tally", function()
  local s = {}; O.receive(s, tally(), "Bob-Home", guild, 101); O.credit(s, "kills")
  O.leaveGroup(s, 102); T.ok(not O.isActive(s))
  T.eq(O.receive(s, tally(), "Bob-Home", guild, 103), "joined")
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
  O.receive(s, tally(s.id, 100, 3, 2), "Zed-Home", guild, 101)
  O.receive(s, tally(s.id, 100, 3, 1), "Bob-Home", guild, 102)
  O.receive(s, tally(s.id, 100, 3, 1), "Amy-Home", guild, 103)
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
  O.receive(a, bm, "Bob-Home", leader, 101)
  O.receive(b, am, "Amy-Home", leader, 101)
  T.eq(a.id, "Bob-Home:100"); T.eq(b.id, "Bob-Home:100")
end)
T.test("reordered_tallies_never_reduce_counters", function()
  local s = {}; O.start(s, "Hero-Home", 100)
  O.receive(s, tally(s.id, 100, 7, 2), "Bob-Home", guild, 101)
  O.receive(s, tally(s.id, 100, 3, 1), "Bob-Home", guild, 102)
  T.eq(s.members["Bob-Home"], { kills = 7, deaths = 2, last = 102 })
end)
