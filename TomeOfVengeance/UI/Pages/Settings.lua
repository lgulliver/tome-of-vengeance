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
  anchor:SetSize(host:GetWidth() - 40, 18)
  anchor:SetPoint("TOPLEFT", host, "TOPLEFT", 20, y - 26)
  host.controls[key] = slider
end

local function boardToggle(host, db, key, title, y)
  local control = W.checkbox(host)
  control:SetSize(24, 24)
  control:SetPoint("TOPLEFT", host, "TOPLEFT", 12, y)
  control:SetChecked(db.settings[key])
  local label = Book.text(host, title, y - 3, 14)
  label:SetPoint("TOPLEFT", control, "TOPRIGHT", 8, -3)
  label:SetSize(host:GetWidth() - 56, 24)
  control:SetScript("OnClick", function(self)
    ns.App.db.settings[key] = not not self:GetChecked()
    ns.UI.OutingBoard.refresh()
  end)
  host.controls[key] = control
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
  buildIndex = function(host, db)
    W.heading(host, "Preferences", 0)
    host.controls = {}
    for i, entry in ipairs({ { "alerts", "Nemesis alerts" }, { "sound", "Alert sounds" }, { "minimap", "Minimap button" },
      { "plateMarkers", "Mark revenge targets on nameplates" },
      { "spreeAnnounce", "Announce guildmates' sprees" },
      { "outingBoardEnabled", "Show outing board" }, { "outingSummary", "Post outing summary to guild chat" } }) do
      local key = entry[1]
      local control = W.checkbox(host)
      control:SetSize(24, 24)
      control:SetPoint("TOPLEFT", host, "TOPLEFT", 12, -40 - (i - 1) * 48)
      control:SetChecked(db.settings[key])
      local label = Book.text(host, entry[2], -43 - (i - 1) * 48)
      label:SetPoint("TOPLEFT", control, "TOPRIGHT", 8, -3)
      label:SetSize(host:GetWidth() - 56, 42)
      control.label = label
      control:SetScript("OnClick", function(self)
        ns.App.db.settings[key] = not not self:GetChecked()
        if key == "minimap" then ns.UI.Minimap.refresh() end
        if key == "plateMarkers" then pcall(ns.UI.Plates.refresh) end
        if key == "outingBoardEnabled" then
          ns.App.db.settings.outingBoard.shown = ns.App.db.settings.outingBoardEnabled and (ns.Outing.isActive(ns.App.outingState()) or not ns.App.db.settings.outingBoardOnlyActive)
          ns.UI.OutingBoard.refresh()
        end
      end)
      host.controls[key] = control
    end
    local label = Book.text(host, "Nemesis threshold: " .. db.settings.nemesisThreshold, -386)
    local slider, anchor = W.slider(host, db.settings.nemesisThreshold, 2, 10, function(_, value)
      local threshold = math.max(2, math.min(10, math.floor(value + 0.5)))
      ns.App.db.settings.nemesisThreshold = threshold
      label:SetText("Nemesis threshold: " .. threshold)
      pcall(ns.UI.Plates.refresh)
    end)
    anchor:SetSize(host:GetWidth() - 40, 20)
    anchor:SetPoint("TOPLEFT", host, "TOPLEFT", 20, -422)
    host.controls.threshold = slider
    Book.text(host, "2 – 10 deaths", -452, 12, Theme.MUTED)
    host:SetHeight(490)
  end,
  buildEntry = function(host, db)
    W.heading(host, "Sounds & records", 0)
    host.sounds, host.controls = {}, {}
    for i, kind in ipairs({ "unlock", "title", "nemesis", "spree" }) do
      local y = -38 - (i - 1) * 66
      W.heading(host, kind, y)
      local selectButton = W.soundPicker(host, kind, y - 32)
      local play = button(host, "Play", y - 32, function()
        ns.Compat.playSound(ns.Data.Sounds.forKind(kind, ns.App.db.settings))
      end)
      play:SetPoint("TOPLEFT", host, "TOPLEFT", host:GetWidth() - 86, y - 32)
      play:SetWidth(74)
      play.label:SetWidth(74)
      host.sounds[kind] = { select = selectButton, play = play }
    end
    W.heading(host, "Floating outing board", -310)
    boardSlider(host, db, "outingBoardOpacity", "Background opacity", -346, 20, 100)
    boardSlider(host, db, "outingBoardScale", "Board scale", -410, 70, 150)
    boardToggle(host, db, "outingBoardLocked", "Lock position", -474)
    boardToggle(host, db, "outingBoardOnlyActive", "Show board only during outing", -514)
    host.erase = button(host, "Erase the Tome", -568, function()
      if StaticPopup_Show then StaticPopup_Show("TOMEOFVENGEANCE_RESET") end
    end)
    host:SetHeight(616)
  end,
})
