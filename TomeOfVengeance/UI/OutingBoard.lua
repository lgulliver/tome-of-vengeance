local _, ns = ...

local Book, Theme, W, O = ns.UI.Book, ns.UI.Theme, ns.UI.Widgets, ns.Outing
local Board = {}
ns.UI.OutingBoard = Board

function Board.duration(state)
  local seconds = math.max(0, (state.endedAt or ns.Compat.outingTime()) - (state.startedAt or ns.Compat.outingTime()))
  return string.format("%dh %dm", math.floor(seconds / 3600), math.floor(seconds % 3600 / 60))
end

function Board.snapshot(state)
  local rows, kills, deaths = O.board(state, ns.Compat.me()), 0, 0
  for _, row in ipairs(rows) do kills, deaths = kills + row.kills, deaths + row.deaths end
  return rows, kills, deaths
end

function Board.summary(state)
  local rows, kills, deaths = Board.snapshot(state)
  local top = rows[1]
  return string.format("Tome of Vengeance outing: %d kills, %d deaths in %s. Top: %s (%d).",
    kills, deaths, Board.duration(state), top and top.name:match("^[^-]+") or "None", top and top.kills or 0)
end

function Board.button(host, label, y, click)
  -- Blizzard's red panel button; the gold label sits over its empty text slot.
  local button = Book.region(host, "Button", "UIPanelButtonTemplate")
  button:SetSize(host:GetWidth() - 24, 28)
  button:SetPoint("TOPLEFT", host, "TOPLEFT", 12, y)
  button.label = Book.text(button, label, -7, 13, Theme.HEADING)
  button.label:SetPoint("TOPLEFT", button, "TOPLEFT", 0, -7)
  button.label:SetWidth(button:GetWidth())
  button.label:SetJustifyH("CENTER")
  button:SetScript("OnClick", click)
  return button
end

function Board.enabled(button, enabled)
  button:SetEnabled(enabled)
  -- The template greys its own art; dim the overlaid label to match.
  button.label:SetTextColor(unpack(enabled and Theme.HEADING or Theme.MUTED))
end

function Board.own(row, mine)
  if not row.own then
    row.own = row:CreateTexture(nil, "BACKGROUND")
    row.own:SetAllPoints()
    row.own:SetColorTexture(1, 0.82, 0, 0.12)
  end
  row.own:SetShown(mine)
end

local function create()
  if Board.frame then return Board.frame end
  local frame = Theme.panel(UIParent, "raised")
  Board.frame = frame
  -- Theme panels use a solid backing border. Keep this board's centre transparent.
  frame.edges = { frame.border }
  for i, anchors in ipairs({
    { "TOPLEFT", "TOPRIGHT", -2, 2, 2, 2 },
    { "BOTTOMLEFT", "BOTTOMRIGHT", -2, -2, 2, -2 },
    { "TOPLEFT", "BOTTOMLEFT", -2, 0, -2, 0 },
    { "TOPRIGHT", "BOTTOMRIGHT", 2, 0, 2, 0 },
  }) do
    local edge = i == 1 and frame.border or frame:CreateTexture(nil, "BACKGROUND")
    edge:ClearAllPoints()
    edge:SetTexture(Theme.media.flat)
    edge:SetPoint(anchors[1], frame, anchors[1], anchors[3], anchors[4])
    edge:SetPoint(anchors[2], frame, anchors[2], anchors[5], anchors[6])
    if i <= 2 then edge:SetHeight(2) else edge:SetWidth(2) end
    frame.edges[i] = edge
  end
  frame:SetSize(306, 330)
  frame:SetClampedToScreen(true)
  frame:SetMovable(true)
  frame:EnableMouse(true)
  frame:RegisterForDrag("LeftButton")
  local pos = ns.App.db.settings.outingBoard
  frame:SetPoint(pos.point or "CENTER", UIParent, pos.relativePoint or "CENTER", pos.x or 350, pos.y or 0)
  frame:SetScript("OnDragStart", function(self)
    if not ns.App.db.settings.outingBoardLocked then self:StartMoving() end
  end)
  frame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    if ns.App.db.settings.outingBoardLocked then return end
    local point, _, relativePoint, x, y = self:GetPoint()
    local saved = ns.App.db.settings.outingBoard
    saved.point, saved.relativePoint, saved.x, saved.y = point, relativePoint, x, y
  end)
  Book.text(frame, "Guild Outing", -12, 16, Theme.HEADING):SetWidth(230)
  frame.duration = Book.text(frame, "", -36, 12, Theme.MUTED)
  frame.close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
  frame.close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -2, -2)
  frame.close:SetScript("OnClick", function()
    ns.App.db.settings.outingBoard.shown = false
    frame:Hide()
  end)
  frame.rows = {}
  for i = 1, 6 do
    frame.rows[i] = W.iconRow(frame, -62 - (i - 1) * 28, { height = 26, value = "0 / 0", valueWidth = 88 })
    frame.rows[i].sub:Hide()
  end
  frame.total = Book.text(frame, "", -240, 13, Theme.TEXT)
  frame.stop = Board.button(frame, "Stop", -270, function() ns.App.stopOuting() end)
  frame.final = CreateFrame("Frame", nil, frame)
  frame.final:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -62)
  frame.final:SetSize(306, 130)
  frame.final.label = Book.text(frame.final, "", 0, 14, Theme.MUTED)
  frame.final.total = Book.text(frame.final, "", -28, 24)
  frame.final.mvp = Book.text(frame.final, "", -64, 14)
  frame.final.open = Board.button(frame.final, "Full board in the Tome → Outing", -94, function() Book.open("outing") end)
  frame.start = Board.button(frame.final, "Start Outing", -130, function() ns.App.startOuting() end)
  frame:Hide()
  return frame
end

function Board.refresh(event)
  local state, settings = ns.App.outingState(), ns.App.db.settings
  local frame = create()
  if event == "started" or event == "joined" then settings.outingBoard.shown = settings.outingBoardEnabled end
  if event == "resumed" and settings.outingBoard.shown == nil then settings.outingBoard.shown = settings.outingBoardEnabled end
  local active = O.isActive(state)
  frame.fill:SetColorTexture(Theme.PANEL[1], Theme.PANEL[2], Theme.PANEL[3], settings.outingBoardOpacity / 100)
  for _, edge in ipairs(frame.edges) do
    edge:SetVertexColor(Theme.EDGE[1], Theme.EDGE[2], Theme.EDGE[3], settings.outingBoardOpacity / 100)
  end
  frame:SetScale(settings.outingBoardScale / 100)
  if settings.outingBoardLocked then frame:StopMovingOrSizing() end
  frame:SetShown(settings.outingBoard.shown == true and (active or not settings.outingBoardOnlyActive))
  local rows, kills, deaths = Board.snapshot(state)
  frame.duration:SetText(active and Board.duration(state) or "Ended")
  frame.visibleRows = {}
  for _, row in ipairs(frame.rows) do row:Hide() end
  if active then
    local chosen = {}
    for i, rec in ipairs(rows) do
      if i <= 5 or rec.me then chosen[#chosen + 1] = { rank = i, rec = rec } end
    end
    for i, entry in ipairs(chosen) do
      local row, rec = frame.rows[i], entry.rec
      row.label:SetText(entry.rank .. "  " .. (rec.me and "You" or W.name(rec.name)))
      row.count:SetText(W.tally(rec.kills, rec.deaths))
      Board.own(row, rec.me)
      row:Show()
      frame.visibleRows[#frame.visibleRows + 1] = row
    end
    local y = -68 - #chosen * 28
    frame.total:ClearAllPoints()
    frame.total:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, y)
    frame.total:SetText("Guild   " .. W.tally(kills, deaths))
    frame.total:Show()
    frame.stop:ClearAllPoints()
    frame.stop:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, y - 28)
    Board.enabled(frame.stop, ns.App.canManageOuting())
    frame.stop:Show()
    frame.final:Hide()
    frame:SetHeight(-y + 68)
  else
    frame.total:Hide()
    frame.stop:Hide()
    frame.final:Show()
    frame.final.label:SetText(state.id and ("Final · " .. Board.duration(state)) or "No outing yet")
    frame.final.total:SetText(W.tally(kills, deaths))
    frame.final.mvp:SetText(rows[1] and rows[1].kills > 0 and ("MVP " .. W.name(rows[1].name) .. " (" .. rows[1].kills .. ")") or "MVP —")
    Board.enabled(frame.start, ns.App.canManageOuting())
    frame:SetHeight(240)
  end
end

function Board.toggle()
  local settings = ns.App.db.settings
  settings.outingBoard.shown = not settings.outingBoard.shown
  Board.refresh()
end
