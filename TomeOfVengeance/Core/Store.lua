local _, ns = ...

local Store = {}

Store.DEFAULTS = {
  version = 5,
  bestSpree = 0,
  settings = {
    outingBoardOpacity = 90, outingBoardScale = 100, outingBoardLocked = false, outingBoardOnlyActive = true,
    killFeed = true, spreeAnnounce = true, outingBoard = {}, outingBoardEnabled = true, outingSummary = false,
    alerts = true, sound = true, nemesisThreshold = 3, minimap = true, plateMarkers = true, killScreenshot = false,
    sounds = { unlock = "READY_CHECK", title = "PVP_THROUGH_QUEUE", nemesis = "RAID_WARNING", spree3 = "RAID_WARNING",
      spree5 = "RAID_WARNING", spree10 = "RAID_WARNING", spree15 = "RAID_WARNING" },
  },
  players = {}, races = {}, classes = {}, total = { kills = 0, deaths = 0 },
  titles = {}, ledger = {}, zones = {}, guildArchive = {}, factionsSeen = {}, outing = {}, outingHistory = {},
}

local function fillMissing(target, defaults)
  for key, value in pairs(defaults) do
    if target[key] == nil then
      if type(value) == "table" then
        target[key] = {}
        fillMissing(target[key], value)
      else
        target[key] = value
      end
    elseif type(target[key]) == "table" and type(value) == "table" then
      fillMissing(target[key], value)
    end
  end
end

-- Version 1 counted one death per PLAYER_DEAD event, and the client can fire it
-- twice per death. The ledger still holds the evidence for the latest events.
local DUPLICATE_WINDOW = 5

local function lower(counts, field)
  if counts and type(counts[field]) == "number" and counts[field] > 0 then counts[field] = counts[field] - 1 end
end

local function dropDuplicateDeaths(db)
  local kept, lastDeath = {}, {}
  for _, event in ipairs(db.ledger) do
    local previous = event.kind == "death" and lastDeath[event.guid]
    if previous and type(event.t) == "number" and type(previous.t) == "number"
      and event.t - previous.t <= DUPLICATE_WINDOW then
      lower(db.total, "deaths")
      local rec = db.players[event.guid]
      if rec then
        lower(rec, "deaths")
        lower(rec.ctx and rec.ctx[event.ctxKind], "d")
        -- The ledger doesn't say which character died; only fix an unambiguous one.
        local only, count = nil, 0
        for _, char in pairs(rec.chars or {}) do only, count = char, count + 1 end
        if count == 1 then lower(only, "d") end
        lower(rec.raceFile and db.races[rec.raceFile], "deaths")
        lower(rec.classFile and db.classes[rec.classFile], "deaths")
      end
    else
      kept[#kept + 1] = event
      if event.kind == "death" then lastDeath[event.guid] = event end
    end
  end
  db.ledger = kept
end

-- Kills on a race missing from Data/Races (e.g. Forever's Skyborne)
-- were kept per player but never tallied; rebuild only races with no tally yet.
local function backfillRaces(db)
  local found = {}
  for _, rec in pairs(db.players) do
    local file = rec.raceFile
    if file and db.races[file] == nil and ns.Roster.race(file) then
      local counts = found[file] or { kills = 0, deaths = 0 }
      found[file] = counts
      counts.kills = counts.kills + (tonumber(rec.kills) or 0)
      counts.deaths = counts.deaths + (tonumber(rec.deaths) or 0)
      local first = rec.first and rec.first.t
      if (tonumber(rec.kills) or 0) > 0 and type(first) == "number"
        and (counts.unlockedAt == nil or first < counts.unlockedAt) then
        counts.unlockedAt = first
      end
    end
  end
  for file, counts in pairs(found) do
    if counts.kills > 0 or counts.deaths > 0 then db.races[file] = counts end
  end
end

function Store.migrate(db)
  db = db or {}
  local version = db.version
  fillMissing(db, Store.DEFAULTS)
  if version ~= nil and version < 2 then dropDuplicateDeaths(db) end
  if version ~= nil and version < 3 then
    db.zones = {}
    for _, event in ipairs(db.ledger) do
      if event.kind == "kill" or event.kind == "death" then
        ns.Hotspots.add(db, event.zone, nil, event.kind == "kill" and "k" or "d", event.t)
      end
    end
  end
  if version == nil or version < 4 then
    local sounds = db.settings.sounds
    if sounds.spree ~= nil then
      for _, kind in ipairs({ "spree3", "spree5", "spree10", "spree15" }) do
        local choice = sounds.spree
        if type(choice) == "table" then
          choice = {}
          for key, value in pairs(sounds.spree) do choice[key] = value end
        end
        sounds[kind] = choice
      end
      sounds.spree = nil
    end
  end
  if version ~= nil and version < 5 then backfillRaces(db) end
  db.version = 5
  return db
end

-- SavedVariables are account-wide; each character owns its participation/tally.
function Store.outingFor(db, me)
  local current = db.outing
  if current.meName and current.meName ~= me then
    db.outingByCharacter = db.outingByCharacter or {}
    db.outingByCharacter[current.meName] = current
    db.outing = db.outingByCharacter[me] or {}
    db.outingByCharacter[me] = nil
  end
  -- Character binding on sealed snapshots is verified before glue sets it.
  if db.outing.seal == nil then db.outing.meName = me end
  return db.outing
end

local identityFields = { "name", "realm", "raceFile", "raceID", "classFile", "faction", "level", "guild" }

function Store.player(db, who, ctx)
  local rec = db.players[who.guid]
  if not rec then
    rec = {
      kills = 0, deaths = 0,
      ctx = { world = { k = 0, d = 0 }, battleground = { k = 0, d = 0 }, arena = { k = 0, d = 0 } },
      chars = {}, first = { t = ctx.now, zone = ctx.zone },
    }
    db.players[who.guid] = rec
  end
  for _, key in ipairs(identityFields) do
    if who[key] ~= nil then rec[key] = who[key] end
  end
  rec.last = { t = ctx.now, zone = ctx.zone }
  return rec
end

function Store.charKey(name, realm)
  return name .. "-" .. realm
end

ns.Store = Store
