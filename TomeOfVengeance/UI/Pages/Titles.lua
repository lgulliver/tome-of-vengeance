local _, ns = ...

local Book, Theme, W = ns.UI.Book, ns.UI.Theme, ns.UI.Widgets
Book.registerSection("titles", {
  label = "titles", order = 5,
  buildIndex = function(host, db)
    W.heading(host, "Earned titles", 0)
    local y = -38
    host.rows = {}
    for _, group in ipairs({ { "total", "Overall" }, { "race", "Races" }, { "class", "Classes" }, { "special", "Deeds" } }) do
      local ids = {}
      for id in pairs(db.titles) do
        if id:match("^([^:]+):") == group[1] then ids[#ids + 1] = id end
      end
      table.sort(ids, function(a, b)
        local an, bn = ns.Titles.name(a), ns.Titles.name(b)
        return an == bn and a < b or an < bn
      end)
      if #ids > 0 then
        y = W.heading(host, group[2], y)
        for _, id in ipairs(ids) do
          local row = W.iconRow(host, y, {
            key = id, name = (db.activeTitle == id and "• " or "") .. ns.Titles.name(id),
            height = 44, nameColor = db.activeTitle == id and Theme.HEADING or Theme.TEXT,
            onClick = function() ns.App.db.activeTitle = id; Book.open("titles", id) end,
          })
          row.label:SetHeight(36)
          row.label:SetWordWrap(true)
          host.rows[#host.rows + 1] = row
          y = y - 46
        end
        y = y - 12
      end
    end
    if #host.rows == 0 then Book.text(host, "Your deeds have yet to earn a title.", y) end
    host:SetHeight(math.max(460, -y + 20))
  end,
  buildEntry = function(host, db)
    W.heading(host, "Your epithet", 0)
    Book.text(host, db.activeTitle and ns.Titles.name(db.activeTitle) or "Choose an earned title.", -42)
    Book.text(host, "Titles live within the Tome.", -80, 14, Theme.MUTED)
    host.bestSpree = Book.text(host, "Best spree ever: " .. db.bestSpree, -116, 14, Theme.HEADING)
  end,
})
