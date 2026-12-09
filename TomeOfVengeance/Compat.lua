local _, ns = ...

local C_Secrets_HasSecretRestrictions = C_Secrets and C_Secrets.HasSecretRestrictions
local C_ChatInfo_RegisterAddonMessagePrefix = C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix
local C_ChatInfo_SendAddonMessage = C_ChatInfo and C_ChatInfo.SendAddonMessage
local registerSuccess = Enum and Enum.RegisterAddonMessagePrefixResult and Enum.RegisterAddonMessagePrefixResult.Success
local sendSuccess = Enum and Enum.SendAddonMessageResult and Enum.SendAddonMessageResult.Success
local WOW_PROJECT_ID = WOW_PROJECT_ID
local WOW_PROJECT_MAINLINE = WOW_PROJECT_MAINLINE
local GetClientDisplayExpansionLevel = GetClientDisplayExpansionLevel
local GetBuildInfo = GetBuildInfo
local UnitGUID = UnitGUID
local UnitName = UnitName
local GetRealmName = GetRealmName
local UnitFactionGroup = UnitFactionGroup
local GetPlayerInfoByGUID = GetPlayerInfoByGUID
local UnitIsVisible = UnitIsVisible
local UnitLevel = UnitLevel
local GetGuildInfo = GetGuildInfo
local IsInInstance = IsInInstance
local GetRealZoneText = GetRealZoneText
local GetSubZoneText = GetSubZoneText
local time = time
local GetTime = GetTime
local issecretvalue = issecretvalue
local PlaySoundFile = PlaySoundFile
local C_UIFileAsset = C_UIFileAsset
local IsKnownFile = C_UIFileAsset and C_UIFileAsset.IsKnownFile
local LibStub = LibStub
local LSM = LibStub and LibStub("LibSharedMedia-3.0", true)
local PlaySound = PlaySound
local SOUNDKIT = SOUNDKIT
local CombatLogGetCurrentEventInfo = CombatLogGetCurrentEventInfo
local IsInGroup = IsInGroup
local IsInRaid = IsInRaid
local LE_PARTY_CATEGORY_HOME = LE_PARTY_CATEGORY_HOME
local LE_PARTY_CATEGORY_INSTANCE = LE_PARTY_CATEGORY_INSTANCE
local GetNumGroupMembers = GetNumGroupMembers
local UnitIsInMyGuild = UnitIsInMyGuild
local UnitIsGroupLeader = UnitIsGroupLeader
local UnitIsGroupAssistant = UnitIsGroupAssistant
local GetServerTime = GetServerTime
local GetNormalizedRealmName = GetNormalizedRealmName
local GetPVPSessionStats = GetPVPSessionStats
local C_PvP = C_PvP
local GetNumBattlefieldScores = GetNumBattlefieldScores
local GetBattlefieldScore = GetBattlefieldScore
local RequestBattlefieldScoreData = RequestBattlefieldScoreData

local globals = _G

local Compat = {}
ns.Compat = Compat

function Compat.isRetail()
  return WOW_PROJECT_ID ~= nil and WOW_PROJECT_MAINLINE ~= nil and WOW_PROJECT_ID == WOW_PROJECT_MAINLINE
end

function Compat.isForever()
  return GetBuildInfo ~= nil and select(4, GetBuildInfo()) == 16001
end

function Compat.expansion()
  if GetClientDisplayExpansionLevel then return GetClientDisplayExpansionLevel() end
  local interface = GetBuildInfo and select(4, GetBuildInfo()) or 10000
  if interface == 16001 then return 0 end
  return math.max(0, math.floor(interface / 10000) - 1)
end

function Compat.playerGUID()
  return UnitGUID and UnitGUID("player")
end

-- Midnight-engine clients (Retail 12.x, Forever) forbid addons from registering
-- the combat log; trying raises the "blocked from an action" popup even under pcall.
function Compat.combatLogAllowed()
  if C_Secrets_HasSecretRestrictions then
    local ok, restricted = pcall(C_Secrets_HasSecretRestrictions)
    if not ok or restricted then return false end
  end
  return CombatLogGetCurrentEventInfo ~= nil
end

function Compat.isSecret(value)
  return issecretvalue and issecretvalue(value) or false
end

-- Session honorable kills; nil where the client lacks or hides the counter.
function Compat.honorableKills()
  if not GetPVPSessionStats then return end
  local ok, kills = pcall(GetPVPSessionStats)
  if ok and not Compat.isSecret(kills) and type(kills) == "number" then return kills end
end

local function scoreboardBlows(guid)
  if C_PvP and C_PvP.GetScoreInfoByPlayerGuid and guid then
    local ok, info = pcall(C_PvP.GetScoreInfoByPlayerGuid, guid)
    if ok and type(info) == "table" then return info.killingBlows end
  end
  if not GetNumBattlefieldScores then return end
  local ok, count = pcall(GetNumBattlefieldScores)
  if not ok or Compat.isSecret(count) or type(count) ~= "number" then return end
  local me = UnitName and UnitName("player")
  for i = 1, count do
    if C_PvP and C_PvP.GetScoreInfo then
      local found, info = pcall(C_PvP.GetScoreInfo, i)
      if found and type(info) == "table" and not Compat.isSecret(info.guid) and info.guid == guid then
        return info.killingBlows
      end
    elseif GetBattlefieldScore then
      local found, name, blows = pcall(GetBattlefieldScore, i)
      if found and not Compat.isSecret(name) and not Compat.isSecret(me) and name == me then return blows end
    end
  end
end

function Compat.inBattleground()
  if not IsInInstance then return false end
  local _, instance = IsInInstance()
  return instance == "pvp"
end

-- Your battleground scoreboard killing blows; nil outside battlegrounds or when hidden.
function Compat.killingBlows()
  if not Compat.inBattleground() then return end
  local blows = scoreboardBlows(Compat.playerGUID())
  if not Compat.isSecret(blows) and type(blows) == "number" then return blows end
end

-- Saves a screenshot to the client's Screenshots folder; false where unavailable.
function Compat.screenshot()
  if not Screenshot then return false end
  return (pcall(Screenshot))
end

function Compat.requestScores()
  if RequestBattlefieldScoreData then pcall(RequestBattlefieldScoreData) end
end

function Compat.who(guid, fallbackName)
  local who = { guid = guid }
  if fallbackName then
    who.name, who.realm = fallbackName:match("^([^-]+)%-(.+)$")
    who.name = who.name or fallbackName
  end
  if GetPlayerInfoByGUID then
    local className, classFile, raceName, raceFile, _, name, realm = GetPlayerInfoByGUID(guid)
    who.className, who.classFile = className, classFile
    who.raceName, who.raceFile = raceName, raceFile
    who.name = name or who.name
    if realm and realm ~= "" then who.realm = realm end
    local race = ns.Roster.race(raceFile)
    if race then who.raceID, who.faction = race.raceID, race.faction end
  end
  return who
end

function Compat.enrich(who, unit)
  if not UnitIsVisible or not UnitIsVisible(unit) then return end
  if UnitLevel then who.level = UnitLevel(unit) end
  if GetGuildInfo then who.guild = GetGuildInfo(unit) end
end

function Compat.context()
  local _, instance = nil, nil
  if IsInInstance then _, instance = IsInInstance() end
  local name, realm
  if UnitName then name, realm = UnitName("player") end
  if not realm or realm == "" then realm = GetRealmName and GetRealmName() end
  return {
    now = time and time() or 0, clock = GetTime and GetTime() or 0,
    kind = instance == "arena" and "arena" or instance == "pvp" and "battleground" or "world",
    zone = GetRealZoneText and GetRealZoneText() or "",
    subzone = GetSubZoneText and GetSubZoneText() or "",
    char = ns.Store.charKey(name or "", realm or ""),
    faction = UnitFactionGroup and UnitFactionGroup("player"),
  }
end

function Compat.loadSoundPacks()
  ns.Data.Sounds.loadPacks(rawget(globals, "TomeOfVengeancePacks"), IsKnownFile)
end

function Compat.soundDisplayName(value)
  return (value:gsub("|", "||"))
end

function Compat.soundChoices(kind)
  local choices = {}
  for _, entry in ipairs(ns.Data.Sounds.LIST[kind] or ns.Data.Sounds.LIST.nemesis) do
    choices[#choices + 1] = { key = entry.key, label = entry.label, group = "Built-in" }
  end
  if not PlaySoundFile then return choices end
  for slot = 1, 5 do
    if not IsKnownFile or IsKnownFile(ns.Data.Sounds.customPath(slot)) then
      choices[#choices + 1] = { key = { kind = "custom", slot = slot }, label = "Custom " .. slot, group = "Custom" }
    end
  end
  for _, pack in ipairs(ns.Data.Sounds.packs) do
    for _, category in ipairs(ns.Data.Sounds.CATEGORIES) do
      local clips = pack.categories[category]
      if clips then
        choices[#choices + 1] = { key = { kind = "peon", pack = pack.name, category = category },
          label = "Random: " .. category, group = Compat.soundDisplayName(pack.display_name) }
        for _, clip in ipairs(clips) do
          choices[#choices + 1] = { key = { kind = "peon", pack = pack.name, path = clip.path },
            label = Compat.soundDisplayName(clip.label), group = Compat.soundDisplayName(pack.display_name) }
        end
      end
    end
  end
  if LSM then
    for _, name in ipairs(LSM:List("sound")) do
      if name ~= "None" then
        choices[#choices + 1] = { key = { kind = "lsm", name = name }, label = Compat.soundDisplayName(name), group = "Installed packs" }
      end
    end
  end
  return choices
end

function Compat.watchSounds(owner, refresh)
  if LSM then
    LSM.RegisterCallback(owner, "LibSharedMedia_Registered", function(_, mediaType)
      if mediaType == "sound" then refresh() end
    end)
  end
end

function Compat.playSound(value, fallback)
  local key, path = value
  if type(value) == "table" then
    key = fallback or "RAID_WARNING"
    if value.kind == "custom" then path = ns.Data.Sounds.customPath(value.slot)
    elseif value.kind == "peon" then path = ns.Data.Sounds.peonPath(value)
    elseif value.kind == "lsm" and LSM and LSM:IsValid("sound", value.name) then
      path = LSM:Fetch("sound", value.name, true)
    end
  end
  if path and PlaySoundFile then
    local ok, played = pcall(PlaySoundFile, path, "Master")
    if ok and played then return true end
    if value.kind == "custom" then
      return false, "custom" .. value.slot .. ".ogg not found in TomeOfVengeance_CustomSounds"
    end
  end
  local ok = pcall(function()
    if PlaySound then PlaySound(SOUNDKIT and SOUNDKIT[key] or 8959, "Master") end
  end)
  return ok
end

local function home() return LE_PARTY_CATEGORY_HOME or 1 end

function Compat.groupChannel()
  if IsInRaid and IsInRaid(home()) then return "RAID" end
  if IsInGroup and IsInGroup(home()) then return "PARTY" end
end

function Compat.normalizeName(name)
  if type(name) ~= "string" or Compat.isSecret(name) then return end
  if not name:find("-", 1, true) then
    local realm = GetNormalizedRealmName and GetNormalizedRealmName() or GetRealmName and GetRealmName() or ""
    name = name .. "-" .. realm
  end
  return (name:gsub("%s", ""))
end

local function unitName(unit)
  if not UnitName then return end
  local name, realm = UnitName(unit)
  if not name or Compat.isSecret(name) or Compat.isSecret(realm) then return end
  return Compat.normalizeName(name .. (realm and realm ~= "" and ("-" .. realm) or ""))
end

function Compat.me() return unitName("player") end
function Compat.outingTime() return GetServerTime and GetServerTime() or time and time() or 0 end

function Compat.registerOutingPrefix()
  if not C_ChatInfo_RegisterAddonMessagePrefix then return false end
  local ok, result = pcall(C_ChatInfo_RegisterAddonMessagePrefix, ns.Outing.PREFIX)
  if not ok or result == false then return false end
  local success = registerSuccess
  return type(result) ~= "number" or (success ~= nil and result == success) or false
end

-- Bind signatures to the normalized wire identity, including short local senders.
function Compat.encodeOuting(msg)
  return ns.Outing.encode(msg, Compat.me())
end

function Compat.decodeOuting(text, sender)
  return ns.Outing.decode(text, Compat.normalizeName(sender))
end

function Compat.sendOuting(text)
  local channel = Compat.groupChannel()
  if not channel or not text or not C_ChatInfo_SendAddonMessage then return false end
  local ok, result = pcall(C_ChatInfo_SendAddonMessage, ns.Outing.PREFIX, text, channel)
  if not ok or result == false then return false end
  local success = sendSuccess
  return type(result) ~= "number" or (success ~= nil and result == success) or false
end

function Compat.senderAuth(sender)
  local auth = { guild = false, leader = false }
  local channel = Compat.groupChannel()
  sender = Compat.normalizeName(sender)
  if not channel or not sender then return auth end
  -- Instance rosters can shadow home raid/party unit tokens. Do not infer home
  -- membership or assistant rank from that roster; heartbeat heals on return.
  local shadowed = IsInGroup and IsInGroup(LE_PARTY_CATEGORY_INSTANCE or 2)
  if shadowed and sender ~= Compat.me() then return auth end
  local function inspect(unit)
    if unitName(unit) ~= sender then return false end
    auth.guild = UnitIsInMyGuild and not not UnitIsInMyGuild(unit) or false
    auth.leader = (UnitIsGroupLeader and not not UnitIsGroupLeader(unit, home()))
      or (not shadowed and channel == "RAID" and UnitIsGroupAssistant and not not UnitIsGroupAssistant(unit)) or false
    return true
  end
  if inspect("player") then return auth end
  local count = GetNumGroupMembers and GetNumGroupMembers(home()) or 0
  for i = 1, channel == "RAID" and count or math.max(0, count - 1) do
    if inspect((channel == "RAID" and "raid" or "party") .. i) then return auth end
  end
  return auth
end
