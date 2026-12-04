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
T.test("join_from_leader_starter_tally", function()
  local s = {}
  T.eq(O.receive(s, tally(), "Bob-Home", leader, 121), "joined")
  T.eq(s.members["Bob-Home"], { kills = 3, deaths = 1, seq = 2, last = 121, streak = 0, best = 0, killer = "" })
end)
T.test("newer_outing_replaces_older", function()
  local s = {}
  O.receive(s, tally(), "Bob-Home", leader, 121); O.credit(s, "kills")
  T.eq(O.receive(s, tally("Amy-Home:200", 200, nil, nil, "Amy-Home"), "Amy-Home", leader, 221), "joined")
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
  local s = {}; O.receive(s, tally(), "Bob-Home", leader, 121)
  T.eq(O.stop(s, 130).kind, "E")
  T.eq(O.stop(s, 131), nil)
  T.eq(O.receive(s, startMsg(), "Bob-Home", leader, 132), nil)
  T.eq(O.receive(s, tally(), "Bob-Home", guild, 133), nil)
  T.ok(not O.isActive(s)); T.eq(s.endedAt, 130)
end)
T.test("rejoin_same_id_keeps_tally", function()
  local s = {}; O.receive(s, tally(), "Bob-Home", leader, 121); O.credit(s, "kills")
  O.leaveGroup(s, 122); T.ok(not O.isActive(s))
  T.eq(O.receive(s, packet("T", nil, nil, 3, 1, 3), "Bob-Home", guild, 123), "joined")
  T.eq(s.me.kills, 1); T.ok(O.isActive(s))
end)
T.test("credit_only_when_active", function()
  local s = {}; O.credit(s, "kills"); T.eq(s, {})
  O.start(s, "Hero-Home", 100); O.credit(s, "kills"); O.credit(s, "deaths"); O.credit(s, "bad")
  T.eq(s.me, { kills = 1, deaths = 1, streak = 0, best = 1, killer = "" }); O.stop(s, 101); O.credit(s, "kills"); T.eq(s.me.kills, 1)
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
  O.receive(s, packet("T", s.id, 100, 3, 1, 1, "Bob-Home"), "Bob-Home", guild, 122)
  O.receive(s, tally(s.id, 100, 3, 1, "Amy-Home"), "Amy-Home", guild, 123)
  local rows = O.board(s, "Hero-Home")
  T.eq(#rows, 4); T.eq(rows[1].name, "Amy-Home"); T.eq(rows[2].name, "Bob-Home")
  T.eq(rows[3].name, "Zed-Home"); T.eq(rows[4].name, "Hero-Home"); T.ok(rows[4].me)
  T.eq(rows[4].kills, 1)
end)

T.test("restore_active_outing", function()
  local state = { id = "Hero-Home:100", startedAt = 100, starter = "Hero-Home", lastOther = 100,
    me = { kills = 7, deaths = 2 }, members = {}, seq = 0 }
  local restored, reset = O.restore(O.save(state))
  T.ok(not reset)
  local db = ns.Store.migrate({ outing = restored, settings = { outingBoardEnabled = false, outingSummary = true } })
  T.ok(not rawequal(db.outing, state)); T.ok(O.isActive(db.outing))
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
  O.receive(s, packet("T", s.id, 100, 3, 1, 1, "Bob-Home"), "Bob-Home", guild, 122)
  T.eq(s.members["Bob-Home"], { kills = 7, deaths = 2, seq = 2, last = 121, streak = 0, best = 0, killer = "" })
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
    local s = {}; O.receive(s, signed(2, 2, 2), "Bob-Home", leader, 104)
    local before = s.members["Bob-Home"]
    T.eq(O.receive(s, signed(unpack(values)), "Bob-Home", guild, 110), nil)
    T.ok(rawequal(before, s.members["Bob-Home"]))
  end
end)
T.test("implausible_jump_rejected", function()
  local s = {}; O.receive(s, signed(1, 0, 1), "Bob-Home", leader, 102)
  T.eq(O.receive(s, signed(999, 0, 2), "Bob-Home", guild, 104), nil)
  T.eq(s.members["Bob-Home"].kills, 1)
  local fresh = {}; T.eq(O.receive(fresh, signed(999, 0, 1), "Bob-Home", guild, 102), nil)
  T.eq(fresh.id, nil)
end)
T.test("valid_sequence_accepted", function()
  local s = {}; O.receive(s, signed(1, 0, 1), "Bob-Home", leader, 102)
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
    assert(loadfile("TomeOfVengeance/Core/Util.lua"))("TomeOfVengeance", isolated)
    assert(loadfile("TomeOfVengeance/Core/Outing.lua"))("TomeOfVengeance", isolated)
    local state = {}
    local msg = isolated.Outing.start(state, "Hero-Home", 1000)
    T.ok(isolated.Outing.decode(isolated.Outing.encode(msg, "Hero-Home"), "Hero-Home"))
  end)
  bit = saved
  T.ok(ok, err)
end)

local function spreePacket(k, d, streak, best, seq, killer)
  return O.decode(O.encode({ kind = "T", id = "Bob-Home:100", startedAt = 100,
    kills = k, deaths = d, streak = streak, best = best, killer = killer or "", seq = seq }, "Bob-Home"), "Bob-Home")
end
T.test("spree_fields_signed_and_killer_pipe_rejected", function()
  local msg = spreePacket(10, 1, 5, 8, 1, "Foe-Away")
  T.eq(msg.streak, 5); T.eq(msg.best, 8); T.eq(msg.killer, "Foe-Away")
  for _, field in ipairs({ "streak", "best", "killer" }) do
    local changed = {}; for k, v in pairs(msg) do changed[k] = v end
    changed[field] = field == "killer" and "Other" or 9
    T.eq(O.receive({}, changed, "Bob-Home", guild, 130), nil, field)
  end
  T.eq(O.encode({ kind = "T", id = "Bob-Home:100", startedAt = 100, kills = 1,
    deaths = 0, streak = 1, best = 1, seq = 1, killer = "Bad|Name" }, "Bob-Home"), nil)
end)
T.test("spree_rate_rules_leave_rejected_state_unchanged", function()
  for _, values in ipairs({ { 3, 0, 4, 4 }, { 4, 0, 5, 5 }, { 3, 0, 0, 3 },
    { 4, 0, 2, 3 }, { 4, 1, 1, 2 } }) do
    local s = {}; O.receive(s, spreePacket(3, 0, 3, 3, 1), "Bob-Home", leader, 110)
    local before = s.members["Bob-Home"]
    T.eq(O.receive(s, spreePacket(values[1], values[2], values[3], values[4], 2),
      "Bob-Home", guild, 120), nil)
    T.ok(rawequal(before, s.members["Bob-Home"])); T.eq(s.lastOther, 110)
  end
  local s = {}; O.receive(s, spreePacket(3, 0, 3, 3, 1), "Bob-Home", leader, 110)
  T.eq(O.receive(s, spreePacket(5, 0, 5, 5, 2), "Bob-Home", guild, 120), "updated")
  T.eq(O.receive(s, spreePacket(5, 1, 0, 5, 3, "Foe"), "Bob-Home", guild, 121), "updated")
  T.eq(O.board(s, "Hero-Home")[1].best, 5)
end)
T.test("spree_wire_truncates_utf8_killer_to_255_bytes", function()
  local msg = spreePacket(5, 1, 0, 5, 3, string.rep("é", 200))
  T.ok(msg); T.ok(#msg.killer > 0 and #msg.killer < 400); T.eq(#msg.killer % 2, 0)
  T.ok(#O.encode(msg, "Bob-Home") <= 255)
end)
T.test("spree_best_of_outing_sealed_for_self_and_members", function()
  local s = {}; O.start(s, "Hero-Home", 100)
  for _ = 1, 3 do O.credit(s, "kills") end
  O.credit(s, "deaths", "Foe")
  T.eq(s.me.streak, 0); T.eq(s.me.best, 3)
  local msg = { kind = "T", id = s.id, startedAt = 100, kills = 3, deaths = 0,
    streak = 3, best = 3, seq = 1 }
  O.receive(s, O.decode(O.encode(msg, "Bob-Home"), "Bob-Home"), "Bob-Home", guild, 110)
  for _, member in ipairs({ "me", "Bob-Home" }) do
    local saved = O.save(s)
    if member == "me" then saved.me.best = 999 else saved.members[member].best = 999 end
    local _, reset = O.restore(saved); T.ok(reset, member)
  end
end)

T.test("spree_malformed_saved_best_resets_without_error", function()
  local s = {}; O.start(s, "Hero-Home", 100); O.credit(s, "kills")
  for _, bad in ipairs({ "bad", {}, -1 }) do
    local saved = O.save(s); saved.me.best = bad
    local restored, reset = O.restore(saved)
    T.ok(reset); T.eq(restored.me.kills, 0)
  end
end)
T.test("spree_upgrade_keeps_existing_sealed_outing_scores", function()
  local saved = { id = "Hero-Home:100", startedAt = 100, me = { kills = 7, deaths = 2 },
    seq = 4, members = { ["Bob-Home"] = { kills = 3, deaths = 1 } } }
  saved.seal = ns.OutingIntegrity.sign("save", "Hero-Home:100", "100", "7", "2", "4")
  local restored, reset = O.restore(saved)
  T.ok(not reset); T.eq(restored.me.kills, 7); T.eq(next(restored.members), nil)
  T.ok(O.save(restored).seal ~= saved.seal, "upgraded snapshots use spree seal")
end)
T.test("spree_seal_covers_remote_current_and_killer", function()
  local s = {}; O.receive(s, spreePacket(3, 0, 3, 3, 1), "Bob-Home", leader, 110)
  for _, field in ipairs({ "streak", "killer" }) do
    local saved = O.save(s)
    saved.members["Bob-Home"][field] = field == "killer" and "Forged" or 2
    local _, reset = O.restore(saved); T.ok(reset, field)
  end
end)
T.test("spree_wire_rejects_changed_signed_fields", function()
  local text = O.encode({ kind = "T", id = "Bob-Home:100", startedAt = 100,
    kills = 10, deaths = 1, seq = 2, streak = 5, best = 8, killer = "Foe" }, "Bob-Home")
  for _, replacement in ipairs({ "|6|8|Foe|", "|5|9|Foe|", "|5|8|Other|" }) do
    local tampered, count = text:gsub("|5|8|Foe|", replacement)
    T.eq(count, 1); T.eq(O.decode(tampered, "Bob-Home"), nil)
  end
end)
T.test("spree_false_seal_cannot_bypass_upgrade_check", function()
  local s = {}; O.start(s, "Hero-Home", 100); O.credit(s, "kills")
  local saved = O.save(s); saved.seal = false
  local restored, reset = O.restore(saved)
  T.ok(reset); T.eq(restored.me.kills, 0)
end)
T.test("spree_bad_seal_discards_untrusted_remote_sprees", function()
  local s = {}; O.receive(s, spreePacket(3, 0, 3, 3, 1), "Bob-Home", leader, 110)
  local saved = O.save(s); saved.members["Bob-Home"].best = "bad"
  local restored, reset = O.restore(saved)
  T.ok(reset); T.eq(next(restored.members), nil)
  T.ok(O.save(restored).seal, "reset state can be saved again")
end)

T.test("review_outing_join_authority_and_time_bounds", function()
  local function msg(kind, id, at, sender)
    return O.decode(O.encode({ kind = kind, id = id, startedAt = at, kills = 0, deaths = 0,
      streak = 0, best = 0, seq = 1 }, sender), sender)
  end
  T.eq(O.receive({}, msg("T", "Eve-Home:100", 100, "Bob-Home"), "Bob-Home", guild, 110), nil)
  for _, kind in ipairs({ "S", "T" }) do
    for _, at in ipairs({ 1000, 1 }) do
      T.eq(O.receive({}, msg(kind, "Bob-Home:" .. at, at, "Bob-Home"), "Bob-Home", leader,
        at == 1 and 50000 or 100), nil)
    end
  end
  local s = {}; O.start(s, "Hero-Home", 200); O.stop(s, 210)
  T.eq(O.receive(s, msg("S", "Bob-Home:150", 150, "Bob-Home"), "Bob-Home", leader, 220), "started")
end)
T.test("review_equal_sequences_do_not_extend_timeout", function()
  local s = {}; local msg = signed(1, 0, 2)
  O.receive(s, msg, "Bob-Home", leader, 110)
  T.eq(O.receive(s, msg, "Bob-Home", guild, 120), nil)
  T.eq(s.lastOther, 110)
end)
T.test("review_seal_covers_entire_outing", function()
  local s = {}; O.start(s, "Hero-Home", 100)
  O.receive(s, tally(s.id, 100, 1, 0), "Bob-Home", guild, 110)
  s.endedIds = { ["Old-Home:1"] = true }
  for _, mutate in ipairs({
    function(v) v.starter = "Eve-Home" end,
    function(v) v.endedAt = 120 end,
    function(v) v.endedIds = {} end,
    function(v) v.sequences["Bob-Home"] = 99 end,
    function(v) v.members["Bob-Home"].kills = 99 end,
    function(v) v.members["Bob-Home"].deaths = 99 end,
    function(v) v.members["Bob-Home"].seq = 99 end,
  }) do
    local v = O.save(s); mutate(v)
    T.ok(select(2, O.restore(v)))
  end
end)
T.test("review_ended_ids_bounded_and_latest_stop_final", function()
  local s = {}
  for i = 1, 30 do O.start(s, "Hero-Home", i); O.stop(s, i) end
  local n = 0; for _ in pairs(s.endedIds) do n = n + 1 end
  T.eq(n, 20); T.ok(s.endedIds["Hero-Home:30"]); T.eq(s.endedIds["Hero-Home:1"], nil)
end)
T.test("review_best_cannot_rise_without_kills", function()
  local s = {}; O.receive(s, spreePacket(10, 1, 0, 5, 1), "Bob-Home", leader, 130)
  T.eq(O.receive(s, spreePacket(10, 1, 0, 10, 2), "Bob-Home", guild, 140), nil)
  T.eq(s.members["Bob-Home"].best, 5)
end)
T.test("review_previous_spree_seal_keeps_authenticated_local_score", function()
  local state = { id = "Hero-Home:100", startedAt = 100, seq = 4,
    me = { kills = 7, deaths = 2, best = 5, streak = 2, killer = "" }, members = {} }
  state.seal = ns.OutingIntegrity.sign("save", "", "5", "2", "", "Hero-Home:100", "100", "7", "2", "4")
  local restored, reset = O.restore(state)
  T.ok(not reset); T.eq(restored.me, state.me)
end)
T.test("review_legacy_final_outing_never_revives", function()
  for _, spree in ipairs({ false, true }) do
    local state = { id = "Hero-Home:100", startedAt = 100, seq = 4, endedAt = 200,
      me = { kills = 7, deaths = 2 }, members = {} }
    if spree then
      state.me.best, state.me.streak, state.me.killer = 5, 2, ""
      state.seal = ns.OutingIntegrity.sign("save", "", "5", "2", "", "Hero-Home:100", "100", "7", "2", "4")
    else
      state.seal = ns.OutingIntegrity.sign("save", "Hero-Home:100", "100", "7", "2", "4")
    end
    local restored, reset = O.restore(state)
    T.ok(not reset); T.eq(restored.me.kills, 7); T.ok(not O.isActive(restored))
    T.eq(O.receive(restored, packet("T", "Hero-Home:100", 100, 1, 0, 5), "Bob-Home", guild, 210), nil)
  end
end)
T.test("review_legacy_migration_discards_unsigned_local_fields", function()
  local state = { id = "Hero-Home:100", startedAt = 100, seq = 4,
    me = { kills = 7, deaths = 2, injected = "unsealed" }, members = {} }
  state.seal = ns.OutingIntegrity.sign("save", "Hero-Home:100", "100", "7", "2", "4")
  local restored, reset = O.restore(state)
  T.ok(not reset); T.eq(restored.me, { kills = 7, deaths = 2 })
end)

T.test("rereview_tally_cannot_create_outing_without_leader_starter", function()
  local function tally(id, at, sender)
    return O.decode(O.encode({ kind = "T", id = id, startedAt = at, kills = 0, deaths = 0,
      streak = 0, best = 0, seq = 1 }, sender), sender)
  end
  local isLeader = function(name) return name == "Lead-Home" and leader or guild end
  -- Non-leader naming themselves as starter.
  T.eq(O.receive({}, tally("Eve-Home:100", 100, "Eve-Home"), "Eve-Home", guild, 110, isLeader), nil)
  -- Non-leader forging an id that names the real leader as starter.
  T.eq(O.receive({}, tally("Lead-Home:100", 100, "Eve-Home"), "Eve-Home", guild, 110, isLeader), nil)
  -- Active outing is not replaced by either route.
  local s = {}
  O.receive(s, tally("Lead-Home:100", 100, "Lead-Home"), "Lead-Home", leader, 110, isLeader)
  T.eq(s.id, "Lead-Home:100")
  O.credit(s, "kills")
  T.eq(O.receive(s, tally("Eve-Home:105", 105, "Eve-Home"), "Eve-Home", guild, 111, isLeader), nil)
  T.eq(O.receive(s, tally("Lead-Home:105", 105, "Eve-Home"), "Eve-Home", guild, 111, isLeader), nil)
  T.eq(s.id, "Lead-Home:100"); T.eq(s.me.kills, 1)
end)

T.test("rereview_restored_outing_does_not_time_out_immediately", function()
  local s = {}
  O.start(s, "Hero-Home", 100)
  s.lastOther = nil
  T.eq(O.tick(s, 100 + O.TIMEOUT + 5), nil, "first tick after restore starts the inactivity clock")
  T.eq(O.tick(s, 100 + 2 * O.TIMEOUT + 10), "ended")
end)

local function feedPair()
  local actor, receiver = {}, {}
  O.start(actor, "Bob-Home", 100)
  O.start(receiver, "Hero-Home", 99)
  O.receive(receiver, packet("T", actor.id, 100, 0, 0, 2), "Bob-Home", leader, 100)
  actor.seq = 2
  return actor, receiver
end
local function feedPacket(actor, kind, enemy, class)
  return O.decode(O.encode(O.feedMessage(actor, kind or "k", enemy or "Goma", class or "MAGE"), "Bob-Home"), "Bob-Home")
end
T.test("feed_roundtrip", function()
  T.ok(type(O.feedMessage) == "function", "feed message API missing")
  local actor, receiver = feedPair()
  local msg = feedPacket(actor)
  T.eq(msg.kind, "K")
  T.eq(O.receiveFeed(receiver, msg, "Bob-Home", guild, 101),
    { actor = "Bob-Home", kind = "k", enemy = "Goma", classFile = "MAGE", at = 101 })
end)
T.test("feed_wrong_outing_dropped", function()
  local actor, receiver = feedPair()
  receiver.id = "Hero-Home:99"
  T.eq(O.receiveFeed(receiver, feedPacket(actor), "Bob-Home", guild, 101), nil)
end)
T.test("feed_non_member_dropped", function()
  local actor, receiver = feedPair()
  receiver.members = {}
  T.eq(O.receiveFeed(receiver, feedPacket(actor), "Bob-Home", guild, 101), nil)
end)
T.test("feed_replay_dropped", function()
  local actor, receiver = feedPair()
  local msg = feedPacket(actor)
  T.ok(O.receiveFeed(receiver, msg, "Bob-Home", guild, 101))
  T.eq(O.receiveFeed(receiver, msg, "Bob-Home", guild, 104), nil)
  T.eq(O.receive(receiver, packet("T", actor.id, 100, 0, 0, msg.seq), "Bob-Home", guild, 104), nil)
end)
T.test("feed_rate_capped", function()
  local actor, receiver = feedPair()
  T.ok(O.receiveFeed(receiver, feedPacket(actor), "Bob-Home", guild, 101))
  local msg = feedPacket(actor, "d")
  local before = ns.CoreUtil.copy(receiver)
  T.eq(O.receiveFeed(receiver, msg, "Bob-Home", guild, 101), nil)
  T.eq(receiver, before)
  T.ok(O.receiveFeed(receiver, msg, "Bob-Home", guild, 102))
end)
T.test("feed_never_changes_tally", function()
  local actor, receiver = feedPair()
  local me, members, last = ns.CoreUtil.copy(receiver.me), ns.CoreUtil.copy(receiver.members), receiver.lastOther
  T.ok(O.receiveFeed(receiver, feedPacket(actor), "Bob-Home", guild, 101))
  T.eq(receiver.me, me); T.eq(receiver.members, members); T.eq(receiver.lastOther, last)
end)
T.test("feed_truncates_long_name", function()
  local actor = feedPair()
  local text = O.encode(O.feedMessage(actor, "k", string.rep("é", 200), "MAGE"), "Bob-Home")
  T.ok(#text <= 255)
  local msg = O.decode(text, "Bob-Home")
  T.ok(msg and #msg.enemyName > 0 and #msg.enemyName % 2 == 0)
end)
T.test("feed_rejects_unsafe_and_forged_fields", function()
  local actor, receiver = feedPair()
  for _, bad in ipairs({ "x|cffff0000", "x\n", "x\0", "x\127", "|Hitem:1|h" }) do
    T.eq(O.feedMessage(actor, "k", bad, "MAGE"), nil)
    T.eq(O.feedMessage(actor, "k", "Goma", bad), nil)
    local fields = { "K", "1", actor.id, "k", bad, "MAGE", "3" }
    local sig = ns.OutingIntegrity.sign("Bob-Home", unpack(fields))
    T.eq(O.decode(table.concat(fields, "|") .. "|" .. sig, "Bob-Home"), nil)
  end
  local msg = feedPacket(actor)
  T.eq(O.receiveFeed(receiver, msg, "Bob-Home", { guild = false }, 101), nil)
  msg.enemyName = "Forged"
  T.eq(O.receiveFeed(receiver, msg, "Bob-Home", guild, 101), nil)
  msg = feedPacket(actor)
  receiver.endedAt = 101
  T.eq(O.receiveFeed(receiver, msg, "Bob-Home", guild, 102), nil)
end)

T.test("feed_decode_rejects_signed_unsafe_class_and_invalid_kind", function()
  for _, class in ipairs({ "MAGE\n", "MAGE\127", "|cffffffff" }) do
    local fields = { "K", "1", "Bob-Home:100", "k", "Goma", class, "3" }
    local sig = ns.OutingIntegrity.sign("Bob-Home", unpack(fields))
    T.eq(O.decode(table.concat(fields, "|") .. "|" .. sig, "Bob-Home"), nil)
  end
  local actor = feedPair()
  T.eq(O.feedMessage(actor, "T", "Goma", "MAGE"), nil)
  local text = O.encode(O.feedMessage(actor, "k", "Goma", "MAGE"), "Bob-Home")
  T.eq(O.decode(text, "Imposter-Home"), nil)
end)
T.test("feed_idle_time_does_not_allow_flood", function()
  local actor, receiver = feedPair()
  T.ok(O.receiveFeed(receiver, feedPacket(actor), "Bob-Home", guild, 101))
  T.ok(O.receiveFeed(receiver, feedPacket(actor), "Bob-Home", guild, 161))
  T.eq(O.receiveFeed(receiver, feedPacket(actor), "Bob-Home", guild, 161), nil)
end)

T.test("credit_kill_without_blow_keeps_streak", function()
  local s = {}; O.start(s, "Bob-Home", 100)
  O.credit(s, "kills")
  O.credit(s, "kills", nil, false)
  T.eq({ s.me.kills, s.me.streak, s.me.best }, { 2, 1, 1 })
  O.credit(s, "kills", nil, true)
  T.eq({ s.me.kills, s.me.streak, s.me.best }, { 3, 2, 2 })
  local r = {}
  T.eq(O.receive(r, O.decode(O.encode(O.message(s, "T"), "Bob-Home"), "Bob-Home"), "Bob-Home", leader, 121), "joined")
  O.credit(s, "kills", nil, false)
  T.eq(O.receive(r, O.decode(O.encode(O.message(s, "T"), "Bob-Home"), "Bob-Home"), "Bob-Home", leader, 160), "updated")
  T.eq({ r.members["Bob-Home"].kills, r.members["Bob-Home"].streak }, { 4, 2 })
end)
