local _, ns = ...

local Hotspots = {}

function Hotspots.add(db, zone, subzone, counter, now)
  if not zone or zone == "" then zone = "Unknown zone" end
  local counts = db.zones[zone]
  if not counts then
    counts = { k = 0, d = 0, since = now, sub = {} }
    db.zones[zone] = counts
  end
  counts[counter] = counts[counter] + 1
  if now and (not counts.since or now < counts.since) then counts.since = now end
  if not subzone or subzone == "" then return end
  local sub = counts.sub[subzone]
  if not sub then
    sub = { k = 0, d = 0 }
    counts.sub[subzone] = sub
  end
  sub[counter] = sub[counter] + 1
  local size, least = 0, nil
  for name, row in pairs(counts.sub) do
    size = size + 1
    if name ~= subzone and (not least or row.k + row.d < counts.sub[least].k + counts.sub[least].d
      or (row.k + row.d == counts.sub[least].k + counts.sub[least].d and name < least)) then least = name end
  end
  if size > 50 then counts.sub[least] = nil end
end

local function rows(entries)
  local list = {}
  for zone, counts in pairs(entries) do
    list[#list + 1] = { zone = zone, k = counts.k, d = counts.d, since = counts.since }
  end
  table.sort(list, function(a, b)
    if a.k + a.d ~= b.k + b.d then return a.k + a.d > b.k + b.d end
    return a.zone < b.zone
  end)
  return list
end

function Hotspots.list(db)
  return rows(db.zones)
end

function Hotspots.get(db, zone)
  local counts = db.zones[zone]
  if not counts then return nil end
  return { zone = zone, k = counts.k, d = counts.d, since = counts.since, subs = rows(counts.sub) }
end

ns.Hotspots = Hotspots
