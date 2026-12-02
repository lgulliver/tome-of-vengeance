local _, ns = ...

local Book, Theme, W = ns.UI.Book, ns.UI.Theme, ns.UI.Widgets
local Board, O = ns.UI.OutingBoard, ns.Outing
local Page = {}
ns.UI.OutingPage = Page

function Page.refresh() Book.refresh("outing") end

Book.registerSection("outing", {
  label = "outing", order = 5.5,
  buildIndex = function(host, db)
    local state, active = ns.App.outingState(), O.isActive(ns.App.outingState())
    W.heading(host, "Guild outing", 0)
    host.action = Board.button(host, active and "Stop Outing" or "Start Outing", -40, function()
      if O.isActive(ns.App.outingState()) then ns.App.stopOuting() else ns.App.startOuting() end
    end)
    Board.enabled(host.action, ns.App.canManageOuting())
    Book.text(host, "Only the group leader or a raid assistant can start or stop.", -82, 13, Theme.MUTED)
    if state.id then
      W.heading(host, active and "Live outing" or "Last outing", -154)
      Book.text(host, "Started by " .. (state.starter or "Unknown"), -192, 13)
      Book.text(host, "Duration · " .. Board.duration(state), -238, 13, Theme.MUTED)
    end
    Board.button(host, "Toggle floating board", -300, function() Board.toggle() end)
  end,
  buildEntry = function(host, db)
    local state = ns.App.outingState()
    W.heading(host, "Guild outing", 0)
    host.rows, host.badge, host.prompt = {}, nil, nil
    if not state.id then
      host.prompt = Book.text(host, "No outing yet. Gather your guild and press Start.", -46, 15)
      return
    end
    host.badge = W.badge(host, O.isActive(state) and "LIVE" or "FINAL", O.isActive(state) and Theme.KILL or Theme.MUTED)
    host.badge:SetPoint("TOPRIGHT", host, "TOPRIGHT", -12, 0)
    local rows, kills, deaths = Board.snapshot(state)
    local y = W.tiles(host, -44, {
      { label = "Guild kills", value = kills, color = Theme.KILL },
      { label = "Guild deaths", value = deaths, color = Theme.DEATH },
      { label = "On the board", value = #rows },
      { label = "MVP", value = rows[1] and rows[1].name:match("^[^-]+") or "—", color = Theme.HEADING },
    })
    local mvp = host.tiles[4].value
    mvp:SetFontObject(Theme.font(14))
    mvp:SetHeight(30)
    mvp:SetWordWrap(false)
    y = W.heading(host, "Leaderboard · " .. Board.duration(state), y)
    W.iconRow(host, y, { name = "#  Member", value = "K / D", height = 26, nameColor = Theme.MUTED })
    y = y - 28
    for i, rec in ipairs(rows) do
      local age = math.max(0, (state.endedAt or ns.Compat.outingTime()) - (rec.last or state.startedAt))
      local row = W.iconRow(host, y, { name = i .. "  " .. rec.name .. (rec.me and " (you)" or ""),
        value = W.tally(rec.kills, rec.deaths), sub = rec.me and "Your tally" or ("Last update · " .. age .. "s"), height = 48 })
      Board.own(row, rec.me)
      host.rows[#host.rows + 1] = row
      y = y - 48
    end
    host:SetHeight(math.max(460, -y + 16))
  end,
})
