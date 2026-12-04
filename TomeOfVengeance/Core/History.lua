local _, ns = ...

local H = { MAX = 100 }
ns.History = H
local U = ns.CoreUtil

local function signature(db)
  return ns.OutingIntegrity.sign("outing-history-v1", U.canonical(db.outingHistory))
end

function H.seal(db) db.outingHistorySeal = signature(db) end

function H.verify(db)
  if type(db.outingHistory) ~= "table" then return false end
  if db.outingHistorySeal == nil and next(db.outingHistory) == nil then return true end
  local ok, actual = pcall(signature, db)
  return ok and type(db.outingHistorySeal) == "string" and actual == db.outingHistorySeal
end

local function newest(a, b)
  if a.endedAt ~= b.endedAt then return a.endedAt > b.endedAt end
  if a.id ~= b.id then return a.id > b.id end
  return a.meName < b.meName
end

-- Caller supplies validated live state, never an unverified SavedVariables snapshot.
function H.record(db, state, me)
  if not state.id or not state.endedAt or not H.verify(db) then return false end
  if state.endedAt == state.startedAt and state.me.kills == 0 and state.me.deaths == 0 then
    local hasOther
    for name in pairs(state.members or {}) do if name ~= me then hasOther = true; break end end
    if not hasOther then return false end
  end
  local index = #db.outingHistory + 1
  for i, entry in ipairs(db.outingHistory) do
    if entry.id == state.id and entry.meName == me then
      if state.endedAt <= entry.endedAt then return false end
      index = i
      break
    end
  end
  local entry = { id = state.id, meName = me, startedAt = state.startedAt,
    endedAt = state.endedAt, starter = state.starter, members = {} }
  for _, row in ipairs(ns.Outing.board(state, me)) do
    entry.members[row.name] = { kills = row.kills, deaths = row.deaths, best = row.best }
  end
  db.outingHistory[index] = entry
  table.sort(db.outingHistory, newest)
  for i = #db.outingHistory, H.MAX + 1, -1 do db.outingHistory[i] = nil end
  H.seal(db)
  return true
end

function H.list(db)
  local entries = U.copy(db.outingHistory)
  table.sort(entries, newest)
  return entries
end

function H.standings(db, since)
  local members, rows, outings = {}, {}, {}
  for _, entry in ipairs(db.outingHistory) do
    local previous = outings[entry.id]
    if not previous or newest(entry, previous) then outings[entry.id] = entry end
  end
  for _, entry in pairs(outings) do
    if not since or entry.startedAt >= since then
      for name, rec in pairs(entry.members) do
        local row = members[name]
        if not row then
          row = { name = name, kills = 0, deaths = 0, outings = 0, best = 0 }
          members[name], rows[#rows + 1] = row, row
        end
        row.kills, row.deaths = row.kills + rec.kills, row.deaths + rec.deaths
        row.outings, row.best = row.outings + 1, math.max(row.best, rec.best)
      end
    end
  end
  table.sort(rows, function(a, b)
    if a.kills ~= b.kills then return a.kills > b.kills end
    if a.deaths ~= b.deaths then return a.deaths < b.deaths end
    return a.name < b.name
  end)
  return rows
end
