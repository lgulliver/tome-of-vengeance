local _, ns = ...

ns.UI = ns.UI or {}

local Theme = {
  HEADING = { 1, 0.82, 0 },
  TEXT = { 0.94, 0.94, 0.94 },
  MUTED = { 0.604, 0.604, 0.604 },
  KILL = { 0.27, 0.85, 0.35 },
  DEATH = { 1, 0.30, 0.30 },
  PANEL = { 0.075, 0.075, 0.085 },
  INSET = { 0.035, 0.035, 0.045 },
  EDGE = { 0.28, 0.29, 0.32 },
  BLOOD = { 0.541, 0.110, 0.063 },
  GOLD = { 0.788, 0.635, 0.290 },
  GOLD_TEXT = { 1, 0.906, 0.627 },
  TOAST_BG = { 0.106, 0.071, 0.043 },

  media = {
    flat = "Interface\\Buttons\\WHITE8x8",
    toastBorder = "Interface\\DialogFrame\\UI-DialogBox-Border",
    statusBar = "Interface\\TargetingFrame\\UI-StatusBar",
    classIcons = "Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes",
  },
}

-- Use the normal Blizzard UI face for compact, readable panel text.
function Theme.font(size, outline, heading)
  local name = "TomeOfVengeance_Font" .. size .. (outline and "SC" or "") .. (heading and "H" or "")
  local f = _G[name]
  if not f then
    f = CreateFont(name)
    local base = GameFontNormal
    local path, _, flags = base:GetFont()
    f:SetFont(path, size, outline and "OUTLINE" or (flags or ""))
  end
  return f
end

local function colorTexture(tex, c, a)
  tex:SetColorTexture(c[1], c[2], c[3], a or c[4] or 1)
end

function Theme.panel(parent, kind)
  local f = CreateFrame("Frame", nil, parent)
  local bg, border = Theme.PANEL, Theme.EDGE
  if kind == "toast" then bg, border = Theme.TOAST_BG, Theme.GOLD end
  if kind == "nemesis" then
    bg, border = Theme.TOAST_BG, Theme.BLOOD
  elseif kind == "inset" then
    bg, border = Theme.INSET, Theme.EDGE
  elseif kind == "raised" then
    bg, border = Theme.PANEL, Theme.EDGE
  end

  -- The border bleeds 2px past the frame; the fill above it leaves only that rim visible.
  local fill = f:CreateTexture(nil, "BACKGROUND", nil, 1)
  fill:SetAllPoints(f)
  colorTexture(fill, bg)
  f.fill = fill

  local borderTex = f:CreateTexture(nil, "BACKGROUND", nil, -8)
  borderTex:SetPoint("TOPLEFT", f, "TOPLEFT", -2, 2)
  borderTex:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 2, -2)
  borderTex:SetTexture(Theme.media.flat)
  borderTex:SetVertexColor(border[1], border[2], border[3], 1)
  f.border = borderTex

  return f
end

ns.UI.Theme = Theme
