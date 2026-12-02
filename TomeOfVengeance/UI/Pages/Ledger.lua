local _, ns = ...

local Book, Theme, W = ns.UI.Book, ns.UI.Theme, ns.UI.Widgets
Book.registerSection("ledger", {
  label = "ledger", order = 4,
  buildIndex = function(host, db)
    local y = W.heading(host, "Recent encounters", 0)
    host.rows = {}
    if #db.ledger == 0 then Book.text(host, "No encounters recorded. Yet.", -42) end
    for i = #db.ledger, 1, -1 do
      local event = db.ledger[i]
      local rec = db.players[event.guid]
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
      y = y - 92
    end
    host:SetHeight(math.max(460, -y + 20))
  end,
  buildEntry = ns.UI.Nemeses.entry,
})
