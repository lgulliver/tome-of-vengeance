local _, ns = ...

local Search = {}
ns.Search = Search

function Search.matches(query, ...)
  if not query or query == "" then return true end
  query = query:lower()
  for i = 1, select("#", ...) do
    local field = select(i, ...)
    if type(field) == "string" and field:lower():find(query, 1, true) then return true end
  end
  return false
end

function Search.players(db, query, limit)
  local rows = {}
  for guid, rec in pairs(db.players) do
    if Search.matches(query, rec.name, rec.guild, rec.realm) then
      local row = ns.CoreUtil.copy(rec)
      row.guid = guid
      rows[#rows + 1] = row
    end
  end
  table.sort(rows, function(a, b)
    local at, bt = (a.kills or 0) + (a.deaths or 0), (b.kills or 0) + (b.deaths or 0)
    if at ~= bt then return at > bt end
    if (a.name or "") ~= (b.name or "") then return (a.name or "") < (b.name or "") end
    return a.guid < b.guid
  end)
  for i = #rows, (limit or 100) + 1, -1 do rows[i] = nil end
  return rows
end
