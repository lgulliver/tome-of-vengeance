local _, ns = ...

local Theme = ns.UI.Theme
local Book = { queries = {} }
local sections, frame = {}, nil

local function reset(host, keepSearch)
  host.poolUsed = {}
  for _, pool in pairs(host.pool or {}) do
    for _, child in ipairs(pool) do
      reset(child)
      -- Keep the active search box focused while its results rebuild.
      if not (keepSearch and child == host.search) then child:Hide() end
    end
  end
end

local function region(parent, kind, template)
  parent.pool, parent.poolUsed = parent.pool or {}, parent.poolUsed or {}
  -- Templated frames pool apart from plain ones of the same kind.
  local slot = template and (kind .. ":" .. template) or kind
  local pool = parent.pool[slot] or {}
  parent.pool[slot] = pool
  local index = (parent.poolUsed[slot] or 0) + 1
  parent.poolUsed[slot] = index
  local child = pool[index]
  if not child then
    if kind == "FontString" then child = parent:CreateFontString(nil, "OVERLAY")
    elseif kind == "Texture" then child = parent:CreateTexture(nil, "BACKGROUND")
    else child = CreateFrame(kind, nil, parent, template) end
    pool[index] = child
  end
  child:ClearAllPoints()
  child:SetAlpha(1)
  if child.own then child.own:Hide() end
  if kind == "Button" or kind == "CheckButton" then child:SetEnabled(true) end
  child:Show()
  return child
end

local function text(parent, value, y, size, color)
  local label = region(parent, "FontString")
  label:SetFontObject(Theme.font(size or 15, size == 20 and color == Theme.GOLD_TEXT, (size or 15) >= 16))
  label:SetPoint("TOPLEFT", parent, "TOPLEFT", 12, y)
  label:SetWidth(parent:GetWidth() - 24)
  label:SetHeight(0)
  label:SetWordWrap(true)
  label:SetMaxLines(0)
  label:SetJustifyV("MIDDLE")
  label:SetJustifyH("LEFT")
  label:SetTextColor(unpack(color or Theme.TEXT))
  label:SetText(value)
  return label
end
Book.text = text

-- HIGHLIGHT regions show only while the mouse is over the button.
function Book.highlight(row)
  if row.wash then return end
  row.wash = row:CreateTexture(nil, "HIGHLIGHT")
  row.wash:SetAllPoints()
  row.wash:SetColorTexture(1, 1, 1, 0.08)
end
Book.region = region

-- XML templates are not globals. Query the registry when available; older clients
-- need a protected creation attempt. Cache failures rather than retrying on rebuild.
local unavailable = {}
function Book.tryRegion(parent, kind, template)
  local key = kind .. ":" .. template
  if unavailable[key] then return end
  if C_XMLUtil and type(C_XMLUtil.GetTemplateInfo) == "function" then
    local ok, info = pcall(C_XMLUtil.GetTemplateInfo, template)
    if not ok or not info then unavailable[key] = true; return end
  end
  local ok, child = pcall(region, parent, kind, template)
  if ok then return child end
  unavailable[key] = true
end

function Book.control(parent, kind, templates)
  for _, template in ipairs(templates) do
    local child = Book.tryRegion(parent, kind, template)
    if child then return child, template end
  end
  return region(parent, kind)
end

function Book.searchBox(host, section, onChange)
  local box, template = Book.control(host, "EditBox", { "SearchBoxTemplate", "InputBoxTemplate" })
  box:SetSize(host:GetWidth() - 32, 24)
  box:SetPoint("TOPLEFT", host, "TOPLEFT", 16, -34)
  box:SetAutoFocus(false)
  box:SetFontObject(Theme.font(14))
  box:SetTextInsets(template == "SearchBoxTemplate" and 20 or 8, 8, 0, 0)
  if not template then ns.UI.Widgets.inset(box) end
  if not box.searchInitialized then
    box.searchTextChanged = box:GetScript("OnTextChanged")
    box.searchInitialized = true
  end
  box:SetScript("OnTextChanged", nil)
  local query = Book.queries[section] or ""
  if box:GetText() ~= query then box:SetText(query) end
  box:SetScript("OnTextChanged", function(self, userInput)
    if self.searchTextChanged then self.searchTextChanged(self, userInput) end
    local value = self:GetText()
    if value == (Book.queries[section] or "") then return end
    Book.queries[section] = value
    onChange(value)
  end)
  if box.searchTextChanged then box.searchTextChanged(box, false) end
  box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  host.search = box
  return box
end

local function page(parent, x, width)
  local pane = Theme.panel(parent, "inset")
  pane:SetSize(width, 480)
  pane:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -54)
  pane:SetFrameLevel(parent:GetFrameLevel() + 2)
  local scroll, bar
  if ScrollUtil and type(ScrollUtil.InitScrollFrameWithScrollBar) == "function" then
    bar = Book.tryRegion(pane, "EventFrame", "MinimalScrollBar")
    if bar then
      scroll = CreateFrame("ScrollFrame", nil, pane)
      if not pcall(ScrollUtil.InitScrollFrameWithScrollBar, scroll, bar) then
        scroll:Hide()
        bar:Hide()
        scroll, bar = nil, nil
      end
    end
  end
  if not scroll then
    scroll = Book.tryRegion(pane, "ScrollFrame", "UIPanelScrollFrameTemplate")
    if scroll then bar = scroll.ScrollBar end
  end
  scroll = scroll or CreateFrame("ScrollFrame", nil, pane)
  scroll.bar = bar
  scroll:SetPoint("TOPLEFT", pane, "TOPLEFT", 6, -10)
  scroll:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", bar and -26 or -6, 10)
  if bar then
    bar:ClearAllPoints()
    bar:SetPoint("TOPRIGHT", pane, "TOPRIGHT", -8, -12)
    bar:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", -8, 12)
  end
  scroll:EnableMouseWheel(true)
  scroll:SetScript("OnMouseWheel", function(self, delta)
    self:SetVerticalScroll(math.max(0, math.min(self:GetVerticalScroll() - delta * 30, self:GetVerticalScrollRange())))
  end)
  if bar and bar.SetValue then
    scroll:HookScript("OnVerticalScroll", function(self, offset)
      if bar:GetValue() ~= offset then bar:SetValue(offset) end
    end)
  end
  local function update()
    local range = scroll:GetVerticalScrollRange()
    scroll:SetVerticalScroll(math.max(0, math.min(scroll:GetVerticalScroll(), range)))
    if bar then
      bar:SetShown(range > 0)
      -- The classic template may hide only its thumb by default.
      if bar.SetMinMaxValues then bar:SetMinMaxValues(0, range) end
      if bar.SetValue then bar:SetValue(scroll:GetVerticalScroll()) end
    end
  end
  scroll:HookScript("OnScrollRangeChanged", update)
  scroll:HookScript("OnSizeChanged", update)
  pane.updateScroll = update
  pane.scroll = scroll
  return pane
end

local function content(pane, keepSearch)
  local host = pane.content or CreateFrame("Frame", nil, pane.scroll)
  reset(host, keepSearch)
  host:SetSize(pane:GetWidth() - (pane.scroll.bar and 32 or 12), 460)
  pane.scroll:SetScrollChild(host)
  pane.scroll:SetVerticalScroll(0)
  pane.content = host
  host:Show()
  return host
end

local function sidebar()
  if frame.sidebar.entries then for _, entry in ipairs(frame.sidebar.entries) do entry:Hide() end end
  frame.sidebar.entries = {}
  local ordered = {}
  for id, section in pairs(sections) do ordered[#ordered + 1] = { id = id, section = section } end
  table.sort(ordered, function(a, b) return a.section.order < b.section.order end)
  for i, entry in ipairs(ordered) do
    local button = CreateFrame("Button", nil, frame.sidebar)
    button.id = entry.id
    button:SetSize(104, 34)
    button:SetPoint("TOPLEFT", frame.sidebar, "TOPLEFT", 3, -6 - (i - 1) * 38)
    button.selected = button:CreateTexture(nil, "BACKGROUND")
    button.selected:SetAllPoints()
    button.selected:SetColorTexture(1, 0.82, 0, 0.18)
    button.selected:SetShown(frame.section == entry.id)
    button.label = text(button, entry.section.label:gsub("^%l", string.upper), -9, 12, Theme.HEADING)
    button.label:SetPoint("TOPLEFT", button, "TOPLEFT", 6, -9)
    button.label:SetWidth(92)
    Book.highlight(button)
    button:SetScript("OnClick", function() Book.open(entry.id) end)
    button:Show()
    frame.sidebar.entries[#frame.sidebar.entries + 1] = button
  end
end

function Book.registerSection(id, section)
  sections[id] = section
  if frame then sidebar() end
end

function Book.create()
  if frame then return end
  frame = CreateFrame("Frame", "TomeOfVengeanceBook", UIParent)
  frame:SetSize(880, 550)
  frame:SetFrameStrata("DIALOG")
  frame:SetClampedToScreen(true)
  frame:SetMovable(true)
  frame:EnableMouse(true)
  frame:RegisterForDrag("LeftButton")
  local pos = ns.App.db.settings.bookPos
  frame:SetPoint(pos and pos.point or "CENTER", UIParent, pos and pos.relativePoint or "CENTER", pos and pos.x or 0, pos and pos.y or 0)
  frame:SetScript("OnHide", function()
    Book.queries = {}
    Book.ledgerKind = nil
    if frame.leftPage and frame.leftPage.search then frame.leftPage.search:ClearFocus() end
  end)
  frame:SetScript("OnDragStart", function(self) self:StartMoving() end)
  frame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, relativePoint, x, y = self:GetPoint()
    ns.App.db.settings.bookPos = { point = point, relativePoint = relativePoint, x = x, y = y }
  end)
  local cover = Theme.panel(frame, "raised")
  cover:SetAllPoints()
  text(cover, "Tome of Vengeance", -15, 20, Theme.HEADING):SetWidth(400)
  frame.activeTitle = text(cover, "", -19, 13, Theme.HEADING)
  frame.activeTitle:SetPoint("TOPLEFT", cover, "TOPLEFT", 470, -19)
  frame.activeTitle:SetWidth(340)
  frame.activeTitle:SetJustifyH("RIGHT")
  frame.sidebar = Theme.panel(frame, "inset")
  frame.sidebar:SetSize(110, 480)
  frame.sidebar:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -54)
  frame.leftPaper, frame.rightPaper = page(frame, 132, 230), page(frame, 372, 496)
  local close = Book.control(frame, "Button", { "UIPanelCloseButton", "UIPanelButtonTemplate" })
  close:SetSize(28, 28)
  if close.SetText then close:SetText("X") end
  close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -4, -4)
  close:SetFrameLevel(frame:GetFrameLevel() + 4)
  close:SetScript("OnClick", function() frame:Hide() end)
  table.insert(UISpecialFrames, "TomeOfVengeanceBook")
  sidebar()
  frame:Hide()
end

function Book.open(section, key)
  Book.create()
  section = sections[section] and section or "races"
  local sameSection = frame.section == section
  frame.section, frame.key = section, key
  frame.activeTitle:SetText(ns.App.db.activeTitle and ns.Titles.name(ns.App.db.activeTitle) or "")
  frame.leftPage, frame.rightPage = content(frame.leftPaper, sameSection), content(frame.rightPaper)
  local def = sections[section]
  def.buildIndex(frame.leftPage, ns.App.db, key)
  def.buildEntry(frame.rightPage, ns.App.db, key)
  for _, entry in ipairs(frame.sidebar.entries) do
    entry.selected:SetShown(entry.id == section)
    entry.label:SetTextColor(unpack(entry.id == section and Theme.TEXT or Theme.HEADING))
  end
  frame:Show()
  frame.leftPaper.updateScroll()
  frame.rightPaper.updateScroll()
end

function Book.refresh(section)
  if not Book.isShown() or frame.section ~= section then return end
  local left, right = frame.leftPaper.scroll:GetVerticalScroll(), frame.rightPaper.scroll:GetVerticalScroll()
  Book.open(section, frame.key)
  frame.leftPaper.scroll:SetVerticalScroll(left)
  frame.rightPaper.scroll:SetVerticalScroll(right)
end

function Book.toggle()
  if Book.isShown() then frame:Hide() else Book.open(frame and frame.section or "races", frame and frame.key) end
end

function Book.isShown(section)
  return frame ~= nil and frame:IsShown() and (section == nil or frame.section == section)
end

local function display(entry, kind)
  -- Forever-only races span two faction-named raceIDs; keep the shared name.
  if kind == "race" and not entry.forever and C_CreatureInfo and C_CreatureInfo.GetRaceInfo then
    local info = C_CreatureInfo.GetRaceInfo(entry.raceID)
    if info and info.raceName then return info.raceName end
  elseif kind == "class" then
    if C_CreatureInfo and C_CreatureInfo.GetClassInfo then
      local info = C_CreatureInfo.GetClassInfo(entry.classID)
      if info and info.className then return info.className end
    end
    if LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[entry.classFile] then
      return LOCALIZED_CLASS_NAMES_MALE[entry.classFile]
    end
  end
  return entry.singular
end

Book.display = display

function Book.collection(kind, heading)
  local W = ns.UI.Widgets
  local section = kind == "race" and "races" or "classes"
  local field = kind == "race" and "raceFile" or "classFile"
  local icon = kind == "race" and W.raceIcon or W.classIcon
  return {
    label = section, order = kind == "race" and 1 or 2,
    buildIndex = function(host, db)
      local y = W.heading(host, heading, 0)
      local entries = kind == "race" and ns.Roster.races(ns.Compat.expansion(), ns.Compat.isRetail(),
        db.factionsSeen, ns.Compat.isForever())
        or ns.Roster.classes(ns.Compat.expansion())
      host.rows = {}
      for _, entry in ipairs(entries) do
        local key = entry[field]
        local counts = db[section][key]
        local unlocked = counts and counts.unlockedAt ~= nil
        local row = W.iconRow(host, y, {
          key = key, icon = unlocked and icon(key), locked = not unlocked,
          name = unlocked and display(entry, kind) or "???",
          nameColor = not unlocked and Theme.MUTED or (kind == "class" and W.classColor(key) or Theme.TEXT),
          value = unlocked and tostring(counts.kills) or "???", valueColor = unlocked and Theme.KILL or Theme.MUTED,
          onClick = function() Book.open(section, key) end,
        })
        host.rows[#host.rows + 1] = row
        y = y - row:GetHeight()
      end
      host:SetHeight(math.max(460, -y + 16))
    end,
    buildEntry = function(host, db, key)
      local entry = kind == "race" and ns.Roster.race(key) or ns.Roster.class(key)
      local counts = db[section][key]
      if not entry or not counts or counts.unlockedAt == nil then
        W.iconRow(host, 0, { name = "???", locked = true })
        host.prompt = text(host, "Slay one to fill this page.", -60)
        return
      end
      W.iconRow(host, 0, { name = display(entry, kind), icon = icon(key), nameColor = Theme.HEADING })
      local y = W.tiles(host, -58, {
        { value = counts.kills, label = "Slain", color = Theme.KILL },
        { value = counts.deaths, label = "Slain by", color = Theme.DEATH },
        { value = W.ratio(counts.kills, counts.deaths), label = "K / D" },
      })
      local count, tier, name = ns.Titles.progress(db, kind, key)
      local bar = region(host, "StatusBar")
      bar:SetPoint("TOPLEFT", host, "TOPLEFT", 12, y)
      bar:SetSize(host:GetWidth() - 24, 10)
      bar:SetStatusBarTexture(Theme.media.statusBar)
      bar:SetStatusBarColor(unpack(Theme.HEADING))
      bar:SetMinMaxValues(0, tier or math.max(1, count))
      bar:SetValue(count)
      W.inset(bar)
      text(host, tier and ("Next title at " .. tier .. ": " .. name) or "Every title earned", y - 20, 12, Theme.MUTED)
      y = W.heading(host, "Titles earned", y - 58)
      local earned = false
      for _, n in ipairs(ns.Data.Titles.TIERS) do
        local id = kind .. ":" .. key .. ":" .. n
        if db.titles[id] ~= nil then
          text(host, ns.Titles.name(id) .. " (" .. n .. ")", y, 14)
          y, earned = y - 24, true
        end
      end
      if not earned then text(host, "None yet", y, 14, Theme.MUTED); y = y - 24 end
      y = W.heading(host, "Most slain", y - 16)
      local players = {}
      for guid, rec in pairs(db.players) do
        if rec[field] == key and rec.kills > 0 then players[#players + 1] = { guid = guid, rec = rec } end
      end
      table.sort(players, function(a, b)
        if a.rec.kills ~= b.rec.kills then return a.rec.kills > b.rec.kills end
        local an, bn = a.rec.name or "Unknown", b.rec.name or "Unknown"
        if an ~= bn then return an < bn end
        return a.guid < b.guid
      end)
      host.players = {}
      for i = 1, math.min(5, #players) do
        local rec = players[i].rec
        host.players[i] = W.iconRow(host, y, {
          name = W.name(rec.name, rec.realm),
          nameColor = W.classColor(rec.classFile), value = tostring(rec.kills), valueColor = Theme.KILL,
          badge = ns.Nemesis.is(rec, db.settings.nemesisThreshold) and "NEMESIS" or nil,
        })
        y = y - 52
      end
      host:SetHeight(math.max(460, -y + 16))
    end,
  }
end

ns.UI.Book = Book
