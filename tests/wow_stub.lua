local env = setmetatable({}, { __index = _G })
env._G = env
env.C_UIFileAsset = { IsKnownFile = function() return true end }
env.strmatch = string.match
env.GetLocale = function() return "enUS" end
env.securecallfunction = function(fn, ...) return fn(...) end
env.getfenv = function(level) if level == 0 then return env end return getfenv(level) end
env.frames, env.messages, env.sounds = {}, {}, {}
-- Forever exposes bit operations without LuaJIT's tobit helper.
env.bit = { band = bit.band, bor = bit.bor, bxor = bit.bxor }
env.missingTextureMethods, env.missingFrameMethods = {}, {}
env.sent, env.chat, env.tickers = {}, {}, {}
env.homeGroup, env.homeRaid = false, false
env.roster = {}
env.LE_PARTY_CATEGORY_HOME = 1
env.Enum = { SendAddonMessageResult = { Success = 0 }, RegisterAddonMessagePrefixResult = { Success = 0 } }
env.SlashCmdList, env.StaticPopupDialogs = {}, {}
env.WOW_PROJECT_ID, env.WOW_PROJECT_MAINLINE = 1, 1
env.Settings = {
  RegisterCanvasLayoutCategory = function(panel, name)
    env.settingsCategory = { panel = panel, name = name }
    return env.settingsCategory
  end,
  RegisterAddOnCategory = function(category) env.settingsRegistered = category end,
}
env.UISpecialFrames = {}
env.RAID_CLASS_COLORS = { MAGE = { r = 0.25, g = 0.78, b = 0.92 } }
env.C_Texture = { GetAtlasInfo = function(atlas) return atlas == "raceicon-gnome-male" and {} or nil end }
env.CLASS_ICON_TCOORDS = { MAGE = { 0.25, 0.49609375, 0, 0.25 } }

local clock = 100
local noop = function() end

-- Frame object model --------------------------------------------------------

local methods = {}
local objects = {}

local mt = {
  __index = function(t, k)
    if t._kind == "Texture" and env.missingTextureMethods[k] then return nil end
    if t._kind ~= "Texture" and env.missingFrameMethods[k] then return nil end
    local m = methods[k]
    if m then return m end
    if ({ SetupMenu = true, Init = true, RegisterCallback = true, SetDefaultText = true,
      Low = true, High = true, Text = true, Slider = true, ScrollBar = true, SetScrollPercentage = true, SetVisibleExtentPercentage = true, SetPanExtentPercentage = true })[k] then return nil end
    if type(k) == "string" and k:find("^[A-Z]") then return noop end
    return nil
  end,
}

local function newObject(kind, parent)
  local o = {
    _kind = kind, _parent = parent, _children = {},
    _shown = true, _alpha = 1, _scale = 1,
    _level = (parent and parent._level or 0) + 1,
    _w = 0, _h = 0,
    _scripts = {}, _hooks = {}, _events = {}, _points = {},
  }
  setmetatable(o, mt)
  objects[#objects + 1] = o
  if parent then parent._children[#parent._children + 1] = o end
  return o
end

-- UIParent ------------------------------------------------------------------

local UIParent = newObject("Frame", nil)
UIParent._w, UIParent._h = 1920, 1080
UIParent._scale = 1
UIParent._shown = true
UIParent._level = 0
env.UIParent = UIParent

env.Minimap = newObject("Frame", UIParent)
env.Minimap:SetSize(140, 140)
env.Minimap:Show()
env.GameTooltip = newObject("Frame", UIParent)
env.GameTooltip.SetText = function(self, text) self._text = text; self._lines = {} end
env.GameTooltip.AddLine = function(self, text) self._line = text; self._lines[#self._lines + 1] = text end
env.GetCursorPosition = function() return 200, 100 end

-- Font stubs ----------------------------------------------------------------

local function newFont(name)
  return {
    _name = name,
    _path = "Fonts\\FRIZQT__.TTF", _size = 12, _flags = "",
    SetFont = function(self, path, size, flags)
      self._path, self._size, self._flags = path, size, flags or ""
    end,
    GetFont = function(self)
      return self._path, self._size, self._flags
    end,
  }
end

env.GameFontNormal = newFont("GameFontNormal")
env.CreateFont = function(name)
  local f = newFont(name)
  rawset(env, name, f)
  return f
end

local function runScript(self, name, ...)
  local fn = self._scripts[name]
  if fn then fn(self, ...) end
  local hooks = self._hooks[name]
  if hooks then
    for _, h in ipairs(hooks) do h(self, ...) end
  end
end

env.runScript = runScript

methods.StartMoving = function(self) self._moving = true end
methods.StopMovingOrSizing = function(self) self._moving = false end
methods.SetScript = function(self, name, fn) self._scripts[name] = fn end
methods.GetScript = function(self, name) return self._scripts[name] end
methods.HookScript = function(self, name, fn)
  self._hooks[name] = self._hooks[name] or {}
  table.insert(self._hooks[name], fn)
end
methods.Show = function(self)
  if not self._shown then
    self._shown = true
    runScript(self, "OnShow")
  end
end
methods.Hide = function(self)
  if self._shown then
    self._shown = false
    if self._kind == "EditBox" then self:ClearFocus() end
    runScript(self, "OnHide")
  end
end
methods.SetText = function(self, value)
  self._text = value
  if self._kind == "EditBox" then runScript(self, "OnTextChanged", false) end
end
methods.GetText = function(self) return self._text or "" end
methods.SetFocus = function(self)
  if self._focused then return end
  self._focused = true
  runScript(self, "OnEditFocusGained")
end
methods.ClearFocus = function(self)
  if not self._focused then return end
  self._focused = false
  runScript(self, "OnEditFocusLost")
end
methods.HighlightText = function(self, start, stop) self._highlighted = start ~= 0 or stop ~= 0 end
methods.HasFocus = function(self) return self._focused == true end
methods.SetShown = function(self, shown) if shown then self:Show() else self:Hide() end end
methods.IsShown = function(self) return self._shown end
methods.SetAlpha = function(self, a) self._alpha = a end
methods.GetAlpha = function(self) return self._alpha end
methods.SetScale = function(self, s) self._scale = s end
methods.GetScale = function(self) return self._scale end
methods.EnableMouse = function(self, on) self._mouse = on end
methods.SetFrameStrata = function(self, s) self._strata = s end
methods.GetFrameStrata = function(self) return self._strata or "MEDIUM" end
methods.SetBackdrop = function(self, backdrop) self._backdrop = backdrop end
methods.SetFrameLevel = function(self, n) self._level = n end
methods.GetFrameLevel = function(self) return self._level end
methods.SetParent = function(self, parent) self._parent = parent end
methods.GetParent = function(self) return self._parent end

methods.SetPoint = function(self, point, rel, relPoint, x, y)
  if type(rel) == "number" then
    rel, relPoint, x, y = nil, nil, rel, relPoint
  elseif type(relPoint) == "number" then
    relPoint, x, y = nil, relPoint, x
  end
  local entry = { point, rel or self._parent, relPoint or point, x or 0, y or 0 }
  for i, p in ipairs(self._points) do
    if p[1] == point then
      self._points[i] = entry
      return
    end
  end
  self._points[#self._points + 1] = entry
end
methods.ClearAllPoints = function(self) self._points = {} end
methods.SetAllPoints = function(self, rel)
  self._points = {
    { "TOPLEFT", rel or self._parent, "TOPLEFT", 0, 0 },
    { "BOTTOMRIGHT", rel or self._parent, "BOTTOMRIGHT", 0, 0 },
  }
end
methods.GetName = function(self) return self._name end
methods.GetPoint = function(self, i) return unpack(self._points[i or 1]) end
methods.SetScrollChild = function(self, child) self._scrollChild = child end
methods.SetVerticalScroll = function(self, value)
  self._scroll = value
  runScript(self, "OnVerticalScroll", value)
end
methods.GetVerticalScroll = function(self) return self._scroll or 0 end
methods.GetVerticalScrollRange = function(self) return math.max(0, self._scrollChild:GetHeight() - 420) end
methods.SetEnabled = function(self, value) self._enabled = value end
methods.IsEnabled = function(self) return self._enabled ~= false end
methods.Click = function(self)
  if self._enabled == false then return end
  if self._kind == "CheckButton" then self._checked = not self._checked end
  runScript(self, "OnClick")
end
methods.SetChecked = function(self, value) self._checked = value end
methods.GetChecked = function(self) return self._checked end
methods.SetMinMaxValues = function(self, low, high) self._min, self._max = low, high end
methods.SetValueStep = function(self, step) self._step = step end
methods.SetValue = function(self, value)
  self._value = value
  runScript(self, "OnValueChanged", value)
end
methods.GetValue = function(self) return self._value end
methods.GetCenter = function() return 100, 100 end
methods.GetNumPoints = function(self) return #self._points end
methods.SetSize = function(self, w, h) self._w, self._h = w, h end
methods.SetWidth = function(self, w) self._w = w end
methods.SetHeight = function(self, h) self._h = h end
methods.GetWidth = function(self) return self._w end
methods.GetHeight = function(self) return self._h end
methods.GetSize = function(self) return self._w, self._h end
methods.GetEffectiveScale = function(self)
  if self == UIParent then return UIParent._scale end
  return self._scale * (self._parent and self._parent:GetEffectiveScale() or UIParent._scale)
end

methods.RegisterEvent = function(self, event) self._events[event] = true end
methods.UnregisterEvent = function(self, event) self._events[event] = nil end

methods.CreateTexture = function(self, name)
  local t = newObject("Texture", self)
  t._texture = nil
  t._color = nil
  t._vertex = { 1, 1, 1, 1 }
  t.SetTexture = function(self_, tex) self_._texture = tex end
  t.GetTexture = function(self_) return self_._texture end
  t.SetColorTexture = function(self_, r, g, b, a)
    self_._color = { r, g, b, a == nil and 1 or a }
  end
  t.SetVertexColor = function(self_, r, g, b, a)
    self_._vertex = { r, g, b, a == nil and 1 or a }
  end
  t.GetVertexColor = function(self_)
    return self_._vertex[1], self_._vertex[2], self_._vertex[3], self_._vertex[4]
  end
  t.SetTexCoord = function(self_, ...) self_._coords = { ... } end
  t.SetAtlas = function(self_, atlas) self_._atlas = atlas end
  for method in pairs(env.missingTextureMethods) do t[method] = nil end
  return t
end

methods.CreateFontString = function(self, name, layer, template)
  local fs = newObject("FontString", self)
  fs._fontTemplate = template
  fs._text = ""
  fs._textColor = { 1, 1, 1, 1 }
  fs._fontObject = nil
  fs.SetText = function(self_, t) self_._text = t end
  fs.GetText = function(self_) return self_._text end
  fs.SetTextColor = function(self_, r, g, b, a)
    self_._textColor = { r, g, b, a == nil and 1 or a }
  end
  fs.GetTextColor = function(self_)
    return self_._textColor[1], self_._textColor[2], self_._textColor[3], self_._textColor[4]
  end
  fs.SetFontObject = function(self_, obj) self_._fontObject = obj end
  fs.GetFontObject = function(self_) return self_._fontObject end
  fs.SetJustifyH = function(self_, j) self_._justify = j end
  fs.SetWordWrap = function(self_, value) self_._wordWrap = value end
  fs.GetStringWidth = function(self_) return env.textMetrics(self_) end
  return fs
end

env.templates = { UIPanelButtonTemplate = true, UICheckButtonTemplate = true,
  UIPanelCloseButton = true, UIPanelScrollFrameTemplate = true, UIDropDownMenuTemplate = true,
  OptionsSliderTemplate = true, HorizontalSliderTemplate = true,
  SearchBoxTemplate = true, InputBoxTemplate = true }
env.C_XMLUtil = { GetTemplateInfo = function(template) return env.templates[template] and {} or nil end }
env.UIDropDownMenu_Initialize = function(frame, initialize) frame._initialize = initialize end
env.UIDropDownMenu_AddButton = function(info) table.insert(env.menuOwner._items, info) end
env.UIDropDownMenu_SetSelectedValue = function(frame, value) frame._selectedValue = value end
env.UIDropDownMenu_SetText = function(frame, value) frame._text = value end
env.UIDropDownMenu_SetWidth = function(frame, value)
  frame._menuWidth = value
  frame:SetWidth(value + 50)
end
env.openMenu = function(frame)
  frame._items = {}
  if frame._generator then
    frame._generator(frame, { CreateTitle = function(_, label)
      table.insert(frame._items, { text = label, isTitle = true })
    end, CreateRadio = function(_, label, selected, choose)
      table.insert(frame._items, { text = label, checked = selected(), func = choose })
    end })
  elseif frame._initialize then
    env.menuOwner = frame
    frame._initialize(frame, 1)
    env.menuOwner = nil
  end
  return frame._items
end
env.modernControls = function()
  for _, template in ipairs({ "MinimalScrollBar", "WowStyle1DropdownTemplate", "MinimalSliderWithSteppersTemplate" }) do
    env.templates[template] = true
  end
  env.MenuUtil = { CreateRadio = noop }
  env.ScrollUtil = { InitScrollFrameWithScrollBar = function(scroll, bar)
    scroll:SetScript("OnVerticalScroll", function(_, offset)
      bar._percentage = offset / math.max(1, scroll:GetVerticalScrollRange())
    end)
    bar.ScrollTo = function(_, percent) scroll:SetVerticalScroll(percent * scroll:GetVerticalScrollRange()) end
  end }
end

env.CreateFrame = function(kind, name, parent, template)
  assert(not template or env.templates[template], "Unknown template: " .. tostring(template))
  local f = newObject(kind or "Frame", parent or UIParent)
  f._template = template
  f._name = name
  if template == "UIPanelScrollFrameTemplate" then
    f.ScrollBar = newObject("Slider", f)
    f.ScrollBar:SetScript("OnValueChanged", function(_, value) f:SetVerticalScroll(value) end)
  elseif template == "InputBoxTemplate" then
    f:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
  elseif template == "SearchBoxTemplate" then
    f.clearButton = newObject("Button", f)
    f.clearButton:SetSize(14, 14)
    f.clearButton:SetPoint("RIGHT", f, "RIGHT", -4, 0)
    f.clearButton:SetScript("OnClick", function() f:SetText("") end)
    f:SetScript("OnTextChanged", function(self)
      self.clearButton:SetShown(self:GetText() ~= "")
    end)
  elseif template == "WowStyle1DropdownTemplate" then
    f.SetupMenu = function(self, generator)
      self._generator = generator
      env.openMenu(self)
    end
    f.SetDefaultText = function(self, value) self._text = value end
  elseif template == "MinimalSliderWithSteppersTemplate" then
    f.Slider = newObject("Slider", f)
    f.Slider:SetPoint("TOPLEFT", f, "TOPLEFT", 16, 0)
    f.Slider:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -16, 0)
    f.Back, f.Forward = newObject("Button", f), newObject("Button", f)
    f.Back:SetSize(16, 16); f.Back:SetPoint("LEFT", f, "LEFT", 0, 0)
    f.Forward:SetSize(16, 16); f.Forward:SetPoint("RIGHT", f, "RIGHT", 0, 0)
    local function step(direction)
      local slider = f.Slider
      slider:SetValue(math.max(slider._min, math.min(slider._max, slider:GetValue() + direction * slider._step)))
    end
    f.Back:SetScript("OnClick", function() step(-1) end)
    f.Forward:SetScript("OnClick", function() step(1) end)
    f.Init = function(self, value, low, high, steps)
      self.Slider:SetMinMaxValues(low, high)
      self.Slider._step = (high - low) / steps
      self.Slider:SetValue(value)
    end
    f.RegisterCallback = function(self, event, callback, owner)
      self._callbackCount = (self._callbackCount or 0) + 1
      self.Slider:SetScript("OnValueChanged", function(_, value) callback(owner, value) end)
    end
  end
  -- Preserve the field names used by the older minimal stub.
  f.events = f._events
  f.scripts = f._scripts
  if name then rawset(env, name, f) end
  env.frames[#env.frames + 1] = f
  return f
end

env.fire = function(event, ...)
  local snapshot = {}
  for i, f in ipairs(env.frames) do snapshot[i] = f end
  for _, f in ipairs(snapshot) do
    if f._events[event] and f._scripts.OnEvent then
      f._scripts.OnEvent(f, event, ...)
    end
  end
end

-- A real death follows being alive; revive first so tests model one death per life.
env.die = function()
  env.fire("PLAYER_UNGHOST")
  env.fire("PLAYER_DEAD")
end

env.advance = function(seconds)
  local snapshot = {}
  for i, f in ipairs(objects) do snapshot[i] = f end
  for _, f in ipairs(snapshot) do
    if f._scripts.OnUpdate and f._shown then
      f._scripts.OnUpdate(f, seconds)
    end
  end
end

-- Moves the clock without running tickers, e.g. to reach an event before the next tick.
env.skip = function(seconds) clock = clock + seconds end

env.elapse = function(seconds)
  for _ = 1, seconds do
    clock = clock + 1
    for _, ticker in ipairs(env.tickers) do ticker.fn() end
  end
end

-- WoW API stubs --------------------------------------------------------------
env.GetServerTime = function() return 1000 + clock - 100 end
env.C_Timer = { NewTicker = function(interval, fn)
  assert(interval == 1)
  local ticker = { fn = fn }
  env.tickers[#env.tickers + 1] = ticker
  return ticker
end }
env.IsInGroup = function(category)
  assert(category == 1 or category == 2)
  return category == 2 and env.instance == true or category == 1 and env.homeGroup
end
env.IsInRaid = function(category) assert(category == 1); return env.homeRaid end
env.GetNumGroupMembers = function(category)
  assert(category == 1)
  return env.homeRaid and #env.roster or env.homeGroup and #env.roster + 1 or 0
end
env.UnitIsInMyGuild = function(unit)
  if unit == "player" then return env.guilded ~= false end
  local i = tonumber(unit:match("%d+"))
  return env.roster[i] and env.roster[i].guild or false
end
env.UnitIsGroupLeader = function(unit, category)
  assert(category == 1)
  if unit == "player" then return env.leader == true end
  local i = tonumber(unit:match("%d+"))
  return env.roster[i] and env.roster[i].leader or false
end
env.UnitIsGroupAssistant = function(unit)
  if unit == "player" then return env.assistant == true end
  local i = tonumber(unit:match("%d+"))
  return env.roster[i] and env.roster[i].assistant or false
end
env.C_ChatInfo = {
  RegisterAddonMessagePrefix = function(prefix) env.prefix = prefix; return 0 end,
  SendAddonMessage = function(prefix, text, channel)
    if env.sendFailure == "error" then error("send blocked") end
    if env.sendFailure == "false" then return false end
    if env.sendFailure == "enum" then return 8 end
    env.sent[#env.sent + 1] = { prefix = prefix, text = text, channel = channel }
    return 0
  end,
}
env.SendChatMessage = function(text, channel) env.chat[#env.chat + 1] = { text = text, channel = channel } end

env.CombatLogGetCurrentEventInfo = function() return unpack(env.cleu or {}) end
env.GetClientDisplayExpansionLevel = function() return 11 end
env.GetBuildInfo = function() return "12.0", "", "", 120100 end
env.nameplates = {}
env.C_NamePlate = {
  GetNamePlateForUnit = function(unit) return env.nameplates[unit] end,
  GetNamePlates = function()
    local plates = {}
    for _, plate in pairs(env.nameplates) do plates[#plates + 1] = plate end
    return plates
  end,
}
env.addPlate = function(unit)
  local plate = env.CreateFrame("Frame")
  plate.namePlateUnitToken = unit
  plate:Show()
  -- Any attempt to parent regions to a protected nameplate is a test failure.
  plate.CreateTexture = function() error("texture parented to protected nameplate") end
  env.nameplates[unit] = plate
  return plate
end
env.UnitGUID = function(unit) return unit == "player" and "ME" or "E1" end
env.UnitName = function(unit)
  if unit == "player" then return "Hero", "Home" end
  local i = tonumber(unit:match("%d+"))
  local entry = i and env.roster[i]
  if entry then return entry.name, entry.realm or "Home" end
  if unit:match("^raid") or unit:match("^party") then return end
  return "Fizz"
end
env.GetRealmName = function() return "Home" end
env.UnitFactionGroup = function() return "Horde" end
env.GetPlayerInfoByGUID = function()
  return "Mage", "MAGE", "Gnome", "Gnome", 2, "Fizz", "Away"
end
env.UnitLevel = function() return 60 end
env.GetGuildInfo = function() return "Enemy Guild" end
env.UnitIsVisible = function() return true end
env.UnitIsPlayer = function() return true end
env.UnitCanAttack = function() return true end
env.IsInInstance = function() return false, "none" end
env.GetRealZoneText = function() return "Duskwood" end
env.GetSubZoneText = function() return "Darkshire" end
env.date = os.date
env.time = function() return 1000 end
env.GetTime = function() return clock end
env.issecretvalue = function(value) return env.secret ~= nil and value == env.secret end
env.Ambiguate = function(name) return name:match("^[^-]+") end
env.SOUNDKIT = { RAID_WARNING = 8959 }
env.PlaySound = function(id, channel) env.sounds[#env.sounds + 1] = { id, channel } end
env.StaticPopup_Show = function(id) env.popup = id end
env.StartDuel = function() end
env.hooksecurefunc = function(name, fn)
  local orig = env[name]
  env[name] = function(...) orig(...); fn(...) end
end
env.print = function(message) env.messages[#env.messages + 1] = message end

-- Test-only indirection. Captured functions keep their identities while fixtures
-- deliberately vary API responses. These hooks never exist in the addon.
local apiImpl, apiWrappers = {}, {}
local function registerAPI(path, default)
  local owner, key = env, path
  local namespace, method = path:match("^([^.]+)%.(.+)$")
  if namespace then
    env[namespace] = env[namespace] or {}
    owner, key = env[namespace], method
  end
  apiImpl[path] = owner[key] or default or noop
  local wrapper = function(...) return apiImpl[path](...) end
  apiWrappers[wrapper] = path
  owner[key] = wrapper
end
for _, path in ipairs({ "GetPlayerInfoByGUID", "IsInInstance", "UnitGUID", "UnitName",
  "UnitIsPlayer", "UnitCanAttack", "GetBuildInfo", "GetClientDisplayExpansionLevel",
  "GetPVPSessionStats", "GetDeathRecapLink", "UnitIsDeadOrGhost", "PlaySound",
  "C_DeathRecap.GetRecapEvents", "C_ChatInfo.SendAddonMessage", "C_ChatInfo.RegisterAddonMessagePrefix" }) do
  registerAPI(path)
end
function env.setAPI(path, fn)
  -- Saving/restoring a wrapper restores the implementation, not recursive dispatch.
  assert(not apiWrappers[fn], "restore APIs with resetAPI")
  apiImpl[path] = fn or noop
end
local defaultImpl = {}
for path, fn in pairs(apiImpl) do defaultImpl[path] = fn end
function env.resetAPI(path) apiImpl[path] = defaultImpl[path] end

-- Geometry used by layout audits. Coordinates are top-left, y grows downward.
local fractions = { TOPLEFT = {0, 0}, TOP = {.5, 0}, TOPRIGHT = {1, 0},
  LEFT = {0, .5}, CENTER = {.5, .5}, RIGHT = {1, .5},
  BOTTOMLEFT = {0, 1}, BOTTOM = {.5, 1}, BOTTOMRIGHT = {1, 1} }
function env.plainText(value)
  return tostring(value or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    :gsub("|T.-|t", "XX"):gsub("|A.-|a", "XX")
end
function env.textMetrics(object, width)
  local size = object._fontSize or (object._fontObject and object._fontObject._size) or 12
  local longest, lines = 0, 0
  for line in (env.plainText(object._text) .. "\n"):gmatch("(.-)\n") do
    local chars = select(2, line:gsub("[^\128-\191]", ""))
    local measured = chars * size * .55
    longest = math.max(longest, measured)
    local count, used = 1, 0
    if object._wordWrap ~= false and width and width > 0 then
      for word in line:gmatch("%S+") do
        local n = select(2, word:gsub("[^\128-\191]", "")) * size * .55
        if used > 0 and used + size * .55 + n > width then count, used = count + 1, 0 end
        local pieces = math.max(1, math.ceil(n / width))
        count, used = count + pieces - 1, (used > 0 and used + size * .55 or 0) + n - (pieces - 1) * width
      end
    end
    lines = lines + count
  end
  return longest, lines * size * 1.2, lines
end
methods.GetStringHeight = function(self) local _, height = env.textMetrics(self, self._w); return height end
methods.SetFont = function(self, path, size, flags) self._fontPath, self._fontSize, self._fontFlags = path, size, flags end
methods.SetJustifyV = function(self, value) self._justifyV = value end
methods.SetJustifyH = function(self, value) self._justify = value end
methods.SetWordWrap = function(self, value) self._wordWrap = value end
methods.SetMaxLines = function(self, value) self._maxLines = value end
methods.SetFontObject = function(self, value) self._fontObject = value end
function env.rect(object, visiting)
  if object == UIParent then return { x = 0, y = 0, w = 1920 * UIParent._scale, h = 1080 * UIParent._scale } end
  visiting = visiting or {}
  assert(not visiting[object], "cyclic layout anchor")
  visiting[object] = true
  local w, h = object._w, object._h
  if object._kind == "FontString" then
    if w == 0 then w = env.textMetrics(object) end
    if h == 0 then local _, height = env.textMetrics(object, w); h = height end
  end
  local scale = object:GetEffectiveScale()
  w, h = w * scale, h * scale
  local xs, ys = {}, {}
  for _, point in ipairs(object._points) do
    local r = env.rect(point[2], visiting)
    local own, relative = assert(fractions[point[1]]), assert(fractions[point[3]])
    xs[#xs + 1] = { own[1], r.x + relative[1] * r.w + point[4] * scale }
    ys[#ys + 1] = { own[2], r.y + relative[2] * r.h - point[5] * scale }
  end
  local function axis(anchors, length)
    for i = 2, #anchors do
      if anchors[i][1] ~= anchors[1][1] then
        length = (anchors[i][2] - anchors[1][2]) / (anchors[i][1] - anchors[1][1])
        break
      end
    end
    return anchors[1] and anchors[1][2] - anchors[1][1] * length or nil, length
  end
  local x, y
  x, w = axis(xs, w); y, h = axis(ys, h)
  if not x or not y then
    local parent = env.rect(object._parent or UIParent, visiting)
    x, y = x or parent.x, y or parent.y
  end
  visiting[object] = nil
  return { x = x, y = y, w = w, h = h }
end

return env
