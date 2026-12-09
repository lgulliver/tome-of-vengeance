local addon, ns = ...

local C_DeathRecap_GetRecapEvents = C_DeathRecap and C_DeathRecap.GetRecapEvents
local C_ChatInfo_SendChatMessage = C_ChatInfo and C_ChatInfo.SendChatMessage
local C_Timer_After = C_Timer and C_Timer.After
local C_Timer_NewTicker = C_Timer and C_Timer.NewTicker
local band = bit and bit.band
local UnitGUID = UnitGUID
local UnitName = UnitName
local GetTime = GetTime
local CreateFrame = CreateFrame
local Ambiguate = Ambiguate
local UnitIsPlayer = UnitIsPlayer
local UnitCanAttack = UnitCanAttack
local CombatLogGetCurrentEventInfo = CombatLogGetCurrentEventInfo
local StaticPopup_Show = StaticPopup_Show
local hooksecurefunc = hooksecurefunc
local StartDuel = StartDuel
local SendChatMessage = SendChatMessage
local UnitIsDeadOrGhost = UnitIsDeadOrGhost
local GetDeathRecapLink = GetDeathRecapLink

local App = {}
ns.App = App
local C = ns.Compat
local frame = CreateFrame("Frame")
local combat, sightings, cleuRegistered = nil, {}, false
local names, purgedAt = {}, 0
local honorKills

function App.announce(anns)
  for _, ann in ipairs(anns or {}) do
    if ns.UI and ns.UI.Toast and ns.UI.Toast.show then pcall(ns.UI.Toast.show, ann) end
  end
end

function App.toggle()
  if ns.UI and ns.UI.Book then pcall(ns.UI.Book.toggle) end
end

local O, G, S = ns.Outing, ns.Grudges, ns.Sprees
local H = ns.History
local spree, spreeSeen, spreeSession = S.new(), {}, nil
local outingTicker, lastTally, lastPayload, sendingId
local outing, grudges, history = {}, G.new(), { outingHistory = {} }
local grudgeQueue, grudgeLive, grudgeSession = {}, {}, nil
local grudgeReady, grudgeLast = 0, nil
local grudgeDirty, grudgeSavedAt, grudgeAlerts = false, nil, {}
local heardCache = G.heardSet()
function App.grudgeState() return grudges end
local function saveGrudges(force)
  grudgeDirty = true
  local now = C.outingTime()
  if force or not grudgeSavedAt or now - grudgeSavedAt >= 10 then
    App.db.grudges = G.save(grudges)
    grudgeDirty, grudgeSavedAt = false, now
  end
end
local function grudgeMe() return C.me() or outing.meName end
local function grudgeKey(rec) return G.gossipKey(rec, grudgeMe()) end
local function heard(rec) heardCache:add(grudgeKey(rec)) end
local function beginGrudgeSync()
  grudgeSession, grudgeQueue, grudgeLive = outing.id, {}, {}
  grudgeReady = C.outingTime() + math.random(0, 10)
  heardCache = G.heardSet()
  -- Recent tombstones first, then open grudges; bounded independently of storage.
  grudgeQueue = G.sync(grudges, C.outingTime())
end
local function transmitGrudge(rec, now)
  local payload = G.encode(G.message(grudges, rec, now), grudgeMe())
  saveGrudges()
  grudgeLast = now
  return C.sendOuting(payload)
end
local function grudgeTick(now)
  if grudgeSession ~= outing.id then beginGrudgeSync() end
  if grudgeLast and now - grudgeLast < 1 then return end
  while true do
    local queue = #grudgeLive > 0 and grudgeLive or grudgeQueue
    if queue == grudgeQueue and now < grudgeReady then return end
    local rec = queue[1]
    if not rec then return end
    local current = rec.kind == "G" and grudges.open[rec.guid]
      or grudges.tombstones[G.token(rec.guid, rec.createdAt)]
    if current ~= rec or heardCache:has(grudgeKey(rec)) then table.remove(queue, 1)
    else
      if transmitGrudge(rec, now) then
        heard(rec)
        table.remove(queue, 1)
      end
      return
    end
  end
end
local function queueGrudge(rec)
  if not rec or not O.isActive(outing) then return end
  if grudgeSession ~= outing.id then beginGrudgeSync() end
  -- Live changes bypass only their own delay, preserving jitter for old gossip.
  if rec.kind == "A" and transmitGrudge(rec, C.outingTime()) then
    heard(rec)
    return
  end
  table.insert(grudgeLive, 1, rec)
end
local function announceGrudge(event, rec, sender)
  if not rec then return end
  if sender and (event == "created" or event == "avenged") then
    local now = C.outingTime()
    if grudgeAlerts[sender] and now - grudgeAlerts[sender] < 5 then return end
    grudgeAlerts[sender] = now
  end
  local realm = (grudgeMe() or ""):match("^[^-]+%-(.+)$")
  local function name(value) return ns.Display.name(value, nil, realm) end
  if event == "created" and rec.victim ~= grudgeMe() then
    App.announce({ { kind = "grudge", silent = true, header = "Tome of Vengeance",
      title = "Guild grudge: " .. name(rec.enemyName or rec.guid) .. " slew " .. name(rec.victim) } })
  elseif event == "avenged" then
    App.announce({ { kind = "avenged", header = "Guild grudge",
      title = rec.victim and ("Avenged " .. name(rec.victim) .. "!") or "Avenged!",
      reason = "By " .. name(rec.avenger) } })
  end
end
local function refreshGrudges()
  saveGrudges()
  if ns.UI.Plates then pcall(ns.UI.Plates.refresh) end
  if ns.UI.OutingPage then pcall(ns.UI.OutingPage.refresh) end
end
function App.outingState() return outing end
local function saveOuting() App.db.outing = O.save(outing) end
local function saveHistory()
  App.db.outingHistory = ns.CoreUtil.copy(history.outingHistory)
  App.db.outingHistorySeal = history.outingHistorySeal
end
local function recordHistory(state)
  if H.record(history, state, C.me()) then saveHistory() end
end

-- Without the combat log only a battleground scoreboard rise confirms a
-- killing blow, so a kill's outing credit and spree step wait for it briefly.
local blows, blowBase, scoresAskedAt = ns.Confirm.new(5), nil, nil
local lastShot
-- Waits a beat so the kill is on screen; one shot per second covers multi-kills.
local function killShot()
  if not App.db.settings.killScreenshot then return end
  local now = GetTime and GetTime() or 0
  if lastShot and now - lastShot < 1 then return end
  lastShot = now
  if C_Timer_After then C_Timer_After(0.3, function() pcall(C.screenshot) end) else C.screenshot() end
end
local function stepSpree()
  killShot()
  local tier = S.kill(spree)
  App.db.bestSpree = spree.best
  if tier then App.announce({ { kind = "spree", tier = tier, header = "Tome of Vengeance",
    title = tier .. "! (" .. spree.streak .. ")" } }) end
end
-- Kill and streak rise in one tally, as receivers require.
local function settleBlows(items, blow)
  if #items == 0 then return end
  for _ = 1, #items do
    O.credit(outing, "kills", nil, blow)
    if blow then stepSpree() end
  end
  saveOuting()
end
local function requestScores(now)
  if scoresAskedAt and now - scoresAskedAt < 1 then return end
  scoresAskedAt = now
  C.requestScores()
end

function App.refreshOuting(event)
  if event == "ended" then recordHistory(outing) end
  if spreeSession ~= outing.id then spreeSession, spreeSeen = outing.id, {} end
  saveOuting()
  if O.isActive(outing) then
    if event == "started" or event == "joined" or event == "resumed" then beginGrudgeSync() end
  else grudgeSession, grudgeQueue, grudgeLive = nil, {}, {} end
  if ns.UI.OutingBoard then pcall(ns.UI.OutingBoard.refresh, event) end
  if ns.UI.OutingPage then pcall(ns.UI.OutingPage.refresh) end
  if event == "started" or event == "joined" then
    App.announce({ { kind = "outing", header = "Tome of Vengeance",
      title = event == "started" and "Guild outing started" or "Joined guild outing" } })
  end
end

function App.canManageOuting()
  local auth = C.senderAuth(C.me())
  return auth.guild and auth.leader
end

local function send(msg) return C.sendOuting(C.encodeOuting(msg)) end

local function tally(now)
  local state = outing
  local msg = O.message(state, "T")
  local payload = C.encodeOuting(msg)
  -- Failed attempts are throttled too; heartbeat sends the full tally again.
  C.sendOuting(payload)
  lastTally, lastPayload, sendingId = now, state.me.kills .. ":" .. state.me.deaths, state.id
  state.lastMe = now
  saveOuting()
end

local feedQueue, feedId, lastFeed = {}, nil, nil
local function feedTick(now)
  if feedId ~= outing.id or not O.isActive(outing) then
    feedQueue, feedId, lastFeed = {}, outing.id, nil
    return
  end
  while feedQueue[1] and now - feedQueue[1].at >= 60 do table.remove(feedQueue, 1) end
  if not feedQueue[1] or (lastFeed and now - lastFeed < O.THROTTLE) then return end
  local entry = table.remove(feedQueue, 1)
  send(O.feedMessage(outing, entry.kind, entry.enemy, entry.classFile))
  lastFeed = now
  saveOuting()
end

local function creditedFeed(kind, who)
  if not O.isActive(outing) then return end
  local now = C.outingTime()
  if feedId ~= outing.id then feedQueue, feedId, lastFeed = {}, outing.id, nil end
  -- Encode/decode validates and bounds local text exactly like incoming text.
  local msg = O.feedMessage(outing, kind, who.name or "Unknown", who.classFile)
  local checked = msg and C.decodeOuting(C.encodeOuting(msg), C.me())
  if not checked then return end
  local entry = { actor = C.me(), kind = kind, enemy = checked.enemyName, classFile = checked.classFile, at = now }
  if ns.UI.OutingBoard then pcall(ns.UI.OutingBoard.addFeed, entry) end
  feedQueue[#feedQueue + 1] = entry
  if #feedQueue > 5 then table.remove(feedQueue, 1) end
  feedTick(now)
end

function App.startOuting()
  if not C.groupChannel() then print("Tome of Vengeance: Join a home party or raid to start an outing."); return end
  if not App.canManageOuting() then print("Tome of Vengeance: Only the group leader or a raid assistant can start the outing."); return end
  local state, now = outing, C.outingTime()
  if O.isActive(state) then return end
  local msg = O.start(state, C.me(), now)
  if not msg then return end
  send(msg)
  lastTally, lastPayload, sendingId = now, nil, state.id
  App.refreshOuting("started")
end

-- Zoning (releasing after a death, entering an instance) can briefly report no
-- home group, so the group only counts as left once it stays missing for
-- GROUP_GRACE seconds while alive.
local groupGoneSince
local function groupGone(now)
  if C.groupChannel() or (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")) then
    groupGoneSince = nil
    return false
  end
  groupGoneSince = groupGoneSince or now
  return now - groupGoneSince >= O.GROUP_GRACE
end

local function retryStops(now)
  local state = outing
  if not C.groupChannel() then return end
  for id, pending in pairs(state.pendingStops or {}) do
    if now - pending.attemptedAt >= O.HEARTBEAT then
      pending.attemptedAt = now
      if C.sendOuting(pending.tally) and C.sendOuting(pending.stop) then state.pendingStops[id] = nil end
    end
  end
end

function App.stopOuting()
  if not App.canManageOuting() then return end
  local state, now = outing, C.outingTime()
  if not O.isActive(state) then return end
  local payload = C.encodeOuting(O.message(state, "T"))
  local msg = O.stop(state, now)
  local stopPayload = C.encodeOuting(msg)
  -- Flush the final score before STOP, including after a blocked send recovers.
  if not (C.sendOuting(payload) and C.sendOuting(stopPayload)) then
    state.pendingStops = state.pendingStops or {}
    state.pendingStops[msg.id] = { tally = payload, stop = stopPayload, attemptedAt = now }
  end
  if App.db.settings.outingSummary and ns.UI.OutingBoard then
    local post = C_ChatInfo_SendChatMessage or SendChatMessage
    if post then pcall(post, ns.UI.OutingBoard.summary(state), "GUILD") end
  end
  App.refreshOuting("ended")
end

local function outingTick()
  if not App.db then return end
  local state, now = outing, C.outingTime()
  local held = GetTime and GetTime() or 0
  settleBlows(ns.Confirm.expire(blows, held), false)
  -- Score data only arrives when asked; keep asking while kills wait or no baseline exists.
  if #blows.held > 0 or (blowBase == nil and C.inBattleground()) then requestScores(held) end
  local gone = groupGone(now)
  if gone then state.pendingStops = nil end
  retryStops(now)
  if grudgeDirty and (not grudgeSavedAt or now - grudgeSavedAt >= 10) then saveGrudges() end
  if O.isActive(state) then
    if not C.groupChannel() then
      if gone then
        O.leaveGroup(state, groupGoneSince)
        App.refreshOuting("ended")
      end
      return
    end
    if O.tick(state, now) then App.refreshOuting("ended"); return end
    grudgeTick(now)
    local payload = state.me.kills .. ":" .. state.me.deaths
    local heartbeat = not lastTally or now - lastTally >= O.HEARTBEAT
    if sendingId ~= state.id or heartbeat or (payload ~= lastPayload and now - lastTally >= O.THROTTLE) then
      if heartbeat and state.starter == C.me() and now - state.startedAt < O.RESEND_START then
        send(O.message(state, "S"))
      end
      local changed = sendingId ~= state.id or payload ~= lastPayload
      tally(now)
      if changed then App.refreshOuting() end
    end
  end
  feedTick(now)
  if ns.UI.OutingBoard then pcall(ns.UI.OutingBoard.tick) end
  if ns.UI.OutingPage then pcall(ns.UI.OutingPage.tick) end
end

local function short(name)
  if not name then return end
  if Ambiguate then return Ambiguate(name, "short") end
  return name:match("^[^-]+")
end

local function clock()
  return GetTime and GetTime() or 0
end

local function sight(guid, now)
  local ann = ns.Nemesis.sighted(App.db, sightings, guid, now or clock())
  if ann then App.announce({ ann }) end
end

local function unitSight(unit)
  if not UnitIsPlayer or not UnitCanAttack or not UnitIsPlayer(unit) or not UnitCanAttack("player", unit) then return end
  local guid = UnitGUID and UnitGUID(unit)
  if C.isSecret(guid) or not guid then return end
  local who = C.who(guid, UnitName and UnitName(unit))
  C.enrich(who, unit)
  ns.Store.player(App.db, who, C.context())
  ns.CombatLog.engage(combat, guid, who.name, clock())
  sight(guid)
end

local function recapEvents()
  if not C_DeathRecap_GetRecapEvents then return end
  local link = GetDeathRecapLink and GetDeathRecapLink()
  local id = type(link) == "string" and not C.isSecret(link) and tonumber(link:match("death:(%d+)"))
  return C_DeathRecap_GetRecapEvents(id)
end

local function refreshPlates()
  if ns.UI and ns.UI.Plates then pcall(ns.UI.Plates.refresh) end
end

-- The client can fire PLAYER_DEAD more than once per death (seen on Forever,
-- 0-3 s apart), so count at most one death until we're alive again.
local deathRecorded = false

local function recordDeath(result, ctx)
  if deathRecorded then return end
  deathRecorded = true
  local entry = names[result.who.guid]
  local announcements = ns.Record.death(App.db, C.who(result.who.guid, entry and entry.name or result.who.name), ctx)
  local who = App.db.players[result.who.guid] or result.who
  local enemyName = who.name
  if enemyName and not enemyName:find("-", 1, true) and who.realm and who.realm ~= "" then
    enemyName = enemyName .. "-" .. who.realm
  end
  settleBlows(ns.Confirm.drain(blows), false)
  S.death(spree)
  ns.Outing.credit(outing, "deaths", enemyName or "Unknown")
  creditedFeed("d", who)
  saveOuting()
  App.announce(announcements)
  local rec = G.create(grudges, { guid = result.who.guid, name = enemyName, classFile = who.classFile },
    grudgeMe(), C.outingTime(), O.isActive(outing))
  if rec then queueGrudge(rec); refreshGrudges() else refreshPlates() end
end

-- The recap can fill in a moment after death.
local function recapDeath(retry)
  local ctx = C.context()
  local result = ns.CombatLog.fromRecap(combat, recapEvents())
  if result then return recordDeath(result, ctx) end
  if retry and C_Timer_After then C_Timer_After(1, function() pcall(recapDeath, false) end) end
end

-- Combat-log kills are killing blows; other kills count towards sprees only
-- once the battleground scoreboard confirms them.
local function credit(held, blow)
  local announcements = ns.Record.kill(App.db, held.who, held.ctx)
  local pending = false
  blow = blow == true
  if not blow and C.killingBlows() then
    local now = clock()
    local confirmed, expired = ns.Confirm.hold(blows, true, now)
    settleBlows(expired, false)
    blow = confirmed ~= nil
    pending = not blow
    requestScores(now)
  end
  if not pending then ns.Outing.credit(outing, "kills", nil, blow) end
  creditedFeed("k", held.who)
  saveOuting()
  App.announce(announcements)
  if blow then stepSpree() end
  local rec = G.avenge(grudges, held.who.guid, grudgeMe(), C.outingTime())
  if rec then queueGrudge(rec); refreshGrudges(); announceGrudge("avenged", rec) else refreshPlates() end
end

local function handle(event, ...)
  if event == "ADDON_LOADED" then
    if ... ~= addon or App.db then return end
    TomeOfVengeanceDB = ns.Store.migrate(TomeOfVengeanceDB or {})
    App.db = TomeOfVengeanceDB
    if not H.verify(App.db) then
      App.db.outingHistory = {}
      print("Tome of Vengeance: outing history failed its integrity check and was reset.")
    end
    history = { outingHistory = ns.CoreUtil.copy(App.db.outingHistory) }
    H.seal(history)
    saveHistory()
    spree = S.new(App.db.bestSpree)
    local grudgeReset
    grudges, grudgeReset = G.restore(App.db.grudges)
    if grudgeReset then print("Tome of Vengeance: guild grudges failed their integrity check and were reset.") end
    saveGrudges(true)
    combat = ns.CombatLog.new({ playerGUID = C.playerGUID(), isSecret = C.isSecret, window = 12 })
    if ns.UI and ns.UI.Book and ns.UI.Book.create then ns.UI.Book.create() end
    if ns.UI and ns.UI.Minimap then ns.UI.Minimap.create() end
    if ns.UI and ns.UI.Settings then ns.UI.Settings.create() end
    C.registerOutingPrefix()
    local saved = ns.Store.outingFor(App.db, C.me())
    local reset
    outing, reset = O.restore(saved)
    outing.meName = C.me()
    if reset then print("Tome of Vengeance: outing tally failed its integrity check and was reset.")
    else recordHistory(outing) end
    saveOuting()
    return
  end
  if not App.db then return end
  if event == "PLAYER_LOGOUT" then
    settleBlows(ns.Confirm.drain(blows), false)
    saveGrudges(true)
    saveOuting()
    saveHistory()
  elseif event == "PLAYER_LOGIN" then
    local protected = {}
    for guid in pairs(grudges.open) do protected[guid] = true end
    local ok, removed = pcall(ns.Prune.run, App.db, C.context().now, protected)
    if ok and removed > 0 then print("Tome of Vengeance: tidied " .. removed .. " old one-off foes.") end
    C.loadSoundPacks()
    if not outingTicker and C_Timer_NewTicker then
      outingTicker = C_Timer_NewTicker(1, function() pcall(outingTick) end)
    end
    local state = outing
    if O.isActive(state) then
      -- Group info can lag at login; the ticker ends the outing if the group stays gone.
      if O.tick(state, C.outingTime()) then App.refreshOuting("ended")
      else
        if C.groupChannel() then tally(C.outingTime()) end
        App.refreshOuting("resumed")
      end
    end
    combat.playerGUID = C.playerGUID()
    honorKills = C.honorableKills()
    local faction = C.context().faction
    if faction then App.db.factionsSeen[faction] = true end
  elseif event == "CHAT_MSG_ADDON" then
    local prefix, text, channel, sender = ...
    if C.isSecret(prefix) or C.isSecret(text) or C.isSecret(sender) then return end
    if prefix ~= O.PREFIX or channel ~= C.groupChannel() or not C.groupChannel() then return end
    sender = C.normalizeName(sender)
    if sender == C.me() then return end
    local grudgeMsg = G.decode(text, sender)
    if grudgeMsg then
      local change, rec = G.receive(grudges, grudgeMsg, sender, C.senderAuth(sender), O.isActive(outing), C.outingTime())
      if change then
        heard(grudgeMsg)
        if change == "heard" then grudgeDirty = true
        else
          refreshGrudges()
          announceGrudge(change, rec, sender)
        end
      end
      return
    end
    local msg = C.decodeOuting(text, sender)
    if not msg then return end
    local state = outing
    if msg.kind == "K" then
      local entry = O.receiveFeed(state, msg, sender, C.senderAuth(sender), C.outingTime())
      if entry then
        if ns.UI.OutingBoard then pcall(ns.UI.OutingBoard.addFeed, entry) end
      end
      return
    end
    state.meName = C.me()
    local old = state.id == msg.id and state.members and state.members[sender]
    local before = old and old.streak or 0
    local previous = state.id ~= msg.id and O.isActive(state) and ns.CoreUtil.copy(state)
    local now = C.outingTime()
    local change = O.receive(state, msg, sender, C.senderAuth(sender), now, C.senderAuth)
    if change then
      if previous and state.id ~= previous.id then
        previous.endedAt = now
        recordHistory(previous)
      end
      if spreeSession ~= state.id then spreeSession, spreeSeen = state.id, {} end
      if msg.kind == "T" then
        local spreeEvent = S.remote(spreeSeen, sender, before, msg.streak or 0, C.outingTime())
        if spreeEvent and App.db.settings.spreeAnnounce then
          local realm = (C.me() or ""):match("^[^-]+%-(.+)$")
          local name = ns.Display.name(sender, nil, realm)
          local title = spreeEvent == "ended" and (name .. "'s " .. S.tier(before) .. " was ended by "
            .. ns.Display.name(msg.killer ~= "" and msg.killer or "Unknown", nil, realm))
            or (name .. " is on a " .. spreeEvent .. "! (" .. msg.streak .. ")")
          App.announce({ { kind = "spree", tier = spreeEvent, silent = spreeEvent == "ended", header = "Guild outing", title = title } })
        end
      end
      App.refreshOuting(change)
    end
  elseif event == "GROUP_ROSTER_UPDATE" or event == "GROUP_LEFT" then
    -- Leaving is confirmed by the ticker after GROUP_GRACE; roster events can be transient.
    App.refreshOuting()
  elseif event == "COMBAT_LOG_EVENT_UNFILTERED" then
    if not CombatLogGetCurrentEventInfo then return end
    local values = { CombatLogGetCurrentEventInfo() }
    for _, value in pairs(values) do if C.isSecret(value) then return end end
    local ev = {
      subevent = values[2], sourceGUID = values[4], sourceName = values[5], sourceFlags = values[6],
      destGUID = values[8], destName = values[9], destFlags = values[10],
    }
    -- Core compares duel names exactly; both client sources need the same form.
    local sourceName, destName = ev.sourceName, ev.destName
    ev.sourceName, ev.destName = short(sourceName), short(destName)
    -- CLEU fires constantly in battlegrounds; build the full context only when recording.
    local now = clock()
    -- Keep full fallback identities while Core uses short names for duel matching.
    if now - purgedAt > 12 then
      for guid, entry in pairs(names) do
        if now - entry.clock > 12 then names[guid] = nil end
      end
      purgedAt = now
    end
    if type(ev.sourceGUID) == "string" and type(sourceName) == "string" then
      local entry = names[ev.sourceGUID]
      if entry then entry.name, entry.clock = sourceName, now
      else names[ev.sourceGUID] = { name = sourceName, clock = now } end
    end
    local result = ns.CombatLog.handle(combat, ev, now)
    if result then credit({ who = C.who(result.who.guid, destName), ctx = C.context() }, true) end
    local F = ns.CombatLog.FLAGS
    local hostilePlayer = F.TYPE_PLAYER + F.CONTROL_PLAYER + F.REACTION_HOSTILE
    for _, party in ipairs({ "source", "dest" }) do
      local flags, guid = ev[party .. "Flags"], ev[party .. "GUID"]
      if type(flags) == "number" and band and band(flags, hostilePlayer) == hostilePlayer and guid then sight(guid, now) end
    end
  elseif event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST" then
    -- PLAYER_ALIVE also fires on release to ghost; still the same death then.
    if not (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")) then deathRecorded = false end
  elseif event == "PLAYER_DEAD" then
    if cleuRegistered then
      local ctx = C.context()
      local result = ns.CombatLog.onPlayerDeath(combat, ctx.clock)
      if result then recordDeath(result, ctx) end
    else
      recapDeath(true)
    end
    names = {}
  elseif event == "UNIT_DIED" then
    local guid = ...
    if C.isSecret(guid) then return end
    -- A long fight against our target outlasts its first sighting.
    if UnitGUID and guid == UnitGUID("target") then unitSight("target") end
    local result = ns.CombatLog.onUnitDied(combat, guid, clock())
    if not result then return end
    local kill = { who = C.who(guid, result.who.name), ctx = C.context() }
    honorKills = honorKills or C.honorableKills()
    if not honorKills then return credit(kill) end
    local confirmed = ns.CombatLog.holdKill(combat, kill, clock())
    if confirmed then credit(confirmed) end
  elseif event == "PLAYER_PVP_KILLS_CHANGED" then
    local kills = C.honorableKills()
    if not kills then return end
    local gained = honorKills and math.max(kills - honorKills, 0) or 0
    honorKills = kills
    for _, confirmed in ipairs(ns.CombatLog.honorableKills(combat, gained, clock())) do credit(confirmed) end
  elseif event == "UPDATE_BATTLEFIELD_SCORE" then
    local reading = C.killingBlows()
    if reading and blowBase and reading > blowBase then
      local confirmed, expired = ns.Confirm.tick(blows, reading - blowBase, clock())
      settleBlows(expired, false)
      settleBlows(confirmed, true)
    end
    blowBase = reading
  elseif event == "PLAYER_ENTERING_WORLD" then
    settleBlows(ns.Confirm.drain(blows), false)
    blowBase = C.killingBlows()
    if C.inBattleground() then C.requestScores() end
  elseif event == "DUEL_REQUESTED" then
    ns.CombatLog.setDuel(combat, short((...)))
  elseif event == "DUEL_FINISHED" then
    ns.CombatLog.setDuel(combat, nil)
  elseif event == "NAME_PLATE_UNIT_ADDED" then
    pcall(ns.UI.Plates.show, (...))
    unitSight((...))
  elseif event == "NAME_PLATE_UNIT_REMOVED" then
    pcall(ns.UI.Plates.hide, (...))
  elseif event == "PLAYER_TARGET_CHANGED" then
    unitSight("target")
  elseif event == "UPDATE_MOUSEOVER_UNIT" then
    unitSight("mouseover")
  end
end

frame:SetScript("OnEvent", function(_, event, ...) pcall(handle, event, ...) end)
for _, event in ipairs({ "ADDON_LOADED", "PLAYER_LOGIN", "COMBAT_LOG_EVENT_UNFILTERED", "PLAYER_DEAD",
  "PLAYER_ALIVE", "PLAYER_UNGHOST", "PLAYER_LOGOUT",
  "DUEL_REQUESTED", "DUEL_FINISHED", "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED",
  "PLAYER_TARGET_CHANGED", "UPDATE_MOUSEOVER_UNIT", "CHAT_MSG_ADDON", "GROUP_ROSTER_UPDATE", "GROUP_LEFT" }) do
  if event ~= "COMBAT_LOG_EVENT_UNFILTERED" then
    pcall(frame.RegisterEvent, frame, event)
  elseif C.combatLogAllowed() then
    cleuRegistered = pcall(frame.RegisterEvent, frame, event)
  end
end
if not cleuRegistered then
  pcall(frame.RegisterEvent, frame, "UNIT_DIED")
  pcall(frame.RegisterEvent, frame, "PLAYER_PVP_KILLS_CHANGED")
  pcall(frame.RegisterEvent, frame, "UPDATE_BATTLEFIELD_SCORE")
  pcall(frame.RegisterEvent, frame, "PLAYER_ENTERING_WORLD")
end

-- No event names the opponent when we issue the challenge ourselves.
if hooksecurefunc and StartDuel then
  hooksecurefunc("StartDuel", function(unit)
    if combat and unit then ns.CombatLog.setDuel(combat, short(UnitName and UnitName(unit))) end
  end)
end

if StaticPopupDialogs then
  StaticPopupDialogs.TOMEOFVENGEANCE_RESET = {
    text = "Erase every page of the Tome of Vengeance?", button1 = "Erase", button2 = "Cancel",
    timeout = 0, whileDead = true, hideOnEscape = true,
    OnAccept = function()
      TomeOfVengeanceDB = ns.Store.migrate({})
      App.db, sightings, names = TomeOfVengeanceDB, {}, {}
      outing, lastTally, lastPayload, sendingId = {}, nil, nil, nil
      feedQueue, feedId, lastFeed = {}, nil, nil
      history = { outingHistory = {} }
      H.seal(history)
      saveHistory()
      spree, spreeSeen, spreeSession = S.new(), {}, nil
      grudgeAlerts, heardCache = {}, G.heardSet()
      grudges, grudgeQueue, grudgeLive, grudgeSession = G.new(), {}, {}, nil
      saveGrudges(true)
      App.refreshOuting("reset")
      refreshPlates()
      local faction = C.context().faction
      if faction then App.db.factionsSeen[faction] = true end
      combat = ns.CombatLog.new({ playerGUID = C.playerGUID(), isSecret = C.isSecret, window = 12 })
      if ns.UI and ns.UI.Minimap then ns.UI.Minimap.refresh() end
      if ns.UI and ns.UI.Book and ns.UI.Book.isShown() then ns.UI.Book.open("settings") end
    end,
  }
end

SLASH_TOMEOFVENGEANCE1 = "/tov"
SlashCmdList.TOMEOFVENGEANCE = function(message)
  pcall(function()
    local command = (message or ""):match("^%s*(.-)%s*$"):lower()
    if command == "outing start" then App.startOuting()
    elseif command == "outing stop" then App.stopOuting()
    elseif command == "outing" then
      if ns.UI.OutingBoard then ns.UI.OutingBoard.toggle() end
    elseif command == "settings" then
      if ns.UI and ns.UI.Book then ns.UI.Book.open("settings") end
    elseif command == "reset" then
      if StaticPopup_Show then StaticPopup_Show("TOMEOFVENGEANCE_RESET") end
    elseif command == "debug" then
      local count = 0
      for _ in pairs(App.db and App.db.players or {}) do count = count + 1 end
      print("Tome of Vengeance: " .. (C.isRetail() and "Retail" or "Classic/Forever")
        .. ", expansion: " .. C.expansion() .. ", source: " .. (cleuRegistered and "combat log" or "death recap + UNIT_DIED")
        .. ", records: " .. count .. ", kills: " .. (App.db and App.db.total.kills or 0)
        .. ", deaths: " .. (App.db and App.db.total.deaths or 0))
      if UnitGUID and UnitGUID("target") and ns.UI.Plates then
        local plate = C_NamePlate and C_NamePlate.GetNamePlateForUnit and C_NamePlate.GetNamePlateForUnit("target")
        local token = plate and plate.namePlateUnitToken
        local ok, why = pcall(ns.UI.Plates.show, token or "target")
        print("Tome of Vengeance: target plate " .. tostring(token) .. ": " .. (ok and tostring(why) or ("error " .. tostring(why))))
      end
    elseif command == "" then App.toggle() end
  end)
end
TomeOfVengeance_OnCompartmentClick = App.toggle
