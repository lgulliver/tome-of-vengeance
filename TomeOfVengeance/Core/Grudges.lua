local _, ns = ...

local G = {}
ns.Grudges = G

local integer, copy = ns.CoreUtil.integer, ns.CoreUtil.copy
local function field(v, empty)
  return type(v) == "string" and (empty or v ~= "") and not v:find("|", 1, true)
end
local function senderName(sender)
  if not field(sender) then return end
  sender = sender:gsub("%s", "")
  if sender:match("^[^-]+%-.+$") then return sender end
end

function G.new()
  return { open = {}, history = {}, tombstones = {}, seq = 0, sequences = {} }
end

local function trim(state)
  local open = {}
  for _, rec in pairs(state.open) do open[#open + 1] = rec end
  table.sort(open, function(a, b)
    if a.at ~= b.at then return a.at > b.at end
    return a.guid > b.guid
  end)
  for i = 51, #open do state.open[open[i].guid] = nil end
  local tombs = {}
  for key, rec in pairs(state.tombstones) do tombs[#tombs + 1] = { key = key, rec = rec } end
  table.sort(tombs, function(a, b)
    if a.rec.avengedAt ~= b.rec.avengedAt then return a.rec.avengedAt > b.rec.avengedAt end
    return a.key > b.key
  end)
  state.history = {}
  for i, entry in ipairs(tombs) do
    if i > 200 then state.tombstones[entry.key] = nil
    elseif i <= 20 then state.history[i] = copy(entry.rec) end
  end
end

local function token(guid, createdAt) return guid .. ":" .. string.format("%.0f", createdAt) end
G.token = token

function G.create(state, who, victim, now, active)
  if not active or type(who) ~= "table" or not field(who.guid) or not senderName(victim)
    or not integer(now) or (who.name ~= nil and not field(who.name))
    or (who.classFile ~= nil and not field(who.classFile, true)) then return end
  local previous = state.open[who.guid]
  local createdAt = now
  if previous then createdAt = previous.createdAt
  else
    for _, tomb in pairs(state.tombstones) do
      if tomb.guid == who.guid then createdAt = math.max(createdAt, tomb.createdAt + 1) end
    end
  end
  local rec = { kind = "G", guid = who.guid, createdAt = createdAt, at = math.max(now, createdAt),
    count = previous and previous.count + 1 or 1, victim = victim,
    enemyName = who.name or who.guid, classFile = who.classFile or (previous and previous.classFile) or "" }
  state.open[who.guid] = rec
  trim(state)
  return rec
end

function G.avenge(state, guid, avenger, now)
  if not field(guid) or not senderName(avenger) or not integer(now) then return end
  local rec = state.open[guid]
  if not rec or rec.at > now then return end
  local tomb = { kind = "A", guid = guid, createdAt = rec.createdAt, avengedAt = now,
    avenger = avenger, enemyName = rec.enemyName, classFile = rec.classFile, victim = rec.victim }
  state.open[guid] = nil
  state.tombstones[token(guid, rec.createdAt)] = tomb
  trim(state)
  return tomb
end

local function valid(msg)
  if type(msg) ~= "table" or not field(msg.guid) or not integer(msg.createdAt) or not integer(msg.seq) then return false end
  if msg.kind == "G" then
    return integer(msg.at) and msg.at >= msg.createdAt and integer(msg.count) and msg.count > 0
      and senderName(msg.victim) ~= nil and field(msg.enemyName) and field(msg.classFile, true)
  end
  return msg.kind == "A" and integer(msg.avengedAt) and senderName(msg.avenger) ~= nil
end
local function decimal(v) return string.format("%.0f", v) end
local function fields(msg)
  if msg.kind == "G" then
    return { msg.guid, decimal(msg.createdAt), decimal(msg.at), decimal(msg.count),
      msg.victim, msg.enemyName, msg.classFile, decimal(msg.seq) }
  end
  return { msg.guid, decimal(msg.createdAt), decimal(msg.avengedAt), msg.avenger, decimal(msg.seq) }
end
local function signature(msg, sender)
  return ns.OutingIntegrity.sign(senderName(sender), msg.kind, unpack(fields(msg)))
end
local function verified(msg, sender)
  return ns.OutingIntegrity.verify(msg.sig, senderName(sender), msg.kind, unpack(fields(msg)))
end

function G.encode(msg, sender)
  if not valid(msg) or not senderName(sender) then return end
  msg = copy(msg)
  local function wire()
    return msg.kind .. "|1|" .. table.concat(fields(msg), "|") .. "|" .. signature(msg, sender)
  end
  local text = wire()
  -- Reserve the largest exact sequence width so gossip keys stay stable when
  -- another sender or a later heartbeat uses more decimal digits.
  local sizeOnWire = #text + (16 - #decimal(msg.seq))
  if sizeOnWire > 255 and msg.kind == "G" then
    local size = #msg.enemyName - (sizeOnWire - 255)
    if size < 1 then return end
    -- Back up over a partial UTF-8 codepoint, never cut a name mid-character.
    while size > 0 and msg.enemyName:byte(size + 1) and msg.enemyName:byte(size + 1) >= 128
      and msg.enemyName:byte(size + 1) < 192 do size = size - 1 end
    msg.enemyName = msg.enemyName:sub(1, size)
    if msg.enemyName == "" then return end
    text = wire()
  end
  if #text <= 255 then return text end
end

function G.decode(text, sender)
  if type(text) ~= "string" or #text > 255 or not senderName(sender) then return end
  local f = {}
  for value in (text .. "|"):gmatch("([^|]*)|") do f[#f + 1] = value end
  if f[2] ~= "1" then return end
  local msg
  if f[1] == "G" and #f == 11 then
    for _, i in ipairs({ 4, 5, 6, 10 }) do if not f[i]:match("^%d+$") then return end end
    msg = { kind = "G", guid = f[3], createdAt = tonumber(f[4]), at = tonumber(f[5]), count = tonumber(f[6]),
      victim = f[7], enemyName = f[8], classFile = f[9], seq = tonumber(f[10]), sig = f[11] }
  elseif f[1] == "A" and #f == 8 then
    for _, i in ipairs({ 4, 5, 7 }) do if not f[i]:match("^%d+$") then return end end
    msg = { kind = "A", guid = f[3], createdAt = tonumber(f[4]), avengedAt = tonumber(f[5]),
      avenger = f[6], seq = tonumber(f[7]), sig = f[8] }
  end
  if valid(msg) and verified(msg, sender) then return msg end
end

local lastSequence = 0
function G.message(state, rec, now)
  state.seq = math.max(state.seq + 1, lastSequence + 1, (now or rec.at or rec.avengedAt or rec.createdAt) * 1000)
  lastSequence = state.seq
  local msg = copy(rec)
  msg.seq = state.seq
  return msg
end

function G.receive(state, msg, sender, auth, active, now)
  if not active or not auth or not auth.guild or not senderName(sender) or not valid(msg)
    or not verified(msg, sender) then return end
  if not integer(now) then return end
  for _, at in ipairs({ msg.createdAt, msg.kind == "G" and msg.at or msg.avengedAt }) do
    if at > now + 300 or at < now - 30 * 86400 then return end
  end
  -- Future skew is tolerated for clocks, never stored: a future time would block
  -- new grudges or avenging until it passed. createdAt stays as signed (it keys).
  if msg.at then msg.at = math.min(msg.at, now) end
  if msg.avengedAt then msg.avengedAt = math.min(msg.avengedAt, now) end
  sender = senderName(sender)
  if msg.seq <= (state.sequences[sender] or -1) then return end
  state.sequences[sender] = msg.seq
  local key, previous = token(msg.guid, msg.createdAt), state.open[msg.guid]
  if msg.kind == "A" then
    if state.tombstones[key] and state.tombstones[key].avengedAt >= msg.avengedAt then return "heard" end
    local tomb = { kind = "A", guid = msg.guid, createdAt = msg.createdAt,
      avengedAt = msg.avengedAt, avenger = msg.avenger }
    if previous and previous.at <= msg.avengedAt then
      tomb.enemyName, tomb.victim, tomb.classFile = previous.enemyName, previous.victim, previous.classFile
      state.open[msg.guid] = nil
    end
    state.tombstones[key] = tomb
    trim(state)
    return "avenged", tomb
  end
  local tomb = state.tombstones[key]
  if tomb and msg.at <= tomb.avengedAt then
    if not tomb.enemyName then
      tomb.enemyName, tomb.victim, tomb.classFile = msg.enemyName, msg.victim, msg.classFile
      trim(state)
    end
    return "heard"
  end
  for _, other in pairs(state.tombstones) do
    if other.guid == msg.guid and other.avengedAt >= msg.at then return "heard" end
  end
  if previous and previous.createdAt > msg.createdAt then return "heard" end
  local rec = { kind = "G", guid = msg.guid, createdAt = msg.createdAt, at = msg.at,
    count = msg.count, victim = msg.victim, enemyName = msg.enemyName, classFile = msg.classFile }
  local same = previous and previous.createdAt == msg.createdAt
  if same then
    rec.count = math.max(previous.count, rec.count)
    -- Deterministic latest victim; repeated gossip must not increment counts.
    if previous.at > rec.at or (previous.at == rec.at and previous.victim > rec.victim) then
      rec.at, rec.victim, rec.enemyName, rec.classFile = previous.at, previous.victim, previous.enemyName, previous.classFile
    end
  end
  state.open[msg.guid] = rec
  trim(state)
  return same and "updated" or "created", rec
end

-- Canonical, length-delimited plain data covers every saved field, including
-- replay watermarks. SavedVariables never share tables with the live state.
local function seal(state) return ns.OutingIntegrity.sign("grudges-save", ns.CoreUtil.canonical(state)) end

function G.sync(state, now)
  local entries, tombs = {}, {}
  for _, rec in pairs(state.tombstones) do
    if rec.avengedAt >= now - 7 * 86400 then tombs[#tombs + 1] = rec end
  end
  table.sort(tombs, function(a, b)
    if a.avengedAt ~= b.avengedAt then return a.avengedAt > b.avengedAt end
    return token(a.guid, a.createdAt) < token(b.guid, b.createdAt)
  end)
  for i = 1, math.min(20, #tombs) do entries[#entries + 1] = tombs[i] end
  local open = {}
  for _, rec in pairs(state.open) do open[#open + 1] = rec end
  table.sort(open, function(a, b) return a.guid < b.guid end)
  for _, rec in ipairs(open) do entries[#entries + 1] = rec end
  return entries
end

function G.heardSet()
  local keys, order = {}, {}
  return {
    has = function(_, key) return key and keys[key] or false end,
    add = function(_, key)
      if not key or keys[key] then return end
      keys[key] = true
      order[#order + 1] = key
      if #order > 1000 then keys[table.remove(order, 1)] = nil end
    end,
  }
end

function G.gossipKey(rec, sender)
  -- Encode before keying so UTF-8 truncation exactly matches received gossip.
  local candidate = copy(rec)
  candidate.seq = 0
  local wire = G.encode(candidate, sender)
  local msg = wire and G.decode(wire, sender)
  if not msg then return end
  local key = msg.kind .. ":" .. token(msg.guid, msg.createdAt)
  if msg.kind == "G" then
    key = key .. ":" .. msg.at .. ":" .. msg.count .. ":" .. msg.victim .. ":" .. msg.enemyName .. ":" .. msg.classFile
  else key = key .. ":" .. msg.avengedAt .. ":" .. msg.avenger end
  return key
end

function G.save(state)
  local saved = copy(state)
  saved.seal = seal(state)
  return saved
end
function G.restore(saved)
  if saved == nil then return G.new(), false end
  if type(saved) ~= "table" then return G.new(), true end
  local expected = saved.seal
  -- Validate before copying to handle malformed/cyclic input safely.
  local data = {}
  for k, v in pairs(saved) do if k ~= "seal" then data[k] = v end end
  local ok, actual = pcall(seal, data)
  if not ok or expected ~= actual then return G.new(), true end
  return copy(data), false
end
