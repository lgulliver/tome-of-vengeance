local _, ns = ...

local Book, Theme, W = ns.UI.Book, ns.UI.Theme, ns.UI.Widgets
local Page = {}
ns.UI.Settings = Page

local button = W.button

local function boardSlider(host, db, key, title, y, low, high)
  local label = Book.text(host, title .. ": " .. db.settings[key] .. "%", y, 14)
  local slider, anchor = W.slider(host, db.settings[key], low, high, function(_, value)
    local percent = math.max(low, math.min(high, math.floor(value + 0.5)))
    ns.App.db.settings[key] = percent
    label:SetText(title .. ": " .. percent .. "%")
    ns.UI.OutingBoard.refresh()
  end)
  anchor:SetSize(host:GetWidth() - 24, 18)
  anchor:SetPoint("TOPLEFT", host, "TOPLEFT", 12, y - 26)
  host.controls[key] = slider
end

local function toggle(host, db, key, title, y, changed)
  local control, height = W.checkboxRow(host, title, y)
  control:SetChecked(db.settings[key])
  control:SetScript("OnClick", function(self)
    ns.App.db.settings[key] = not not self:GetChecked()
    if changed then changed() end
  end)
  host.controls[key] = control
  return y - height - 12
end

local groups = { { "general", "General" }, { "sounds", "Sounds" }, { "board", "Outing board" }, { "data", "Data" } }
local function groupKey(key)
  for _, group in ipairs(groups) do if group[1] == key then return key end end
  return "general"
end

function Page.create()
  if Page.category or not Settings or not Settings.RegisterCanvasLayoutCategory or not Settings.RegisterAddOnCategory then return end
  local panel = CreateFrame("Frame")
  panel:SetSize(390, 420)
  Book.text(panel, "Tome of Vengeance", -20, 20, Theme.HEADING)
  panel.launch = button(panel, "Open the Tome settings", -65, function() Book.open("settings") end)
  Page.category = Settings.RegisterCanvasLayoutCategory(panel, "Tome of Vengeance")
  Settings.RegisterAddOnCategory(Page.category)
end

Book.registerSection("settings", {
  label = "settings", order = 6,
  buildIndex = function(host, _, key)
    W.heading(host, "Settings", 0)
    host.rows = {}
    local selected = groupKey(key)
    for i, group in ipairs(groups) do
      local row = button(host, group[2], -38 - (i - 1) * 40, function() Book.open("settings", group[1]) end)
      row.key = group[1]
      row.selected = Book.region(row, "Texture")
      row.selected:SetAllPoints()
      row.selected:SetColorTexture(1, 0.82, 0, 0.18)
      row.selected:SetShown(selected == group[1])
      host.rows[i] = row
    end
  end,
  buildEntry = function(host, db, key)
    key = groupKey(key)
    host.controls, host.sounds, host.erase = {}, {}, nil
    if key == "general" then
      local y = W.heading(host, "General", 0)
      for _, entry in ipairs({ { "alerts", "Nemesis alerts" }, { "sound", "Alert sounds" },
        { "minimap", "Minimap button" }, { "plateMarkers", "Mark revenge targets on nameplates" },
        { "killScreenshot", "Screenshot on killing blows" },
        { "spreeAnnounce", "Announce guildmates' sprees" } }) do
        local setting = entry[1]
        y = toggle(host, db, setting, entry[2], y, function()
          if setting == "minimap" then ns.UI.Minimap.refresh() end
          if setting == "plateMarkers" then pcall(ns.UI.Plates.refresh) end
        end)
      end
      local label = Book.text(host, "Nemesis threshold: " .. db.settings.nemesisThreshold, y, 14)
      local slider, anchor = W.slider(host, db.settings.nemesisThreshold, 2, 10, function(_, value)
        local threshold = math.max(2, math.min(10, math.floor(value + 0.5)))
        ns.App.db.settings.nemesisThreshold = threshold
        label:SetText("Nemesis threshold: " .. threshold)
        pcall(ns.UI.Plates.refresh)
      end)
      anchor:SetSize(host:GetWidth() - 24, 20)
      anchor:SetPoint("TOPLEFT", host, "TOPLEFT", 12, y - 28)
      host.controls.threshold = slider
      host.thresholdLabel = label
      host.thresholdHint = Book.text(host, "2 – 10 deaths", y - 58, 12, Theme.MUTED)
      host:SetHeight(math.max(460, -y + 90))
    elseif key == "sounds" then
      W.heading(host, "Sounds", 0)
      local labels = { spree3 = "Killing Spree", spree5 = "Rampage", spree10 = "Unstoppable", spree15 = "Godlike" }
      for i, kind in ipairs({ "unlock", "title", "nemesis", "spree3", "spree5", "spree10", "spree15" }) do
        local y = -38 - (i - 1) * 96
        W.heading(host, labels[kind] or kind, y)
        local selectButton = W.soundPicker(host, kind, y - 32)
        local hint = Book.text(host, "", y - 64, 10, Theme.MUTED)
        local play = button(host, "Play", y - 32, function()
          local _, message = ns.Compat.playSound(ns.Data.Sounds.forKind(kind, ns.App.db.settings))
          hint:SetText(message or "")
        end)
        play:SetPoint("TOPLEFT", host, "TOPLEFT", host:GetWidth() - 86, y - 32)
        play:SetWidth(74)
        play.label:SetWidth(74)
        host.sounds[kind] = { select = selectButton, play = play, hint = hint }
      end
      host:SetHeight(730)
    elseif key == "board" then
      local y = W.heading(host, "Outing board", 0)
      local function refresh()
        local settings = ns.App.db.settings
        settings.outingBoard.shown = settings.outingBoardEnabled
          and (ns.Outing.isActive(ns.App.outingState()) or not settings.outingBoardOnlyActive)
        ns.UI.OutingBoard.refresh()
      end
      y = toggle(host, db, "outingBoardEnabled", "Show outing board", y, refresh)
      y = toggle(host, db, "outingBoardOnlyActive", "Show board only during outing", y, refresh)
      boardSlider(host, db, "outingBoardOpacity", "Background opacity", y, 20, 100)
      boardSlider(host, db, "outingBoardScale", "Board scale", y - 64, 70, 150)
      y = y - 136
      y = toggle(host, db, "outingBoardLocked", "Lock position", y, ns.UI.OutingBoard.refresh)
      y = toggle(host, db, "killFeed", "Show kill feed", y, ns.UI.OutingBoard.refresh)
      y = toggle(host, db, "outingSummary", "Post outing summary to guild chat", y)
      host:SetHeight(math.max(460, -y + 16))
    else
      local y = W.heading(host, "Data", 0)
      local function count(entries) local n = 0; for _ in pairs(entries) do n = n + 1 end; return n end
      Book.text(host, "Saved foes: " .. count(db.players), y, 14)
      Book.text(host, "Saved guilds: " .. #ns.Guilds.list(db), y - 30, 14)
      Book.text(host, "Saved outings: " .. #ns.History.list(db), y - 60, 14)
      host.erase = button(host, "Erase the Tome", y - 110, function()
        if StaticPopup_Show then StaticPopup_Show("TOMEOFVENGEANCE_RESET") end
      end)
    end
  end,
})
