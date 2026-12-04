local ns, T = ...

T.test("empty_query_matches", function()
  T.ok(ns.Search.matches(nil))
  T.ok(ns.Search.matches(""))
  T.ok(ns.Search.matches("", "Foe"))
end)

T.test("case_insensitive", function()
  T.ok(ns.Search.matches("rIdE", "Foe", "Horde Pride", "Home"))
  T.ok(not ns.Search.matches("missing", "Foe", "Horde Pride"))
end)

T.test("pattern_chars_literal", function()
  T.ok(ns.Search.matches("a%[-", "prefix A%[- suffix"))
  T.ok(not ns.Search.matches("a%[-", "anything"))
  for _, query in ipairs({ "%", "[", "-" }) do
    T.ok(ns.Search.matches(query, "a%[-"))
    T.ok(not ns.Search.matches(query, "abc"))
  end
end)

T.test("nil_fields_ignored", function()
  T.ok(ns.Search.matches("home", nil, 4, false, {}, "Home", nil))
  T.ok(not ns.Search.matches("home", nil, 4, false, {}))
end)

T.test("players_searches_all_foes_limit_and_order", function()
  local db = ns.Store.migrate({})
  db.players.A = { name = "Amy", kills = 1, deaths = 0, guild = "Pride", last = { t = 10 } }
  db.players.B = { name = "Bob", kills = 1, deaths = 2, realm = "Pride" }
  db.players.C = { name = "Pride Zed", kills = 3, deaths = 0 }
  db.players.D = { name = "Other", kills = 50, deaths = 0 }
  db.players.E = {}
  local rows = ns.Search.players(db, "PRIDE", 2)
  T.eq({ rows[1].guid, rows[2].guid, #rows }, { "B", "C", 2 })
  T.eq(#ns.Search.players(db, "pride"), 3)
  T.eq(ns.Search.players(db, "absent"), {})
  T.eq(ns.Search.players(db, "", 0), {})
  rows = ns.Search.players(db, "amy")
  T.eq(rows[1].guid, "A")
  rows[1].last.t, rows[1].kills = 99, 99
  T.eq(db.players.A.last.t, 10)
  T.eq(db.players.A.kills, 1)
  T.eq(db.players.A.guid, nil)
  for i = 1, 110 do db.players["F" .. i] = { name = "Foe", kills = i, deaths = 0 } end
  rows = ns.Search.players(db, "foe")
  T.eq(#rows, 100)
  T.eq(rows[1].kills, 110)
  T.eq(rows[100].kills, 11)
  T.eq(#ns.Search.players(db, ""), 100)
end)

T.test("players_copy_only_selected_survivors", function()
  local db = { players = {} }
  for _, guid in ipairs({ "A", "B", "C", "D" }) do
    db.players[guid] = { name = "Foe", kills = 1, last = { t = 10 } }
  end
  local copy, copied = ns.CoreUtil.copy, 0
  ns.CoreUtil.copy = function(value)
    for _, rec in pairs(db.players) do if value == rec then copied = copied + 1 end end
    return copy(value)
  end
  local ok, rows = pcall(ns.Search.players, db, "foe", 2)
  ns.CoreUtil.copy = copy
  T.ok(ok, rows)
  T.eq(copied, 2)
  T.eq({ rows[1].guid, rows[2].guid }, { "A", "B" })
  rows[1].last.t = 99
  T.eq(db.players.A.last.t, 10)
end)
