local _, ns = ...

local O = { PREFIX = "TOVOUT", VERSION = 1, THROTTLE = 2, HEARTBEAT = 30, RESEND_START = 120, TIMEOUT = 1800 }

local function integer(value)
  return type(value) == "number" and value >= 0 and value < math.huge and value == math.floor(value)
end

local function identity(id)
  if type(id) ~= "string" then return end
  local starter, stamp = id:match("^([^|:%s]+%-[^|:%s]+):(%d+)$")
  if starter and integer(tonumber(stamp)) then return starter, tonumber(stamp) end
end

local function valid(msg)
  if type(msg) ~= "table" then return false end
  local starter, stamp = identity(msg.id)
  if not starter then return false end
  if msg.kind == "E" then return true end
  if msg.kind ~= "S" and msg.kind ~= "T" then return false end
  if not integer(msg.startedAt) or msg.startedAt ~= stamp then return false end
  return msg.kind == "S" or (integer(msg.kills) and integer(msg.deaths))
end

function O.encode(msg)
  if not valid(msg) then return end
  local text = msg.kind .. "|1|" .. msg.id
  if msg.kind ~= "E" then text = text .. "|" .. string.format("%.0f", msg.startedAt) end
  if msg.kind == "T" then text = text .. "|" .. string.format("%.0f|%.0f", msg.kills, msg.deaths) end
  if #text <= 255 then return text end
end

function O.decode(text)
  if type(text) ~= "string" or #text > 255 then return end
  local fields = {}
  for value in (text .. "|"):gmatch("([^|]*)|") do fields[#fields + 1] = value end
  local kind = fields[1]
  local count = kind == "E" and 3 or kind == "S" and 4 or kind == "T" and 6
  if not count or #fields ~= count or fields[2] ~= "1" then return end
  for i = 4, count do if not fields[i]:match("^%d+$") then return end end
  local msg = { kind = kind, id = fields[3], startedAt = tonumber(fields[4]),
    kills = tonumber(fields[5]), deaths = tonumber(fields[6]) }
  if valid(msg) then return msg end
end

function O.isActive(state) return state.id ~= nil and state.endedAt == nil end

local function begin(state, id, at, now)
  state.id, state.startedAt, state.starter = id, at, identity(id)
  state.endedAt, state.lastOther = nil, now
  state.me, state.members = { kills = 0, deaths = 0 }, {}
end

function O.start(state, me, now)
  local id = me .. ":" .. string.format("%.0f", now)
  if state.id and now <= state.startedAt then return end
  begin(state, id, now, now)
  state.meName = me
  return { kind = "S", id = id, startedAt = now }
end

local function finish(state, now)
  state.endedAt, state.endedId = now, state.id
  -- Keep STOP final even if a later outing replaces the last result.
  state.endedIds = state.endedIds or {}
  state.endedIds[state.id] = true
end

function O.stop(state, now)
  if not O.isActive(state) then return end
  finish(state, now)
  return { kind = "E", id = state.id }
end

function O.receive(state, msg, sender, auth, now)
  if not auth or not auth.guild or not valid(msg) or sender == state.meName then return end
  if (msg.kind == "S" or msg.kind == "E") and not auth.leader then return end
  if msg.kind == "E" then
    -- A delayed STOP still tombstones its id without ending a different outing.
    state.endedIds = state.endedIds or {}
    state.endedIds[msg.id] = true
    if msg.id == state.id then
      local active = O.isActive(state)
      finish(state, state.endedAt or now)
      return active and "ended" or nil
    end
    return
  end
  if state.endedId == msg.id or (state.endedIds and state.endedIds[msg.id]) then return end
  local event
  if state.id ~= msg.id then
    if state.startedAt and (msg.startedAt < state.startedAt
      or (msg.startedAt == state.startedAt and msg.id <= state.id)) then return end
    begin(state, msg.id, msg.startedAt, now)
    event = msg.kind == "S" and "started" or "joined"
  elseif not O.isActive(state) then
    state.endedAt = nil
    event = "joined"
  end
  state.lastOther = now
  if msg.kind == "T" then
    local previous = state.members[sender]
    state.members[sender] = { kills = math.max(msg.kills, previous and previous.kills or 0),
      deaths = math.max(msg.deaths, previous and previous.deaths or 0), last = now }
  end
  return event or "updated"
end

function O.credit(state, field)
  if O.isActive(state) and (field == "kills" or field == "deaths") then state.me[field] = state.me[field] + 1 end
end

function O.tick(state, now)
  if O.isActive(state) and now - (state.lastOther or state.startedAt) >= O.TIMEOUT then
    finish(state, now)
    return "ended"
  end
end

function O.leaveGroup(state, now)
  if O.isActive(state) then state.endedAt = now end
end

function O.board(state, me)
  local rows = {}
  if not state.id then return rows end
  for name, rec in pairs(state.members or {}) do
    if name ~= me then rows[#rows + 1] = { name = name, kills = rec.kills, deaths = rec.deaths, last = rec.last, me = false } end
  end
  rows[#rows + 1] = { name = me, kills = state.me.kills, deaths = state.me.deaths,
    last = state.lastMe or state.startedAt, me = true }
  table.sort(rows, function(a, b)
    if a.kills ~= b.kills then return a.kills > b.kills end
    if a.deaths ~= b.deaths then return a.deaths < b.deaths end
    return a.name < b.name
  end)
  return rows
end

ns.Outing = O
