local _, ns = ...

local Book, Theme, W = ns.UI.Book, ns.UI.Theme, ns.UI.Widgets
local Board, O = ns.UI.OutingBoard, ns.Outing
local Page = {}
ns.UI.OutingPage = Page

function Page.refresh() Book.refresh("outing") end

Book.registerSection("outing", {
  label = "outing", order = 5.5,
  buildIndex = function(host)
    local state = ns.App.outingState()
    local active = O.isActive(state)
    host.action, host.hint = nil, nil
    W.heading(host, active and "Current outing" or "Last outing", 0)
    if state.id then
      local _, kills, deaths = Board.snapshot(state)
      Book.text(host, "Started by " .. W.name(state.starter), -40, 13)
      Book.text(host, "Duration · " .. Board.duration(state), -64, 13, Theme.MUTED)
      Book.text(host, "Guild   " .. W.tally(kills, deaths), -88, 13)
    else
      Book.text(host, "No outing recorded yet.", -40, 13, Theme.MUTED)
    end
    local y = state.id and -124 or -76
    if not ns.App.canManageOuting() then
      host.hint = Book.text(host, "Only the group leader or a raid assistant can start or stop.", y, 13, Theme.MUTED)
      host.hint:SetHeight(62)
      y = y - 72
    end
    Board.button(host, "Toggle floating board", y, function() Board.toggle() end)
  end,
  buildEntry = function(host)
    local state = ns.App.outingState()
    local active = O.isActive(state)
    Book.text(host, "Guild outing", -3, 18, Theme.HEADING):SetWidth(140)
    host.action = Board.button(host, active and "Stop Outing" or "Start Outing", 0, function()
      if O.isActive(ns.App.outingState()) then ns.App.stopOuting() else ns.App.startOuting() end
    end)
    host.action:ClearAllPoints()
    host.action:SetPoint("TOPRIGHT", host, "TOPRIGHT", -12, 0)
    host.action:SetWidth(128)
    host.action.label:SetWidth(128)
    Board.enabled(host.action, ns.App.canManageOuting())
    host.rows, host.badge, host.prompt = {}, nil, nil
    if not state.id then
      host.prompt = Book.text(host, "No outing yet. Gather your guild and press Start.", -46, 15)
      return
    end
    host.badge = W.badge(host, active and "LIVE" or "FINAL", active and Theme.KILL or Theme.MUTED)
    host.badge:SetPoint("TOPLEFT", host, "TOPLEFT", 158, -3)
    Book.text(host, "Started by " .. W.name(state.starter) .. " · " .. Board.duration(state), -36, 13, Theme.MUTED)
    local rows, kills, deaths = Board.snapshot(state)
    local y = W.tiles(host, -64, {
      { label = "Guild kills", value = kills, color = Theme.KILL },
      { label = "Guild deaths", value = deaths, color = Theme.DEATH },
      { label = "On the board", value = #rows },
      { label = "MVP", value = rows[1] and rows[1].kills > 0 and W.name(rows[1].name) or "—", color = Theme.HEADING },
    })
    local mvp = host.tiles[4].value
    mvp:SetFontObject(Theme.font(14))
    mvp:SetHeight(30)
    mvp:SetWordWrap(false)
    y = W.heading(host, "Leaderboard", y)
    W.iconRow(host, y, { name = "#  Member", value = "K / D", height = 26, nameColor = Theme.MUTED })
    y = y - 28
    for i, rec in ipairs(rows) do
      local age = math.max(0, (state.endedAt or ns.Compat.outingTime()) - (rec.last or state.startedAt))
      local height = rec.me and 28 or 48
      local row = W.iconRow(host, y, { name = i .. "  " .. W.name(rec.name) .. (rec.me and " (you)" or ""),
        value = W.tally(rec.kills, rec.deaths), sub = not rec.me and ("Last update · " .. age .. "s") or nil, height = height })
      Board.own(row, rec.me)
      host.rows[#host.rows + 1] = row
      y = y - height
    end
    host:SetHeight(math.max(460, -y + 16))
  end,
})
