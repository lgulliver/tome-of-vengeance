local _, ns = ...

local Book, Theme, W = ns.UI.Book, ns.UI.Theme, ns.UI.Widgets
local Page = {}
ns.UI.Guilds = Page

function Page.entry(host, db, key)
  local group = ns.Guilds.get(db, key)
  if not group then Book.text(host, "Choose a guild to read its tally.", -42); return end
  W.iconRow(host, 0, { name = group.name, nameColor = Theme.HEADING,
    sub = W.realmLine(group.realm, #group.members .. " members met") })
  local y = W.tiles(host, -58, {
    { value = group.kills, label = "You slew", color = Theme.KILL },
    { value = group.deaths, label = "Slew you", color = Theme.DEATH },
    { value = W.ratio(group.kills, group.deaths), label = "K / D" },
  })
  host.contexts = {}
  for _, kind in ipairs({ "world", "battleground", "arena" }) do
    local counts = group.ctx[kind]
    host.contexts[#host.contexts + 1] = W.iconRow(host, y, {
      name = kind:sub(1, 1):upper() .. kind:sub(2), value = W.tally(counts.k, counts.d), height = 28,
    })
    y = y - 30
  end
  y = W.heading(host, "Members met", y - 16)
  host.members = {}
  for _, rec in ipairs(group.members) do
    local guid = rec.guid
    local nemesis = ns.Nemesis.is(rec, db.settings.nemesisThreshold)
    host.members[#host.members + 1] = W.iconRow(host, y, {
      name = W.name(rec.name), nameColor = W.classColor(rec.classFile), value = W.tally(rec.kills, rec.deaths),
      badge = nemesis and "NEMESIS" or nil, height = 30,
      onClick = nemesis and function() Book.open("nemeses", guid) end or nil,
    })
    y = y - 32
  end
  host:SetHeight(math.max(460, -y + 20))
end

Book.registerSection("guilds", {
  label = "guilds", order = 3.5,
  buildIndex = function(host, db)
    W.heading(host, "Guilds", 0)
    Book.searchBox(host, "guilds", function() Book.refresh("guilds") end)
    local y = -70
    host.rows = {}
    local list = {}
    for _, group in ipairs(ns.Guilds.list(db)) do
      if ns.Search.matches(Book.queries.guilds, group.name, group.realm) then list[#list + 1] = group end
    end
    if #list == 0 then
      Book.text(host, (Book.queries.guilds or "") ~= "" and "No matching guilds." or "No guilded foes recorded yet.", y)
    end
    for _, group in ipairs(list) do
      local key = group.key
      host.rows[#host.rows + 1] = W.iconRow(host, y, {
        key = key, name = group.name, nameColor = Theme.HEADING,
        icon = { texture = "Interface\\Icons\\INV_BannerPVP_01" },
        sub = W.realmLine(group.realm, #group.members .. " met"), value = W.tally(group.kills, group.deaths),
        onClick = function() Book.open("guilds", key) end,
      })
      y = y - host.rows[#host.rows]:GetHeight() - 4
    end
    host:SetHeight(math.max(460, -y + 20))
  end,
  buildEntry = Page.entry,
})
