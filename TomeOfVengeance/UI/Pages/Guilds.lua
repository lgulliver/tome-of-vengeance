local _, ns = ...

local Book, Theme = ns.UI.Book, ns.UI.Theme
local Page = {}
ns.UI.Guilds = Page

function Page.entry(host, db, key)
  local group = ns.Guilds.get(db, key)
  if not group then Book.text(host, "Choose a guild to read its tally.", -42); return end
  Book.text(host, group.name, 0, 20, Theme.BLOOD)
  Book.text(host, group.realm, -35)
  Book.text(host, "Slain: " .. group.kills, -70)
  Book.text(host, "Slain by: " .. group.deaths, -92)
  local y = -130
  for _, kind in ipairs({ "world", "battleground", "arena" }) do
    local counts = group.ctx[kind]
    Book.text(host, kind:sub(1, 1):upper() .. kind:sub(2) .. ": " .. counts.k .. " / " .. counts.d, y, 14)
    y = y - 24
  end
  Book.text(host, "Members met", y - 16, 16)
  y = y - 45
  for _, rec in ipairs(group.members) do
    local label = (rec.name or "Unknown") .. "   " .. rec.kills .. " / " .. rec.deaths
    if ns.Nemesis.is(rec, db.settings.nemesisThreshold) then
      local guid = rec.guid
      local row = Book.region(host, "Button")
      row:SetSize(366, 24)
      row:SetPoint("TOPLEFT", host, "TOPLEFT", 0, y)
      Book.highlight(row)
      Book.text(row, label, 0, 14)
      row:SetScript("OnClick", function() Book.open("nemeses", guid) end)
    else
      Book.text(host, label, y, 14)
    end
    y = y - 26
  end
  host:SetHeight(math.max(420, -y + 20))
end

Book.registerSection("guilds", {
  label = "guilds", order = 3.5,
  buildIndex = function(host, db)
    Book.text(host, "Guilds", 0, 20, Theme.BLOOD)
    host.rows = {}
    local list = ns.Guilds.list(db)
    if #list == 0 then Book.text(host, "No guilded foes recorded yet.", -42) end
    for i, group in ipairs(list) do
      local key = group.key
      local row = Book.region(host, "Button")
      row:SetSize(366, 54)
      row:SetPoint("TOPLEFT", host, "TOPLEFT", 12, -38 - (i - 1) * 58)
      row.key = key
      Book.highlight(row)
      Book.text(row, group.name .. "   " .. group.kills .. " / " .. group.deaths, 0)
      Book.text(row, group.realm .. " · " .. #group.members .. " met", -25, 12)
      row:SetScript("OnClick", function() Book.open("guilds", key) end)
      host.rows[#host.rows + 1] = row
    end
    host:SetHeight(math.max(420, 42 + #list * 58))
  end,
  buildEntry = Page.entry,
})
