local _, ns = ...

local Book, Theme, W = ns.UI.Book, ns.UI.Theme, ns.UI.Widgets
local Page = {}
ns.UI.Nemeses = Page

local function identity(rec)
  local race, class = ns.Roster.race(rec.raceFile), ns.Roster.class(rec.classFile)
  if not race and not class then return "Unknown" end
  return (race and Book.display(race, "race") or "") .. (race and class and " " or "")
    .. (class and Book.display(class, "class") or "")
end

function Page.entry(host, db, guid)
  local rec = db.players[guid]
  if not rec then Book.text(host, "Choose a foe to read their story.", -42); return end
  host.header = W.iconRow(host, 0, {
    name = W.name(rec.name), nameColor = W.classColor(rec.classFile), icon = W.classIcon(rec.classFile),
    sub = identity(rec) .. (rec.level and (" · Level " .. rec.level) or "") .. " · "
      .. (rec.guild or "No guild") .. (W.realm(rec.realm) ~= "" and (" · " .. W.realm(rec.realm)) or ""),
    subHeight = 54, height = 88,
    badge = ns.Nemesis.is(rec, db.settings.nemesisThreshold) and "NEMESIS" or nil,
  })
  local y = W.tiles(host, -96, {
    { value = rec.kills, label = "You slew", color = Theme.KILL },
    { value = rec.deaths, label = "Slew you", color = Theme.DEATH },
    { value = math.max(rec.deaths - rec.kills, 0), label = "Still owed" },
  })
  y = W.heading(host, "Where", y)
  for _, kind in ipairs({ "world", "battleground", "arena" }) do
    local counts = rec.ctx and rec.ctx[kind] or { k = 0, d = 0 }
    y = W.kv(host, y, kind:sub(1, 1):upper() .. kind:sub(2), W.tally(counts.k, counts.d), counts.k + counts.d == 0)
  end
  y = W.heading(host, "Met", y - 12)
  for _, field in ipairs({ "first", "last" }) do
    local met = rec[field]
    local stamp = met and met.t and date("%Y-%m-%d %H:%M", met.t) or "Unknown"
    Book.text(host, (field == "first" and "First met: " or "Last met: ") .. stamp, y, 14)
    Book.text(host, met and met.zone or "Unknown zone", y - 21, 12, Theme.MUTED)
    y = y - 49
  end
  for i = #db.ledger, 1, -1 do
    local event = db.ledger[i]
    if event.guid == guid then
      if event.kind == "kill" then Book.text(host, "Avenged", y - 12, 16, Theme.KILL); y = y - 36 end
      break
    end
  end
  host:SetHeight(math.max(460, -y + 20))
end

Book.registerSection("nemeses", {
  label = "nemeses", order = 3,
  buildIndex = function(host, db)
    W.heading(host, "Nemeses", 0)
    Book.searchBox(host, "nemeses", function() Book.refresh("nemeses") end)
    local y = -70
    host.rows = {}
    local query = Book.queries.nemeses or ""
    local list = query ~= "" and ns.Search.players(db, query) or ns.Nemesis.list(db)
    if #list == 0 then
      Book.text(host, query ~= "" and "No matching foes." or "No one has bested you thrice. Yet.", y)
    end
    for _, rec in ipairs(list) do
      local guid = rec.guid
      host.rows[#host.rows + 1] = W.iconRow(host, y, {
        key = guid, name = W.name(rec.name), nameColor = W.classColor(rec.classFile),
        icon = W.classIcon(rec.classFile), sub = identity(rec) .. (rec.level and (" · " .. rec.level) or ""),
        value = W.tally(rec.kills, rec.deaths), onClick = function() Book.open("nemeses", guid) end,
      })
      y = y - host.rows[#host.rows]:GetHeight() - 4
    end
    host:SetHeight(math.max(460, -y + 20))
  end,
  buildEntry = Page.entry,
})
