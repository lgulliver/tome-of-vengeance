local _, ns = ...

local O = { PREFIX = "TOVOUT", VERSION = 1, THROTTLE = 2, HEARTBEAT = 30, RESEND_START = 120, TIMEOUT = 1800,
  GROUP_GRACE = 10 }

local integer, copy = ns.CoreUtil.integer, ns.CoreUtil.copy

local function identity(id)
  if type(id) ~= "string" then return end
  local starter, stamp = id:match("^([^|:%s]+%-[^|:%s]+):(%d+)$")
  if starter and integer(tonumber(stamp)) then return starter, tonumber(stamp) end
end

-- Key and hash never leave this closure. Plain arithmetic only: WoW's bit
-- library differs between clients (Forever has no bit.tobit).
local KEY = "ToV.outing.v1:9d2f6b74c813a5e0"
local function hash(...)
  return ns.CoreUtil.fnv(KEY .. "|" .. table.concat({ ... }, "|"))
end

-- Shared only through the addon's private namespace; never exported to _G.
ns.OutingIntegrity = {
  sign = hash,
  verify = function(sig, ...) return type(sig) == "string" and sig == hash(...) end,
}

local function normalized(sender)
  if type(sender) == "string" then return (sender:gsub("%s", "")) end
end

local function feedField(value, empty)
  return type(value) == "string" and (empty or value ~= "")
    and not value:find("|", 1, true) and not value:find("[%c]")
end

local function validFeed(msg)
  return type(msg) == "table" and msg.kind == "K" and identity(msg.id) ~= nil
    and (msg.event == "k" or msg.event == "d") and feedField(msg.enemyName)
    and feedField(msg.classFile, true) and integer(msg.seq)
end

local function feedFields(msg, sender)
  return { normalized(sender), "K", "1", msg.id, msg.event, msg.enemyName,
    msg.classFile, string.format("%.0f", msg.seq) }
end

local function encodeFeed(msg, sender)
  if not validFeed(msg) or not normalized(sender) then return end
  local wire = copy(msg)
  local function encode()
    local fields = feedFields(wire, sender)
    return table.concat(fields, "|", 2) .. "|" .. ns.OutingIntegrity.sign(unpack(fields))
  end
  local text = encode()
  if #text > 255 then
    local size = math.max(0, #wire.enemyName - (#text - 255))
    while size > 0 and wire.enemyName:byte(size + 1) and wire.enemyName:byte(size + 1) >= 128
      and wire.enemyName:byte(size + 1) < 192 do size = size - 1 end
    wire.enemyName = wire.enemyName:sub(1, size)
    text = encode()
  end
  if #text <= 255 and validFeed(wire) then return text end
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
  if type(msg) == "table" and msg.kind == "K" then return encodeFeed(msg, sender) end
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
  if fields[1] == "K" then
    if #fields ~= 8 or fields[2] ~= "1" or not fields[7]:match("^%d+$") then return end
    local msg = { kind = "K", id = fields[3], event = fields[4], enemyName = fields[5],
      classFile = fields[6], seq = tonumber(fields[7]), sig = fields[8] }
    if validFeed(msg) and ns.OutingIntegrity.verify(msg.sig, unpack(feedFields(msg, sender))) then return msg end
    return
  end
  local tally = fields[1] == "T"
  if #fields ~= (tally and 11 or 8) or fields[2] ~= "1" then return end
  if tally and (not fields[8]:match("^%d+$") or not fields[9]:match("^%d+$")) then return end
  for i = 4, 7 do if not fields[i]:match("^%d+$") then return end end
  local msg = { kind = fields[1], id = fields[3], startedAt = tonumber(fields[4]),
    kills = tonumber(fields[5]), deaths = tonumber(fields[6]), seq = tonumber(fields[7]), sig = fields[tally and 11 or 8] }
  if tally then msg.streak, msg.best, msg.killer = tonumber(fields[8]), tonumber(fields[9]), fields[10] end
  if valid(msg) and msg.sig == signature(msg, sender) then return msg end
end

local function seal(state)
  local data = {}
  for k, v in pairs(state) do if k ~= "seal" then data[k] = v end end
  return hash("outing-save-v2", ns.CoreUtil.canonical(data))
end

function O.save(state)
  local saved = copy(state)
  saved.seal = seal(state)
  return saved
end

function O.restore(saved)
  if type(saved) ~= "table" then return {}, saved ~= nil end
  local ok, actual = pcall(seal, saved)
  if ok and actual == saved.seal then return copy(saved), false end
  -- Older seals authenticated local counters but not authority/replay metadata.
  -- Verify their exact shape, then retain only authenticated local fields.
  local me, legacy = saved.me, nil
  if type(me) == "table" and identity(saved.id) and integer(saved.startedAt) and integer(saved.seq)
    and integer(me.kills) and integer(me.deaths) then
    local base = { saved.id, string.format("%.0f", saved.startedAt), string.format("%.0f", me.kills),
      string.format("%.0f", me.deaths), string.format("%.0f", saved.seq) }
    if me.best == nil and me.streak == nil and me.killer == nil then
      legacy = hash("save", unpack(base))
    elseif integer(me.best or 0) and integer(me.streak or 0) and type(me.killer or "") == "string"
      and type(saved.members or {}) == "table" then
      local members, validMembers = {}, true
      for name, rec in pairs(saved.members or {}) do
        if type(name) ~= "string" or type(rec) ~= "table" or not integer(rec.best or 0)
          or not integer(rec.streak or 0) or type(rec.killer or "") ~= "string" then
          validMembers = false; break
        end
        local killer = rec.killer or ""
        members[#members + 1] = #name .. ":" .. name .. ":" .. string.format("%.0f:%.0f", rec.best or 0,
          rec.streak or 0) .. ":" .. #killer .. ":" .. killer
      end
      if validMembers then
        table.sort(members)
        legacy = hash("save", table.concat(members, "|"), string.format("%.0f", me.best or 0),
          string.format("%.0f", me.streak or 0), me.killer or "", unpack(base))
      end
    end
  end
  if legacy and saved.seal == legacy then
    local trustedMe = { kills = me.kills, deaths = me.deaths }
    if me.best ~= nil or me.streak ~= nil or me.killer ~= nil then
      trustedMe.best, trustedMe.streak, trustedMe.killer = me.best or 0, me.streak or 0, me.killer or ""
    end
    return { id = saved.id, startedAt = saved.startedAt, starter = identity(saved.id),
      meName = type(saved.meName) == "string" and saved.meName or nil, me = trustedMe, seq = saved.seq, members = {}, sequences = {},
      -- Unsigned legacy final metadata may restrict resumption, never authorise it.
      endedAt = saved.endedAt ~= nil and saved.startedAt or nil,
      endedId = saved.endedAt ~= nil and saved.id or nil }, false
  end
  return { me = { kills = 0, deaths = 0 }, seq = 0, members = {} }, saved.id ~= nil
end

-- Sequence counts every outbound message, including START heartbeats and STOP.
function O.message(state, kind)
  state.seq = (state.seq or 0) + 1
  return { kind = kind, id = state.id, startedAt = state.startedAt,
    kills = state.me.kills, deaths = state.me.deaths, seq = state.seq,
    streak = state.me.streak or 0, best = state.me.best or 0, killer = state.me.killer or "" }
end

function O.feedMessage(state, kind, enemyName, classFile)
  local msg = { kind = "K", id = state.id, event = kind, enemyName = enemyName,
    classFile = classFile or "", seq = (state.seq or 0) + 1 }
  if not O.isActive(state) or not validFeed(msg) then return end
  state.seq = msg.seq
  return msg
end

function O.receiveFeed(state, msg, sender, auth, now)
  sender = normalized(sender)
  if not O.isActive(state) or not validFeed(msg) or msg.id ~= state.id
    or not sender or sender == state.meName or not auth or not auth.guild
    or not state.members or not state.members[sender]
    or not ns.OutingIntegrity.verify(msg.sig, unpack(feedFields(msg, sender))) then return end
  local seq = state.sequences and state.sequences[sender] or 0
  if msg.seq <= seq then return end
  local rate = state.feedRates and state.feedRates[sender]
  if rate and now - rate < O.THROTTLE - 1 then return end
  state.feedRates = state.feedRates or {}
  state.feedRates[sender] = now
  state.sequences = state.sequences or {}
  state.sequences[sender] = msg.seq
  return { actor = sender, kind = msg.event, enemy = msg.enemyName, classFile = msg.classFile, at = now }
end

function O.isActive(state) return state.id ~= nil and state.endedAt == nil end

local function begin(state, id, at, now)
  state.id, state.startedAt, state.starter = id, at, identity(id)
  state.endedAt, state.lastOther = nil, now
  state.feedRates = nil
  state.me, state.members, state.sequences, state.seq = { kills = 0, deaths = 0 }, {}, {}, 0
end

function O.start(state, me, now)
  local id = me .. ":" .. string.format("%.0f", now)
  if O.isActive(state) and now <= state.startedAt then return end
  begin(state, id, now, now)
  state.meName = me
  return O.message(state, "S")
end

local function rememberEnd(state, id, now)
  state.endedIds = state.endedIds or {}
  state.endedIds[id] = now
  local entries = {}
  for key, at in pairs(state.endedIds) do entries[#entries + 1] = { key, type(at) == "number" and at or 0 } end
  table.sort(entries, function(a, b)
    if a[2] ~= b[2] then return a[2] > b[2] end
    return a[1] > b[1]
  end)
  for i = 21, #entries do state.endedIds[entries[i][1]] = nil end
end

local function finish(state, now)
  state.endedAt, state.endedId = now, state.id
  -- Keep STOP final even if a later outing replaces the last result.
  rememberEnd(state, state.id, now)
end

function O.stop(state, now)
  if not O.isActive(state) then return end
  finish(state, now)
  return O.message(state, "E")
end

function O.receive(state, msg, sender, auth, now, senderAuth)
  sender = normalized(sender)
  if not auth or not auth.guild or not valid(msg) or not sender or sender == state.meName
    or msg.sig ~= signature(msg, sender) then return end
  if (msg.kind == "S" or msg.kind == "T")
    and (msg.startedAt > now + 300 or msg.startedAt < now - 43200) then return end
  -- An unknown outing can only be adopted from its starter while they lead:
  -- a START, or the starter's own TALLY (late joiners who missed the START).
  if msg.kind == "T" and state.id ~= msg.id and (identity(msg.id) ~= sender or not auth.leader) then return end
  local previous = state.id == msg.id and state.members and state.members[sender]
  local sequence = state.id == msg.id and state.sequences and state.sequences[sender]
  if sequence and msg.seq <= sequence then return end
  if msg.kind == "T" then
    local last = previous and previous.last or math.max(msg.startedAt, now - 43200)
    local kills = previous and previous.kills or 0
    if previous and (msg.kills < kills or msg.deaths < previous.deaths or msg.seq <= previous.seq) then return end
    local streak, best = msg.streak or 0, msg.best or 0
    local old = previous and previous.streak or 0
    if streak > msg.kills or best > msg.kills or best < streak
      or (previous and best < (previous.best or 0)) then return end
    if (streak > old or (previous and best > (previous.best or 0))) and msg.kills <= kills then return end
    if streak < old and (msg.deaths <= (previous and previous.deaths or 0)
      or (streak ~= 0 and msg.kills <= kills)) then return end
    if msg.kills - kills > math.max(0, now - last) / 2 + 1 then return end
  end
  if (msg.kind == "S" or msg.kind == "E") and not auth.leader then return end
  if msg.kind == "E" then
    -- A delayed STOP still tombstones its id without ending a different outing.
    rememberEnd(state, msg.id, now)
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
    if O.isActive(state) and state.startedAt and (msg.startedAt < state.startedAt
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

-- A kill with blow == false (not a confirmed killing blow) keeps the streak as it is.
function O.credit(state, field, killer, blow)
  if not O.isActive(state) or (field ~= "kills" and field ~= "deaths") then return end
  local me = state.me
  me[field] = me[field] + 1
  if field == "deaths" then me.streak = 0
  elseif blow ~= false then me.streak = (me.streak or 0) + 1
  else me.streak = me.streak or 0 end
  me.best = math.max(me.best or 0, me.streak)
  me.killer = field == "deaths" and killer or ""
end

function O.tick(state, now)
  -- Saves from older versions lack lastOther; start the inactivity clock now
  -- rather than ending a long-running outing on the first tick after loading.
  if O.isActive(state) and state.lastOther == nil then state.lastOther = now end
  if O.isActive(state) and now - state.lastOther >= O.TIMEOUT then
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
