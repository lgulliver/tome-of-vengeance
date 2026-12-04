local _, ns = ...

local Plates = {}
ns.UI.Plates = Plates
local markers, units = {}, {}
local icons = {
  grudge = { "Interface\\Icons\\INV_BannerPVP_01", 18 },
  killer = { "Interface\\Icons\\Ability_DualWield", 16 },
  nemesis = { "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8", 20 },
}

local function supports(object, methods)
  if not object then return false end
  for _, method in ipairs(methods) do
    if type(object[method]) ~= "function" then return false end
  end
  return true
end

local frameMethods = { "Hide", "Show", "SetSize", "SetPoint", "CreateTexture" }
local textureMethods = { "Hide", "Show", "SetSize", "SetPoint", "SetTexture" }

local function hide(marker)
  if marker and type(marker.frame.Hide) == "function" then marker.frame:Hide() end
end

local function create(plate)
  if type(CreateFrame) ~= "function" then return end
  -- Never parent regions to protected nameplates; only anchor our own frame.
  local frame = CreateFrame("Frame", nil, UIParent)
  local marker = { frame = frame }
  -- Cache incomplete markers too: unsupported clients must not leak frames on refresh.
  markers[plate] = marker
  if type(frame.Hide) == "function" then frame:Hide() end
  if not supports(frame, frameMethods) then return end
  local texture = frame:CreateTexture(nil, "OVERLAY")
  marker.texture = texture
  if not supports(texture, textureMethods) then return end
  frame:SetPoint("RIGHT", plate, "LEFT", -4, 0)
  texture:SetPoint("CENTER", frame, "CENTER", 0, 0)
  if type(frame.EnableMouse) == "function" then frame:EnableMouse(false) end
  if type(frame.SetFrameStrata) == "function" then frame:SetFrameStrata("HIGH") end
  return marker
end

function Plates.hide(unit)
  if ns.Compat.isSecret(unit) or not unit then return end
  hide(units[unit])
  units[unit] = nil
end

-- Returns why no marker was shown, or "shown <kind>"; /tov debug prints it.
function Plates.show(unit)
  if ns.Compat.isSecret(unit) or not unit then return "no unit" end
  Plates.hide(unit)
  local db = ns.App and ns.App.db
  if not db or not db.settings.plateMarkers then return "markers off" end
  if not C_NamePlate or type(C_NamePlate.GetNamePlateForUnit) ~= "function"
    or type(UnitGUID) ~= "function" or type(UnitIsPlayer) ~= "function"
    or type(UnitCanAttack) ~= "function" then return "missing API" end
  local guid = UnitGUID(unit)
  if ns.Compat.isSecret(guid) then return "secret GUID" end
  if not guid then return "no GUID" end
  local player, hostile = UnitIsPlayer(unit), UnitCanAttack("player", unit)
  if ns.Compat.isSecret(player) or ns.Compat.isSecret(hostile) then return "secret player/hostile" end
  if not player or not hostile then return "not a hostile player" end
  local plate = C_NamePlate.GetNamePlateForUnit(unit)
  if not plate then return "no plate" end
  -- Anchoring to a forbidden plate raises an error; leave those alone.
  if plate.IsForbidden and plate:IsForbidden() then return "forbidden plate" end
  local marker = markers[plate]
  hide(marker)
  local rec = db.players[guid]
  local kind = ns.Nemesis.mark(rec, db.settings.nemesisThreshold)
  if not kind and ns.App.grudgeState then
    local state = ns.App.grudgeState()
    if state.open[guid] then kind = "grudge" end
  end
  if not kind then
    return rec and ("no mark (" .. rec.kills .. " kills, " .. rec.deaths .. " deaths)") or "not in the Tome"
  end
  marker = marker or create(plate)
  if not marker or not supports(marker.frame, frameMethods) or not supports(marker.texture, textureMethods) then
    return "marker unsupported"
  end
  if marker.unit then units[marker.unit] = nil end
  marker.unit, units[unit] = unit, marker
  local icon = icons[kind]
  marker.frame:SetSize(icon[2], icon[2])
  marker.texture:SetSize(icon[2], icon[2])
  marker.texture:SetTexture(icon[1])
  marker.texture:Show()
  marker.frame:Show()
  return "shown " .. kind
end

function Plates.refresh()
  for _, marker in pairs(markers) do hide(marker) end
  local db = ns.App and ns.App.db
  if not db or not db.settings.plateMarkers then return end
  if C_NamePlate and type(C_NamePlate.GetNamePlates) == "function" then
    for _, plate in pairs(C_NamePlate.GetNamePlates() or {}) do
      Plates.show(plate.namePlateUnitToken)
    end
  else
    -- Removal events and setting changes still work without enumeration.
    for unit in pairs(units) do Plates.show(unit) end
  end
end
