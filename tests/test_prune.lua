local ns, T = ...

local NOW = 10000000
local function database(count)
  local db = ns.Store.migrate({})
  for i = 1, count do
    db.players["P" .. i] = { kills = 1, deaths = 0, last = { t = i } }
  end
  return db
end
local function count(db)
  local n = 0
  for _ in pairs(db.players) do n = n + 1 end
  return n
end

T.test("under_cap_noop", function()
  local db = database(2000)
  T.eq(ns.Prune.run(db, NOW, {}), 0)
  T.eq(count(db), 2000)
end)

T.test("prunes_oldest_eligible_to_target", function()
  local db = database(2100)
  db.total = { kills = 2100, deaths = 8 }
  db.races.Orc = { kills = 7 }
  db.classes.WARRIOR = { kills = 6 }
  db.titles.Blooded = 10
  T.eq(ns.Prune.run(db, NOW, {}), 300)
  T.eq(count(db), 1800)
  for i = 1, 2100 do T.eq(db.players["P" .. i] ~= nil, i > 300) end
  T.eq(db.total, { kills = 2100, deaths = 8 })
  T.eq(db.races.Orc, { kills = 7 })
  T.eq(db.classes.WARRIOR, { kills = 6 })
  T.eq(db.titles.Blooded, 10)
  T.eq(ns.Prune.run(db, NOW, {}), 0)
end)

T.test("keeps_ineligible", function()
  local db = database(2100)
  for i = 1, 2094 do db.players["P" .. i].kills = 2 end
  db.players.P1.kills = 1
  db.players.P1.deaths = 1
  db.players.P2095.last.t = NOW - 90 * 86400
  db.players.P2096.last.t = NOW - 1
  db.ledger = { { guid = "P2097", kind = "kill" } }
  db.players.P2098.kills, db.players.P2098.deaths = 0, 1
  db.players.P2099.kills, db.players.P2099.deaths = 0, 3
  T.eq(ns.Prune.run(db, NOW, { P2100 = true }), 0)
  T.eq(count(db), 2100)
end)

T.test("archives_guild_totals", function()
  local db = database(2100)
  for _, rec in pairs(db.players) do
    rec.guild, rec.realm = "Vanguard", "Home"
    rec.ctx = { world = { k = rec.kills, d = rec.deaths }, battleground = { k = 0, d = 0 }, arena = { k = 0, d = 0 } }
  end
  db.guildArchive["Vanguard\tHome"] = { kills = 5, deaths = 2, members = 7 }
  local before = ns.Guilds.list(db)[1]
  T.eq(before.kills, 2105)
  T.eq(ns.Prune.run(db, NOW, {}), 300)
  local after = ns.Guilds.get(db, "Vanguard\tHome")
  T.eq({ after.kills, after.deaths }, { before.kills, before.deaths })
  T.eq(after.archived, 307)
  T.eq(after.ctx.world, before.ctx.world)
  T.eq(#after.members, 1800)
  T.eq(db.guildArchive["Vanguard\tHome"].members, 307)
end)

T.test("tolerates_partial_records", function()
  local db = database(2001)
  db.players.P1 = { kills = 1, deaths = 0 }
  db.players.P2 = { kills = 1, deaths = 0, guild = "Vanguard" }
  db.players.P3 = { kills = 0, deaths = 0, last = {} }
  T.eq(ns.Prune.run(db, NOW), 201)
  T.eq(db.players.P1, nil)
  T.eq(db.players.P2, nil)
  T.eq(db.players.P3, nil)
  T.eq(db.guildArchive["Vanguard\tUnknown realm"], { kills = 1, deaths = 0, members = 1 })
  T.eq(count(db), 1800)
end)
