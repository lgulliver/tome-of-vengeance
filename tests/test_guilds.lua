local ns, T = ...

local function database()
  return ns.Store.migrate({})
end

T.test("empty", function()
  T.eq(ns.Guilds.list(database()), {})
end)

T.test("skips_unguilded", function()
  local db = database()
  db.players.G1 = { name = "Solo", kills = 1, deaths = 0 }
  db.players.G2 = { guild = "Horde Pride", realm = "Silvermoon", kills = 2, deaths = 1 }
  local list = ns.Guilds.list(db)
  T.eq(#list, 1)
  T.eq(list[1].name, "Horde Pride")
end)

T.test("aggregates_members", function()
  local db = database()
  db.players.G1 = { name = "Zed", guild = "Horde Pride", realm = "Silvermoon", kills = 3, deaths = 0,
    ctx = { world = { k = 3, d = 0 } } }
  db.players.G2 = { name = "Amy", guild = "Horde Pride", realm = "Silvermoon", kills = 1, deaths = 2,
    ctx = { battleground = { k = 1, d = 2 } } }
  local group = ns.Guilds.list(db)[1]
  T.eq(group.kills, 4)
  T.eq(group.deaths, 2)
  T.eq(group.ctx, { world = { k = 3, d = 0 }, battleground = { k = 1, d = 2 }, arena = { k = 0, d = 0 } })
  T.eq(#group.members, 2)
  T.eq(group.members[1].guid, "G2")
  db.players.G1.kills = 4
  T.eq(ns.Guilds.list(db)[1].members[1].guid, "G1")
end)

T.test("same_name_other_realm", function()
  local db = database()
  db.players.G1 = { guild = "Vanguard", realm = "Ragnaros", kills = 0, deaths = 0 }
  db.players.G2 = { guild = "Vanguard", realm = "Kazzak", kills = 0, deaths = 0 }
  local list = ns.Guilds.list(db)
  T.eq(#list, 2)
  T.ok(list[1].key ~= list[2].key)
  T.eq({ list[1].realm, list[2].realm }, { "Kazzak", "Ragnaros" })
  T.eq(ns.Guilds.key("Vanguard", "Kazzak"), "Vanguard\tKazzak")
end)

T.test("missing_realm", function()
  local db = database()
  db.players.G1 = { guild = "Vanguard", kills = 0, deaths = 0 }
  local group = ns.Guilds.list(db)[1]
  T.eq(group.realm, "Unknown realm")
  T.eq(group.key, ns.Guilds.key("Vanguard"))
  T.eq(group.ctx.world, { k = 0, d = 0 })
end)

T.test("sorted", function()
  local db = database()
  db.players.G1 = { guild = "Zed", kills = 2, deaths = 3 }
  db.players.G2 = { guild = "Bob", kills = 4, deaths = 1 }
  db.players.G3 = { guild = "Top", kills = 0, deaths = 9 }
  db.players.G4 = { guild = "Amy", kills = 4, deaths = 1 }
  local list = ns.Guilds.list(db)
  T.eq({ list[1].name, list[2].name, list[3].name, list[4].name }, { "Top", "Amy", "Bob", "Zed" })
end)

T.test("get_unknown", function()
  local db = database()
  T.eq(ns.Guilds.get(db, "nope"), nil)
  db.players.G1 = { guild = "Vanguard", kills = 1, deaths = 0 }
  local group = ns.Guilds.list(db)[1]
  T.eq(ns.Guilds.get(db, group.key), group)
  T.eq(ns.Guilds.get(db, "nope"), nil)
end)

T.test("no_db_writes", function()
  local db = database()
  db.players.G1 = { name = "Amy", guild = "Vanguard", kills = 1, deaths = 0 }
  local function copy(value)
    if type(value) ~= "table" then return value end
    local result = {}
    for k, v in pairs(value) do result[k] = copy(v) end
    return result
  end
  local before = copy(db)
  ns.Guilds.list(db)
  ns.Guilds.get(db, ns.Guilds.key("Vanguard"))
  T.eq(db, before)
  T.eq(db.guilds, nil)
end)

T.test("archive_only_guild_listed", function()
  local db = database()
  T.eq(db.guildArchive, {})
  db.guildArchive["Vanguard\tHome"] = { kills = 12, deaths = 3, members = 15 }
  db.guildArchive["Vanguard\tAway"] = { kills = 2, deaths = 0, members = 2 }
  local list = ns.Guilds.list(db)
  T.eq(#list, 2)
  local group = ns.Guilds.get(db, "Vanguard\tHome")
  T.eq({ group.name, group.realm, group.kills, group.deaths, group.archived },
    { "Vanguard", "Home", 12, 3, 15 })
  T.eq(group.members, {})
  T.eq(list[1].key, group.key)
  T.eq(db.guildArchive["Vanguard\tHome"], { kills = 12, deaths = 3, members = 15 })
end)
