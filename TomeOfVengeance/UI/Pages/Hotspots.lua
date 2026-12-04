local _, ns = ...

local Book, Theme, W = ns.UI.Book, ns.UI.Theme, ns.UI.Widgets
local date = date
local Page = {}
ns.UI.Hotspots = Page

function Page.entry(host, db, zone)
  local row = ns.Hotspots.get(db, zone)
  if not row then
    Book.text(host, next(db.zones) and "Choose a zone to read its tally." or "No blood spilled yet.", -42)
    return
  end
  W.iconRow(host, 0, { name = row.zone, nameColor = Theme.HEADING })
  local y = W.tiles(host, -58, {
    { value = row.k, label = "You slew", color = Theme.KILL },
    { value = row.d, label = "Slew you", color = Theme.DEATH },
    { value = W.ratio(row.k, row.d), label = "K / D" },
  })
  y = W.heading(host, "Subzones", y)
  for _, sub in ipairs(row.subs) do
    y = W.kv(host, y, sub.zone, W.tally(sub.k, sub.d))
  end
  if row.since and type(date) == "function" then
    Book.text(host, "Counting from " .. date("%Y-%m-%d", row.since), y - 16, 12, Theme.MUTED)
    y = y - 46
  end
  host:SetHeight(math.max(460, -y + 20))
end

Book.registerSection("hotspots", {
  label = "hotspots", order = 4.5,
  buildIndex = function(host, db)
    local y = W.heading(host, "Hotspots", 0)
    host.rows = {}
    for _, row in ipairs(ns.Hotspots.list(db)) do
      local zone = row.zone
      host.rows[#host.rows + 1] = W.iconRow(host, y, {
        key = zone, name = zone, nameColor = Theme.HEADING, value = W.tally(row.k, row.d), height = 30,
        onClick = function() Book.open("hotspots", zone) end,
      })
      y = y - host.rows[#host.rows]:GetHeight() - 2
    end
    if #host.rows == 0 then Book.text(host, "No blood spilled yet.", y) end
    host:SetHeight(math.max(460, -y + 20))
  end,
  buildEntry = Page.entry,
})
