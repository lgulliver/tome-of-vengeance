local _, ns = ...

local Prune = { CAP = 2000, TARGET = 1800, AGE = 90 * 86400 }
ns.Prune = Prune

function Prune.run(db, now, protected)
  local count = 0
  for _ in pairs(db.players) do count = count + 1 end
  if count <= Prune.CAP then return 0 end

  local referenced, eligible = {}, {}
  for _, event in ipairs(db.ledger) do
    if event.guid then referenced[event.guid] = true end
  end
  for guid, rec in pairs(db.players) do
    local seen = rec.last and rec.last.t or 0
    if rec.kills + rec.deaths <= 1 and now - seen > Prune.AGE
      and not referenced[guid] and not (protected and protected[guid])
      and not ns.Nemesis.mark(rec, db.settings.nemesisThreshold) then
      eligible[#eligible + 1] = { guid = guid, t = seen }
    end
  end
  table.sort(eligible, function(a, b)
    if a.t ~= b.t then return a.t < b.t end
    return a.guid < b.guid
  end)

  local removed = math.min(count - Prune.TARGET, #eligible)
  for i = 1, removed do
    local guid = eligible[i].guid
    local rec = db.players[guid]
    if rec.guild then
      local key = ns.Guilds.key(rec.guild, rec.realm)
      local archive = db.guildArchive[key] or { kills = 0, deaths = 0, members = 0 }
      archive.kills = archive.kills + rec.kills
      archive.deaths = archive.deaths + rec.deaths
      archive.members = archive.members + 1
      for kind, counts in pairs(rec.ctx or {}) do
        archive.ctx = archive.ctx or {}
        local into = archive.ctx[kind] or { k = 0, d = 0 }
        into.k, into.d = into.k + (counts.k or 0), into.d + (counts.d or 0)
        archive.ctx[kind] = into
      end
      db.guildArchive[key] = archive
    end
    db.players[guid] = nil
  end
  return removed
end
