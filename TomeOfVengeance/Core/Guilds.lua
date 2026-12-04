local _, ns = ...

local Guilds = {}
ns.Guilds = Guilds

function Guilds.key(guild, realm)
  return guild .. "\t" .. (realm or "Unknown realm")
end

function Guilds.list(db)
  local groups, list = {}, {}
  local function groupFor(key, name, realm)
    local group = groups[key]
    if not group then
      group = { key = key, name = name, realm = realm or "Unknown realm", kills = 0, deaths = 0,
        archived = 0,
        ctx = { world = { k = 0, d = 0 }, battleground = { k = 0, d = 0 }, arena = { k = 0, d = 0 } },
        members = {} }
      groups[key] = group
      list[#list + 1] = group
    end
    return group
  end
  for key, archive in pairs(db.guildArchive or {}) do
    local name, realm = key:match("^(.-)\t(.*)$")
    local group = groupFor(key, name, realm)
    group.kills, group.deaths, group.archived = archive.kills, archive.deaths, archive.members
    for kind, counts in pairs(group.ctx) do
      local source = archive.ctx and archive.ctx[kind]
      if source then counts.k, counts.d = source.k, source.d end
    end
  end
  for guid, rec in pairs(db.players) do
    if rec.guild then
      local group = groupFor(Guilds.key(rec.guild, rec.realm), rec.guild, rec.realm)
      group.kills = group.kills + rec.kills
      group.deaths = group.deaths + rec.deaths
      for kind, counts in pairs(group.ctx) do
        local source = rec.ctx and rec.ctx[kind]
        if source then
          counts.k = counts.k + source.k
          counts.d = counts.d + source.d
        end
      end
      -- Add navigation identity without changing the saved player record.
      local member = {}
      for field, value in pairs(rec) do member[field] = value end
      member.guid = guid
      group.members[#group.members + 1] = member
    end
  end
  for _, group in ipairs(list) do
    table.sort(group.members, function(a, b)
      local at, bt = a.kills + a.deaths, b.kills + b.deaths
      if at ~= bt then return at > bt end
      return (a.name or "") < (b.name or "")
    end)
  end
  table.sort(list, function(a, b)
    local at, bt = a.kills + a.deaths, b.kills + b.deaths
    if at ~= bt then return at > bt end
    if a.kills ~= b.kills then return a.kills > b.kills end
    if a.name ~= b.name then return a.name < b.name end
    return a.realm < b.realm
  end)
  return list
end

function Guilds.get(db, key)
  for _, group in ipairs(Guilds.list(db)) do
    if group.key == key then return group end
  end
end
