local _, ns = ...

ns.Data = ns.Data or {}

local Sounds = {}

-- Curated shortlists per alert kind. Each key must exist in SOUNDKIT on every
-- supported client; any missing key falls back to 8959 at runtime via
-- ns.Compat.playSound.
Sounds.LIST = {
  spree3 = {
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

for _, kind in ipairs({ "spree5", "spree10", "spree15" }) do
  Sounds.LIST[kind] = Sounds.LIST.spree3
end

-- This registry accepts plain data only. Never index tables with metatables:
-- even reading a field could otherwise execute an untrusted __index function.
Sounds.CATEGORIES = { "session.start", "task.acknowledge", "task.complete", "task.error",
  "input.required", "resource.limit", "user.spam", "session.end", "task.progress" }
Sounds.packs = {}
local packsByName, previous = {}, {}
local function plain(value) return type(value) == "table" and getmetatable(value) == nil end
local function text(value, cap)
  return type(value) == "string" and #value > 0 and #value <= cap and not value:find("[%c|]")
end
local function validName(value)
  return text(value, 64) and value:match("^[a-z0-9][a-z0-9_-]*$") ~= nil
end
local function validPath(path, name)
  if not text(path, 512) or path:find("..", 1, true) then return false end
  local prefix = "Interface\\AddOns\\TomeOfVengeance_Peon_" .. name .. "\\"
  if path:sub(1, #prefix) ~= prefix then return false end
  local rest = path:sub(#prefix + 1)
  if rest == "" or rest:sub(1, 1) == "\\" or rest:sub(-1) == "\\" or rest:find("\\\\", 1, true) then return false end
  for component in rest:gmatch("[^\\]+") do
    if component == "." or not component:match("^[a-zA-Z0-9._-]+$") then return false end
  end
  return rest:match("%.ogg$") ~= nil or rest:match("%.mp3$") ~= nil
end

function Sounds.loadPacks(registry, knownFile)
  Sounds.packs, packsByName, previous = {}, {}, {}
  if not plain(registry) then return end
  local examined = 0
  for i = 1, 50 do
    local source = registry[i]
    if plain(source) and validName(source.name) and text(source.display_name, 128)
      and (source.license == nil or text(source.license, 128)) and plain(source.categories)
      and not packsByName[source.name] then
      local pack = { name = source.name, display_name = source.display_name, license = source.license, categories = {} }
      local any, packExamined = false, 0
      for _, category in ipairs(Sounds.CATEGORIES) do
        local input = source.categories[category]
        local clips, paths = {}, {}
        if plain(input) then
          for j = 1, 500 do
            if examined >= 500 or packExamined >= 100 then break end
            local clip = input[j]
            if clip == nil then break end
            examined = examined + 1
            packExamined = packExamined + 1
            if plain(clip) and text(clip.label, 256) and validPath(clip.path, source.name) and not paths[clip.path] then
              local ok, known = true, true
              if knownFile then ok, known = pcall(knownFile, clip.path) end
              if ok and known then
                paths[clip.path] = true
                clips[#clips + 1] = { label = clip.label, path = clip.path }
              end
            end
          end
        end
        if #clips > 0 then pack.categories[category] = clips; any = true end
      end
      if any then
        Sounds.packs[#Sounds.packs + 1] = pack
        packsByName[pack.name] = pack
      end
    end
  end
end

local function peonClips(value)
  if not plain(value) or not validName(value.pack) then return end
  local pack = packsByName[value.pack]
  if not pack then return end
  if value.category ~= nil and value.path == nil and type(value.category) == "string" then
    return pack.categories[value.category], value.category
  elseif value.path ~= nil and value.category == nil and type(value.path) == "string" then
    for _, category in ipairs(Sounds.CATEGORIES) do
      for _, clip in ipairs(pack.categories[category] or {}) do
        if clip.path == value.path then return { clip } end
      end
    end
  end
end

function Sounds.peonPath(value, random)
  local clips, category = peonClips(value)
  if not clips then return end
  if not category then return clips[1].path end
  local id = value.pack .. ":" .. category
  local last = previous[id]
  local count = #clips
  local index = (random or math.random)(count > 1 and last and count - 1 or count)
  if count > 1 and last and index >= last then index = index + 1 end
  previous[id] = index
  return clips[index].path
end

function Sounds.same(a, b)
  if type(a) ~= "table" or type(b) ~= "table" then return a == b end
  return a.kind == b.kind and a.slot == b.slot and a.name == b.name
    and a.pack == b.pack and a.category == b.category and a.path == b.path
end

function Sounds.customPath(slot)
  return "Interface\\AddOns\\TomeOfVengeance_CustomSounds\\custom" .. slot .. ".ogg"
end

function Sounds.forKind(kind, settings)
  local list = Sounds.LIST[kind] or Sounds.LIST.nemesis
  local chosen = settings.sounds and settings.sounds[kind]
  if plain(chosen) then
    if chosen.kind == "peon" and peonClips(chosen) then return chosen, list[1].key end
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
