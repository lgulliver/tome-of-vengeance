local _, ns = ...

local Book, Theme, W = ns.UI.Book, ns.UI.Theme, ns.UI.Widgets
local Board, O = ns.UI.OutingBoard, ns.Outing
local Page = {}
local view, selectedHistory, season = "board", nil, "all"
local date, time = date, time
local H = ns.History
ns.UI.OutingPage = Page

function Page.refresh() Book.refresh("outing") end
local indexDuration, detailDuration
function Page.tick()
  if not Book.isShown("outing") then return end
  local state = ns.App.outingState()
  if indexDuration then indexDuration:SetText("Duration · " .. Board.duration(state)) end
  if detailDuration and view == "board" and state.id then
    detailDuration:SetText("Started by " .. W.name(state.starter) .. " · " .. Board.duration(state))
  end
end

local function relative(at)
  local seconds = math.max(0, ns.Compat.outingTime() - at)
  if seconds < 60 then return seconds .. "s ago" end
  if seconds < 3600 then return math.floor(seconds / 60) .. "m ago" end
  if seconds < 86400 then return math.floor(seconds / 3600) .. "h ago" end
  return math.floor(seconds / 86400) .. "d ago"
end

local function buildGrudges(host)
  host.action, host.badge, host.prompt = nil, nil, nil
  host.grudgeRows, host.avengedRows = {}, {}
  local state, rows = ns.App.grudgeState(), {}
  for _, rec in pairs(state.open) do rows[#rows + 1] = rec end
  table.sort(rows, function(a, b)
    if a.at ~= b.at then return a.at > b.at end
    return a.guid < b.guid
  end)
  local y = W.heading(host, "Grudges", 0)
  if #rows == 0 then
    Book.text(host, "No open guild grudges.", y, 13, Theme.MUTED)
    y = y - 32
  end
  for _, rec in ipairs(rows) do
    local row = W.iconRow(host, y, { name = W.name(rec.enemyName), nameColor = W.classColor(rec.classFile),
      value = rec.count > 1 and ("×" .. rec.count) or nil,
      sub = "slew " .. W.name(rec.victim) .. " · " .. relative(rec.at) })
    host.grudgeRows[#host.grudgeRows + 1] = row
    y = y - 54
  end
  y = W.heading(host, "Avenged", y - 10)
  if #state.history == 0 then
    Book.text(host, "No grudges avenged yet.", y, 13, Theme.MUTED)
    y = y - 32
  end
  for _, rec in ipairs(state.history) do
    local known = ns.App.db.players[rec.guid] or {}
    local row = W.iconRow(host, y, { name = W.name(rec.enemyName or known.name or rec.guid),
      nameColor = W.classColor(rec.classFile or known.classFile), sub = "avenged by " .. W.name(rec.avenger) })
    host.avengedRows[#host.avengedRows + 1] = row
    y = y - 54
  end
  host:SetHeight(math.max(460, -y + 16))
end

local MenuUtil = MenuUtil
local Initialize, AddButton = UIDropDownMenu_Initialize, UIDropDownMenu_AddButton
local SetSelectedValue, SetText, SetWidth = UIDropDownMenu_SetSelectedValue, UIDropDownMenu_SetText, UIDropDownMenu_SetWidth
local kinds = { { label = "All time", key = "all" }, { label = "Last 30 days", key = "30" },
  { label = "This month", key = "month" } }

local function seasonPicker(host)
  local function selected() return season end
  local function choose(key)
    season = key
    Page.refresh()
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
    control = W.button(host, "", -126, function()
      for i, entry in ipairs(kinds) do
        if entry.key == selected() then choose(kinds[i % #kinds + 1].key); return end
      end
    end)
  end
  control:SetSize(host:GetWidth() - 24, 28)
  control:SetPoint("TOPLEFT", host, "TOPLEFT", 12, -126)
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
  host.seasonPicker = control
end

local function snapshot(state)
  local rows, kills, deaths = O.board(state, state.meName or ns.Compat.me()), 0, 0
  for _, row in ipairs(rows) do kills, deaths = kills + row.kills, deaths + row.deaths end
  return rows, kills, deaths
end

local function historical(entry)
  return { id = entry.id, startedAt = entry.startedAt, endedAt = entry.endedAt, starter = entry.starter,
    meName = entry.meName, me = entry.members[entry.meName], members = entry.members }
end

local function historyIndex(host, y)
  local entries = H.list(ns.App.db)
  local chars, count = {}, 0
  for _, entry in ipairs(entries) do
    if not chars[entry.meName] then chars[entry.meName], count = true, count + 1 end
  end
  for _, entry in ipairs(entries) do
    local state = historical(entry)
    local rows, kills, deaths = snapshot(state)
    local rank
    for i, row in ipairs(rows) do if row.me then rank = i end end
    local row = W.iconRow(host, y, { name = date and date("%Y-%m-%d %H:%M", entry.startedAt) or tostring(entry.startedAt),
      value = W.tally(kills, deaths), height = 76, subHeight = 40,
      sub = Board.duration(state) .. " · Rank " .. rank .. (count > 1 and (" · " .. W.name(entry.meName)) or ""),
      onClick = function() selectedHistory = entry.id .. "|" .. entry.meName; Page.refresh() end })
    host.rows[#host.rows + 1] = row
    y = y - 80
  end
  if #entries == 0 then Book.text(host, "No past outings yet.", y, 13, Theme.MUTED) end
  host:SetHeight(math.max(460, -y + 20))
end

local function standings(host)
  local now, since = ns.Compat.outingTime(), nil
  if season == "30" then since = now - 30 * 86400
  elseif season == "month" and date and time then
    local month = date("*t", now)
    month.day, month.hour, month.min, month.sec, month.isdst = 1, 0, 0, 0, nil
    since = time(month)
  end
  local rows = H.standings(ns.App.db, since)
  local y = W.heading(host, "Season standings", 0)
  for i, rec in ipairs(rows) do
    local row = W.iconRow(host, y, { name = i .. "  " .. W.name(rec.name), value = W.tally(rec.kills, rec.deaths),
      sub = "from " .. rec.outings .. " outings · Best spree " .. rec.best, height = 52 })
    host.rows[#host.rows + 1] = row
    y = y - 56
  end
  if #rows == 0 then host.prompt = Book.text(host, "No outings in this period.", y, 13, Theme.MUTED) end
  host:SetHeight(math.max(460, -y + 20))
end

Book.registerSection("outing", {
  label = "outing", order = 5.5,
  buildIndex = function(host)
    local state = ns.App.outingState()
    local active = O.isActive(state)
    host.action, host.hint, host.seasonPicker, indexDuration = nil, nil, nil, nil
    host.rows = {}
    W.heading(host, view == "history" and "History" or view == "standings" and "Standings"
      or (active and "Current outing" or "Last outing"), 0)
    local function switch(target)
      view = view == target and "board" or target
      Page.refresh()
    end
    host.grudges = W.button(host, view == "grudges" and "View outing" or "View grudges", -34, function() switch("grudges") end)
    host.history = W.button(host, view == "history" and "View outing" or "History", -72, function() switch("history") end)
    host.standings = W.button(host, view == "standings" and "View outing" or "Standings", -72, function() switch("standings") end)
    host.history:SetWidth(112)
    host.history.label:SetWidth(112)
    host.standings:ClearAllPoints()
    host.standings:SetPoint("TOPLEFT", host, "TOPLEFT", 132, -72)
    host.standings:SetWidth(112)
    host.standings.label:SetWidth(112)
    if view == "history" then historyIndex(host, -116); return end
    if view == "standings" then seasonPicker(host); return end
    if state.id then
      local _, kills, deaths = snapshot(state)
      Book.text(host, "Started by " .. W.name(state.starter), -116, 13)
      indexDuration = Book.text(host, "Duration · " .. Board.duration(state), -140, 13, Theme.MUTED)
      Book.text(host, "Guild   " .. W.tally(kills, deaths), -164, 13)
    else
      Book.text(host, "No outing recorded yet.", -116, 13, Theme.MUTED)
    end
    local y = state.id and -200 or -152
    if not ns.App.canManageOuting() then
      host.hint = Book.text(host, "Only the group leader or a raid assistant can start or stop.", y, 13, Theme.MUTED)
      host.hint:SetHeight(62)
      y = y - 72
    end
    W.button(host, "Toggle floating board", y, function() Board.toggle() end)
  end,
  buildEntry = function(host)
    detailDuration = nil
    host.action, host.badge, host.prompt, host.duration = nil, nil, nil, nil
    host.rows = {}
    if view == "grudges" then buildGrudges(host); return end
    if view == "standings" then standings(host); return end
    local state = ns.App.outingState()
    if view == "history" then
      state = nil
      for _, entry in ipairs(H.list(ns.App.db)) do
        if selectedHistory == entry.id .. "|" .. entry.meName then state = historical(entry); break end
      end
      if not state then
        host.prompt = Book.text(host, "Choose a past outing to read its final board.", -46, 15)
        return
      end
    end
    local active = O.isActive(state)
    Book.text(host, "Guild outing", -3, 18, Theme.HEADING):SetWidth(140)
    if view == "board" then
      host.action = W.button(host, active and "Stop Outing" or "Start Outing", 0, function()
        if O.isActive(ns.App.outingState()) then ns.App.stopOuting() else ns.App.startOuting() end
      end)
      host.action:ClearAllPoints()
      host.action:SetPoint("TOPRIGHT", host, "TOPRIGHT", -12, 0)
      host.action:SetWidth(128)
      host.action.label:SetWidth(128)
      Board.enabled(host.action, ns.App.canManageOuting())
    end
    host.rows, host.badge, host.prompt, host.duration = {}, nil, nil, nil
    if not state.id then
      host.prompt = Book.text(host, "No outing yet. Gather your guild and press Start.", -46, 15)
      return
    end
    host.badge = W.badge(host, active and "LIVE" or "FINAL", active and Theme.KILL or Theme.MUTED)
    host.badge:SetPoint("TOPLEFT", host, "TOPLEFT", 158, -3)
    detailDuration = Book.text(host, "Started by " .. W.name(state.starter) .. " · " .. Board.duration(state), -36, 13, Theme.MUTED)
    host.duration = detailDuration
    local rows, kills, deaths = snapshot(state)
    local y = W.tiles(host, -64, {
      { label = "Guild kills", value = kills, color = Theme.KILL },
      { label = "Guild deaths", value = deaths, color = Theme.DEATH },
      { label = "On the board", value = #rows },
      { label = "MVP", value = rows[1] and rows[1].kills > 0 and W.name(rows[1].name) or "—", color = Theme.HEADING },
      { label = "Best spree", value = Board.best(rows), color = Theme.HEADING },
    })
    host.tiles[5].value:SetFontObject(Theme.font(12))
    host.tiles[5].value:SetHeight(30)
    local mvp = host.tiles[4].value
    mvp:SetFontObject(Theme.font(14))
    mvp:SetHeight(30)
    mvp:SetWordWrap(false)
    y = W.heading(host, "Leaderboard", y)
    local heading = W.iconRow(host, y, { name = "#  Member", value = "K / D", height = 26, nameColor = Theme.MUTED })
    Board.spree(heading, {})
    heading.streak:SetText(Board.FIRE)
    y = y - 28
    for i, rec in ipairs(rows) do
      local age = math.max(0, (state.endedAt or ns.Compat.outingTime()) - (rec.last or state.startedAt))
      local height = rec.me and 28 or 48
      local row = W.iconRow(host, y, { name = i .. "  " .. W.name(rec.name) .. (rec.me and " (you)" or ""),
        value = W.tally(rec.kills, rec.deaths), sub = view == "board" and not rec.me and ("Last update · " .. age .. "s") or nil, height = height })
      Board.own(row, rec.me)
      Board.spree(row, rec)
      host.rows[#host.rows + 1] = row
      y = y - height
    end
    host:SetHeight(math.max(460, -y + 16))
  end,
})
