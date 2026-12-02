local _, ns = ...

ns.Data = ns.Data or {}

local Sounds = {}

-- Curated shortlists per alert kind. Each key must exist in SOUNDKIT on every
-- supported client; any missing key falls back to 8959 at runtime via
-- ns.Compat.playSound.
Sounds.LIST = {
  spree = {
    { key = "RAID_WARNING", label = "Raid warning" },
    { key = "PVP_THROUGH_QUEUE", label = "PvP queue ready" },
    { key = "READY_CHECK", label = "Ready check" },
  },
  unlock = {
    { key = "READY_CHECK", label = "Ready check" },
    { key = "UI_BATTLEGROUND_COUNTDOWN_FINISHED", label = "Battleground countdown" },
  },
  title = {
    { key = "PVP_THROUGH_QUEUE", label = "PvP queue ready" },
    { key = "RAID_WARNING", label = "Raid warning" },
  },
  nemesis = {
    { key = "RAID_WARNING", label = "Raid warning" },
    { key = "ALARM_CLOCK_WARNING_3", label = "Alarm clock" },
    { key = "READY_CHECK", label = "Ready check" },
  },
}

function Sounds.same(a, b)
  if type(a) ~= "table" or type(b) ~= "table" then return a == b end
  return a.kind == b.kind and a.slot == b.slot and a.name == b.name
end

function Sounds.customPath(slot)
  return "Interface\\AddOns\\TomeOfVengeance_CustomSounds\\custom" .. slot .. ".ogg"
end

function Sounds.forKind(kind, settings)
  local list = Sounds.LIST[kind] or Sounds.LIST.nemesis
  local chosen = settings.sounds and settings.sounds[kind]
  if type(chosen) == "table" then
    if chosen.kind == "custom" and type(chosen.slot) == "number" and chosen.slot >= 1
      and chosen.slot <= 5 and chosen.slot == math.floor(chosen.slot) then return chosen, list[1].key end
    if chosen.kind == "lsm" and type(chosen.name) == "string" and chosen.name ~= "" then return chosen, list[1].key end
  elseif chosen then
    for _, entry in ipairs(list) do
      if entry.key == chosen then return chosen, list[1].key end
    end
  end
  return list[1].key, list[1].key
end

ns.Data.Sounds = Sounds
