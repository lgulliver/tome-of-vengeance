local ns, T = ...
local H, O = ns.History, ns.Outing
local function finished(at, me)
  local state = {}
  O.start(state, me or "Hero-Home", at or 100)
  O.credit(state, "kills")
  O.stop(state, (at or 100) + 60)
  return state
end

T.test("records_finished_only", function()
  local db, state = ns.Store.migrate(), {}
  O.start(state, "Hero-Home", 100)
  T.eq(H.record(db, state, "Hero-Home"), false)
  O.credit(state, "kills"); O.stop(state, 160)
  T.eq(H.record(db, state, "Hero-Home"), true)
  T.eq(db.outingHistory[1], { id = state.id, meName = "Hero-Home", startedAt = 100,
    endedAt = 160, starter = "Hero-Home", members = { ["Hero-Home"] = { kills = 1, deaths = 0, best = 1 } } })
  state.me.kills = 999
  T.eq(db.outingHistory[1].members["Hero-Home"].kills, 1)
end)
T.test("dedupes_same_outing", function()
  local db, state = ns.Store.migrate(), finished()
  T.ok(H.record(db, state, "Hero-Home"))
  T.eq(H.record(db, O.restore(O.save(state)), "Hero-Home"), false)
  T.ok(H.record(db, state, "Alt-Home"))
  T.eq(#db.outingHistory, 2)
end)
T.test("cap_100", function()
  local db = ns.Store.migrate()
  for i = 101, 1, -1 do H.record(db, finished(i), "Hero-Home") end
  T.eq(#db.outingHistory, 100)
  local entries = H.list(db)
  T.eq(entries[1].startedAt, 101); T.eq(entries[100].startedAt, 2)
  entries[1].members["Hero-Home"].kills = 999
  T.ok(H.verify(db), "list cannot mutate saved history")
end)
T.test("standings_aggregate_and_sort", function()
  local db, state = ns.Store.migrate(), finished()
  state.members = { ["Bob-Home"] = { kills = 2, deaths = 1, best = 2 },
    ["Amy-Home"] = { kills = 2, deaths = 0, best = 1 },
    ["Ann-Home"] = { kills = 2, deaths = 0, best = 2 } }
  H.record(db, state, "Hero-Home")
  H.record(db, finished(200), "Hero-Home")
  T.eq(H.standings(db), {
    { name = "Amy-Home", kills = 2, deaths = 0, outings = 1, best = 1 },
    { name = "Ann-Home", kills = 2, deaths = 0, outings = 1, best = 2 },
    { name = "Hero-Home", kills = 2, deaths = 0, outings = 2, best = 1 },
    { name = "Bob-Home", kills = 2, deaths = 1, outings = 1, best = 2 },
  })
end)
T.test("standings_since_filter", function()
  local db = ns.Store.migrate()
  H.record(db, finished(100), "Hero-Home"); H.record(db, finished(200), "Hero-Home")
  T.eq(H.standings(db, 200)[1].outings, 1)
  T.eq(H.standings(db, 201), {})
end)
T.test("tampered_history_fails_verify", function()
  local db = ns.Store.migrate()
  T.ok(H.verify(db), "empty migration needs no seal")
  H.record(db, finished(), "Hero-Home"); T.ok(H.verify(db))
  for _, change in ipairs({
    function(d) d.outingHistory[1].members["Hero-Home"].kills = 999 end,
    function(d) d.outingHistory[1].meName = "Forged" end,
    function(d) d.outingHistory[1].endedAt = 999 end,
    function(d) d.outingHistorySeal = nil end,
    function(d) d.outingHistory = false end,
    function(d) d.outingHistory[1].members = function() end end,
  }) do
    local bad = ns.CoreUtil.copy(db); change(bad); T.eq(H.verify(bad), false)
  end
end)
T.test("timeout_end_recorded", function()
  local db, state = ns.Store.migrate(), {}
  O.start(state, "Hero-Home", 100)
  T.eq(O.tick(state, 100 + O.TIMEOUT), "ended")
  T.ok(H.record(db, state, "Hero-Home"))
  T.eq(H.record(db, state, "Hero-Home"), false)
  T.eq(#db.outingHistory, 1)
end)
T.test("record_does_not_reseal_tampered_history", function()
  local db = ns.Store.migrate()
  H.record(db, finished(), "Hero-Home")
  db.outingHistory[1].members["Hero-Home"].kills = 999
  T.eq(H.record(db, finished(200), "Hero-Home"), false)
  T.eq(H.verify(db), false)
end)

T.test("resumed_outing_replaces_partial_snapshot_and_resorts", function()
  local db, state = ns.Store.migrate(), {}
  O.start(state, "Hero-Home", 100)
  for _ = 1, 10 do O.credit(state, "kills") end
  O.leaveGroup(state, 160)
  T.ok(H.record(db, state, "Hero-Home"))
  H.record(db, finished(150), "Hero-Home")
  state.endedAt = nil
  for _ = 1, 5 do O.credit(state, "kills") end
  O.credit(state, "deaths")
  O.stop(state, 250)
  T.ok(H.record(db, state, "Hero-Home"))
  T.eq(#db.outingHistory, 2)
  local entry = db.outingHistory[1]
  T.eq(entry.id, state.id)
  T.eq(entry.endedAt, 250)
  T.eq(entry.members["Hero-Home"], { kills = 15, deaths = 1, best = 15 })
  T.ok(H.verify(db))
  state.endedAt, state.me.kills = 240, 99
  T.eq(H.record(db, state, "Hero-Home"), false)
  T.eq(H.record(db, finished(100), "Hero-Home"), false)
  T.eq(entry.members["Hero-Home"].kills, 15)
  T.ok(H.verify(db))
end)

T.test("empty_legacy_final_snapshot_is_not_recorded", function()
  local saved = { id = "Hero-Home:100", startedAt = 100, seq = 4, endedAt = 200,
    me = { kills = 0, deaths = 0 }, members = {} }
  saved.seal = ns.OutingIntegrity.sign("save", "Hero-Home:100", "100", "0", "0", "4")
  local state, reset = O.restore(saved)
  T.eq(reset, false)
  local db = ns.Store.migrate()
  T.eq(H.record(db, state, "Hero-Home"), false)
  T.eq(db.outingHistory, {})
  T.ok(H.verify(db))
end)

T.test("zero_duration_with_real_data_is_recorded", function()
  for _, kind in ipairs({ "kills", "deaths", "member", "self" }) do
    local state = finished()
    state.endedAt, state.me.kills = state.startedAt, 0
    if kind == "member" then state.members.Bob = { kills = 0, deaths = 0 }
    elseif kind == "self" then state.members["Hero-Home"] = { kills = 0, deaths = 0 }
    else state.me[kind] = 1 end
    T.eq(H.record(ns.Store.migrate(), state, "Hero-Home"), kind ~= "self")
  end
end)

T.test("standings_choose_latest_snapshot_per_outing_id", function()
  local db, state = ns.Store.migrate(), finished()
  state.members = { Bob = { kills = 2, deaths = 1, best = 2 } }
  H.record(db, state, "Alt-Home")
  state.endedAt, state.members.Bob = 170, { kills = 5, deaths = 2, best = 3 }
  H.record(db, state, "Hero-Home")
  T.eq(H.standings(db, 100), {
    { name = "Bob", kills = 5, deaths = 2, best = 3, outings = 1 },
    { name = "Hero-Home", kills = 1, deaths = 0, best = 1, outings = 1 },
  })
end)

T.test("standings_equal_end_uses_meName_tiebreak_in_any_order", function()
  for _, reverse in ipairs({ false, true }) do
    local db, state = ns.Store.migrate(), finished()
    H.record(db, state, "Zed-Home")
    H.record(db, state, "Amy-Home")
    if reverse then db.outingHistory[1], db.outingHistory[2] = db.outingHistory[2], db.outingHistory[1] end
    T.eq(H.standings(db), { { name = "Amy-Home", kills = 1, deaths = 0, best = 1, outings = 1 } })
  end
end)
