local _, ns = ...

local Book, Theme, W = ns.UI.Book, ns.UI.Theme, ns.UI.Widgets
local Page = {}
ns.UI.Settings = Page

local function button(host, label, y, click)
  local control = Book.region(host, "Button")
  control:SetSize(host:GetWidth() - 24, 28)
  control:SetPoint("TOPLEFT", host, "TOPLEFT", 12, y)
  control.fill = W.inset(control)
  Book.highlight(control)
  control.label = Book.text(control, label, -5, 14, Theme.HEADING)
  control:SetScript("OnClick", click)
  return control
end

local function boardSlider(host, db, key, title, y, low, high)
  local label = Book.text(host, title .. ": " .. db.settings[key] .. "%", y, 14)
  local slider = Book.region(host, "Slider")
  slider:SetSize(host:GetWidth() - 40, 18)
  slider:SetPoint("TOPLEFT", host, "TOPLEFT", 20, y - 26)
  slider:SetOrientation("HORIZONTAL")
  slider:SetMinMaxValues(low, high)
  slider:SetValueStep(1)
  if slider.SetObeyStepOnDrag then slider:SetObeyStepOnDrag(true) end
  slider:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
  local track = Book.region(slider, "Texture")
  track:SetPoint("LEFT", slider, "LEFT", 0, 0)
  track:SetSize(slider:GetWidth(), 4)
  track:SetColorTexture(unpack(Theme.EDGE))
  slider:SetScript("OnValueChanged", nil)
  slider:SetValue(db.settings[key])
  slider:SetScript("OnValueChanged", function(_, value)
    local percent = math.max(low, math.min(high, math.floor(value + 0.5)))
    ns.App.db.settings[key] = percent
    label:SetText(title .. ": " .. percent .. "%")
    ns.UI.OutingBoard.refresh()
  end)
  host.controls[key] = slider
end

local function boardToggle(host, db, key, title, y)
  local control = Book.region(host, "CheckButton")
  control:SetSize(24, 24)
  control:SetPoint("TOPLEFT", host, "TOPLEFT", 12, y)
  control:SetNormalTexture("Interface\\Buttons\\UI-CheckBox-Up")
  control:SetCheckedTexture("Interface\\Buttons\\UI-CheckBox-Check")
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
      { "outingBoardEnabled", "Show outing board" }, { "outingSummary", "Post outing summary to guild chat" } }) do
      local key = entry[1]
      local control = Book.region(host, "CheckButton")
      control:SetSize(24, 24)
      control:SetPoint("TOPLEFT", host, "TOPLEFT", 12, -40 - (i - 1) * 48)
      control:SetNormalTexture("Interface\\Buttons\\UI-CheckBox-Up")
      control:SetCheckedTexture("Interface\\Buttons\\UI-CheckBox-Check")
      control:SetChecked(db.settings[key])
      local label = Book.text(host, entry[2], -43 - (i - 1) * 48)
      label:SetPoint("TOPLEFT", control, "TOPRIGHT", 8, -3)
      label:SetSize(host:GetWidth() - 56, 42)
      control.label = label
      control:SetScript("OnClick", function(self)
        ns.App.db.settings[key] = not not self:GetChecked()
        if key == "minimap" then ns.UI.Minimap.refresh() end
        if key == "outingBoardEnabled" then
          ns.App.db.settings.outingBoard.shown = ns.App.db.settings.outingBoardEnabled and (ns.Outing.isActive(ns.App.outingState()) or not ns.App.db.settings.outingBoardOnlyActive)
          ns.UI.OutingBoard.refresh()
        end
      end)
      host.controls[key] = control
    end
    local label = Book.text(host, "Nemesis threshold: " .. db.settings.nemesisThreshold, -290)
    local slider = Book.region(host, "Slider")
    slider:SetSize(host:GetWidth() - 40, 20)
    slider:SetPoint("TOPLEFT", host, "TOPLEFT", 20, -326)
    slider:SetOrientation("HORIZONTAL")
    slider:SetMinMaxValues(2, 10)
    slider:SetValueStep(1)
    if slider.SetObeyStepOnDrag then slider:SetObeyStepOnDrag(true) end
    slider:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
    local track = Book.region(slider, "Texture")
    track:SetAllPoints()
    track:SetColorTexture(unpack(Theme.EDGE))
    slider:SetScript("OnValueChanged", nil)
    slider:SetValue(db.settings.nemesisThreshold)
    slider:SetScript("OnValueChanged", function(_, value)
      local threshold = math.max(2, math.min(10, math.floor(value + 0.5)))
      ns.App.db.settings.nemesisThreshold = threshold
      label:SetText("Nemesis threshold: " .. threshold)
    end)
    host.controls.threshold = slider
    Book.text(host, "2 – 10 deaths", -356, 12, Theme.MUTED)
  end,
  buildEntry = function(host, db)
    W.heading(host, "Sounds & records", 0)
    host.sounds, host.controls = {}, {}
    for i, kind in ipairs({ "unlock", "title", "nemesis" }) do
      local y = -38 - (i - 1) * 66
      W.heading(host, kind, y)
      local list = ns.Data.Sounds.LIST[kind]
      local function selected()
        local key = ns.Data.Sounds.forKind(kind, ns.App.db.settings)
        for index, entry in ipairs(list) do if entry.key == key then return index end end
        return 1
      end
      local selectButton
      selectButton = button(host, list[selected()].label .. " ›", y - 32, function()
        local index = selected() % #list + 1
        ns.App.db.settings.sounds[kind] = list[index].key
        selectButton.label:SetText(list[index].label .. " ›")
      end)
      selectButton:SetWidth(host:GetWidth() - 114)
      selectButton.label:SetWidth(selectButton:GetWidth() - 24)
      local play = button(host, "Play", y - 32, function()
        ns.Compat.playSound(ns.Data.Sounds.forKind(kind, ns.App.db.settings))
      end)
      play:SetPoint("TOPLEFT", host, "TOPLEFT", host:GetWidth() - 86, y - 32)
      play:SetWidth(74)
      play.label:SetWidth(50)
      host.sounds[kind] = { select = selectButton, play = play }
    end
    W.heading(host, "Floating outing board", -244)
    boardSlider(host, db, "outingBoardOpacity", "Background opacity", -280, 20, 100)
    boardSlider(host, db, "outingBoardScale", "Board scale", -344, 70, 150)
    boardToggle(host, db, "outingBoardLocked", "Lock position", -408)
    boardToggle(host, db, "outingBoardOnlyActive", "Show board only during outing", -448)
    host.erase = button(host, "Erase the Tome", -502, function()
      if StaticPopup_Show then StaticPopup_Show("TOMEOFVENGEANCE_RESET") end
    end)
    host:SetHeight(550)
  end,
})
