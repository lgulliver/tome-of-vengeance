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
    and integer(msg.streak or 0) and integer(msg.best or 0)
    and (msg.killer == nil or (type(msg.killer) == "string" and not msg.killer:find("|", 1, true)))
end

local function signature(msg, sender)
  local base = { normalized(sender), msg.kind, msg.id, string.format("%.0f", msg.startedAt),
    string.format("%.0f", msg.kills), string.format("%.0f", msg.deaths), string.format("%.0f", msg.seq) }
  if msg.kind == "T" then
    base[#base + 1], base[#base + 2], base[#base + 3] = string.format("%.0f", msg.streak or 0),
      string.format("%.0f", msg.best or 0), msg.killer or ""
  end
  return hash(unpack(base))
end

function O.encode(msg, sender)
  if not valid(msg) or not normalized(sender) then return end
  local wire = {}
  for k, v in pairs(msg) do wire[k] = v end
  local function encode()
    local extra = wire.kind == "T" and string.format("|%.0f|%.0f|%s", wire.streak or 0,
      wire.best or 0, wire.killer or "") or ""
    return string.format("%s|1|%s|%.0f|%.0f|%.0f|%.0f%s|%s", wire.kind, wire.id,
      wire.startedAt, wire.kills, wire.deaths, wire.seq, extra, signature(wire, sender))
  end
  local text = encode()
  if #text > 255 and wire.kind == "T" then
    local killer = wire.killer or ""
    local size = math.max(0, #killer - (#text - 255))
    while size > 0 and killer:byte(size + 1) and killer:byte(size + 1) >= 128
      and killer:byte(size + 1) < 192 do size = size - 1 end
    wire.killer = killer:sub(1, size)
    text = encode()
  end
  if #text <= 255 then return text end
end

function O.decode(text, sender)
  if type(text) ~= "string" or #text > 255 or not normalized(sender) then return end
  local fields = {}
  for value in (text .. "|"):gmatch("([^|]*)|") do fields[#fields + 1] = value end
  local tally = fields[1] == "T"
  if #fields ~= (tally and 11 or 8) or fields[2] ~= "1" then return end
  if tally and (not fields[8]:match("^%d+$") or not fields[9]:match("^%d+$")) then return end
  for i = 4, 7 do if not fields[i]:match("^%d+$") then return end end
  local msg = { kind = fields[1], id = fields[3], startedAt = tonumber(fields[4]),
    kills = tonumber(fields[5]), deaths = tonumber(fields[6]), seq = tonumber(fields[7]), sig = fields[tally and 11 or 8] }
  if tally then msg.streak, msg.best, msg.killer = tonumber(fields[8]), tonumber(fields[9]), fields[10] end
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
    or not integer(state.me.kills) or not integer(state.me.deaths) or not integer(state.seq)
    or not integer(state.me.best or 0) or not integer(state.me.streak or 0)
    or (state.me.killer ~= nil and type(state.me.killer) ~= "string")
    or (state.members ~= nil and type(state.members) ~= "table") then return end
  local members = {}
  for name, rec in pairs(state.members or {}) do
    if type(name) ~= "string" or type(rec) ~= "table" or not integer(rec.best or 0)
      or not integer(rec.streak or 0) or (rec.killer ~= nil and type(rec.killer) ~= "string") then return end
    local killer = rec.killer or ""
    members[#members + 1] = #name .. ":" .. name .. ":" .. string.format("%.0f:%.0f", rec.best or 0,
      rec.streak or 0) .. ":" .. #killer .. ":" .. killer
  end
  table.sort(members)
  return hash("save", table.concat(members, "|"), string.format("%.0f", state.me.best or 0),
    string.format("%.0f", state.me.streak or 0), state.me.killer or "", state.id, string.format("%.0f", state.startedAt),
    string.format("%.0f", state.me.kills), string.format("%.0f", state.me.deaths), string.format("%.0f", state.seq))
end

function O.save(state)
  local saved = copy(state)
  saved.seal = seal(state)
  return saved
end

function O.restore(saved)
  local state = copy(saved)
  local actual = seal(state)
  -- Accept the previous signed save shape once, without losing existing scores.
  -- Any presence of spree fields requires the new seal.
  local legacy = actual and state.me.best == nil and state.me.streak == nil and state.me.killer == nil
  if legacy then
    for _, rec in pairs(state.members or {}) do
      if rec.best ~= nil or rec.streak ~= nil or rec.killer ~= nil then legacy = false end
    end
  end
  local previous = legacy and hash("save", state.id, string.format("%.0f", state.startedAt),
    string.format("%.0f", state.me.kills), string.format("%.0f", state.me.deaths), string.format("%.0f", state.seq))
  local reset = state.id ~= nil and (not actual or (state.seal ~= actual and (not previous or state.seal ~= previous)))
  if reset then
    state.me, state.seq = { kills = 0, deaths = 0 }, 0
    -- A bad seal also invalidates saved remote spree fields; fresh tallies repair them.
    if type(state.members) ~= "table" then state.members = {} end
    for name, rec in pairs(state.members) do
      if type(rec) ~= "table" then state.members[name] = nil
      else rec.streak, rec.best, rec.killer = 0, 0, "" end
    end
  end
  return state, reset
end

-- Sequence counts every outbound message, including START heartbeats and STOP.
function O.message(state, kind)
  state.seq = (state.seq or 0) + 1
  return { kind = kind, id = state.id, startedAt = state.startedAt,
    kills = state.me.kills, deaths = state.me.deaths, seq = state.seq,
    streak = state.me.streak or 0, best = state.me.best or 0, killer = state.me.killer or "" }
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
    local streak, best = msg.streak or 0, msg.best or 0
    local old = previous and previous.streak or 0
    if streak > msg.kills or best > msg.kills or best < streak
      or (previous and best < (previous.best or 0)) then return end
    if streak > old and msg.kills <= kills then return end
    if streak < old and (msg.deaths <= (previous and previous.deaths or 0)
      or (streak ~= 0 and msg.kills <= kills)) then return end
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
    state.members[sender] = { kills = msg.kills, deaths = msg.deaths, seq = msg.seq, last = now,
      streak = msg.streak or 0, best = msg.best or 0, killer = msg.killer or "" }
  end
  return event or "updated"
end

function O.credit(state, field, killer)
  if not O.isActive(state) or (field ~= "kills" and field ~= "deaths") then return end
  local me = state.me
  me[field] = me[field] + 1
  me.streak = field == "kills" and (me.streak or 0) + 1 or 0
  me.best = math.max(me.best or 0, me.streak)
  me.killer = field == "deaths" and killer or ""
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
    if name ~= me then rows[#rows + 1] = { name = name, kills = rec.kills, deaths = rec.deaths, last = rec.last, streak = rec.streak or 0, best = rec.best or 0, me = false } end
  end
  rows[#rows + 1] = { name = me, kills = state.me.kills, deaths = state.me.deaths,
    last = state.lastMe or state.startedAt, streak = state.me.streak or 0, best = state.me.best or 0, me = true }
  table.sort(rows, function(a, b)
    if a.kills ~= b.kills then return a.kills > b.kills end
    if a.deaths ~= b.deaths then return a.deaths < b.deaths end
    return a.name < b.name
  end)
  return rows
end

ns.Outing = O
