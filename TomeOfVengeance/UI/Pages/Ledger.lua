local _, ns = ...

local Book, Theme, W = ns.UI.Book, ns.UI.Theme, ns.UI.Widgets
local MenuUtil = MenuUtil
local Initialize, AddButton = UIDropDownMenu_Initialize, UIDropDownMenu_AddButton
local SetSelectedValue, SetText, SetWidth = UIDropDownMenu_SetSelectedValue, UIDropDownMenu_SetText, UIDropDownMenu_SetWidth
local kinds = { { label = "All", key = "all" }, { label = "Kills", key = "kill" }, { label = "Deaths", key = "death" } }

local function kindPicker(host)
  local function selected() return Book.ledgerKind or "all" end
  local function choose(key)
    Book.ledgerKind = key
    Book.refresh("ledger")
  end
  local control
  if MenuUtil and type(MenuUtil.CreateRadio) == "function" then
    control = Book.tryRegion(host, "DropdownButton", "WowStyle1DropdownTemplate")
    if control then
      local ready = true
      if type(control.SetupMenu) == "function" and type(control.SetDefaultText) == "function" then
        local ok = pcall(function()
          control:SetupMenu(function(_, root)
            if type(root.CreateRadio) ~= "function" then ready = false; return end
            for _, entry in ipairs(kinds) do
              root:CreateRadio(entry.label, function() return selected() == entry.key end,
                function() choose(entry.key) end)
            end
          end)
        end)
        if not ok or not ready then control:Hide(); control = nil end
      else control:Hide(); control = nil end
    end
  end
  if not control and type(Initialize) == "function" and type(AddButton) == "function"
    and type(SetSelectedValue) == "function" and type(SetText) == "function" then
    control = Book.tryRegion(host, "Frame", "UIDropDownMenuTemplate")
    if control then
      Initialize(control, function(_, level)
        for _, entry in ipairs(kinds) do
          AddButton({ text = entry.label, value = entry.key, checked = selected() == entry.key,
            func = function() choose(entry.key) end }, level)
        end
      end)
      SetSelectedValue(control, selected())
    end
  end
  if not control then
    control = W.button(host, "", -66, function()
      for i, entry in ipairs(kinds) do
        if entry.key == selected() then choose(kinds[i % #kinds + 1].key); return end
      end
    end)
  end
  control:SetSize(host:GetWidth() - 24, 28)
  control:SetPoint("TOPLEFT", host, "TOPLEFT", 12, -66)
  for _, entry in ipairs(kinds) do
    if entry.key == selected() then
      if control.label then control.label:SetText(entry.label .. " ›")
      elseif control.SetDefaultText then control:SetDefaultText(entry.label)
      else SetText(control, entry.label) end
    end
  end
  if not control.SetupMenu and not control.label and type(SetWidth) == "function" then
    SetWidth(control, control:GetWidth() - 50)
  end
  host.kindPicker = control
end

Book.registerSection("ledger", {
  label = "ledger", order = 4,
  buildIndex = function(host, db)
    W.heading(host, "Recent encounters", 0)
    Book.searchBox(host, "ledger", function() Book.refresh("ledger") end)
    kindPicker(host)
    local y = -106
    host.rows = {}
    for i = #db.ledger, 1, -1 do
      local event = db.ledger[i]
      local rec = db.players[event.guid]
      if ns.Search.matches(Book.queries.ledger, rec and rec.name, event.zone)
        and (not Book.ledgerKind or Book.ledgerKind == "all" or event.kind == Book.ledgerKind) then
        local row = W.iconRow(host, y, {
          name = (event.kind == "kill" and "Slew " or "Slain by ") .. W.name(rec and rec.name, rec and rec.realm),
          nameColor = event.kind == "kill" and Theme.KILL or Theme.DEATH,
          icon = W.classIcon(rec and rec.classFile)
            or { texture = "Interface\\Icons\\INV_Misc_Bone_Skull_01" },
          sub = date("%Y-%m-%d %H:%M", event.t) .. "\n" .. (event.zone or "Unknown zone")
            .. ((event.ctxKind or "world") ~= "world" and (" (" .. event.ctxKind .. ")") or ""),
          subHeight = 54, height = 88,
          onClick = function() Book.open("nemeses", event.guid) end,
        })
        row.event = event
        host.rows[#host.rows + 1] = row
        y = y - row:GetHeight() - 4
      end
    end
    if #host.rows == 0 then
      Book.text(host, #db.ledger == 0 and "No encounters recorded. Yet." or "No matching encounters.", y)
    end
    host:SetHeight(math.max(460, -y + 20))
  end,
  buildEntry = ns.UI.Nemeses.entry,
})
