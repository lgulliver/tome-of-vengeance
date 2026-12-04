local _, ns = ...

local Theme = ns.UI.Theme
local W = {}
local PlaySoundFile = PlaySoundFile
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

function W.button(host, label, y, click)
  local control, template = ns.UI.Book.control(host, "Button", { "UIPanelButtonTemplate" })
  control:SetSize(host:GetWidth() - 24, 28)
  control:SetPoint("TOPLEFT", host, "TOPLEFT", 12, y)
  if not template then W.inset(control); ns.UI.Book.highlight(control) end
  control.label = text(control, label, -7, 13, Theme.HEADING)
  control.label:ClearAllPoints()
  control.label:SetPoint("TOPLEFT", control, "TOPLEFT", 0, -7)
  control.label:SetWidth(control:GetWidth())
  control.label:SetJustifyH("CENTER")
  control:SetScript("OnClick", click)
  return control
end

function W.checkbox(host)
  local control, template = ns.UI.Book.control(host, "CheckButton", { "UICheckButtonTemplate" })
  if not template then
    control:SetNormalTexture("Interface\\Buttons\\UI-CheckBox-Up")
    control:SetCheckedTexture("Interface\\Buttons\\UI-CheckBox-Check")
  end
  return control
end

-- Labels share the box centre even when a second line grows the row.
function W.checkboxRow(host, title, y)
  local control = W.checkbox(host)
  control:SetSize(24, 24)
  local label = text(host, title, 0, 14)
  label:SetWidth(host:GetWidth() - 56)
  label:SetWordWrap(true)
  label:SetMaxLines(2)
  local height = math.max(24, math.min(34, label:GetStringHeight()))
  control:SetPoint("TOPLEFT", host, "TOPLEFT", 12, y - (height - 24) / 2)
  label:ClearAllPoints()
  label:SetPoint("LEFT", control, "RIGHT", 8, 0)
  label:SetHeight(height)
  label:SetJustifyV("MIDDLE")
  control.label = label
  return control, height
end

-- Return the actual Slider so callers retain native SetValue/OnValueChanged semantics.
function W.slider(host, value, low, high, changed)
  local wrapper = ns.UI.Book.tryRegion(host, "Frame", "MinimalSliderWithSteppersTemplate")
  if wrapper then
    local inner = wrapper.Slider
    if type(wrapper.Init) == "function" and type(wrapper.RegisterCallback) == "function" and inner then
      wrapper.changed = nil
      local ok = pcall(function()
        wrapper:Init(value, low, high, high - low)
        if not wrapper.wired then
          wrapper:RegisterCallback("OnValueChanged", function(_, nextValue)
            if wrapper.changed then wrapper.changed(inner, nextValue) end
          end, wrapper)
          wrapper.wired = true
        end
      end)
      if ok then
        wrapper.changed = changed
        return inner, wrapper
      end
    end
    wrapper:Hide()
  end
  local slider, template = ns.UI.Book.control(host, "Slider", { "OptionsSliderTemplate", "HorizontalSliderTemplate" })
  slider:SetOrientation("HORIZONTAL")
  slider:SetMinMaxValues(low, high)
  slider:SetValueStep(1)
  if slider.SetObeyStepOnDrag then slider:SetObeyStepOnDrag(true) end
  if not template then
    slider:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
    local track = region(slider, "Texture")
    track:SetPoint("LEFT", slider, "LEFT", 0, 0)
    track:SetSize(host:GetWidth() - 40, 4)
    track:SetColorTexture(unpack(Theme.EDGE))
  end
  -- OptionsSlider's built-in labels vary across clients; the page supplies its own.
  for _, key in ipairs({ "Low", "High", "Text" }) do
    if slider[key] then slider[key]:Hide() end
  end
  slider:SetScript("OnValueChanged", nil)
  slider:SetValue(value)
  slider:SetScript("OnValueChanged", changed)
  return slider, slider
end

function W.soundPicker(host, kind, y)
  local Sounds = ns.Data.Sounds
  local function choices() return ns.Compat.soundChoices(kind) end
  local function selected() return Sounds.forKind(kind, ns.App.db.settings) end
  local function choose(key) ns.App.db.settings.sounds[kind] = key end
  local function checked(key) return Sounds.same(selected(), key) end
  local control
  if MenuUtil and type(MenuUtil.CreateRadio) == "function" then
    control = ns.UI.Book.tryRegion(host, "DropdownButton", "WowStyle1DropdownTemplate")
    if control then
      if type(control.SetupMenu) == "function" and type(control.SetDefaultText) == "function" then
        local menuReady = true
        local ok = pcall(function()
          control:SetupMenu(function(_, root)
            if type(root.CreateRadio) ~= "function" then menuReady = false; return end
            local group
            for _, entry in ipairs(choices()) do
              if PlaySoundFile and group ~= entry.group and root.CreateTitle then root:CreateTitle(entry.group) end
              group = entry.group
              root:CreateRadio(entry.label, function() return checked(entry.key) end,
                function() choose(entry.key) end)
            end
          end)
        end)
        if not ok or not menuReady then control:Hide(); control = nil end
      else control:Hide(); control = nil end
    end
  end
  if not control and type(UIDropDownMenu_Initialize) == "function" and type(UIDropDownMenu_AddButton) == "function"
    and type(UIDropDownMenu_SetSelectedValue) == "function" and type(UIDropDownMenu_SetText) == "function" then
    control = ns.UI.Book.tryRegion(host, "Frame", "UIDropDownMenuTemplate")
    if control then
      UIDropDownMenu_Initialize(control, function(_, level)
        local group
        for _, entry in ipairs(choices()) do
          if PlaySoundFile and group ~= entry.group then
            UIDropDownMenu_AddButton({ text = entry.group, isTitle = true, notCheckable = true }, level)
          end
          group = entry.group
          UIDropDownMenu_AddButton({ text = entry.label, value = entry.key, checked = checked(entry.key),
            func = function()
              choose(entry.key)
              UIDropDownMenu_SetSelectedValue(control, entry.key)
              UIDropDownMenu_SetText(control, entry.label)
            end }, level)
        end
      end)
      UIDropDownMenu_SetSelectedValue(control, selected())
    end
  end
  if not control then
    control = W.button(host, "", y, function()
      local list, index = choices(), 0
      for i, entry in ipairs(list) do if checked(entry.key) then index = i end end
      local entry = list[index % #list + 1]
      choose(entry.key)
      control.label:SetText(entry.label .. " ›")
    end)
  end
  control:SetSize(host:GetWidth() - 114, 28)
  control:SetPoint("TOPLEFT", host, "TOPLEFT", 12, y)
  local function refresh()
    local value = selected()
    local label = type(value) == "table" and (value.name or value.pack or "Custom " .. tostring(value.slot)) or value
    label = ns.Compat.soundDisplayName(label)
    for _, entry in ipairs(choices()) do if checked(entry.key) then label = entry.label end end
    if control.label then
      control.label:SetText(label .. " ›")
      control.label:SetWidth(control:GetWidth())
    elseif control.SetDefaultText then control:SetDefaultText(label)
    else UIDropDownMenu_SetText(control, label) end
    if control.GenerateMenu then control:GenerateMenu() end
  end
  refresh()
  ns.Compat.watchSounds(control, refresh)
  if not control.SetupMenu and not control.label and type(UIDropDownMenu_SetWidth) == "function" then
    UIDropDownMenu_SetWidth(control, control:GetWidth() - 50)
  end
  return control
end

function W.heading(host, value, y)
  text(host, value:upper(), y, 12, Theme.HEADING)
  local line = region(host, "Texture")
  line:SetPoint("TOPLEFT", host, "TOPLEFT", 12, y - 21)
  line:SetSize(host:GetWidth() - 24, 1)
  line:SetColorTexture(unpack(Theme.EDGE))
  return y - 34
end

function W.tiles(host, y, entries, columns)
  host.tiles = {}
  columns = columns or #entries
  for i, entry in ipairs(entries) do
    local row = math.floor((i - 1) / columns)
    local count = math.min(columns, #entries - row * columns)
    local width = (host:GetWidth() - 24 - (count - 1) * 8) / count
    local tile = region(host, "Frame")
    tile:SetSize(width, 72)
    tile:SetPoint("TOPLEFT", host, "TOPLEFT", 12 + ((i - 1) % columns) * (width + 8), y - row * 88)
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
  return y - math.ceil(#entries / columns) * 88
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
  -- Narrow index panes stack names, counts and details instead of ellipsizing.
  if host:GetWidth() < 260 then
    row.label:SetWidth(row:GetWidth() - left)
    row.label:SetWordWrap(true)
    row.label:SetHeight(0)
    local yNext = 4 + row.label:GetStringHeight() + 4
    if entry.value and entry.value ~= "" then
      row.count:ClearAllPoints()
      row.count:SetPoint("TOPLEFT", row, "TOPLEFT", left, -yNext)
      row.count:SetWidth(row:GetWidth() - left)
      row.count:SetJustifyH("LEFT")
      yNext = yNext + 22
    end
    if entry.sub and entry.sub ~= "" then
      row.sub:ClearAllPoints()
      row.sub:SetPoint("TOPLEFT", row, "TOPLEFT", left, -yNext)
      row.sub:SetWordWrap(true)
      row.sub:SetHeight(0)
      yNext = yNext + row.sub:GetStringHeight() + 4
    end
    row:SetHeight(math.max(row:GetHeight(), yNext + 4))
  end
  row:SetScript("OnClick", entry.onClick)
  return row
end

function W.kv(host, y, label, value, muted)
  local row = W.iconRow(host, y, { name = label, value = tostring(value), height = 28,
    nameColor = muted and Theme.MUTED or Theme.TEXT })
  row.sub:Hide()
  return y - row:GetHeight() - 2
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
