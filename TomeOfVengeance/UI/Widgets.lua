local _, ns = ...

local Theme = ns.UI.Theme
local W = {}
local function region(parent, kind) return ns.UI.Book.region(parent, kind) end
local function text(parent, value, y, size, color) return ns.UI.Book.text(parent, value, y, size, color) end

local function ownRealm()
  return (ns.Compat.me() or ""):match("^[^-]+%-(.+)$")
end

function W.realm(realm) return ns.Display.realm(realm, ownRealm()) end
function W.name(name, realm) return ns.Display.name(name, realm, ownRealm()) end
function W.realmLine(realm, detail)
  local shown = W.realm(realm)
  return (shown ~= "" and (shown .. " · ") or "") .. detail
end

function W.inset(host)
  local fill = region(host, "Texture")
  fill:SetAllPoints()
  fill:SetColorTexture(unpack(Theme.INSET))
  return fill
end

function W.heading(host, value, y)
  text(host, value:upper(), y, 12, Theme.HEADING)
  local line = region(host, "Texture")
  line:SetPoint("TOPLEFT", host, "TOPLEFT", 12, y - 21)
  line:SetSize(host:GetWidth() - 24, 1)
  line:SetColorTexture(unpack(Theme.EDGE))
  return y - 34
end

function W.tiles(host, y, entries)
  host.tiles = {}
  local width = (host:GetWidth() - 24 - (#entries - 1) * 8) / #entries
  for i, entry in ipairs(entries) do
    local tile = region(host, "Frame")
    tile:SetSize(width, 72)
    tile:SetPoint("TOPLEFT", host, "TOPLEFT", 12 + (i - 1) * (width + 8), y)
    W.inset(tile)
    tile.value = text(tile, tostring(entry.value), -9, 24, entry.color or Theme.TEXT)
    tile.label = text(tile, entry.label:upper(), -46, 12, Theme.MUTED)
    tile.label:ClearAllPoints()
    tile.label:SetPoint("TOPLEFT", tile, "TOPLEFT", 4, -46)
    tile.label:SetSize(width - 8, 18)
    tile.label:SetWordWrap(false)
    tile.label:SetJustifyH("CENTER")
    tile.value:SetJustifyH("CENTER")
    tile.value:SetWordWrap(false)
    host.tiles[i] = tile
  end
  return y - 88
end

function W.classColor(key)
  local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[key]
  return c and { c.r, c.g, c.b } or Theme.TEXT
end

function W.classIcon(key)
  local coords = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[key]
  if coords then return { texture = Theme.media.classIcons, coords = coords } end
end

function W.raceIcon(key)
  if not key then return end
  local atlas = "raceicon-" .. key:lower() .. "-male"
  if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas) then return { atlas = atlas } end
  local coords = RACE_ICON_TCOORDS and RACE_ICON_TCOORDS[key:upper() .. "_MALE"]
  if coords then return { texture = "Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Races", coords = coords } end
end

function W.iconRow(host, y, entry)
  local row = region(host, "Button")
  row:SetSize(host:GetWidth() - 24, entry.height or 52)
  row:SetPoint("TOPLEFT", host, "TOPLEFT", 12, y)
  row.key, row.icon, row.placeholder = entry.key, nil, nil
  ns.UI.Book.highlight(row)
  local left = 0
  if entry.icon or entry.locked then
    left = 36
    if entry.locked then
      row.placeholder = text(row, "?", -8, 24, Theme.MUTED)
      row.placeholder:SetWidth(28)
    else
      row.icon = region(row, "Texture")
      row.icon:SetSize(28, 28)
      row.icon:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -5)
      row.icon:SetTexCoord(0, 1, 0, 1)
      if entry.icon.atlas then row.icon:SetAtlas(entry.icon.atlas)
      else
        row.icon:SetTexture(entry.icon.texture)
        if entry.icon.coords then row.icon:SetTexCoord(unpack(entry.icon.coords)) end
      end
    end
  end
  row.count = text(row, entry.value or "", -4, 12, entry.valueColor or Theme.TEXT)
  local reserve = entry.valueWidth or (entry.value and math.min(112, math.max(36, math.ceil(row.count:GetStringWidth()) + 6)) or 0)
  row.label = text(row, entry.name or "Unknown", -4, 14, entry.nameColor or Theme.TEXT)
  row.label:SetPoint("TOPLEFT", row, "TOPLEFT", left, -4)
  row.label:SetSize(math.max(12, row:GetWidth() - left - reserve - (entry.badge and 84 or 8)), 18)
  row.label:SetWordWrap(false)
  row.sub = text(row, entry.sub or "", -26, 12, Theme.MUTED)
  row.sub:SetPoint("TOPLEFT", row, "TOPLEFT", left, -26)
  row.sub:SetSize(math.max(12, row:GetWidth() - left), entry.subHeight or 18)
  row.sub:SetWordWrap(entry.subHeight ~= nil)
  row.sub:SetShown(entry.sub ~= nil and entry.sub ~= "")
  row.count:ClearAllPoints()
  row.count:SetPoint("TOPRIGHT", row, "TOPRIGHT", 0, -4)
  row.count:SetSize(reserve, 18)
  row.count:SetWordWrap(false)
  row.count:SetJustifyH("RIGHT")
  row.badge = nil
  if entry.badge then
    row.badge = W.badge(row, entry.badge)
    row.badge:SetPoint("TOPLEFT", row, "TOPLEFT", left + row.label:GetWidth() + 4, -3)
  end
  row:SetScript("OnClick", entry.onClick)
  return row
end

function W.kv(host, y, label, value, muted)
  local row = W.iconRow(host, y, { name = label, value = tostring(value), height = 28,
    nameColor = muted and Theme.MUTED or Theme.TEXT })
  row.sub:Hide()
  return y - 30
end

function W.badge(parent, value, tone)
  local badge = region(parent, "Frame")
  badge:SetSize(80, 20)
  local color = tone or Theme.DEATH
  -- Circular caps and a centre strip give every status badge the same pill shape.
  for i = 1, 3 do
    local fill = region(badge, "Texture")
    if i == 2 then
      fill:SetPoint("TOPLEFT", badge, "TOPLEFT", 10, 0)
      fill:SetSize(60, 20)
      fill:SetColorTexture(color[1] * 0.25, color[2] * 0.25, color[3] * 0.25, 1)
    else
      fill:SetPoint("TOPLEFT", badge, "TOPLEFT", i == 1 and 0 or 60, 0)
      fill:SetSize(20, 20)
      fill:SetTexture("Interface\\CHARACTERFRAME\\TempPortraitAlphaMask")
      fill:SetVertexColor(color[1] * 0.25, color[2] * 0.25, color[3] * 0.25, 1)
    end
  end
  badge.label = text(badge, value, -3, 12, tone or Theme.DEATH)
  badge.label:SetPoint("TOPLEFT", badge, "TOPLEFT", 4, -3)
  badge.label:SetWidth(72)
  badge.label:SetJustifyH("CENTER")
  badge.label:SetWordWrap(false)
  return badge
end

function W.ratio(kills, deaths) return deaths > 0 and string.format("%.1f", kills / deaths) or tostring(kills) end
function W.tally(kills, deaths)
  return "|cff45d959" .. kills .. "|r / |cffff4d4d" .. deaths .. "|r"
end

ns.UI.Widgets = W
