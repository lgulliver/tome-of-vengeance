local _, ns = ...

local Store = {}

Store.DEFAULTS = {
  version = 1,
  settings = {
    outingBoardOpacity = 90, outingBoardScale = 100, outingBoardLocked = false, outingBoardOnlyActive = true,
    outingBoard = {}, outingBoardEnabled = true, outingSummary = false,
    alerts = true, sound = true, nemesisThreshold = 3, minimap = true, plateMarkers = true,
    sounds = { unlock = "READY_CHECK", title = "PVP_THROUGH_QUEUE", nemesis = "RAID_WARNING" },
  },
  players = {}, races = {}, classes = {}, total = { kills = 0, deaths = 0 },
  titles = {}, ledger = {}, factionsSeen = {}, outing = {},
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

function Store.migrate(db)
  db = db or {}
  fillMissing(db, Store.DEFAULTS)
  db.version = 1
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
  db.outing.meName = me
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
