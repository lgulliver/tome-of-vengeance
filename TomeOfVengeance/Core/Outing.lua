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

-- Key and hash never leave this closure. Plain arithmetic only: WoW's bit
-- library differs between clients (Forever has no bit.tobit).
local KEY = "ToV.outing.v1:9d2f6b74c813a5e0"
local function xor8(a, b)
  local r, p = 0, 1
  for _ = 1, 8 do
    local x, y = a % 2, b % 2
    if x ~= y then r = r + p end
    a, b, p = (a - x) / 2, (b - y) / 2, p * 2
  end
  return r
end
-- FNV-1a, 32-bit. The prime is 2^24 + 403; splitting it keeps every product
-- below 2^53, so doubles stay exact.
local function hash(...)
  local text = KEY .. "|" .. table.concat({ ... }, "|")
  local h = 2166136261
  for i = 1, #text do
    local low = h % 256
    h = h - low + xor8(low, text:byte(i))
    h = ((h % 256) * 16777216 + h * 403) % 4294967296
  end
  return string.format("%08x", h)
end

-- Shared only through the addon's private namespace; never exported to _G.
ns.OutingIntegrity = {
  sign = hash,
  verify = function(sig, ...) return type(sig) == "string" and sig == hash(...) end,
}

local function normalized(sender)
  if type(sender) == "string" then return (sender:gsub("%s", "")) end
end

local function valid(msg)
  if type(msg) ~= "table" then return false end
  local starter, stamp = identity(msg.id)
  return starter ~= nil and (msg.kind == "S" or msg.kind == "E" or msg.kind == "T")
    and integer(msg.startedAt) and msg.startedAt == stamp
    and integer(msg.kills) and integer(msg.deaths) and integer(msg.seq)
end

local function signature(msg, sender)
  return hash(normalized(sender), msg.kind, msg.id, string.format("%.0f", msg.startedAt),
    string.format("%.0f", msg.kills), string.format("%.0f", msg.deaths), string.format("%.0f", msg.seq))
end

function O.encode(msg, sender)
  if not valid(msg) or not normalized(sender) then return end
  local text = string.format("%s|1|%s|%.0f|%.0f|%.0f|%.0f|%s", msg.kind, msg.id,
    msg.startedAt, msg.kills, msg.deaths, msg.seq, signature(msg, sender))
  if #text <= 255 then return text end
end

function O.decode(text, sender)
  if type(text) ~= "string" or #text > 255 or not normalized(sender) then return end
  local fields = {}
  for value in (text .. "|"):gmatch("([^|]*)|") do fields[#fields + 1] = value end
  if #fields ~= 8 or fields[2] ~= "1" then return end
  for i = 4, 7 do if not fields[i]:match("^%d+$") then return end end
  local msg = { kind = fields[1], id = fields[3], startedAt = tonumber(fields[4]),
    kills = tonumber(fields[5]), deaths = tonumber(fields[6]), seq = tonumber(fields[7]), sig = fields[8] }
  if valid(msg) and msg.sig == signature(msg, sender) then return msg end
end

local function copy(value)
  if type(value) ~= "table" then return value end
  local result = {}
  for k, v in pairs(value) do result[k] = copy(v) end
  return result
end

local function seal(state)
  if not state.id or not integer(state.startedAt) or type(state.me) ~= "table"
    or not integer(state.me.kills) or not integer(state.me.deaths) or not integer(state.seq) then return end
  return hash("save", state.id, string.format("%.0f", state.startedAt),
    string.format("%.0f", state.me.kills), string.format("%.0f", state.me.deaths), string.format("%.0f", state.seq))
end

function O.save(state)
  local saved = copy(state)
  saved.seal = seal(state)
  return saved
end

function O.restore(saved)
  local state = copy(saved)
  local reset = state.id ~= nil and (not seal(state) or state.seal ~= seal(state))
  if reset then state.me, state.seq = { kills = 0, deaths = 0 }, 0 end
  return state, reset
end

-- Sequence counts every outbound message, including START heartbeats and STOP.
function O.message(state, kind)
  state.seq = (state.seq or 0) + 1
  return { kind = kind, id = state.id, startedAt = state.startedAt,
    kills = state.me.kills, deaths = state.me.deaths, seq = state.seq }
end

function O.isActive(state) return state.id ~= nil and state.endedAt == nil end

local function begin(state, id, at, now)
  state.id, state.startedAt, state.starter = id, at, identity(id)
  state.endedAt, state.lastOther = nil, now
  state.me, state.members, state.sequences, state.seq = { kills = 0, deaths = 0 }, {}, {}, 0
end

function O.start(state, me, now)
  local id = me .. ":" .. string.format("%.0f", now)
  if state.id and now <= state.startedAt then return end
  begin(state, id, now, now)
  state.meName = me
  return O.message(state, "S")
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
  return O.message(state, "E")
end

function O.receive(state, msg, sender, auth, now)
  sender = normalized(sender)
  if not auth or not auth.guild or not valid(msg) or not sender or sender == state.meName
    or msg.sig ~= signature(msg, sender) then return end
  local previous = state.id == msg.id and state.members and state.members[sender]
  local sequence = state.id == msg.id and state.sequences and state.sequences[sender]
  if sequence and msg.seq < sequence then return end
  if msg.kind == "T" then
    local last = previous and previous.last or msg.startedAt
    local kills = previous and previous.kills or 0
    if previous and (msg.kills < kills or msg.deaths < previous.deaths or msg.seq < previous.seq) then return end
    if msg.kills - kills > math.max(0, now - last) / 2 + 1 then return end
  end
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
  state.sequences = state.sequences or {}
  state.sequences[sender] = msg.seq
  state.lastOther = now
  if msg.kind == "T" then
    state.members[sender] = { kills = msg.kills, deaths = msg.deaths, seq = msg.seq, last = now }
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
