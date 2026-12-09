local smokeProfiles = 0
local output = print
local function print(message)
  if type(message) == "string" and message:match("^PASS smoke ") then smokeProfiles = smokeProfiles + 1 end
  output(message)
end

local function sealFixture(state)
  local ns = {}
  assert(loadfile("TomeOfVengeance/Core/Util.lua"))("TomeOfVengeance", ns)
  assert(loadfile("TomeOfVengeance/Core/Outing.lua"))("TomeOfVengeance", ns)
  state.seq = state.seq or 0
  return ns.Outing.save(state)
end

local function outingWire(ns, kind, id, kills, deaths, sender, seq)
  return ns.Outing.encode({ kind = kind, id = id, startedAt = tonumber(id:match(":(%d+)$")),
    kills = kills or 0, deaths = deaths or 0, seq = seq or 1 }, sender)
end

-- Headless smoke of the real addon UI.
local function check(value, message) assert(value, message) end
local function near(a, b) return math.abs(a - b) < 0.01 end

local function settingsGroup(book, group)
  if book.key == group then return end
  for _, row in ipairs(book.leftPage.rows) do
    if row.key == group then row:Click(); return end
  end
  error("missing Settings group: " .. group)
end
local function settingsControl(book, key)
  settingsGroup(book, ({ outingBoardEnabled = "board", outingSummary = "board", outingBoardLocked = "board",
    outingBoardOnlyActive = "board", outingBoardOpacity = "board", outingBoardScale = "board", killFeed = "board" })[key] or "general")
  return book.rightPage.controls[key]
end
local function settingsSound(book, kind)
  settingsGroup(book, "sounds")
  return book.rightPage.sounds[kind]
end
local function settingsErase(book)
  settingsGroup(book, "data")
  return book.rightPage.erase
end

for _, retail in ipairs({ true, false }) do
  local env = dofile("tests/wow_stub.lua")
  if not retail then
    env.WOW_PROJECT_ID = 2
    env.issecretvalue = nil
    env.Settings = nil
    env.GetClientDisplayExpansionLevel = function() return 0 end
  end

  local recorded, sounds = {}, {}
  local ns = {}

  local toc = assert(io.open("TomeOfVengeance/TomeOfVengeance.toc"))
  for line in toc:lines() do
    line = line:gsub("\r", ""):match("^%s*(.-)%s*$")
    if line ~= "" and line:sub(1, 1) ~= "#" then
      setfenv(assert(loadfile("TomeOfVengeance/" .. line:gsub("\\", "/"))), env)("TomeOfVengeance", ns)
    end
  end
  toc:close()

  -- Wrap the real Toast so tests can inspect announcements and sound calls.
  local origShow = ns.UI.Toast.show
  ns.UI.Toast.show = function(ann)
    recorded[#recorded + 1] = ann
    return origShow(ann)
  end
  local origPlaySound = ns.Compat.playSound
  ns.Compat.playSound = function(key)
    sounds[#sounds + 1] = key
    return origPlaySound(key)
  end

  check(ns.App, "Task 7 glue missing")
  env.fire("ADDON_LOADED", "OtherAddon")
  check(not env.TomeOfVengeanceDB, "unrelated addon ignored")
  env.fire("ADDON_LOADED", "TomeOfVengeance")
  local db = env.TomeOfVengeanceDB
  check(db.version == 5 and ns.App.db == db, "database initialised")
  env.fire("PLAYER_LOGIN")
  check(db.factionsSeen.Horde, "login faction")
  check(ns.Compat.isRetail() == retail, "flavour")
  check(ns.Compat.context().char == "Hero-Home", "character key")

  local Book = ns.UI.Book
  check(Book, "real Book module loaded")
  Book.toggle()
  local book = env.TomeOfVengeanceBook
  check(Book.isShown() and book.section == "races", "book defaults to races")
  check(env.UISpecialFrames[1] == book:GetName(), "Escape frame registered")
  if not retail then
    check(#book.leftPage.rows == 4, "Classic Horde sees four races")
    for _, row in ipairs(book.leftPage.rows) do
      check(row.label:GetText() == "???" and row.count:GetText() == "???", "locked rows hide name and count")
    end
  end
  Book.toggle()

  ns.Outing.start(ns.App.outingState(), "Hero-Home", 1000)

  local enemy = 0x540
  local function cleu(sub, source, sourceName, flags, dest, destName, destFlags)
    env.cleu = { 100, sub, false, source, sourceName, flags, 0, dest, destName, destFlags, 0 }
    env.fire("COMBAT_LOG_EVENT_UNFILTERED")
  end

  cleu("PARTY_KILL", "ME", "Hero", 0x511, "E1", "Fizz-Away", enemy)
  check(db.total.kills == 1 and db.races.Gnome.unlockedAt, "kill unlocks race")
  check(ns.App.outingState().me.kills == 1, "CLEU kill credits outing")
  check(ns.UI.Toast.queueLength() == 3, "toast queue holds two unlocks and a title")
  check(recorded[1].kind == "unlock" and recorded[2].kind == "unlock", "race/class unlock announcements")
  check(recorded[3].kind == "title" and recorded[3].title == "Blooded", "first kill earns Blooded")
  check(db.players.E1.realm == "Away", "identity realm")

  Book.open("races", "Gnome")
  check(book.rightPage.tiles[1].value:GetText() == "1", "race entry shows kill")
  local gnome
  for _, row in ipairs(book.leftPage.rows) do if row.key == "Gnome" then gnome = row end end
  check(gnome and gnome.count:GetText() == "1" and gnome.label:GetText() == "Gnome", "race unlock refreshed")
  check(gnome.icon and gnome.icon._atlas == "raceicon-gnome-male", "race atlas icon")
  local textureAPI = env.C_Texture
  env.C_Texture = nil
  Book.open("races", "Gnome")
  for _, row in ipairs(book.leftPage.rows) do
    if row.key == "Gnome" then check(not row.icon, "missing race API renders without icon") end
  end
  env.RACE_ICON_TCOORDS = { GNOME_MALE = { 0.5, 0.75, 0, 0.25 } }
  Book.open("races", "Gnome")
  for _, row in ipairs(book.leftPage.rows) do
    if row.key == "Gnome" then check(row.icon and row.icon._coords[1] == 0.5 and row.icon._coords[2] == 0.75, "Classic race texture fallback") end
  end
  env.RACE_ICON_TCOORDS, env.C_Texture = nil, textureAPI
  db.races.Gnome.kills, db.races.Gnome.deaths = 28, 11
  Book.open("races", "Gnome")
  check(book.rightPage.tiles[1].value:GetText() == "28" and book.rightPage.tiles[2].value:GetText() == "11", "race stat tiles")
  db.races.Gnome.kills, db.races.Gnome.deaths = 1, 0
  local long = ns.UI.Widgets.iconRow(book.rightPage, -400, {
    name = "Benjamin Hammertime-Argent Dawn", value = "999 / 999" })
  check(long.label:GetWidth() <= long:GetWidth() - long.count:GetWidth() - 8, "long name reserves value column")
  check(long.label._h == 18 and long.label._wordWrap == false, "name stays one truncated line")
  check(long.count:GetNumPoints() == 1 and long.count:GetPoint() == "TOPRIGHT", "tally has one right anchor")
  check(long.count:GetHeight() == 18 and long.count._wordWrap == false, "tally stays inside reserved column")
  gnome:Click()
  check(book.key == "Gnome", "index click selects entry")
  if retail then
    book.leftPaper.scroll:GetScript("OnMouseWheel")(book.leftPaper.scroll, -100)
    check(book.leftPaper.scroll:GetVerticalScroll() > 0, "long roster scrolls")
  end
  Book.open("classes", "MAGE")
  check(book.rightPage.tiles[1].value:GetText() == "1", "class entry shows kill")
  local mage
  for _, row in ipairs(book.leftPage.rows) do if row.key == "MAGE" then mage = row end end
  local c = env.RAID_CLASS_COLORS.MAGE
  check(near(select(1, mage.label:GetTextColor()), c.r), "raw class colour on dark panel")
  check(mage.icon and mage.icon:IsShown(), "unlocked class shows icon")
  for _, row in ipairs(book.leftPage.rows) do
    if row.key ~= "MAGE" then check(row.placeholder and row.placeholder:GetText() == "?", "locked class placeholder") end
  end
  check(book.sidebar and #book.sidebar.entries == 9, "sidebar matches registered sections")
  Book.registerSection("test-section", { label = "Test section", order = 99,
    buildIndex = function() end, buildEntry = function() end })
  check(#book.sidebar.entries == 10, "sidebar supports extension sections")
  for _, entry in ipairs(book.sidebar.entries) do
    local _, _, _, x, y = entry:GetPoint()
    check(x >= 0 and x + entry:GetWidth() <= book.sidebar:GetWidth(), "sidebar entry fits width")
    check(-y + entry:GetHeight() <= book.sidebar:GetHeight(), "sidebar entry fits height")
    entry:Click()
    check(book.section == entry.id and entry.selected:IsShown(), "sidebar click selects and highlights")
    for _, other in ipairs(book.sidebar.entries) do
      check(other.selected:IsShown() == (other == entry), "only active sidebar highlighted")
    end
  end
  Book.open("races", "Human")
  check(book.rightPage.prompt:GetText() == "Slay one to fill this page.", "locked entry prompt")
  db.activeTitle = "total:1"
  Book.open("races", "Gnome")
  check(book.activeTitle:GetText() == "Blooded", "header active title")
  book:SetPoint("CENTER", env.UIParent, "CENTER", 25, -35)
  book:GetScript("OnDragStop")(book)
  check(db.settings.bookPos.x == 25 and db.settings.bookPos.y == -35, "drag position saved")
  Book.toggle()
  local function contains(host, value)
    for _, child in ipairs(host._children) do
      if child:IsShown() then
        if child._text and child._text:find(value, 1, true) then return true end
        if contains(child, value) then return true end
      end
    end
    return false
  end
  local players = db.players
  db.players = {}
  Book.open("guilds")
  check(contains(book.leftPage, "No guilded foes recorded yet."), "empty guild index")
  db.players = {
    G1 = { name = "Amy", guild = "Horde Pride", realm = "Silvermoon", kills = 1, deaths = 3,
      ctx = { world = { k = 1, d = 3 }, battleground = { k = 0, d = 0 }, arena = { k = 0, d = 0 } } },
    G2 = { name = "Bob", guild = "Horde Pride", realm = "Silvermoon", kills = 2, deaths = 0 },
  }
  local guildKey = ns.Guilds.key("Horde Pride", "Silvermoon")
  Book.open("guilds")
  local guildRow
  for _, row in ipairs(book.leftPage.rows) do if row.key == guildKey then guildRow = row end end
  check(guildRow and guildRow.label:GetText() == "Horde Pride" and guildRow.count:GetText() == "|cff45d9593|r / |cffff4d4d3|r", "guild index totals")
  check(contains(guildRow, "Silvermoon · 2 met"), "guild index realm and members")
  guildRow:Click()
  check(book.section == "guilds" and book.key == guildKey, "guild row opens entry")
  Book.open("guilds", guildKey)
  check(book.section == "guilds" and contains(book.rightPage, "MEMBERS MET"), "guild entry opens")
  check(book.rightPage.tiles[1].value:GetText() == "3" and book.rightPage.tiles[2].value:GetText() == "3", "guild entry totals")
  check(book.rightPage.contexts[1].count:GetText() == "|cff45d9591|r / |cffff4d4d3|r"
    and book.rightPage.contexts[3].count:GetText() == "|cff45d9590|r / |cffff4d4d0|r", "guild contexts")
  check(book.rightPage.members[1].label:GetText() == "Amy" and book.rightPage.members[2].label:GetText() == "Bob", "guild members rendered")
  local memberButton = book.rightPage.members[1]
  check(memberButton.badge and memberButton.badge.label:GetText() == "NEMESIS", "guild nemesis badge")
  check(not book.rightPage.members[2].badge, "ordinary member has no badge")
  check(memberButton, "nemesis member linked")
  memberButton:Click()
  check(book.section == "nemeses" and book.key == "G1", "member opens nemesis entry")
  check(book.rightPage.tiles[1].label:GetText() == "YOU SLEW"
    and book.rightPage.tiles[2].label:GetText() == "SLEW YOU"
    and book.rightPage.tiles[3].label:GetText() == "STILL OWED", "nemesis tile labels")
  check(book.rightPage.tiles[1].value:GetText() == "1" and book.rightPage.tiles[2].value:GetText() == "3"
    and book.rightPage.tiles[3].value:GetText() == "2", "nemesis owed deaths minus kills")
  check(book.rightPage.header.badge and book.rightPage.header.badge.label:GetText() == "NEMESIS", "nemesis header badge")
  db.players.G1.kills = 9
  Book.open("nemeses", "G1")
  check(book.rightPage.tiles[3].value:GetText() == "0", "still owed never negative")
  db.players.G1.kills = 1
  Book.open("nemeses", "stale")
  check(contains(book.rightPage, "Choose a foe to read their story."), "stale nemesis prompt")
  Book.open("guilds", "stale")
  check(contains(book.rightPage, "Choose a guild to read its tally."), "stale guild prompt")
  db.players = players
  db.races.Gnome.kills = 211
  db.titles["race:Gnome:10"] = 1000
  Book.open("races", "Gnome")
  check(contains(book.rightPage, "Next title at 250: Bane of the Tinkerers"), "next tier rendered")
  check(contains(book.rightPage, "Gnome Punter (10)"), "earned title rendered")
  check(book.rightPage.players[1].label:GetText() == "Fizz-Away", "most slain rendered")
  db.races.Gnome.kills = 1000
  Book.open("races", "Gnome")
  check(contains(book.rightPage, "Every title earned"), "final tier rendered")
  db.races.Gnome.kills = 1
  local frameCount = #env.frames
  for _ = 1, 5 do Book.open("races", "Gnome") end
  check(#env.frames == frameCount, "repeated navigation reuses frames")
  Book.toggle()

  env.advance(4.5)
  check(ns.UI.Toast.queueLength() == 2, "two toasts remain after 4s")

  cleu("SPELL_DAMAGE", "E1", "Fizz-Away", enemy, "ME", "Hero", 0x511)
  env.die()
  check(db.total.deaths == 1, "damage attributed")
  check(ns.App.outingState().me.deaths == 1, "CLEU death credits outing")

  env.setAPI("GetPlayerInfoByGUID", function() return nil end)
  cleu("SWING_DAMAGE", "E2", "Unknown-Elsewhere", enemy, "ME", "Hero", 0x511)
  env.die()
  check(db.players.E2.name == "Unknown" and db.players.E2.realm == "Elsewhere", "uncached death preserves realm")
  env.resetAPI("GetPlayerInfoByGUID")

  env.secret = "E1"
  cleu("PARTY_KILL", "ME", "Hero", 0x511, "E1", "Fizz-Away", enemy)
  check(db.total.kills == (retail and 1 or 2), "secret events skipped when supported")
  env.secret = nil

  local kills, deaths = db.total.kills, db.total.deaths
  for _, start in ipairs({ "requested", "challenged" }) do
    if start == "requested" then env.fire("DUEL_REQUESTED", "Fizz") else env.StartDuel("target") end
    cleu("PARTY_KILL", "ME", "Hero", 0x511, "E1", "Fizz-Away", enemy)
    cleu("SPELL_DAMAGE", "E1", "Fizz-Away", enemy, "ME", "Hero", 0x511)
    env.fire("DUEL_FINISHED")
    env.die()
    env.Ambiguate = nil
  end
  check(db.total.kills == kills and db.total.deaths == deaths, "cross-realm duel excluded")

  while db.players.E1.deaths < 3 do
    cleu("SPELL_DAMAGE", "E1", "Fizz-Away", enemy, "ME", "Hero", 0x511)
    env.die()
  end
  local soundCount = #sounds
  db.settings.sound = false
  cleu("SWING_DAMAGE", "ME", "Hero", 0x511, "E1", "Fizz-Away", enemy)
  check(recorded[#recorded].kind == "nemesis", "hostile combat-log destination sighted")
  check(#sounds == soundCount, "sound disabled does not call PlaySound")
  db.settings.sound = true

  -- Earlier titles queue ahead of the banner; drain to the last toast.
  for _ = 1, 20 do
    if ns.UI.Toast.queueLength() <= 1 then break end
    env.advance(4.5)
  end
  local border = ns.UI.Toast.borderColor()
  check(border and near(border[1], ns.UI.Theme.BLOOD[1]) and near(border[2], ns.UI.Theme.BLOOD[2])
    and near(border[3], ns.UI.Theme.BLOOD[3]), "nemesis border is blood coloured")

  env.fire("NAME_PLATE_UNIT_ADDED", "target")
  check(recorded[#recorded].kind == "nemesis" and db.players.E1.level == 60, "sighting enriches and alerts")
  local length = #recorded
  env.fire("PLAYER_TARGET_CHANGED")
  env.fire("UPDATE_MOUSEOVER_UNIT")
  check(#recorded == length, "sightings throttled")

  env.SlashCmdList.TOMEOFVENGEANCE("")
  check(Book.isShown(), "slash toggles")
  env.TomeOfVengeance_OnCompartmentClick()
  check(not Book.isShown(), "compartment toggles")
  env.SlashCmdList.TOMEOFVENGEANCE("settings")
  check(Book.isShown() and book.section == "settings", "settings opens")
  Book.open("nemeses", "E1")
  check(#book.leftPage.rows == 1 and book.leftPage.rows[1].key == "E1", "nemesis list uses threshold")
  check(contains(book.rightPage, "Enemy Guild"), "player detail includes guild")
  Book.open("ledger")
  check(book.leftPage.rows[1].event == db.ledger[#db.ledger], "ledger newest first")
  local ledgerRow = book.leftPage.rows[1]
  check(ledgerRow.icon and ledgerRow.label:GetText() == "Slain by Fizz-Away", "ledger icon and event label")
  check(ledgerRow.sub:GetText():find("Duskwood", 1, true) and ledgerRow.sub:GetText():find("1970", 1, true), "ledger time and zone")
  check(near(select(1, ledgerRow.label:GetTextColor()), ns.UI.Theme.DEATH[1]), "ledger death colour")
  book.leftPage.rows[1]:Click()
  check(book.section == "nemeses" and book.key == db.ledger[#db.ledger].guid, "ledger opens any player")
  Book.open("titles")
  check(#book.leftPage.rows >= 2, "earned titles listed")
  check(contains(book.leftPage, "OVERALL"), "titles grouped by gold heading")
  check(book.leftPage.rows[1].label, "titles use shared rows")
  book.leftPage.rows[1]:Click()
  check(db.activeTitle == book.leftPage.rows[1].key and book.activeTitle:GetText() == ns.Titles.name(db.activeTitle), "title click updates header")
  check(ns.UI.Minimap.button:IsShown(), "minimap created")
  local minimap = ns.UI.Minimap.button
  minimap:GetScript("OnEnter")(minimap)
  check(env.GameTooltip._text == "Tome of Vengeance" and env.GameTooltip._lines[1]:find("Slain: ", 1, true), "minimap tooltip totals")
  minimap:GetScript("OnLeave")(minimap)
  minimap:GetScript("OnDragStart")(minimap)
  env.advance(0.1)
  check(near(db.settings.minimapAngle, 0), "minimap drag saves angle")
  minimap:GetScript("OnDragStop")(minimap)
  check(not minimap:GetScript("OnUpdate"), "minimap drag stops")
  ns.UI.Minimap.button:Click()
  check(not Book.isShown(), "minimap toggles book")
  Book.open("settings")
  check(settingsControl(book, "threshold"):GetWidth() <= book.rightPage:GetWidth() - 24, "threshold fits entry pane")
  for _, key in ipairs({ "alerts", "sound", "minimap" }) do
    local label = settingsControl(book, key).label
    check(label and label:GetWidth() <= book.rightPage:GetWidth() - 56, "checkbox label fits pane")
  end
  check(settingsErase(book)._template == "UIPanelButtonTemplate", "settings red Blizzard button")
  settingsControl(book, "minimap"):Click()
  check(not db.settings.minimap and not ns.UI.Minimap.button:IsShown(), "minimap setting hides button")
  settingsControl(book, "alerts"):Click()
  check(not db.settings.alerts, "alerts checkbox saved")
  settingsControl(book, "sound"):Click()
  check(not db.settings.sound, "sound checkbox saved")
  settingsControl(book, "threshold"):SetValue(4)
  check(db.settings.nemesisThreshold == 4, "threshold slider saved")
  Book.open("nemeses")
  check(#book.leftPage.rows == 0 and contains(book.leftPage, "No one has bested you thrice. Yet."), "threshold removes nemesis")
  Book.open("settings")
  local oldSound = db.settings.sounds.unlock
  env.openMenu(settingsSound(book, "unlock").select)[2].func()
  check(db.settings.sounds.unlock ~= oldSound, "sound dropdown selects shortlist")
  settingsSound(book, "unlock").play:Click()
  check(sounds[#sounds] == db.settings.sounds.unlock, "preview uses selected sound even muted")
  local warmed = #env.frames
  for _ = 1, 5 do Book.open("settings", "sounds") end
  check(#env.frames == warmed, "settings reuses pooled controls")
  db.ledger[#db.ledger + 1] = { t = 1001, kind = "kill", guid = "E2", zone = "Duskwood", ctxKind = "world" }
  Book.open("ledger")
  book.leftPage.rows[1]:Click()
  check(book.key == "E2" and contains(book.rightPage, "Avenged"), "non-nemesis player shows revenge marker")
  db.ledger[#db.ledger + 1] = { t = 1002, kind = "death", guid = "E2", zone = "Duskwood", ctxKind = "world" }
  Book.open("nemeses", "E2")
  local avenged = false
  for _, label in ipairs(book.rightPage.pool.FontString) do
    if label:IsShown() and label:GetText() == "Avenged" then avenged = true end
  end
  check(not avenged, "later death removes avenged marker")
  Book.open("settings")
  settingsErase(book):Click()
  check(env.popup == "TOMEOFVENGEANCE_RESET" and ns.App.db == db, "erase uses shared confirmation")
  if retail then
    check(env.settingsCategory and env.settingsRegistered, "Retail Settings launcher registered")
    env.settingsCategory.panel.launch:Click()
    check(book.section == "settings", "Settings launcher opens page")
  end
  env.SlashCmdList.TOMEOFVENGEANCE("reset")
  check(ns.App.db == db and db.total.kills == kills, "reset requires confirmation")
  env.StaticPopupDialogs.TOMEOFVENGEANCE_RESET.OnAccept()
  check(ns.App.db.total.kills == 0 and ns.App.db == env.TomeOfVengeanceDB, "confirmed reset")
  check(ns.UI.Minimap.button:IsShown(), "reset restores minimap default")
  check(settingsControl(book, "minimap"):GetChecked(), "reset refreshes visible controls")
  settingsControl(book, "sound"):Click()
  check(not ns.App.db.settings.sound and db.settings.sound == false, "controls use replacement database after reset")
  local before = #env.messages
  env.SlashCmdList.TOMEOFVENGEANCE("debug")
  check(env.messages[before + 1]:find("source: combat log", 1, true), "debug registration")
  check(env.messages[before + 2]:find("target plate", 1, true), "debug explains target plate marker")

  local identity = ns.Compat.who("E1", "Fizz-Away")
  check(identity.raceID == 7 and identity.faction == "Alliance" and identity.className == "Mage", "identity metadata")

  env.setAPI("IsInInstance", function() return true, "pvp" end)
  check(ns.Compat.context().kind == "battleground", "battleground context")
  env.setAPI("IsInInstance", function() return true, "arena" end)
  check(ns.Compat.context().kind == "arena", "arena context")

  ns.Compat.playSound("MISSING")
  check(env.sounds[1][1] == 8959 and env.sounds[1][2] == "Master", "sound fallback")

  env.setAPI("GetPlayerInfoByGUID", nil)
  identity = ns.Compat.who("E3", "Uncached-Away")
  check(identity.name == "Uncached" and identity.realm == "Away" and identity.raceFile == nil, "missing lookup API")

  env.setAPI("GetPlayerInfoByGUID", function() error("uncached API error") end)
  check(pcall(env.fire, "COMBAT_LOG_EVENT_UNFILTERED"), "handler errors contained")

  env.GetClientDisplayExpansionLevel = nil
  env.GetBuildInfo = function() return "1.60", "", "", 16001 end
  local fallback = {}
  setfenv(assert(loadfile("TomeOfVengeance/Compat.lua")), env)("TomeOfVengeance", fallback)
  check(fallback.Compat.expansion() == 0, "Forever expansion fallback")
  check(fallback.Compat.isForever(), "Forever detected")

  env.GetBuildInfo = function() return "5.5", "", "", 50504 end
  setfenv(assert(loadfile("TomeOfVengeance/Compat.lua")), env)("TomeOfVengeance", fallback)
  check(fallback.Compat.expansion() == 4, "Classic expansion fallback")
  check(not fallback.Compat.isForever(), "Classic is not Forever")

  env.setAPI("PlaySound", function() error("sound unavailable") end)
  check(pcall(ns.Compat.playSound, "MISSING"), "sound errors contained")

  print("PASS smoke " .. (retail and "Retail" or "Classic"))
end
-- Midnight-engine clients must never try to register the combat log.
do
  local env = dofile("tests/wow_stub.lua")
  env.C_Secrets = { HasSecretRestrictions = function() return true end }
  local ns = {}
  local toc = assert(io.open("TomeOfVengeance/TomeOfVengeance.toc"))
  for line in toc:lines() do
    line = line:gsub("\r", ""):match("^%s*(.-)%s*$")
    if line ~= "" and line:sub(1, 1) ~= "#" then
      setfenv(assert(loadfile("TomeOfVengeance/" .. line:gsub("\\", "/"))), env)("TomeOfVengeance", ns)
    end
  end
  toc:close()
  for _, frame in ipairs(env.frames) do
    check(not frame.events.COMBAT_LOG_EVENT_UNFILTERED, "restricted client skips combat log")
  end
  env.fire("ADDON_LOADED", "TomeOfVengeance")
  env.fire("PLAYER_LOGIN")
  local db = env.TomeOfVengeanceDB

  ns.Outing.start(ns.App.outingState(), "Hero-Home", 1000)

  -- Kills: an engaged hostile player who dies.
  env.fire("UNIT_DIED", "E9")
  check(db.total.kills == 0, "unengaged death ignored")
  env.fire("PLAYER_TARGET_CHANGED")
  env.fire("UNIT_DIED", "E1")
  check(db.total.kills == 1 and db.players.E1.kills == 1, "engaged death counts as kill")
  env.setAPI("UnitGUID", function(unit) return unit == "player" and "ME" or nil end)
  env.fire("UNIT_DIED", "E1")
  check(db.total.kills == 1, "one kill per engagement")
  env.resetAPI("UnitGUID")

  -- With the honorable-kill counter, a death only counts once it ticks.
  local sessionKills = 4
  env.setAPI("GetPVPSessionStats", function() return sessionKills, 0 end)
  env.fire("PLAYER_TARGET_CHANGED")
  env.fire("UNIT_DIED", "E1")
  check(db.total.kills == 1, "kill held until the counter ticks")
  check(ns.App.outingState().me.kills == 1, "outing excludes unconfirmed kills")
  sessionKills = 5
  env.fire("PLAYER_PVP_KILLS_CHANGED")
  env.fire("PLAYER_PVP_KILLS_CHANGED")
  check(db.total.kills == 2 and db.players.E1.kills == 2, "counter tick confirms one kill")
  check(ns.App.outingState().me.kills == 2, "honour-confirmed kill credits outing once")
  env.fire("PLAYER_TARGET_CHANGED")
  env.fire("UNIT_DIED", "E1")
  env.fire("PLAYER_PVP_KILLS_CHANGED")
  check(db.total.kills == 2, "death without a tick is not a kill")
  env.setAPI("GetPVPSessionStats", nil)

  -- Deaths: killer read from the death recap.
  env.setAPI("GetDeathRecapLink", function() return "|cff71d5ff|Hdeath:18|h[You died.]|h" end)
  local recapId
  env.setAPI("C_DeathRecap.GetRecapEvents", function(id)
    recapId = id
    return { { sourceGUID = "E1", sourceName = "Fizz", sourceFlags = 0x10548, timestamp = 5 } }
  end)
  env.die()
  check(recapId == 18 and db.total.deaths == 1 and db.players.E1.deaths == 1, "recap death recorded")
  env.fire("PLAYER_DEAD")
  env.fire("PLAYER_DEAD")
  check(db.total.deaths == 1 and db.players.E1.deaths == 1, "repeated PLAYER_DEAD counts one death")
  env.setAPI("UnitIsDeadOrGhost", function() return true end)
  env.fire("PLAYER_ALIVE")
  env.fire("PLAYER_DEAD")
  check(db.total.deaths == 1, "release to ghost is still the same death")
  env.setAPI("UnitIsDeadOrGhost", nil)
  check(ns.App.outingState().me.deaths == 1, "recap death credits outing")
  env.setAPI("C_DeathRecap.GetRecapEvents", function() return {} end)
  env.die()
  check(db.total.deaths == 1, "empty recap records nothing")

  for _, section in ipairs({ "races", "classes", "nemeses", "guilds", "ledger", "titles", "settings" }) do
    ns.UI.Book.open(section)
    check(env.TomeOfVengeanceBook.section == section, "restricted UI opens " .. section)
  end
  ns.UI.Book.open("races", "Gnome")
  check(env.TomeOfVengeanceBook.rightPage.tiles[1].value:GetText() == "2", "restricted race tiles")

  local before = #env.messages
  env.SlashCmdList.TOMEOFVENGEANCE("debug")
  check(env.messages[before + 1]:find("source: death recap", 1, true), "debug reports restriction")
  print("PASS smoke Restricted")
end
-- Additional outing integration profiles follow.
-- Outing integration: real controller, real core, external WoW APIs stubbed.
do
  local env = dofile("tests/wow_stub.lua")
  local ns = {}
  local toc = assert(io.open("TomeOfVengeance/TomeOfVengeance.toc"))
  for line in toc:lines() do
    line = line:gsub("\r", ""):match("^%s*(.-)%s*$")
    if line ~= "" and line:sub(1, 1) ~= "#" then
      setfenv(assert(loadfile("TomeOfVengeance/" .. line:gsub("\\", "/"))), env)("TomeOfVengeance", ns)
    end
  end
  toc:close()
  env.fire("ADDON_LOADED", "TomeOfVengeance")
  env.fire("PLAYER_LOGIN")
  local db = ns.App.db
  env.SlashCmdList.TOMEOFVENGEANCE("outing start")
  check(#env.sent == 0 and #env.messages > 0, "ungrouped start prints hint and sends nothing")
  env.homeGroup, env.homeRaid, env.leader = true, true, true
  env.roster = { { name = "Hero", guild = true, leader = true }, { name = "Bob", guild = true },
    { name = "Pug", guild = false, assistant = true } }
  env.fire("GROUP_ROSTER_UPDATE")
  env.SlashCmdList.TOMEOFVENGEANCE("outing start")
  check(env.prefix == "TOVOUT", "outing prefix registered")
  check(env.sent[1] and ns.Outing.decode(env.sent[1].text, "Hero-Home").kind == "S" and env.sent[1].channel == "RAID", "leader starts raid outing")
  local id = ns.App.outingState().id
  env.fire("CHAT_MSG_ADDON", "TOVOUT", "T|1|" .. id .. "|1000|999|0", "RAID", "Bob-Home")
  check(ns.App.outingState().members["Bob-Home"] == nil, "/run-style unsigned forged T ignored")
  env.TomeOfVengeanceDB.outing.me.kills = 999
  env.TomeOfVengeanceDB.outing = { me = { kills = 888, deaths = 888 } }
  check(ns.App.outingState().me.kills == 0, "global DB edits cannot change live outing score")
  env.cleu = { 100, "PARTY_KILL", false, "ME", "Hero", 0x511, 0, "E1", "Fizz", 0x540, 0 }
  env.fire("COMBAT_LOG_EVENT_UNFILTERED")
  env.elapse(2)
  check(ns.Outing.decode(env.sent[#env.sent].text, "Hero-Home").kills == 1, "recorded kill syncs within throttle")
  local function tallyCount()
    local count = 0
    for _, wire in ipairs(env.sent) do if wire.text:sub(1, 2) == "T|" then count = count + 1 end end
    return count
  end
  local count = tallyCount()
  env.fire("COMBAT_LOG_EVENT_UNFILTERED")
  env.elapse(1)
  check(tallyCount() == count, "changed tally throttled")
  env.elapse(1)
  check(ns.Outing.decode(env.sent[#env.sent].text, "Hero-Home").kills == 2, "pending tally sends after throttle")
  env.fire("CHAT_MSG_ADDON", "TOVOUT", outingWire(ns, "T", id, 3, 1, "Bob-Home"), "RAID", "Bob-Home")
  check(ns.App.outingState().members["Bob-Home"].kills == 3, "guild tally joins board")
  env.fire("CHAT_MSG_ADDON", "TOVOUT", "S|1|Pug-Home:2000|2000", "RAID", "Pug-Home")
  env.fire("CHAT_MSG_ADDON", "TOVOUT", "T|1|Pug-Home:2000|2000|90|0", "RAID", "Pug-Home")
  env.fire("CHAT_MSG_ADDON", "TOVOUT", "E|1|" .. id, "GUILD", "Hero-Home")
  check(ns.App.outingState().id == id and ns.Outing.isActive(ns.App.outingState()), "pugs and wrong channels ignored")
  env.elapse(30)
  for _, failure in ipairs({ "error", "false", "enum" }) do
    env.sendFailure = failure
    check(not ns.Compat.sendOuting("T|1|" .. id .. "|1000|2|0"), "send failure contained: " .. failure)
    check(pcall(env.elapse, 30), "heartbeat send failure safe")
  end
  env.sendFailure = nil
  env.elapse(30)
  check(env.sent[#env.sent].text:sub(1, 2) == "T|", "heartbeat heals failed sends")
  local starts = 0
  for _, msg in ipairs(env.sent) do if msg.text:sub(1, 2) == "S|" then starts = starts + 1 end end
  check(starts > 1, "starter resends start during first two minutes")
  env.instance = true
  check(not ns.Compat.senderAuth("Bob-Home").guild, "shadowed instance roster cannot authorize home sender")
  env.fire("GROUP_LEFT", 2)
  check(ns.Outing.isActive(ns.App.outingState()), "instance group departure preserves home outing")
  env.homeGroup, env.homeRaid = false, false
  env.fire("GROUP_LEFT", 1)
  check(ns.Outing.isActive(ns.App.outingState()), "group loss waits out the grace period")
  -- Releasing after a death zones you; the group can read as missing meanwhile.
  env.setAPI("UnitIsDeadOrGhost", function() return true end)
  env.elapse(30)
  check(ns.Outing.isActive(ns.App.outingState()), "dead or ghost never ends the outing")
  env.resetAPI("UnitIsDeadOrGhost")
  env.elapse(5)
  env.homeGroup, env.homeRaid = true, true
  env.elapse(1)
  env.homeGroup, env.homeRaid = false, false
  env.elapse(10)
  check(ns.Outing.isActive(ns.App.outingState()), "brief group loss restarts the grace period")
  env.elapse(1)
  check(not ns.Outing.isActive(ns.App.outingState()), "leaving home group ends locally after grace")
  local finalKills = ns.App.outingState().me.kills
  env.fire("COMBAT_LOG_EVENT_UNFILTERED")
  check(ns.App.outingState().me.kills == finalKills and db.total.kills == 3, "personal tracking continues outside outing")
  env.homeGroup, env.instance = true, false
  env.roster = { { name = "Bob", guild = true, leader = true } }
  env.fire("GROUP_ROSTER_UPDATE")
  env.fire("CHAT_MSG_ADDON", "TOVOUT", outingWire(ns, "T", id, 5, 1, "Bob-Home", 2), "PARTY", "Bob")
  check(ns.Outing.isActive(ns.App.outingState()) and ns.App.outingState().me.kills == 2, "same-id rejoin keeps tally; short sender normalized")
  check(ns.Compat.groupChannel() == "PARTY", "party uses home PARTY")
  env.C_ChatInfo = nil
  local missing = { Outing = ns.Outing }
  setfenv(assert(loadfile("TomeOfVengeance/Compat.lua")), env)("TomeOfVengeance", missing)
  check(not missing.Compat.sendOuting("test") and not missing.Compat.registerOutingPrefix(), "missing comms API guarded")
  print("PASS smoke Outing comms")
end

local function loadAddon(env, noLibraries, beforeLogin)
  local ns = {}
  local toc = assert(io.open("TomeOfVengeance/TomeOfVengeance.toc"))
  for line in toc:lines() do
    line = line:gsub("\r", ""):match("^%s*(.-)%s*$")
    if line ~= "" and line:sub(1, 1) ~= "#" and not (noLibraries and line:match("^Libs/")) then
      setfenv(assert(loadfile("TomeOfVengeance/" .. line:gsub("\\", "/"))), env)("TomeOfVengeance", ns)
    end
  end
  toc:close()
  env.fire("ADDON_LOADED", "TomeOfVengeance")
  if beforeLogin then beforeLogin(ns) end
  env.fire("PLAYER_LOGIN")
  return ns
end

-- Audit real widgets, including scroll content below the viewport. Template-owned
-- decoration stays outside this tree; addon-created regions are all inspected.
local function layoutIssues(env, root)
  local issues, controls, thresholdText = {}, {}, {}
  local function ancestor(parent, child)
    while child do
      if child == parent then return true end
      child = child:GetParent()
    end
    return false
  end
  local bounds = env.rect(root)
  local function report(message) issues[#issues + 1] = message end
  local function walk(object)
    if object ~= root and (not object:IsShown() or object:GetAlpha() == 0) then return end
    local r = env.rect(object)
    local label = env.plainText(object._text or (object.label and object.label:GetText()) or object._kind)
    -- Theme borders deliberately bleed 2px outside their frame.
    local border = object == root.border
    for _, edge in ipairs(root.edges or {}) do if object == edge then border = true end end
    if object ~= root and not border then
      if r.x < bounds.x - .5 or r.x + r.w > bounds.x + bounds.w + .5 then report("horizontal overflow: " .. label) end
      if r.y + r.h > bounds.y + bounds.h + .5 then report("below content: " .. label) end
    end
    if object._kind == "FontString" and label ~= "" then
      if label:match("^Nemesis threshold:") or label == "2 – 10 deaths" then thresholdText[#thresholdText + 1] = object end
      local scale = object:GetEffectiveScale()
      local width, height, lines = env.textMetrics(object, r.w / scale)
      width, height = width * scale, height * scale
      if object._wordWrap == false and width > r.w + .5 then report("text truncated: " .. label) end
      if height > r.h + .5 then report("wrapped text clipped: " .. label) end
      if object._maxLines and object._maxLines > 0 and lines > object._maxLines then report("too many lines: " .. label) end
    end
    if object._kind == "CheckButton" and object.label then
      local text = env.rect(object.label)
      if math.abs(text.y + text.h / 2 - r.y - r.h / 2) > 2 then report("checkbox off-centre: " .. label) end
    end
    local interactive = object._kind == "CheckButton" or object._kind == "Slider" or object._kind == "DropdownButton"
      or object._kind == "EditBox" or object._template == "UIDropDownMenuTemplate"
      or (object._kind == "Button" and object:GetScript("OnClick"))
    if interactive and r.w > 0 and r.h > 0 then
      for _, other in ipairs(controls) do
        local b = other.rect
        if not ancestor(other.object, object) and not ancestor(object, other.object)
          and math.min(r.x + r.w, b.x + b.w) - math.max(r.x, b.x) > .5
          and math.min(r.y + r.h, b.y + b.h) - math.max(r.y, b.y) > .5 then
          report("controls overlap: " .. label .. " / " .. other.label)
        end
      end
      controls[#controls + 1] = { rect = r, label = label, object = object }
    end
    for _, child in ipairs(object._children) do walk(child) end
  end
  walk(root)
  local slider = root.controls and root.controls.threshold
  if slider and slider:IsShown() then
    local anchor = slider:GetParent()._template == "MinimalSliderWithSteppersTemplate" and slider:GetParent() or slider
    for _, text in ipairs(thresholdText) do
      if math.abs(env.rect(text).x - env.rect(anchor).x) > .5 then report("slider label/hint misaligned: " .. text:GetText()) end
    end
  end
  return issues
end

-- Prove each audit rule rejects bad geometry, rather than passing vacuously.
do
  local env = dofile("tests/wow_stub.lua")
  local root = env.CreateFrame("Frame", nil, env.UIParent)
  root:SetSize(200, 120); root:SetPoint("TOPLEFT", env.UIParent, "TOPLEFT", 10, -20)
  local function rejects(fragment)
    for _, issue in ipairs(layoutIssues(env, root)) do if issue:find(fragment, 1, true) then return end end
    error("audit missed " .. fragment)
  end
  local text = root:CreateFontString()
  text:SetPoint("TOPLEFT", root, "TOPLEFT", 0, 0)
  text:SetFont("font", 14); text:SetSize(30, 16); text:SetWordWrap(false); text:SetText("Truncated")
  rejects("text truncated")
  text:SetWordWrap(true); rejects("wrapped text clipped")
  text:SetHeight(100); text:SetMaxLines(2); rejects("too many lines")
  text:Hide()
  local a = env.CreateFrame("CheckButton", nil, root)
  a:SetSize(24, 24); a:SetPoint("TOPLEFT", root, "TOPLEFT", 0, 0)
  a.label = root:CreateFontString()
  a.label:SetSize(100, 42); a.label:SetPoint("TOPLEFT", a, "TOPRIGHT", 8, -3)
  rejects("checkbox off-centre")
  a.label:SetHeight(24); a.label:ClearAllPoints(); a.label:SetPoint("LEFT", a, "RIGHT", 8, 0)
  check(near(env.rect(a.label).y + 12, env.rect(a).y + 12), "LEFT/RIGHT centre anchors resolve")
  local b = env.CreateFrame("Slider", nil, root)
  b:SetSize(40, 20); b:SetPoint("TOPLEFT", root, "TOPLEFT", 10, -10)
  rejects("controls overlap")
  b:SetPoint("TOPLEFT", root, "TOPLEFT", 190, -110)
  rejects("horizontal overflow"); rejects("below content")
  b:Hide()
  check(#layoutIssues(env, root) == 0, "hidden violations ignored and corrected geometry passes")
  local stretch = env.CreateFrame("Frame", nil, root)
  stretch:SetPoint("TOPLEFT", root, "TOPLEFT", 5, -6)
  stretch:SetPoint("BOTTOMRIGHT", root, "BOTTOMRIGHT", -7, 8)
  local r = env.rect(stretch)
  check(near(r.x, 15) and near(r.y, 26) and near(r.w, 188) and near(r.h, 106), "two-anchor dimensions resolve")
  stretch:ClearAllPoints(); stretch:SetSize(20, 10); stretch:SetPoint("CENTER", root, "CENTER", 0, 0)
  r = env.rect(stretch)
  check(near(r.x, 100) and near(r.y, 75), "CENTER resolves")
  stretch:SetScale(.7)
  r = env.rect(stretch)
  check(near(r.w, 14) and near(r.h, 7) and near(r.x, 103), "effective scale resolves")
end

local layoutFailures = {}
for _, profile in ipairs({ "modern", "legacy", "bare" }) do
  for _, populated in ipairs({ false, true }) do
    local env = dofile("tests/wow_stub.lua")
    if profile == "modern" then env.modernControls() elseif profile == "bare" then env.templates = {} end
    env.homeGroup, env.homeRaid, env.leader = true, true, true
    env.roster = { { name = "Hero", guild = true, leader = true } }
    local ns = loadAddon(env)
    local Book, db = ns.UI.Book, ns.App.db
    if populated then
      db.players.E1 = { name = "Fizz", realm = "ArgentDawn", guild = "Stormwind Defenders", raceFile = "Gnome", classFile = "MAGE",
        level = 60, kills = 12, deaths = 4, ctx = { world = { k = 12, d = 4 } },
        first = { t = 100, zone = "Elwynn Forest" }, last = { t = 200, zone = "Elwynn Forest" } }
      db.players.E2 = { name = "Battlemaster", realm = "ArgentDawn", guild = "Stormwind Defenders",
        raceFile = "HighmountainTauren", classFile = "DEATHKNIGHT", level = 60, kills = 1, deaths = 8,
        ctx = { world = { k = 1, d = 8 } } }
      db.races.Gnome = { kills = 12, deaths = 4, unlockedAt = 100 }
      db.classes.MAGE = { kills = 12, deaths = 4, unlockedAt = 100 }
      for _, key in ipairs({ "BloodElf", "Nightborne", "HighmountainTauren" }) do db.races[key] = { kills = 12, deaths = 4, unlockedAt = 100 } end
      db.classes.DEATHKNIGHT = { kills = 12, deaths = 4, unlockedAt = 100 }
      db.titles["total:1"], db.titles["race:Gnome:10"] = 100, 100
      db.ledger = { { guid = "E1", kind = "kill", zone = "Elwynn Forest", t = 200 } }
      ns.Hotspots.add(db, "Northern Stranglethorn", "The Cape of Stranglethorn", "k", 100)
      ns.App.startOuting()
      ns.Outing.credit(ns.App.outingState(), "kills")
      ns.App.stopOuting()
      ns.Grudges.create(ns.App.grudgeState(), { guid = "E2", name = "Enemy", classFile = "MAGE" }, "Hero-Home", 1000, true)
      ns.Grudges.avenge(ns.App.grudgeState(), "E2", "Bob-Home", 1001)
      ns.Grudges.create(ns.App.grudgeState(), { guid = "E1", name = "Fizz", classFile = "MAGE" }, "Hero-Home", 1002, true)
    end
    local function audit(name, root)
      check(root:IsShown(), "audit target shown: " .. name)
      for _, issue in ipairs(layoutIssues(env, root)) do
        layoutFailures[#layoutFailures + 1] = profile .. "/" .. (populated and "populated/" or "empty/") .. name .. ": " .. issue
      end
    end
    local function panes(name)
      local book = env.TomeOfVengeanceBook
      audit(name .. "/index", book.leftPage); audit(name .. "/entry", book.rightPage)
    end
    for _, section in ipairs({ "settings", "races", "classes", "nemeses", "guilds", "ledger", "hotspots", "titles", "outing" }) do
      Book.open(section)
      panes(section)
      local book = env.TomeOfVengeanceBook
      if section == "settings" then
        check(book.rightPage.controls.alerts and book.leftPage.rows[1].selected:IsShown(), "General defaults and highlights")
        for _, group in ipairs({ "general", "sounds", "board", "data" }) do
          settingsGroup(book, group)
          for _, row in ipairs(book.leftPage.rows) do check(row.selected:IsShown() == (row.key == group), "selected group highlight") end
          if group == "general" then
            local host = book.rightPage
            local slider = host.controls.threshold
            local anchor = profile == "modern" and slider:GetParent() or slider
            check(near(env.rect(host.thresholdLabel).x, env.rect(anchor).x)
              and near(env.rect(host.thresholdHint).x, env.rect(anchor).x), "threshold label, slider and hint align")
          elseif group == "sounds" then
            for _, pair in pairs(book.rightPage.sounds) do pair.play:Click() end
          elseif group == "data" then
            check(book.rightPage.erase ~= nil, "Data contains erase control")
          end
          panes("settings/" .. group)
        end
        local host = env.CreateFrame("Frame", nil, env.UIParent)
        host:SetSize(220, 100)
        local control, height = ns.UI.Widgets.checkboxRow(host, "Mark revenge targets on nameplates", 0)
        local _, _, lines = env.textMetrics(control.label, control.label:GetWidth())
        check(lines == 2 and height > 24, "checkbox row grows for two lines")
        audit("checkbox/wrapped", host)
      elseif section == "outing" then
        for _, view in ipairs({ "history", "standings", "grudges" }) do
          book.leftPage[view]:Click(); panes("outing/" .. view)
          if view == "history" and #book.leftPage.rows > 0 then book.leftPage.rows[1]:Click(); panes("outing/history/selected") end
          book.leftPage[view]:Click()
        end
      else
        for _, row in ipairs(book.leftPage.rows or {}) do
          if row:GetScript("OnClick") then row:Click(); panes(section .. "/selected") end
        end
        if book.leftPage.search and (section == "nemeses" or section == "ledger") then
          Book.open(section); book.leftPage.search:SetText("Fizz"); panes(section .. "/search")
          if section == "ledger" then Book.ledgerKind = "kill"; Book.refresh(section); panes("ledger/filter") end
          book.leftPage.search:SetText("no-match"); panes(section .. "/no-results")
        end
      end
    end
    local Board = ns.UI.OutingBoard
    Board.toggle(); audit("floating/idle", Board.frame)
    ns.App.startOuting()
    if populated then
      local state = ns.App.outingState()
      for i = 1, 7 do
        state.members["Battlemaster" .. i .. "-Home"] = { kills = 10 + i, deaths = i, streak = i, best = i, last = state.startedAt }
      end
      Board.refresh()
    end
    audit("floating/active", Board.frame)
    Book.open("outing"); panes("outing/active")
    for i = 1, 5 do Board.addFeed({ actor = "Battlemaster-Home", enemy = "Battlemaster", classFile = "MAGE",
      kind = i % 2 == 0 and "k" or "d", at = ns.Compat.outingTime() }) end
    for _, scale in ipairs({ 70, 100, 150 }) do
      db.settings.outingBoardScale = scale; Board.refresh(); audit("floating/feed/" .. scale, Board.frame)
    end
    ns.App.stopOuting(); Board.toggle(); audit("floating/final", Board.frame)
  end
end
for _, issue in ipairs(layoutFailures) do output("LAYOUT " .. issue) end
check(#layoutFailures == 0, #layoutFailures .. " layout violations")
print("PASS smoke layout audit all sections and floating board")

do
  local env = dofile("tests/wow_stub.lua")
  local ok, ns = pcall(loadAddon, env, false, function(addon)
    for i = 1, 2001 do
      addon.App.db.players["P" .. i] = { kills = 1, deaths = 0, last = { t = "bad timestamp" } }
    end
  end)
  check(ok, "bad prune record must not abort login: " .. tostring(ns))
  check(ns.App.db.factionsSeen.Horde, "login continues after prune failure")
  check(#env.messages == 0, "prune failure stays silent")
  print("PASS smoke Pruning login error recovery")
end

for _, profile in ipairs({ "modern", "legacy", "bare" }) do
  local env = dofile("tests/wow_stub.lua")
  if profile == "modern" then env.modernControls() end
  if profile == "legacy" then env.WOW_PROJECT_ID = 2; env.issecretvalue = nil end
  if profile == "bare" then env.templates = {} end
  local ns = loadAddon(env)
  local Book, W, db = ns.UI.Book, ns.UI.Widgets, ns.App.db
  Book.open("hotspots")
  local book = env.TomeOfVengeanceBook
  check(book.section == "hotspots", "hotspots section registered")
  local function contains(host, value)
    for _, child in ipairs(host._children or {}) do
      if child:IsShown() and ((child._text and child._text:find(value, 1, true)) or contains(child, value)) then return true end
    end
    return false
  end
  check(#book.leftPage.rows == 0 and contains(book.leftPage, "No blood spilled yet."), "empty hotspot list")
  check(contains(book.rightPage, "No blood spilled yet."), "empty hotspot detail")
  local ledgerIndex, hotspotIndex
  for i, entry in ipairs(book.sidebar.entries) do
    if entry.id == "ledger" then ledgerIndex = i end
    if entry.id == "hotspots" then hotspotIndex = i end
  end
  check(hotspotIndex == ledgerIndex + 1, "hotspots follows ledger")
  local ctx = ns.Compat.context()
  ctx.now = 1000
  ns.Record.kill(db, { guid = "E1", name = "Fizz" }, ctx)
  ns.Record.death(db, { guid = "E1" }, ctx)
  ctx.subzone, ctx.now = "Raven Hill", 1100
  ns.Record.kill(db, { guid = "E1" }, ctx)
  ns.Hotspots.add(db, "Ashenvale", nil, "k", 900)
  Book.open("hotspots")
  check(book.leftPage.rows[1].key == "Duskwood" and book.leftPage.rows[2].key == "Ashenvale", "hotspot list ordered")
  check(book.leftPage.rows[1].count:GetText() == W.tally(2, 1), "hotspot list tally")
  book.leftPage.rows[1]:Click()
  check(book.key == "Duskwood", "hotspot row opens zone")
  check(book.rightPage.tiles[1].value:GetText() == "2" and book.rightPage.tiles[2].value:GetText() == "1"
    and book.rightPage.tiles[3].value:GetText() == "2.0", "hotspot detail tiles")
  check(contains(book.rightPage, "Darkshire") and contains(book.rightPage, "Raven Hill"), "hotspot subzones shown")
  check(contains(book.rightPage, "Counting from " .. env.date("%Y-%m-%d", 1000)), "hotspot first-event footer")
  Book.open("hotspots", "Ashenvale")
  check(book.rightPage.tiles[3].value:GetText() == "1", "hotspot zero-death ratio")
  check(not contains(book.rightPage, "Darkshire"), "old subzones hidden on selection change")
  Book.open("hotspots", "missing")
  check(contains(book.rightPage, "Choose a zone"), "stale hotspot selection safe")
  Book.open("hotspots", "Duskwood")
  local count = #env.frames
  for _ = 1, 10 do Book.open("hotspots", "Duskwood") end
  check(#env.frames == count, "hotspot widgets pooled")
  print("PASS smoke Hotspots " .. profile)
end

for _, withGrudge in ipairs({ false, true }) do
  local env = dofile("tests/wow_stub.lua")
  env.time = function() return 10000000 end
  local private = {}
  for _, file in ipairs({ "Util", "Store", "Outing", "Grudges" }) do
    assert(loadfile("TomeOfVengeance/Core/" .. file .. ".lua"))("TomeOfVengeance", private)
  end
  local db = private.Store.migrate({})
  for i = 1, 2100 do
    db.players["P" .. i] = { kills = 1, deaths = 0, last = { t = i } }
  end
  if withGrudge then
    local state = private.Grudges.new()
    check(private.Grudges.create(state, { guid = "P1", name = "Foe" }, "Hero-Home", 1000, true),
      "create saved open grudge")
    db.grudges = private.Grudges.save(state)
  end
  env.TomeOfVengeanceDB = db
  local ns = loadAddon(env)
  local count = 0
  for _ in pairs(db.players) do count = count + 1 end
  check(count == 1800, "login prunes 2100 old one-offs to 1800")
  check((db.players.P1 ~= nil) == withGrudge, "restored open grudge protects oldest foe")
  if withGrudge then check(ns.App.grudgeState().open.P1, "open grudge restored before pruning") end
  local lines = 0
  for _, message in ipairs(env.messages) do
    if message == "Tome of Vengeance: tidied 300 old one-off foes." then lines = lines + 1 end
  end
  check(lines == 1, "login prints one pruning summary")
  env.fire("PLAYER_LOGIN")
  check(#env.messages == lines, "no pruning message when under cap")
  print("PASS smoke Pruning login " .. (withGrudge and "protected grudge" or "one-offs"))
end

do
  local env = dofile("tests/wow_stub.lua")
  local ns = loadAddon(env)
  local db, Book = ns.App.db, ns.UI.Book
  Book.open("outing")
  local book = env.TomeOfVengeanceBook
  check(book.section == "outing", "outing section registered")
  check(book.rightPage.prompt:GetText() == "No outing yet. Gather your guild and press Start.", "empty outing prompt")
  check(book.rightPage.action._template == "UIPanelButtonTemplate", "outing action uses Blizzard red button")
  check(not book.rightPage.action:IsEnabled(), "ungrouped Start disabled")
  env.SlashCmdList.TOMEOFVENGEANCE("outing")
  local emptyBoard = ns.UI.OutingBoard.frame
  check(emptyBoard.start and not emptyBoard.start:IsEnabled(), "floating empty-card Start disabled without group")
  env.homeGroup, env.homeRaid = true, true
  env.roster = { { name = "Hero", guild = true }, { name = "Bob", guild = true, leader = true } }
  env.fire("GROUP_ROSTER_UPDATE")
  check(not book.rightPage.action:IsEnabled(), "ordinary member Start disabled")
  env.assistant = true
  env.fire("GROUP_ROSTER_UPDATE")
  check(emptyBoard.start:IsEnabled(), "floating Start enabled for home raid assistant")
  emptyBoard.start:Click()
  local board = ns.UI.OutingBoard.frame
  check(board:IsShown() and db.settings.outingBoard.shown, "board auto-shows on start")
  check(book.leftPage.action == nil, "action belongs only to detail header")
  check(book.leftPage.hint == nil, "authorized leader sees summary without disabled hint")
  check(book.rightPage.tiles[4].value:GetText() == "—", "zero kills has no MVP")
  for _, tile in ipairs(book.rightPage.tiles) do
    check(tile.label._wordWrap == false, "tile labels never wrap")
    check(tile.label:GetStringWidth() <= tile.label:GetWidth(), "tile label fits at 1x")
  end
  db.settings.outingBoardOnlyActive = false
  check(book.rightPage.badge.label:GetText() == "LIVE", "live badge")
  local id = ns.App.outingState().id
  env.elapse(20)
  for i = 1, 7 do
    env.roster[#env.roster + 1] = { name = "Member" .. i, guild = true }
    env.fire("CHAT_MSG_ADDON", "TOVOUT", outingWire(ns, "T", id, 10 - i, 1, "Member" .. i .. "-Home"), "RAID", "Member" .. i .. "-Home")
  end
  check(book.rightPage.tiles[1].value:GetText() == "42", "guild kill tile")
  check(book.rightPage.tiles[2].value:GetText() == "7", "guild death tile")
  check(book.rightPage.tiles[3].value:GetText() == "8", "board size tile")
  check(book.rightPage.tiles[4].value:GetText() == "Member1", "MVP tile")
  check(#book.rightPage.rows == 8 and book.rightPage.rows[8].own:IsShown(), "own leaderboard row highlighted")
  check(book.rightPage.rows[8].label:GetText() == "8  Hero (you)", "own name hides local realm")
  check(not book.rightPage.rows[8].sub:IsShown(), "own row has no spilling subline")
  check(#board.visibleRows == 6 and board.visibleRows[6].label:GetText():find("You", 1, true), "top five plus own row")
  check(board.total:GetText():find("42", 1, true) and board.stop:IsEnabled(), "floating total and authorized Stop")
  board:SetPoint("CENTER", env.UIParent, "CENTER", 90, -45)
  board:GetScript("OnDragStop")(board)
  check(db.settings.outingBoard.x == 90 and db.settings.outingBoard.y == -45, "floating position saved")
  board.close:Click()
  env.elapse(35)
  check(not board:IsShown(), "close stays hidden for current outing")
  env.SlashCmdList.TOMEOFVENGEANCE("outing")
  check(board:IsShown(), "bare outing toggles board")
  env.leader, env.assistant = false, false
  env.fire("GROUP_ROSTER_UPDATE")
  check(not board.stop:IsEnabled() and not book.rightPage.action:IsEnabled(), "Stop disabled after demotion")
  env.leader = true
  env.fire("GROUP_ROSTER_UPDATE")
  board.stop:Click()
  check(not ns.Outing.isActive(ns.App.outingState()) and board.final:IsShown() and not board.stop:IsShown(), "stop switches floating board to final card")
  check(book.rightPage.badge.label:GetText() == "FINAL" and #book.rightPage.rows == 8, "last result kept in Tome")
  check(#env.chat == 0, "summary default sends nothing")
  env.elapse(1)
  Book.open("settings")
  check(settingsControl(book, "outingBoardEnabled"):GetChecked(), "board setting default enabled")
  settingsControl(book, "outingBoardEnabled"):Click()
  check(not board:IsShown(), "board setting immediately hides board")
  settingsControl(book, "outingSummary"):Click()
  env.SlashCmdList.TOMEOFVENGEANCE("outing start")
  check(not board:IsShown(), "disabled board does not auto-show")
  env.SlashCmdList.TOMEOFVENGEANCE("outing")
  check(board:IsShown(), "manual toggle works when automatic board display disabled")
  env.SlashCmdList.TOMEOFVENGEANCE("outing")
  env.elapse(26)
  env.fire("CHAT_MSG_ADDON", "TOVOUT", outingWire(ns, "T", ns.App.outingState().id, 14, 2, "Member1-Home"), "RAID", "Member1-Home")
  env.SlashCmdList.TOMEOFVENGEANCE("outing stop")
  env.SlashCmdList.TOMEOFVENGEANCE("outing stop")
  check(#env.chat == 1 and env.chat[1].channel == "GUILD", "opt-in local Stop sends summary exactly once")
  check(env.chat[1].text == "Tome of Vengeance outing: 14 kills, 2 deaths in 0h 0m. Top: Member1 (14).", "summary format")
  env.elapse(1)
  settingsControl(book, "outingBoardEnabled"):Click()
  env.SlashCmdList.TOMEOFVENGEANCE("outing start")
  check(board:IsShown(), "new outing auto-shows after previous close")
  env.fire("CHAT_MSG_ADDON", "TOVOUT", outingWire(ns, "E", ns.App.outingState().id, 0, 0, "Bob-Home", 3), "RAID", "Bob-Home")
  check(#env.chat == 1, "remote Stop sends no duplicate summary")
  print("PASS smoke Outing UI")
end

do
  local env = dofile("tests/wow_stub.lua")
  env.homeGroup, env.homeRaid, env.leader = true, true, true
  env.roster = { { name = "Hero", guild = true, leader = true } }
  env.TomeOfVengeanceDB = { outing = { id = "Hero-Home:900", startedAt = 900, starter = "Hero-Home",
    lastOther = 990, me = { kills = 7, deaths = 2 }, members = {} }, settings = {
      outingBoardOpacity = 55, outingBoardScale = 125, outingBoardLocked = true, outingBoardOnlyActive = false,
      outingBoard = { point = "CENTER", relativePoint = "CENTER", x = 80, y = -40, shown = false } } }
  env.TomeOfVengeanceDB.outing = sealFixture(env.TomeOfVengeanceDB.outing)
  local ns = loadAddon(env)
  check(ns.Outing.isActive(ns.App.outingState()), "reload restores active outing")
  check(ns.Outing.decode(env.sent[1].text, "Hero-Home").kills == 7, "reload broadcasts saved tally")
  local board = ns.UI.OutingBoard.frame
  check(not board:IsShown(), "reload respects closed board")
  check(board:GetScale() == 1.25 and board.fill._color[4] == 0.55, "reload reapplies saved board appearance")
  board:GetScript("OnDragStart")(board)
  check(not board._moving, "reload respects saved position lock")
  env.SlashCmdList.TOMEOFVENGEANCE("outing")
  local _, _, _, x, y = board:GetPoint()
  check(x == 80 and y == -40 and board:IsShown(), "reload restores board position")
  env.elapse(30)
  check(ns.Outing.decode(env.sent[#env.sent].text, "Hero-Home").kills == 7, "reload resumes heartbeat")
  print("PASS smoke Outing reload")
end

do
  local env = dofile("tests/wow_stub.lua")
  env.homeGroup, env.homeRaid, env.leader = true, true, true
  env.roster = { { name = "Hero", guild = true, leader = true } }
  local ns = loadAddon(env)
  env.SlashCmdList.TOMEOFVENGEANCE("outing start")
  local state = ns.App.outingState()
  ns.Outing.credit(state, "kills")
  env.sendFailure = "error"
  ns.App.stopOuting()
  check(not ns.Outing.isActive(state) and #env.sent == 1, "failed stop remains locally final")
  env.sendFailure = nil
  env.elapse(30)
  local sent = env.sent[#env.sent]
  check(sent and ns.Outing.decode(sent.text, "Hero-Home").kind == "E", "transport-rejected STOP retries after return")
  check(ns.Outing.decode(env.sent[#env.sent - 1].text, "Hero-Home").kills == 1, "recovered STOP flushes retained final score first")
  local count = #env.sent
  env.elapse(30)
  check(#env.sent == count, "successful STOP retry clears pending send")
  env.SlashCmdList.TOMEOFVENGEANCE("outing start")
  ns.Outing.credit(state, "kills")
  ns.App.stopOuting()
  check(ns.Outing.decode(env.sent[#env.sent - 1].text, "Hero-Home").kills == 1, "Stop flushes final tally before E")
  check(env.sent[#env.sent].text:sub(1, 2) == "E|", "final tally precedes STOP")
  print("PASS smoke Outing final sync")
end

do
  local env = dofile("tests/wow_stub.lua")
  env.homeGroup, env.homeRaid, env.leader = true, true, true
  env.roster = { { name = "Hero", guild = true, leader = true } }
  local ns = loadAddon(env)
  env.SlashCmdList.TOMEOFVENGEANCE("outing start")
  ns.UI.Book.open("outing")
  local book = env.TomeOfVengeanceBook
  check(book.rightPage.rows[1].own:IsShown(), "own wash initially shown")
  ns.UI.Book.open("settings")
  for _, button in ipairs(book.rightPage.pool.Button) do
    check(not button:IsShown() or not button.own or not button.own:IsShown(), "own wash cleared on reused non-outing button")
  end
  print("PASS smoke Outing pool cleanup")
end

do
  local env = dofile("tests/wow_stub.lua")
  local originalName = env.UnitName
  env.UnitName = function(unit) if unit == "player" then return "Alt", "Home" end; return originalName(unit) end
  env.homeGroup, env.homeRaid = true, true
  env.roster = { { name = "Alt", guild = true } }
  env.TomeOfVengeanceDB = { outing = { id = "Hero-Home:900", startedAt = 900, starter = "Hero-Home",
    meName = "Hero-Home", lastOther = 990, me = { kills = 7, deaths = 2 }, members = {} } }
  local ns = loadAddon(env)
  check(#env.sent == 0 and not ns.Outing.isActive(ns.App.outingState()), "alt never broadcasts main's tally")
  check(ns.App.db.outingByCharacter["Hero-Home"].me.kills == 7, "main outing archived intact")
  env.homeGroup, env.homeRaid = false, false
  env.fire("GROUP_ROSTER_UPDATE")
  check(ns.Outing.isActive(ns.App.db.outingByCharacter["Hero-Home"]), "ungrouped alt cannot end main participation")
  print("PASS smoke Outing character isolation")
end

do
  local env = dofile("tests/wow_stub.lua")
  local saved = sealFixture({ id = "Hero-Home:900", startedAt = 900,
    meName = "Hero-Home", me = { kills = 7, deaths = 2 }, members = {}, lastOther = 990 })
  saved.me.kills = 999
  env.TomeOfVengeanceDB = { outing = saved }
  local ns = loadAddon(env)
  check(ns.App.outingState().me.kills == 0 and ns.App.outingState().me.deaths == 0, "load resets tampered seal")
  local count = 0
  for _, text in ipairs(env.messages) do
    if text == "Tome of Vengeance: outing tally failed its integrity check and was reset." then count = count + 1 end
  end
  env.fire("ADDON_LOADED", "TomeOfVengeance")
  check(count == 1 and #env.messages == 1, "integrity warning prints exactly once")
  check(env.Outing == nil and env.TomeOfVengeanceOuting == nil and env.App == nil, "outing internals remain private")
  print("PASS smoke Outing integrity")
end

do
  local env = dofile("tests/wow_stub.lua")
  env.homeGroup, env.homeRaid, env.leader = true, true, true
  env.bit = { band = bit.band, bor = bit.bor, bxor = bit.bxor }
  env.roster = { { name = "Hero", guild = true, leader = true } }
  local ns = loadAddon(env)
  local mini, Book = ns.UI.Minimap.button, ns.UI.Book
  mini:GetScript("OnClick")(mini, "RightButton")
  local book = env.TomeOfVengeanceBook
  check(book and book.section == "outing" and book:IsShown(), "inactive right click opens Outing")
  book.rightPage.action:Click()
  local board, settings = ns.UI.OutingBoard.frame, ns.App.db.settings
  mini:GetScript("OnEnter")(mini)
  check(env.GameTooltip._lines[2] == "Guild outing: 0 / 0 · you 0 / 0", "active tooltip tallies")
  check(env.GameTooltip._lines[3] == "Left-click: Tome · Right-click: Outing", "tooltip click hint")
  mini:GetScript("OnClick")(mini, "RightButton")
  check(not board:IsShown(), "active right click hides board")
  mini:GetScript("OnClick")(mini, "RightButton")
  check(board:IsShown(), "active right click restores board")
  Book.open("settings")
  settingsGroup(book, "board")
  local controls = book.rightPage.controls
  controls.outingBoardOpacity:SetValue(20)
  check(settings.outingBoardOpacity == 20 and board.fill._color[4] == 0.2, "opacity applies to background live")
  check(board.edges and #board.edges == 4 and board.border:GetHeight() == 2, "border leaves transparent centre unobstructed")
  board.visibleRows[1].count:SetText("123 / 45")
  check(board.visibleRows[1].count:GetWidth() >= board.visibleRows[1].count:GetStringWidth(), "floating counts have room to grow")
  check(board:GetAlpha() == 1 and board.visibleRows[1].label:GetAlpha() == 1, "text stays opaque")
  controls.outingBoardScale:SetValue(150)
  check(settings.outingBoardScale == 150 and board:GetScale() == 1.5, "scale applies live")
  controls.outingBoardScale:SetValue(1)
  check(settings.outingBoardScale == 70 and board:GetScale() == 0.7, "scale clamps low boundary")
  controls.outingBoardOpacity:SetValue(200)
  check(settings.outingBoardOpacity == 100 and board.fill._color[4] == 1, "opacity clamps high boundary")
  controls.outingBoardLocked:Click()
  board:GetScript("OnDragStart")(board)
  check(not board._moving and settings.outingBoardLocked, "locked board cannot drag")
  controls.outingBoardLocked:Click()
  board:GetScript("OnDragStart")(board)
  check(board._moving, "unlocked board can drag")
  board:GetScript("OnDragStop")(board)
  ns.App.stopOuting()
  check(not board:IsShown(), "default hides board after outing ends")
  check(board.final.mvp:GetText() == "MVP —", "final zero-kill board has no MVP")
  controls.outingBoardOnlyActive:Click()
  check(board:IsShown() and board.final:IsShown(), "allow final board applies live")
  controls.outingBoardOnlyActive:Click()
  check(not board:IsShown(), "only-active toggle hides final board live")
  print("PASS smoke Outing preferences and minimap")
end

do
  local env = dofile("tests/wow_stub.lua")
  local ns = loadAddon(env)
  local db, Book = ns.App.db, ns.UI.Book
  local contexts = { world = { k = 0, d = 3 }, battleground = { k = 0, d = 0 }, arena = { k = 0, d = 0 } }
  db.players = {
    localPlayer = { name = "Randy-Home", realm = "Home", guild = "Guild", kills = 0, deaths = 3, ctx = contexts },
    unknown = { name = "Mystery", guild = "Guild", kills = 0, deaths = 3, ctx = contexts },
    foreign = { name = "Visitor", realm = "Away", guild = "Guild", kills = 0, deaths = 3, ctx = contexts },
  }
  Book.open("guilds", ns.Guilds.key("Guild", "Home"))
  local book = env.TomeOfVengeanceBook
  check(#book.leftPage.rows == 3, "display keeps guild plus realm grouping")
  for _, row in ipairs(book.leftPage.rows) do
    if row.key == "Guild\tHome" or row.key == "Guild\tUnknown realm" then
      check(row.sub:GetText() == "1 met", "local and missing guild realm hidden")
    end
  end
  local header = book.rightPage.pool.Button[1]
  check(header.sub:GetText() == "1 members met", "local guild detail hides realm")
  Book.open("nemeses", "localPlayer")
  check(book.rightPage.header.label:GetText() == "Randy", "nemesis name hides embedded local realm")
  check(not book.rightPage.header.sub:GetText():find("Home", 1, true), "nemesis subline hides local realm")
  Book.open("nemeses", "unknown")
  check(not book.rightPage.header.sub:GetText():find("Unknown realm", 1, true), "missing nemesis realm hidden")
  Book.open("nemeses", "foreign")
  check(book.rightPage.header.sub:GetText():find("Away", 1, true), "foreign nemesis realm retained")
  db.ledger = { { guid = "localPlayer", kind = "death", t = 1000 } }
  Book.open("ledger")
  check(book.leftPage.rows[1].label:GetText() == "Slain by Randy", "ledger hides local realm")
  check(db.players.localPlayer.name == "Randy-Home" and db.players.localPlayer.realm == "Home", "display never rewrites identity")
  local host = env.CreateFrame("Frame")
  host:SetSize(218, 460)
  local row = ns.UI.Widgets.iconRow(host, 0, { name = "Earthen Dwarf", icon = { texture = "icon" }, value = "1" })
  check(row.label:GetWidth() >= row.label:GetStringWidth(), "collection names fit beside small counts at 1x")
  ns.UI.Book.text(host, "Wrapped label", 0):SetHeight(18)
  host.poolUsed.FontString = 0
  local reused = ns.UI.Book.text(host, "Long setting which needs two lines", 0)
  check(reused:GetHeight() == 0 and reused._wordWrap, "pooled text resets fixed height and wrapping")
  Book.open("titles")
  db.titles["race:Gnome:1000"] = 1000
  Book.open("titles")
  check(book.leftPage.rows[1].label._wordWrap and env.rect(book.leftPage.rows[1].label).h >= book.leftPage.rows[1].label:GetStringHeight(),
    "earned title names have room to wrap")
  print("PASS smoke Realm display and compact text")
end

local controlCases = {}
for _, family in ipairs({ { "Retail", 1, 11 }, { "Forever", 1, 0 }, { "Era", 2, 0 },
  { "BC Anniversary", 5, 1 }, { "Mists", 14, 4 } }) do
  for _, path in ipairs({ "modern", "legacy" }) do
    controlCases[#controlCases + 1] = { name = family[1] .. " " .. path, path = path, family = family }
  end
end
for _, path in ipairs({ "horizontal", "bare", "partial", "no-introspection", "missing-template", "missing-methods", "broken-init" }) do
  controlCases[#controlCases + 1] = { name = path, path = path }
end
for _, case in ipairs(controlCases) do
  local profile = case.path
  local env = dofile("tests/wow_stub.lua")
  if case.family then
    env.WOW_PROJECT_ID = case.family[2]
    env.GetClientDisplayExpansionLevel = function() return case.family[3] end
    if case.family[1] == "Forever" then env.bit = { band = bit.band, bor = bit.bor, bxor = bit.bxor } end
  end
  if profile == "modern" or profile == "partial" or profile == "missing-template"
    or profile == "missing-methods" or profile == "broken-init" then env.modernControls() end
  if profile == "missing-template" then
    env.templates.MinimalScrollBar, env.templates.WowStyle1DropdownTemplate = nil, nil
    env.templates.MinimalSliderWithSteppersTemplate = nil
  elseif profile == "missing-methods" or profile == "broken-init" then
    local create = env.CreateFrame
    env.CreateFrame = function(kind, name, parent, template)
      local frame = create(kind, name, parent, template)
      for _, method in ipairs({ "SetupMenu", "Init" }) do
        if rawget(frame, method) then
          frame[method] = profile == "broken-init" and function() error("Unavailable dependency") end or nil
        end
      end
      return frame
    end
    env.ScrollUtil.InitScrollFrameWithScrollBar = profile == "broken-init" and function() error("Unavailable dependency") end or nil
  end
  if profile == "partial" then
    env.ScrollUtil, env.MenuUtil = {}, nil
  elseif profile == "horizontal" then
    env.templates.OptionsSliderTemplate = nil
  elseif profile == "bare" then
    env.templates = {}
    env.ScrollUtil, env.MenuUtil = nil, nil
    env.UIDropDownMenu_Initialize, env.UIDropDownMenu_AddButton = nil, nil
    env.UIDropDownMenu_SetSelectedValue, env.UIDropDownMenu_SetText = nil, nil
  elseif profile == "no-introspection" then
    env.C_XMLUtil = nil
  end
  local ns = loadAddon(env)
  ns.UI.Book.open("settings")
  local book, db = env.TomeOfVengeanceBook, ns.App.db
  local bare, modern = profile == "bare", profile == "modern"
  for _, pane in ipairs({ book.leftPaper, book.rightPaper }) do
    local scroll = pane.scroll
    check((scroll.bar ~= nil) == not bare, profile .. " scrollbar exists")
    if scroll.bar then
      check(scroll.bar._template == (modern and "MinimalScrollBar" or nil) or
        scroll._template == "UIPanelScrollFrameTemplate", profile .. " scrollbar template")
      pane.content:SetHeight(1000)
      env.runScript(scroll, "OnScrollRangeChanged", 0, scroll:GetVerticalScrollRange())
      check(scroll.bar:IsShown(), profile .. " long content shows scrollbar")
      if modern then scroll.bar:ScrollTo(0.5) else scroll.bar:SetValue(100) end
      check(scroll:GetVerticalScroll() > 0, profile .. " scrollbar moves content")
      pane.content:SetHeight(100)
      env.runScript(scroll, "OnScrollRangeChanged", 0, 0)
      check(not scroll.bar:IsShown() and scroll:GetVerticalScroll() == 0, profile .. " fitting content hides scrollbar")
    end
    pane.content:SetHeight(1000)
    scroll:GetScript("OnMouseWheel")(scroll, -2)
    check(scroll:GetVerticalScroll() == 60, profile .. " wheel scroll works")
  end
  for _, key in ipairs({ "alerts", "sound", "minimap", "outingBoardEnabled", "outingSummary", "plateMarkers", "killScreenshot" }) do
    local control = settingsControl(book, key)
    check(control ~= nil, profile .. " missing checkbox " .. key)
    check(control._template == (not bare and "UICheckButtonTemplate" or nil), profile .. " checkbox template")
    local old = db.settings[key]
    control:Click()
    check(db.settings[key] ~= old, profile .. " checkbox saves " .. key)
  end
  for _, key in ipairs({ "outingBoardLocked", "outingBoardOnlyActive" }) do
    local control = settingsControl(book, key)
    check(control._template == (not bare and "UICheckButtonTemplate" or nil), profile .. " board checkbox template")
    local old = db.settings[key]
    control:Click()
    check(db.settings[key] ~= old, profile .. " board checkbox saves")
  end
  for _, test in ipairs({ { "threshold", "nemesisThreshold", 6, 2, 10 },
    { "outingBoardOpacity", "outingBoardOpacity", 35, 20, 100 },
    { "outingBoardScale", "outingBoardScale", 120, 70, 150 } }) do
    local slider = settingsControl(book, test[1])
    slider:SetValue(test[3])
    check(db.settings[test[2]] == test[3], profile .. " slider saves " .. test[2])
    check(slider._min == test[4] and slider._max == test[5] and slider._step == 1, profile .. " slider range and step")
    local wrapper = slider:GetParent()
    if modern or profile == "partial" then
      check(wrapper._template == "MinimalSliderWithSteppersTemplate" and wrapper._callbackCount == 1, profile .. " modern slider callback")
      wrapper.Forward:Click()
      check(db.settings[test[2]] == test[3] + 1, profile .. " forward step saves")
      wrapper.Back:Click()
      check(db.settings[test[2]] == test[3], profile .. " back step saves")
    else
      local expected = profile == "horizontal" and "HorizontalSliderTemplate" or "OptionsSliderTemplate"
      if bare then expected = nil end
      check(slider._template == expected, profile .. " slider fallback")
    end
  end
  for _, kind in ipairs({ "unlock", "title", "nemesis" }) do
    local pair = settingsSound(book, kind)
    local list = ns.Data.Sounds.LIST[kind]
    check(pair.select:GetWidth() <= book.rightPage:GetWidth() - 114, profile .. " picker leaves room for Play")
    if bare then pair.select:Click()
    else
      local items = env.openMenu(pair.select)
      check(#items == #list, profile .. " complete sound menu")
      for i, item in ipairs(items) do
        check(item.text == list[i].label, profile .. " sound menu label")
        item.func()
        check(db.settings.sounds[kind] == list[i].key, profile .. " sound menu saves every choice")
      end
    end
    pair.play:Click()
    check(#env.sounds > 0, profile .. " sound preview wired")
    check(pair.play._template == (not bare and "UIPanelButtonTemplate" or nil), profile .. " Play template")
  end
  settingsErase(book):Click()
  check(env.popup == "TOMEOFVENGEANCE_RESET", profile .. " erase confirmation retained")
  local picker = settingsSound(book, "unlock").select
  local count = #env.frames
  for _ = 1, 5 do ns.UI.Book.open("settings", "sounds") end
  check(#env.frames == count and settingsSound(book, "unlock").select == picker, profile .. " controls reused")
  if modern or profile == "partial" then
    check(settingsControl(book, "threshold"):GetParent()._callbackCount == 1, profile .. " no duplicate slider callbacks")
    settingsControl(book, "threshold"):SetValue(7)
    check(db.settings.nemesisThreshold == 7, profile .. " rebuilt slider saves")
  end
  if not bare then check(#env.openMenu(picker) == #ns.Data.Sounds.LIST.unlock, profile .. " no duplicate menu entries") end
  print("PASS smoke Blizzard controls " .. case.name)
end

-- Remove one capability at a time: table presence must not imply method presence.
local missingCapabilities = {
  { "ScrollUtil.InitScrollFrameWithScrollBar", function(env) env.ScrollUtil.InitScrollFrameWithScrollBar = nil end },
  { "MenuUtil.CreateRadio", function(env) env.MenuUtil.CreateRadio = nil end },
  { "C_XMLUtil.GetTemplateInfo", function(env) env.C_XMLUtil.GetTemplateInfo = nil end },
  { "UIDropDownMenu_Initialize", function(env) env.UIDropDownMenu_Initialize = nil; env.MenuUtil = nil end },
  { "UIDropDownMenu_AddButton", function(env) env.UIDropDownMenu_AddButton = nil; env.MenuUtil = nil end },
  { "UIDropDownMenu_SetSelectedValue", function(env) env.UIDropDownMenu_SetSelectedValue = nil; env.MenuUtil = nil end },
  { "UIDropDownMenu_SetText", function(env) env.UIDropDownMenu_SetText = nil; env.MenuUtil = nil end },
  { "UIDropDownMenu_SetWidth", function(env) env.UIDropDownMenu_SetWidth = nil; env.MenuUtil = nil end },
}
for _, missing in ipairs(missingCapabilities) do
  local env = dofile("tests/wow_stub.lua")
  env.modernControls()
  missing[2](env)
  local ns = loadAddon(env)
  ns.UI.Book.open("settings")
  local book, db = env.TomeOfVengeanceBook, ns.App.db
  for _, kind in ipairs({ "unlock", "title", "nemesis" }) do
    local picker = settingsSound(book, kind).select
    if picker.label then
      local old = db.settings.sounds[kind]
      picker:Click()
      check(db.settings.sounds[kind] ~= old, missing[1] .. " cycle fallback saves")
    else
      local list = ns.Data.Sounds.LIST[kind]
      local items = env.openMenu(picker)
      check(#items == #list, missing[1] .. " dropdown still lists sounds")
      items[#items].func()
      check(db.settings.sounds[kind] == list[#list].key, missing[1] .. " dropdown saves")
    end
  end
  settingsControl(book, "threshold"):SetValue(8)
  check(db.settings.nemesisThreshold == 8, missing[1] .. " threshold still saves")
  print("PASS smoke missing " .. missing[1])
end

-- Real event handlers swallow errors by design; surface them in marker tests.
local function strictCalls(env)
  env.pcall = function(fn, ...)
    local result = { pcall(fn, ...) }
    check(result[1], tostring(result[2]))
    return unpack(result)
  end
end

local function markerFor(env, plate)
  for _, frame in ipairs(env.frames) do
    for _, point in ipairs(frame._points) do
      if point[2] == plate then return frame, frame._children[1] end
    end
  end
end

for _, restricted in ipairs({ false, true }) do
  local env = dofile("tests/wow_stub.lua")
  local honorKills = 0
  if restricted then
    env.C_Secrets = { HasSecretRestrictions = function() return true end }
    env.GetPVPSessionStats = function() return honorKills end
  end
  local ns = loadAddon(env)
  strictCalls(env)
  check(ns.UI.Plates, "Plates module missing")
  local plate = env.addPlate("nameplate1")
  local who, ctx = ns.Compat.who("E1", "Fizz"), ns.Compat.context()
  local rec = ns.Store.player(ns.App.db, who, ctx)
  rec.deaths = 1
  env.fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
  local marker, icon = markerFor(env, plate)
  check(marker and marker:IsShown() and icon:IsShown(), "killer marker shown on add")
  check(ns.UI.Plates.show("nameplate1") == "shown killer", "plate show reports what it drew")
  check(marker:GetParent() == env.UIParent and icon:GetParent() == marker, "marker owns texture outside plate")
  check(#plate._children == 0, "protected plate gets no children")
  check(icon:GetTexture() == "Interface\\Icons\\Ability_DualWield" and marker:GetWidth() == 16, "killer swords and size")
  local count = #env.frames
  ns.UI.Plates.refresh()
  check(#env.frames == count, "refresh reuses marker")
  if restricted then
    env.fire("UNIT_DIED", "E1")
    check(rec.kills == 0 and marker:IsShown(), "unconfirmed kill leaves debt marker visible")
    honorKills = 1
    env.fire("PLAYER_PVP_KILLS_CHANGED")
  else
    env.cleu = { 0, "PARTY_KILL", false, "ME", "Hero", 0x511, nil, "E1", "Fizz", 0x10548 }
    env.fire("COMBAT_LOG_EVENT_UNFILTERED")
  end
  check(rec.kills == 1 and not marker:IsShown(), "recorded kill clears even score live")
  if restricted then
    env.setAPI("C_DeathRecap.GetRecapEvents", function()
      return { { sourceGUID = "E1", sourceName = "Fizz", sourceFlags = 0x10548, timestamp = 5 } }
    end)
    env.die()
  else
    env.cleu = { 0, "SWING_DAMAGE", false, "E1", "Fizz", 0x10548, nil, "ME", "Hero", 0x511 }
    env.fire("COMBAT_LOG_EVENT_UNFILTERED")
    env.die()
  end
  check(rec.deaths == 2 and marker:IsShown(), "recorded death restores debt marker live")
  rec.deaths = 3
  ns.UI.Plates.refresh()
  check(icon:GetTexture() == "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8" and marker:GetWidth() == 20,
    "nemesis skull and size")
  ns.UI.Book.open("settings")
  local controls = env.TomeOfVengeanceBook.rightPage.controls
  controls.threshold:SetValue(4)
  check(icon:GetTexture() == "Interface\\Icons\\Ability_DualWield", "threshold changes marker live")
  controls.plateMarkers:Click()
  check(not marker:IsShown(), "setting off hides all markers")
  env.fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
  check(not marker:IsShown(), "setting off suppresses added plates")
  controls.plateMarkers:Click()
  check(marker:IsShown(), "setting on refreshes visible markers")
  env.secret = "E1"
  setmetatable(ns.App.db.players, { __index = function() error("secret GUID used for lookup") end })
  local saved = ns.App.db.players.E1
  ns.App.db.players.E1 = nil
  ns.UI.Plates.show("nameplate1")
  check(not marker:IsShown(), "secret GUID skips lookup and clears stale marker")
  ns.App.db.players.E1, env.secret = saved, nil
  setmetatable(ns.App.db.players, nil)
  ns.UI.Plates.show("nameplate1")
  env.setAPI("UnitCanAttack", function() return false end)
  ns.UI.Plates.show("nameplate1")
  check(not marker:IsShown(), "friendly units skipped")
  env.resetAPI("UnitCanAttack")
  env.setAPI("UnitIsPlayer", function() return false end)
  ns.UI.Plates.show("nameplate1")
  check(not marker:IsShown(), "NPC plates skipped")
  env.resetAPI("UnitIsPlayer")
  ns.UI.Plates.show("nameplate1")
  env.nameplates.nameplate1 = nil
  env.fire("NAME_PLATE_UNIT_REMOVED", "nameplate1")
  check(not marker:IsShown(), "removed unit hides without plate lookup")
  env.nameplates.nameplate2 = plate
  plate.namePlateUnitToken = "nameplate2"
  env.fire("NAME_PLATE_UNIT_ADDED", "nameplate2")
  check(marker:IsShown() and markerFor(env, plate) == marker, "recycled plate reuses marker")
  ns.App.db.players.E1 = nil
  ns.UI.Plates.refresh()
  check(not marker:IsShown(), "recycled plate without record clears marker")
  print("PASS smoke revenge markers " .. (restricted and "Midnight" or "CLEU"))
end

local plateMissing = {
  "C_NamePlate", "GetNamePlateForUnit", "GetNamePlates", "UnitGUID", "UnitIsPlayer", "UnitCanAttack",
  "CreateTexture", "SetTexture", "SetSize", "SetPoint", "Show", "Hide",
}
for _, missing in ipairs(plateMissing) do
  local env = dofile("tests/wow_stub.lua")
  local ns = loadAddon(env)
  strictCalls(env)
  check(ns.UI.Plates, "Plates module missing")
  local plate = env.addPlate("nameplate1")
  local rec = ns.Store.player(ns.App.db, ns.Compat.who("E1", "Fizz"), ns.Compat.context())
  rec.deaths = 3
  if missing == "C_NamePlate" then env.C_NamePlate = nil
  elseif missing == "GetNamePlateForUnit" or missing == "GetNamePlates" then env.C_NamePlate[missing] = nil
  elseif missing:match("^Unit") then env[missing] = nil
  elseif missing == "CreateTexture" then env.missingFrameMethods[missing] = true
  else env.missingTextureMethods[missing] = true end
  ns.UI.Plates.show("nameplate1")
  local count = #env.frames
  for _ = 1, 3 do
    ns.UI.Plates.show("nameplate1")
    ns.UI.Plates.refresh()
  end
  check(#env.frames == count, missing .. " does not leak frames on refresh")
  ns.App.db.settings.plateMarkers = false
  ns.UI.Plates.refresh()
  ns.UI.Plates.hide("nameplate1")
  check(#plate._children == 0, missing .. " leaves plate untouched")
  print("PASS smoke missing nameplate API " .. missing)
end

do
  local env = dofile("tests/wow_stub.lua")
  local ns = loadAddon(env)
  strictCalls(env)
  local db = ns.App.db
  local one, two = env.addPlate("nameplate1"), env.addPlate("nameplate2")
  env.UnitGUID = function(unit) return unit == "nameplate1" and "E1" or "E2" end
  for _, guid in ipairs({ "E1", "E2" }) do
    ns.Store.player(db, ns.Compat.who(guid, "Fizz"), ns.Compat.context()).deaths = 3
  end
  ns.UI.Plates.refresh()
  local first, second = markerFor(env, one), markerFor(env, two)
  check(first:IsShown() and second:IsShown(), "refresh discovers visible plates without add events")
  env.C_NamePlate.GetNamePlates = nil
  db.settings.plateMarkers = false
  ns.UI.Plates.refresh()
  check(not first:IsShown() and not second:IsShown(), "off hides every tracked plate without enumeration")
  db.settings.plateMarkers = true
  ns.UI.Plates.refresh()
  check(first:IsShown() and second:IsShown(), "on refreshes tracked plates without enumeration")
  env.StaticPopupDialogs.TOMEOFVENGEANCE_RESET.OnAccept()
  check(not first:IsShown() and not second:IsShown(), "erase clears every outstanding marker")
  print("PASS smoke marker refresh fallback and reset")
end

-- Grudge controller smoke: real death/kill paths and real signed wire packets.
do
  local env = dofile("tests/wow_stub.lua")
  env.math = setmetatable({ random = function() return 10 end }, { __index = math })
  local ns = loadAddon(env)
  strictCalls(env)
  local function group()
    env.homeGroup, env.homeRaid, env.leader = true, true, true
    env.roster = { { name = "Hero", guild = true, leader = true }, { name = "Bob", guild = true },
      { name = "Pug", guild = false } }
  end
  local function death()
    env.cleu = { 0, "SWING_DAMAGE", false, "E1", "Fizz", 0x10548, nil, "ME", "Hero", 0x511 }
    env.fire("COMBAT_LOG_EVENT_UNFILTERED"); env.die()
  end
  local function kill()
    env.cleu = { 0, "PARTY_KILL", false, "ME", "Hero", 0x511, nil, "E1", "Fizz", 0x10548 }
    env.fire("COMBAT_LOG_EVENT_UNFILTERED")
  end
  local function wire(kind, guid, seq)
    return ns.Grudges.encode({ kind = kind, guid = guid, createdAt = 900, at = 900, count = 1,
      victim = "Bob-Home", enemyName = "Foe", classFile = "MAGE", avengedAt = 1000,
      avenger = "Bob-Home", seq = seq }, "Bob-Home")
  end
  local function receive(text, channel, sender)
    env.fire("CHAT_MSG_ADDON", "TOVOUT", text, channel or "RAID", sender or "Bob")
  end
  local function grudgeSends()
    local list = {}
    for _, sent in ipairs(env.sent) do
      local msg = ns.Grudges.decode(sent.text, "Hero-Home")
      if msg then list[#list + 1] = msg; check(sent.channel == "RAID", "grudges use home raid only") end
    end
    return list
  end
  death(); check(next(ns.App.grudgeState().open) == nil, "no grudge from death outside outing")
  group(); ns.App.startOuting()
  local before = ns.UI.Toast.queueLength()
  death()
  check(ns.App.grudgeState().open.E1.victim == "Hero-Home", "own outing death creates grudge")
  check(ns.App.grudgeState().open.E1.enemyName == "Fizz-Away", "created grudge preserves known foreign realm")
  check(ns.UI.Toast.queueLength() == before, "own death suppresses extra grudge toast")
  env.elapse(1)
  check(grudgeSends()[1].kind == "G", "death broadcasts signed grudge")
  local forged = wire("G", "E2", 1)
  receive(forged, "GUILD"); receive(forged, "RAID", "Pug"); receive(forged .. "x")
  check(ns.App.grudgeState().open.E2 == nil, "wrong channel sender and signature ignored")
  receive(forged)
  check(ns.App.grudgeState().open.E2, "guild grudge accepted from normalized sender")
  local announced = ns.UI.Toast.queueLength()
  receive(forged)
  check(ns.UI.Toast.queueLength() == announced, "replay has no toast")
  ns.App.stopOuting()
  local sent = #grudgeSends()
  kill()
  check(ns.App.grudgeState().open.E1 == nil and #ns.App.grudgeState().history == 1, "kill avenges outside outing")
  check(#grudgeSends() == sent, "outside avenge held")
  env.elapse(1); ns.App.startOuting()
  env.elapse(9); check(#grudgeSends() == sent, "sync waits jitter")
  -- Hearing identical open record suppresses its pending gossip.
  receive(wire("G", "E2", 2))
  env.sendFailure = "false"; env.elapse(1)
  check(#grudgeSends() == sent, "failed send does not consume pending revenge")
  env.sendFailure = nil; env.elapse(1)
  check(#grudgeSends() == sent + 1 and grudgeSends()[sent + 1].kind == "A", "next outing retries held avenge first")
  env.elapse(3); check(#grudgeSends() == sent + 1, "heard gossip skipped")
  local saved = ns.App.db.grudges
  saved.open.E2.count = 999
  check(ns.App.grudgeState().open.E2.count == 1, "global edits cannot change live grudge")
  receive(wire("A", "E2", 3))
  check(ns.App.grudgeState().open.E2 == nil, "received avenge clears")
  check(env.Grudges == nil and env.OutingIntegrity == nil, "grudge signer remains private")
  print("PASS smoke Grudge controller sync and revenge")
end

do
  local env = dofile("tests/wow_stub.lua")
  local ns = loadAddon(env)
  strictCalls(env)
  local plate = env.addPlate("nameplate1")
  env.homeGroup, env.homeRaid, env.leader = true, true, true
  env.roster = { { name = "Hero", guild = true, leader = true }, { name = "Bob", guild = true } }
  ns.App.startOuting()
  local function receive(kind, seq)
    local text = ns.Grudges.encode({ kind = kind, guid = "E1", createdAt = 1000, at = 1000,
      count = 1, victim = "Bob-Home", enemyName = "Fizz", classFile = "MAGE",
      avengedAt = 1001, avenger = "Bob-Home", seq = seq }, "Bob-Home")
    env.fire("CHAT_MSG_ADDON", "TOVOUT", text, "RAID", "Bob")
  end
  receive("G", 1)
  local marker, icon = markerFor(env, plate)
  check(marker and marker:IsShown(), "guild grudge marks enemy without personal debt")
  check(icon:GetTexture() == "Interface\\Icons\\INV_BannerPVP_01", "red guild banner icon")
  local rec = ns.Store.player(ns.App.db, ns.Compat.who("E1", "Fizz"), ns.Compat.context())
  rec.deaths = 1; ns.UI.Plates.refresh()
  check(icon:GetTexture() == "Interface\\Icons\\Ability_DualWield", "personal killer beats grudge")
  rec.deaths = 3; ns.UI.Plates.refresh()
  check(icon:GetTexture() == "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8", "nemesis beats grudge")
  rec.kills = 3; ns.UI.Plates.refresh()
  check(icon:GetTexture() == "Interface\\Icons\\INV_BannerPVP_01", "settled personal score reveals guild grudge")
  receive("A", 2); check(not marker:IsShown(), "avenge refresh removes grudge marker")
  env.StaticPopupDialogs.TOMEOFVENGEANCE_RESET.OnAccept()
  check(next(ns.App.grudgeState().open) == nil, "reset clears private grudges")
  print("PASS smoke Grudge nameplate precedence")
end

do
  local env = dofile("tests/wow_stub.lua")
  local ns = loadAddon(env)
  strictCalls(env)
  env.homeGroup, env.homeRaid, env.leader = true, true, true
  env.roster = { { name = "Hero", guild = true, leader = true }, { name = "Bob", guild = true } }
  ns.App.startOuting()
  env.advance(10)
  local anns, show = {}, ns.UI.Toast.show
  ns.UI.Toast.show = function(ann) anns[#anns + 1] = ann; return show(ann) end
  local function receive(kind, seq, count)
    local text = ns.Grudges.encode({ kind = kind, guid = "E1", createdAt = 1000, at = 1000,
      count = count or 1, victim = "Bob-Home", enemyName = "Fizz-Away", classFile = "MAGE",
      avengedAt = 1001, avenger = "Bob-Home", seq = seq }, "Bob-Home")
    env.fire("CHAT_MSG_ADDON", "TOVOUT", text, "RAID", "Bob")
  end
  receive("G", 1)
  check(anns[1] and anns[1].title == "Guild grudge: Fizz-Away slew Bob", "creation toast follows realm display")
  receive("G", 2, 2); check(#anns == 1, "repeat update does not repeat creation toast")
  env.advance(10)
  env.elapse(5)
  local sounds = #env.sounds
  receive("A", 3)
  check(anns[2].title == "Avenged Bob!" and anns[2].reason == "By Bob", "received revenge credits avenger")
  check(#env.sounds == sounds + 1, "avenge plays sound")
  receive("A", 4); check(#anns == 2, "duplicate tombstone has no extra toast")
  local rec = ns.Grudges.create(ns.App.grudgeState(), { guid = "E1", name = "Fizz" }, "Bob-Home", 1002, true)
  check(rec, "fresh grudge created")
  env.cleu = { 0, "PARTY_KILL", false, "ME", "Hero", 0x511, nil, "E1", "Fizz", 0x10548 }
  env.fire("COMBAT_LOG_EVENT_UNFILTERED")
  check(anns[#anns].title == "Avenged Bob!" and anns[#anns].reason == "By Hero", "own kill toast credits self")
  print("PASS smoke Grudge toasts and sound")
end

do
  local env = dofile("tests/wow_stub.lua")
  local ns = loadAddon(env)
  strictCalls(env)
  local state = ns.App.grudgeState()
  ns.Grudges.create(state, { guid = "E1", name = "Fizz-Home", classFile = "MAGE" }, "Bob-Home", 900, true)
  ns.Grudges.create(state, { guid = "E1", name = "Fizz-Home", classFile = "MAGE" }, "Bob-Home", 940, true)
  ns.Grudges.create(state, { guid = "E2", name = "Other-Away" }, "Sue-Away", 950, true)
  ns.Grudges.avenge(state, "E2", "Amy-Home", 960)
  ns.UI.Book.open("outing")
  local book = env.TomeOfVengeanceBook
  check(book.leftPage.grudges, "Outing exposes Grudges view even without outing")
  book.leftPage.grudges:Click()
  local row = book.rightPage.grudgeRows[1]
  check(row.label:GetText() == "Fizz" and row.count:GetText() == "×2", "open enemy name and repeat count")
  check(row.sub:GetText() == "slew Bob · 1m ago", "victim and relative time")
  local r, g, b = row.label:GetTextColor()
  local color = ns.UI.Widgets.classColor("MAGE")
  check(near(r, color[1]) and near(g, color[2]) and near(b, color[3]), "enemy class color")
  local history = book.rightPage.avengedRows[1]
  check(history.label:GetText() == "Other-Away" and history.sub:GetText() == "avenged by Amy", "Avenged history follows realm rules")
  local count = #env.frames
  for _ = 1, 3 do ns.UI.OutingPage.refresh() end
  check(#env.frames == count, "Grudges refresh reuses controls")
  book.leftPage.grudges:Click()
  check(book.rightPage.action and book.rightPage.prompt, "switch returns to outing controls")
  print("PASS smoke Outing Grudges view")
end

for _, tampered in ipairs({ false, true }) do
  local env = dofile("tests/wow_stub.lua")
  local private = {}
  for _, file in ipairs({ "Util", "Outing", "Grudges" }) do
    assert(loadfile("TomeOfVengeance/Core/" .. file .. ".lua"))("TomeOfVengeance", private)
  end
  local state = private.Grudges.new()
  private.Grudges.create(state, { guid = "E1", name = "Foe" }, "Bob-Home", 900, true)
  local saved = private.Grudges.save(state)
  if tampered then saved.open.E1.count = 999 end
  env.TomeOfVengeanceDB = { grudges = saved, total = { kills = 7, deaths = 4 } }
  local ns = loadAddon(env)
  check((ns.App.grudgeState().open.E1 ~= nil) == not tampered, "reload validates grudge seal")
  check(ns.App.db.total.kills == 7 and ns.App.db.total.deaths == 4, "grudge reset preserves personal totals")
  env.fire("ADDON_LOADED", "TomeOfVengeance")
  local warnings = 0
  for _, text in ipairs(env.messages) do
    if text == "Tome of Vengeance: guild grudges failed their integrity check and were reset." then warnings = warnings + 1 end
  end
  check(warnings == (tampered and 1 or 0), "bad seal warns once")
  if not tampered then
    env.homeGroup, env.homeRaid, env.leader = true, true, true
    env.roster = { { name = "Hero", guild = true, leader = true } }
    ns.App.startOuting()
    for _, missing in ipairs({ "C_ChatInfo", "UnitName", "GetServerTime", "C_NamePlate", "PlaySound" }) do env[missing] = nil end
    strictCalls(env)
    env.cleu = { 0, "PARTY_KILL", false, "ME", "Hero", 0x511, nil, "E1", "Foe", 0x10548 }
    env.fire("COMBAT_LOG_EVENT_UNFILTERED")
    env.elapse(12)
    check(ns.App.grudgeState().open.E1 == nil, "cached character identity permits avenge when UnitName missing")
    check(ns.App.db.total.kills == 8 and ns.App.outingState().me.kills == 1, "missing APIs preserve tracking and outing credit")
  end
  print("PASS smoke Grudge reload " .. (tampered and "tampered" or "intact missing APIs"))
end

-- Forever-style kill confirmation must still gate grudge revenge.
do
  local env = dofile("tests/wow_stub.lua")
  env.bit = { band = bit.band, bor = bit.bor, bxor = bit.bxor }
  env.C_Secrets = { HasSecretRestrictions = function() return true end }
  local honors = 0
  env.GetPVPSessionStats = function() return honors end
  local ns = loadAddon(env)
  strictCalls(env)
  ns.Grudges.create(ns.App.grudgeState(), { guid = "E1", name = "Fizz" }, "Bob-Home", 900, true)
  env.fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
  env.fire("UNIT_DIED", "E1")
  check(ns.App.grudgeState().open.E1, "unconfirmed death cannot avenge grudge")
  honors = 1; env.fire("PLAYER_PVP_KILLS_CHANGED")
  check(ns.App.grudgeState().open.E1 == nil and ns.App.db.total.kills == 1, "honour confirmed kill avenges once")
  env.fire("PLAYER_PVP_KILLS_CHANGED")
  check(#ns.App.grudgeState().history == 1, "duplicate honour event cannot double avenge")
  print("PASS smoke Forever grudge honour confirmation")
end

do
  local env = dofile("tests/wow_stub.lua")
  env.math = setmetatable({ random = function() return 0 end }, { __index = math })
  local private = {}
  for _, file in ipairs({ "Util", "Outing", "Grudges" }) do
    assert(loadfile("TomeOfVengeance/Core/" .. file .. ".lua"))("TomeOfVengeance", private)
  end
  local state = private.Grudges.new()
  for i = 1, 3 do private.Grudges.create(state, { guid = "E" .. i }, "Bob-Home", 900 + i, true) end
  private.Grudges.avenge(state, "E1", "Hero-Home", 910)
  env.TomeOfVengeanceDB = { grudges = private.Grudges.save(state) }
  local ns = loadAddon(env)
  strictCalls(env)
  env.homeGroup, env.homeRaid, env.leader = true, true, true
  env.roster = { { name = "Hero", guild = true, leader = true } }
  ns.App.startOuting()
  local count = 0
  for second = 1, 3 do
    env.elapse(1)
    local actual = 0
    for _, sent in ipairs(env.sent) do
      local msg = ns.Grudges.decode(sent.text, "Hero-Home")
      if msg then
        actual = actual + 1
        if actual == 1 then check(msg.kind == "A", "outside revenge survives reload and sends first") end
      end
    end
    check(actual == count + 1, "sync sends exactly one grudge per second")
    count = actual
  end
  check(#env.tickers == 1, "grudges reuse existing outing ticker")
  print("PASS smoke Grudge reload pending revenge and sync rate")
end

do
  local env = dofile("tests/wow_stub.lua")
  env.math = setmetatable({ random = function() return 10 end }, { __index = math })
  local ns = loadAddon(env)
  strictCalls(env)
  ns.Grudges.create(ns.App.grudgeState(), { guid = "OLD", name = "Old foe" }, "Bob-Home", 900, true)
  env.homeGroup, env.homeRaid, env.leader = true, true, true
  env.roster = { { name = "Hero", guild = true, leader = true } }
  ns.App.startOuting()
  env.cleu = { 0, "SWING_DAMAGE", false, "E1", "Fizz", 0x10548, nil, "ME", "Hero", 0x511 }
  env.fire("COMBAT_LOG_EVENT_UNFILTERED"); env.die()
  env.elapse(9)
  local count = 0
  for _, sent in ipairs(env.sent) do
    local msg = ns.Grudges.decode(sent.text, "Hero-Home")
    if msg then count = count + 1; check(msg.guid == "E1", "live change preserves jitter on old gossip") end
  end
  check(count == 1, "live change sends while old gossip waits")
  env.elapse(1)
  local last = ns.Grudges.decode(env.sent[#env.sent].text, "Hero-Home")
  check(last and last.guid == "OLD", "saved gossip sends when original jitter expires")
  print("PASS smoke Grudge live changes preserve gossip jitter")
end

-- Each local and remote tier routes through the real toast playback path.
do
  local env = dofile("tests/wow_stub.lua")
  local ns = loadAddon(env)
  env.homeGroup, env.homeRaid, env.leader = true, true, true
  env.roster = { { name = "Hero", guild = true, leader = true }, { name = "Bob", guild = true } }
  ns.App.startOuting()
  env.advance(60)
  local tiers = { { 3, "Killing Spree" }, { 5, "Rampage" }, { 10, "Unstoppable" }, { 15, "Godlike" } }
  local last
  local show = ns.UI.Toast.show
  ns.UI.Toast.show = function(ann) last = ann; return show(ann) end
  env.SOUNDKIT.READY_CHECK = 123456
  local kills = 0
  for _, tier in ipairs(tiers) do
    for _, other in ipairs(tiers) do ns.App.db.settings.sounds["spree" .. other[1]] = "RAID_WARNING" end
    ns.App.db.settings.sounds["spree" .. tier[1]] = "READY_CHECK"
    for _ = kills + 1, tier[1] do
      env.cleu = { 0, "PARTY_KILL", false, "ME", "Hero", 0x511, nil, "E1", "Fizz", 0x10548 }
      env.fire("COMBAT_LOG_EVENT_UNFILTERED")
    end
    kills = tier[1]
    env.advance(60)
    check(last.tier == tier[2], "local announcement carries tier")
    check(env.sounds[#env.sounds][1] == 123456, "local tier uses its selection")
  end
  local function receive(k, d, streak, best, seq)
    local state = ns.App.outingState()
    local text = ns.Outing.encode({ kind = "T", id = state.id, startedAt = state.startedAt,
      kills = k, deaths = d, streak = streak, best = best, killer = "Foe-Away", seq = seq }, "Bob-Home")
    env.fire("CHAT_MSG_ADDON", "TOVOUT", text, "RAID", "Bob")
  end
  env.SOUNDKIT.PVP_THROUGH_QUEUE = 654321
  for i, tier in ipairs(tiers) do
    for _, other in ipairs(tiers) do ns.App.db.settings.sounds["spree" .. other[1]] = "RAID_WARNING" end
    ns.App.db.settings.sounds["spree" .. tier[1]] = "PVP_THROUGH_QUEUE"
    env.elapse(30)
    receive(tier[1] + 1, 0, tier[1] + 1, tier[1] + 1, i)
    env.advance(60)
    check(last.tier == tier[2], "remote announcement carries tier after skipped threshold")
    check(env.sounds[#env.sounds][1] == 654321, "remote tier uses its selection")
  end
  local before = #env.sounds
  env.elapse(5)
  receive(16, 1, 0, 16, 5)
  env.advance(60)
  check(last.silent and #env.sounds == before, "ended spree stays silent")
  print("PASS smoke all spree tiers local remote and silent ended")
end

-- Killing sprees: real recording, transport, controls and UI rendering.
do
  local env = dofile("tests/wow_stub.lua")
  env.bit = { band = bit.band, bor = bit.bor, bxor = bit.bxor }
  local ns = loadAddon(env)
  strictCalls(env)
  env.homeGroup, env.homeRaid, env.leader = true, true, true
  env.roster = { { name = "Hero", guild = true, leader = true }, { name = "Bob", guild = true } }
  ns.App.startOuting()
  env.advance(60)
  local anns, show = {}, ns.UI.Toast.show
  ns.UI.Toast.show = function(ann) anns[#anns + 1] = ann; return show(ann) end
  local function kill()
    env.cleu = { 0, "PARTY_KILL", false, "ME", "Hero", 0x511, nil, "E1", "Fizz", 0x10548 }
    env.fire("COMBAT_LOG_EVENT_UNFILTERED")
  end
  local function death()
    env.cleu = { 0, "SWING_DAMAGE", false, "E1", "Fizz", 0x10548, nil, "ME", "Hero", 0x511 }
    env.fire("COMBAT_LOG_EVENT_UNFILTERED"); env.die()
  end
  local function spreeAnns()
    local result = {}
    for _, ann in ipairs(anns) do if ann.kind == "spree" then result[#result + 1] = ann end end
    return result
  end
  env.SOUNDKIT.READY_CHECK = 123456
  ns.App.db.settings.sounds.spree3 = "READY_CHECK"
  for _ = 1, 3 do kill() end
  check(ns.App.db.bestSpree == 3, "best-ever persisted")
  check(spreeAnns()[1] and spreeAnns()[1].title == "Killing Spree! (3)", "local tier toast")
  env.advance(60)
  check(env.sounds[#env.sounds][1] == 123456, "local spree plays selected sound")
  env.elapse(2)
  local own
  for _, sent in ipairs(env.sent) do
    local msg = ns.Outing.decode(sent.text, "Hero-Home")
    if msg and msg.kind == "T" then own = sent.text; check(msg.streak == 3 and msg.best == 3, "own tally carries spree") end
  end
  check(own, "own tally sent")
  local count = #spreeAnns()
  env.fire("CHAT_MSG_ADDON", "TOVOUT", own, "RAID", "Hero")
  check(#spreeAnns() == count, "own broadcast has no duplicate toast")
  env.elapse(20)
  local function receive(k, d, streak, best, seq, killer)
    local state = ns.App.outingState()
    local text = ns.Outing.encode({ kind = "T", id = state.id, startedAt = state.startedAt,
      kills = k, deaths = d, streak = streak, best = best, killer = killer or "", seq = seq }, "Bob-Home")
    env.fire("CHAT_MSG_ADDON", "TOVOUT", text, "RAID", "Bob")
  end
  receive(3, 0, 3, 3, 1)
  check(spreeAnns()[count + 1].title == "Bob is on a Killing Spree! (3)", "remote tier toast")
  env.elapse(5); receive(3, 1, 0, 3, 2, "Foe-Away")
  check(spreeAnns()[count + 2].title == "Bob's Killing Spree was ended by Foe-Away", "ended toast names killer")
  ns.UI.Book.open("settings")
  local book = env.TomeOfVengeanceBook
  check(settingsControl(book, "spreeAnnounce"):GetChecked(), "remote sprees default on")
  settingsControl(book, "spreeAnnounce"):Click()
  env.elapse(10); receive(8, 1, 5, 5, 3)
  check(#spreeAnns() == count + 2, "setting suppresses remote toast")
  local picker = settingsSound(book, "spree3")
  check(picker, "spree sound dropdown exists")
  env.openMenu(picker.select)[2].func()
  check(ns.App.db.settings.sounds.spree3 == "PVP_THROUGH_QUEUE", "spree sound choice saved")
  picker.play:Click()
  check(env.sounds[#env.sounds][1], "spree sound preview")
  ns.UI.Book.open("outing")
  local row = book.rightPage.rows[1]
  check(row.streak:GetText() == "5", "Tome streak column updates with announcements off")
  row:GetScript("OnEnter")(row)
  check(env.GameTooltip._text == "Best spree: 5", "streak tooltip shows outing best")
  row:GetScript("OnLeave")(row)
  check(book.rightPage.tiles[5].label:GetText() == "BEST SPREE" and
    book.rightPage.tiles[5].value:GetText() == "Bob (5)", "Best spree tile")
  check(ns.UI.OutingBoard.frame.visibleRows[1].streak:GetText() == "5", "floating streak column")
  death()
  check(ns.App.outingState().me.streak == 0 and ns.App.outingState().me.best == 3, "death resets current not outing best")
  env.fire("PLAYER_DEAD")
  check(ns.App.db.total.deaths == 1 and ns.App.outingState().me.deaths == 1, "duplicate death guard intact")
  ns.UI.Book.open("titles")
  check(book.rightPage.bestSpree:GetText() == "Best spree ever: 3", "Titles best-ever display")
  for _, missing in ipairs({ "PlaySound", "SOUNDKIT", "GameTooltip", "GetServerTime" }) do env[missing] = nil end
  row:GetScript("OnEnter")(row); row:GetScript("OnLeave")(row)
  for _ = 1, 3 do kill() end
  env.advance(60)
  check(ns.App.db.total.kills == 6 and ns.App.outingState().me.kills == 6, "missing APIs preserve tracking")
  check(env.Sprees == nil and env.Outing == nil, "spree modules stay private")
  print("PASS smoke killing sprees local remote controls board titles and missing APIs")
end

do
  local env = dofile("tests/wow_stub.lua")
  local ns = loadAddon(env)
  strictCalls(env)
  env.homeGroup, env.homeRaid = true, true
  env.roster = { { name = "Hero", guild = true }, { name = "Bob", guild = true, leader = true } }
  local anns = {}
  ns.UI.Toast.show = function(ann) if ann.kind == "spree" then anns[#anns + 1] = ann end end
  local function receive(k, d, streak, best, seq)
    local text = ns.Outing.encode({ kind = "T", id = "Bob-Home:980", startedAt = 980,
      kills = k, deaths = d, streak = streak, best = best, seq = seq }, "Bob-Home")
    env.fire("CHAT_MSG_ADDON", "TOVOUT", text, "RAID", "Bob")
  end
  receive(3, 0, 3, 3, 1)
  check(#anns == 1, "join from TALLY announces member tier")
  env.elapse(4); receive(5, 0, 5, 5, 2)
  check(#anns == 1, "join does not reset member anti-spam clock")
  env.elapse(1); receive(5, 1, 0, 5, 3)
  check(#anns == 2 and anns[2].title == "Bob's Rampage was ended by Unknown", "ended exactly at five seconds")
  check(ns.App.outingState().members["Bob-Home"].streak == 0, "suppressed tier still updates board")
  print("PASS smoke spree joining anti-spam boundary")
end

do
  local env = dofile("tests/wow_stub.lua")
  local ns = loadAddon(env)
  strictCalls(env)
  local function kill()
    env.cleu = { 0, "PARTY_KILL", false, "ME", "Hero", 0x511, nil, "E1", "Fizz", 0x10548 }
    env.fire("COMBAT_LOG_EVENT_UNFILTERED")
  end
  for _ = 1, 3 do kill() end
  local saved = ns.App.db
  check(saved.bestSpree == 3, "personal spree works outside outings")
  env = dofile("tests/wow_stub.lua")
  env.TomeOfVengeanceDB = saved
  ns = loadAddon(env)
  strictCalls(env)
  local anns = {}
  ns.UI.Toast.show = function(ann) if ann.kind == "spree" then anns[#anns + 1] = ann end end
  for _ = 1, 2 do kill() end
  check(#anns == 0 and ns.App.db.bestSpree == 3, "reload resets session streak and keeps best-ever")
  kill()
  check(#anns == 1 and anns[1].title == "Killing Spree! (3)", "first post-reload tier starts at three")
  env.StaticPopupDialogs.TOMEOFVENGEANCE_RESET.OnAccept()
  check(ns.App.db.bestSpree == 0, "erase resets best-ever")
  kill()
  check(#anns == 1 and ns.App.db.bestSpree == 1, "erase also resets runtime streak")
  print("PASS smoke personal sprees reload best-ever and erase")
end

-- Review regressions run independently so every failing boundary is visible.
do
  local failures = {}
  local function regression(name, fn)
    local ok, err = pcall(fn)
    if not ok then failures[#failures + 1] = name .. ": " .. tostring(err) end
  end
  local function grouped()
    local env = dofile("tests/wow_stub.lua")
    env.homeGroup, env.homeRaid, env.leader = true, true, true
    env.roster = { { name = "Hero", guild = true, leader = true }, { name = "Bob", guild = true } }
    return env, loadAddon(env)
  end
  regression("cached APIs resist post-load overrides", function()
    local env, ns = grouped()
    local now = ns.Compat.outingTime()
    env.GetServerTime = function() return 999999 end
    env.UnitIsGroupLeader = function() return false end
    env.C_ChatInfo.SendAddonMessage = function() error("replaced send") end
    env.CombatLogGetCurrentEventInfo = function() error("replaced CLEU") end
    check(ns.Compat.outingTime() == now, "time changed through global")
    ns.App.startOuting()
    check(ns.Outing.isActive(ns.App.outingState()) and #env.sent > 0, "auth/send changed through global")
    env.cleu = { 0, "PARTY_KILL", false, "ME", "Hero", 0x511, nil, "E1", "Fizz", 0x10548 }
    env.fire("COMBAT_LOG_EVENT_UNFILTERED")
    check(ns.App.db.total.kills == 1, "CLEU changed through global")
  end)
  regression("reset clears outing", function()
    local env, ns = grouped(); ns.App.startOuting()
    env.StaticPopupDialogs.TOMEOFVENGEANCE_RESET.OnAccept()
    check(not ns.Outing.isActive(ns.App.outingState()) and ns.App.outingState().id == nil, "old outing survived reset")
  end)
  regression("reset then new outing retains gossip tracking", function()
    local env, ns = grouped(); ns.App.startOuting()
    env.StaticPopupDialogs.TOMEOFVENGEANCE_RESET.OnAccept()
    env.elapse(1); ns.App.startOuting()
    strictCalls(env)
    env.cleu = { 0, "SWING_DAMAGE", false, "E1", "Fizz", 0x10548, nil, "ME", "Hero", 0x511 }
    env.fire("COMBAT_LOG_EVENT_UNFILTERED"); env.die(); env.elapse(1)
    check(ns.App.grudgeState().open.E1, "reset disabled new grudge")
  end)
  regression("explicit board toggle outside outing", function()
    local env, ns = grouped()
    env.SlashCmdList.TOMEOFVENGEANCE("outing")
    check(ns.UI.OutingBoard.frame:IsShown(), "empty board hidden")
  end)
  regression("UI failure preserves kill and death credit", function()
    local env, ns = grouped(); ns.App.startOuting()
    ns.UI.Plates.refresh = function() error("broken plates") end
    ns.UI.OutingPage.refresh = function() error("broken page") end
    env.cleu = { 0, "SWING_DAMAGE", false, "E1", "Fizz", 0x10548, nil, "ME", "Hero", 0x511 }
    env.fire("COMBAT_LOG_EVENT_UNFILTERED"); env.die()
    check(ns.App.db.outing.me.deaths == 1, "UI lost outing death")
    env.cleu = { 0, "PARTY_KILL", false, "ME", "Hero", 0x511, nil, "E1", "Fizz", 0x10548 }
    env.fire("COMBAT_LOG_EVENT_UNFILTERED")
    check(ns.App.db.outing.me.kills == 1 and ns.App.db.bestSpree == 1, "UI lost outing kill")
  end)
  regression("idle tick keeps saved snapshot and page", function()
    local env, ns = grouped(); ns.App.startOuting(); env.elapse(2)
    ns.UI.Book.open("outing")
    local saved = ns.App.db.outing
    local refreshes = 0
    local refresh = ns.UI.OutingPage.refresh
    ns.UI.OutingPage.refresh = function() refreshes = refreshes + 1; refresh() end
    env.elapse(1)
    check(ns.App.db.outing == saved and refreshes == 0, "idle tick resealed/rebuilt")
    local duration = ns.UI.OutingBoard.frame.duration:GetText()
    env.elapse(60)
    check(refreshes == 0, "heartbeat rebuilt unchanged page")
    check(ns.UI.OutingBoard.frame.duration:GetText() ~= duration, "duration stopped updating")
  end)
  regression("grudge seals throttled and logout forced", function()
    local env, ns = grouped(); ns.App.startOuting()
    local saves = 0; local save = ns.Grudges.save
    ns.Grudges.save = function(...) saves = saves + 1; return save(...) end
    for i = 1, 3 do
      local text = ns.Grudges.encode({ kind = "G", guid = "E" .. i, createdAt = 1000,
        at = 1000, count = 1, victim = "Bob-Home", enemyName = "Foe", classFile = "MAGE", seq = i }, "Bob-Home")
      env.fire("CHAT_MSG_ADDON", "TOVOUT", text, "RAID", "Bob")
    end
    check(saves <= 1, "every grudge resealed")
    env.fire("PLAYER_LOGOUT")
    check(ns.App.db.grudges.open.E3, "logout missed dirty grudge")
  end)
  regression("grudge alert rate limited per sender", function()
    local env, ns = grouped(); ns.App.startOuting()
    local alerts = 0
    ns.UI.Toast.show = function(ann) if ann.kind == "grudge" or ann.kind == "avenged" then alerts = alerts + 1 end end
    for i = 1, 3 do
      env.fire("CHAT_MSG_ADDON", "TOVOUT", ns.Grudges.encode({ kind = "G", guid = "R" .. i,
        createdAt = 1000, at = 1000, count = 1, victim = "Bob-Home", enemyName = "Foe",
        classFile = "MAGE", seq = i }, "Bob-Home"), "RAID", "Bob")
    end
    check(alerts == 1, "sender flooded alerts")
  end)
  regression("normalizeName has one return", function()
    local _, ns = grouped()
    check(select("#", ns.Compat.normalizeName("Bob-Home Realm")) == 1, "gsub count escaped")
  end)
  regression("missing bit CLEU path remains safe", function()
    local env = dofile("tests/wow_stub.lua"); env.bit = false
    -- Optional vendored LSM requires bit; exercise addon fallback without libraries.
    local ns = loadAddon(env, true); strictCalls(env)
    env.cleu = { 0, "SPELL_CAST_SUCCESS", false, "E1", "Fizz", 0x10548, nil, "ME", "Hero", 0x511 }
    env.fire("COMBAT_LOG_EVENT_UNFILTERED")
    check(ns.App.db.total.kills == 0, "cast credited")
  end)
  for _, err in ipairs(failures) do output("FAIL review smoke " .. err) end
  check(#failures == 0, #failures .. " review smoke failures")
  print("PASS smoke review regressions")
end


for _, mode in ipairs({ "modern", "legacy", "cycle", "no-file-api", "no-lsm", "no-libstub" }) do
  local env = dofile("tests/wow_stub.lua")
  if mode == "modern" then env.modernControls() end
  if mode == "cycle" then env.UIDropDownMenu_Initialize = nil end
  local files, plays, willPlay = {}, {}, true
  files["Interface\\AddOns\\TomeOfVengeance_CustomSounds\\custom2.ogg"] = true
  env.C_UIFileAsset = { IsKnownFile = function(path) return files[path] or path:find("TestPack", 1, true) ~= nil end }
  if mode == "no-file-api" then env.C_UIFileAsset = nil end
  env.PlaySoundFile = function(path, channel) plays[#plays + 1] = { path, channel }; return willPlay end
  if mode == "no-lsm" then env.LibStub = function() return nil end end
  local ns = loadAddon(env, mode == "no-lsm" or mode == "no-libstub" or mode == "no-file-api")
  local lsm = env.LibStub and env.LibStub("LibSharedMedia-3.0", true)
  if lsm then lsm:Register("sound", "ToV: Test - Clip", "Interface\\AddOns\\TestPack\\clip.ogg") end
  ns.UI.Book.open("settings")
  local book = env.TomeOfVengeanceBook
  for _, kind in ipairs({ "unlock", "title", "nemesis", "spree3", "spree5", "spree10", "spree15" }) do
    local pair = settingsSound(book, kind)
    if mode ~= "cycle" then
      local items = env.openMenu(pair.select)
      local found, groups = {}, {}
      for _, item in ipairs(items) do
        if item.isTitle then groups[item.text] = true else found[item.text] = item end
      end
      check(groups["Built-in"] and groups["Custom"], mode .. " sound groups")
      check(found["Custom 2"] and (mode == "no-file-api" or not found["Custom 1"]), mode .. " known-file filtering")
      check((found["Custom 5"] ~= nil) == (mode == "no-file-api"), mode .. " all slots without file API")
      check(not found.None, mode .. " excludes LSM None")
      check((groups["Installed packs"] ~= nil) == (lsm ~= nil), mode .. " optional LSM group")
      found["Custom 2"].func()
    else
      for _ = 1, #ns.Data.Sounds.LIST[kind] do pair.select:Click() end
    end
    check(ns.App.db.settings.sounds[kind].slot == 2, mode .. " saves custom slot")
    pair.play:Click()
    check(plays[#plays][1] == "Interface\\AddOns\\TomeOfVengeance_CustomSounds\\custom2.ogg" and plays[#plays][2] == "Master", "custom preview path")
    willPlay = false; pair.play:Click()
    check(pair.hint:GetText() == "custom2.ogg not found in TomeOfVengeance_CustomSounds", "inline missing-file hint")
    willPlay = true; pair.play:Click(); check(pair.hint:GetText() == "", "successful preview clears hint")
  end
  if lsm then
    local raw = "|Ttexture|t|cff112233colour|r|Hitem:1|hlink|h\nline"
    local escaped = "||Ttexture||t||cff112233colour||r||Hitem:1||hlink||h\nline"
    lsm:Register("sound", raw, "Interface\\AddOns\\TestPack\\hostile.ogg")
    local pair = settingsSound(book, "title")
    local found
    for _, entry in ipairs(ns.Compat.soundChoices("title")) do
      if type(entry.key) == "table" and entry.key.name == raw then
        check(entry.label == escaped, "LSM escape codes rendered literally"); found = true
      end
    end
    check(found, "hostile LSM choice retained")
    if mode ~= "cycle" then
      found = false
      for _, item in ipairs(env.openMenu(pair.select)) do
        if item.text == escaped then item.func(); found = true end
      end
      check(found, "escaped dropdown label selectable")
    else
      for _ = 1, #lsm:List("sound") + 7 do
        pair.select:Click()
        if ns.App.db.settings.sounds.title.name == raw then break end
      end
      check(pair.select.label:GetText() == escaped .. " ›", "cycle label escaped")
    end
    check(ns.App.db.settings.sounds.title.name == raw, "raw LSM key stored")
    pair.play:Click()
    check(plays[#plays][1] == "Interface\\AddOns\\TestPack\\hostile.ogg", "raw LSM key plays")
    willPlay = false; pair.play:Click()
    check(not pair.hint:GetText():find("|T", 1, true), "preview hint contains no raw sound name")
    willPlay = true
    lsm.MediaTable.sound[raw] = nil
    ns.UI.Book.open("settings")
    pair = settingsSound(book, "title")
    local shown = pair.select.label and pair.select.label:GetText() or pair.select._text
    check(shown and shown:find(escaped, 1, true), "missing LSM selection label escaped")
    local refreshes = 0
    settingsSound(book, "title").select.GenerateMenu = function() refreshes = refreshes + 1 end
    lsm:Register("sound", "ToV: Late", "Interface\\AddOns\\TestPack\\late.mp3")
    check(refreshes == 1, "LSM registration refreshes existing control once")
    local picker = settingsSound(book, "title").select
    if mode ~= "cycle" then
      local found
      for _, item in ipairs(env.openMenu(picker)) do if item.text == "ToV: Late" then found = item end end
      check(found, "registration refreshes existing picker"); found.func()
    else
      for _ = 1, #lsm:List("sound") + 5 do
        picker:Click()
        if ns.App.db.settings.sounds.title.name == "ToV: Late" then break end
      end
    end
    settingsSound(book, "title").play:Click(); check(plays[#plays][1] == "Interface\\AddOns\\TestPack\\late.mp3", "LSM preview resolves name")
    lsm.MediaTable.sound["ToV: Late"] = nil
    lsm:SetGlobal("sound", "ToV: Test - Clip")
    local soundCount = #env.sounds
    ns.Compat.playSound(ns.Data.Sounds.forKind("title", ns.App.db.settings))
    check(#env.sounds == soundCount + 1, "disappearing name falls back even with LSM global override")
    check(env.sounds[#env.sounds][1] == (env.SOUNDKIT and env.SOUNDKIT.PVP_THROUGH_QUEUE or 8959), "disappearing LSM name uses title default")
    lsm:SetGlobal("sound", nil)
  end
  for _, kind in ipairs({ "unlock", "title", "nemesis", "spree3", "spree5", "spree10", "spree15" }) do
    ns.App.db.settings.sounds[kind] = { kind = "lsm", name = "ToV: Missing" }
    ns.Compat.playSound(ns.Data.Sounds.forKind(kind, ns.App.db.settings))
    local key = ns.Data.Sounds.LIST[kind][1].key
    check(env.sounds[#env.sounds][1] == (env.SOUNDKIT and env.SOUNDKIT[key] or 8959), mode .. " missing pack uses kind default")
  end
  -- API references are captured at file load, even if globals later change.
  env.PlaySoundFile = function() error("replaced file API") end
  env.C_UIFileAsset = nil
  env.LibStub = function() error("replaced LibStub") end
  local before = #plays
  ns.App.db.settings.sounds.title = { kind = "custom", slot = 2 }
  settingsSound(book, "title").play:Click()
  check(#plays == before + 1, "cached file playback API")
  settingsGroup(book, "board")
  local controls = book.rightPage.controls
  local opacity = controls.outingBoardOpacity
  local scale = controls.outingBoardScale
  if mode == "modern" then opacity, scale = opacity:GetParent(), scale:GetParent() end
  local opacityY = select(5, opacity:GetPoint())
  local scaleY = select(5, scale:GetPoint())
  check(opacityY ~= scaleY, "sound hints leave distinct board slider rows")
  print("PASS smoke custom sounds " .. mode)
end

do
  local env = dofile("tests/wow_stub.lua")
  local ns = loadAddon(env, true)
  check(#ns.Compat.soundChoices("title") == 2, "no PlaySoundFile lists built-ins only")
  for _, value in ipairs({ { kind = "custom", slot = 1 }, { kind = "lsm", name = "Gone" } }) do
    ns.App.db.settings.sounds.title = value
    check(pcall(function() ns.Compat.playSound(ns.Data.Sounds.forKind("title", ns.App.db.settings)) end), "missing playback API is safe")
    check(env.sounds[#env.sounds][1] == (env.SOUNDKIT and env.SOUNDKIT.PVP_THROUGH_QUEUE or 8959), "missing playback API uses title default")
  end
  print("PASS smoke custom sounds no PlaySoundFile")
end


for _, mode in ipairs({ "modern", "legacy", "cycle", "no-known-file" }) do
  local env = dofile("tests/wow_stub.lua")
  if mode == "modern" then env.modernControls() end
  if mode == "cycle" then env.UIDropDownMenu_Initialize = nil end
  local prefix = "Interface\\AddOns\\TomeOfVengeance_Peon_peon\\sounds\\"
  local plays = {}
  env.PlaySoundFile = function(path, channel) plays[#plays + 1] = path; return channel == "Master" end
  if mode ~= "no-known-file" then
    env.C_UIFileAsset = { IsKnownFile = function(path) return path == prefix .. "one.ogg" or path == prefix .. "two.ogg" end }
  end
  local ns = loadAddon(env, true)
  -- Pack loaded after main addon, before login: exercises real event wiring.
  env.TomeOfVengeancePacks = { { name = "peon", display_name = "Orc Peon", categories = {
    ["task.complete"] = { { label = "Done", path = prefix .. "one.ogg" },
      { label = "Again", path = prefix .. "two.ogg" }, { label = "Missing", path = prefix .. "missing.ogg" } },
  } }, { name = "../hostile", display_name = "Bad", categories = {} } }
  env.fire("PLAYER_LOGIN")
  ns.UI.Book.open("settings")
  for _, kind in ipairs({ "title", "spree3", "spree5", "spree10", "spree15" }) do
    local pair = settingsSound(env.TomeOfVengeanceBook, kind)
    if mode == "cycle" then
      for _ = 1, 30 do
        pair.select:Click()
        local value = ns.App.db.settings.sounds[kind]
        if type(value) == "table" and value.kind == "peon" and value.category then break end
      end
    else
      local found = false
      for _, item in ipairs(env.openMenu(pair.select)) do
        if item.text == "Random: task.complete" then item.func(); found = true end
        check(item.text ~= "Bad", "hostile pack excluded")
      end
      check(found, mode .. " random menu entry exists")
    end
    check(ns.App.db.settings.sounds[kind].kind == "peon", mode .. " peon selected")
    pair.play:Click(); local first = plays[#plays]
    pair.play:Click(); check(plays[#plays] ~= first, mode .. " random avoids immediate repeat")
    if mode ~= "no-known-file" then check(#ns.Data.Sounds.packs[1].categories["task.complete"] == 2, "unknown file filtered") end
    ns.App.db.settings.sounds[kind] = { kind = "peon", pack = "peon", path = prefix .. "one.ogg" }
    pair.play:Click(); check(plays[#plays] == prefix .. "one.ogg", "explicit clip playback")
    local registry = env.TomeOfVengeancePacks
    env.TomeOfVengeancePacks = nil
    env.fire("PLAYER_LOGIN")
    pair.play:Click()
    check(env.sounds[#env.sounds][1] == (env.SOUNDKIT and env.SOUNDKIT[ns.Data.Sounds.LIST[kind][1].key] or 8959), "missing peon pack default")
    env.TomeOfVengeancePacks = registry
    env.fire("PLAYER_LOGIN")
  end
  print("PASS smoke OpenPeon " .. mode)
end

for _, profile in ipairs({ "modern", "input", "bare", "no-registry" }) do
  local env = dofile("tests/wow_stub.lua")
  if profile == "modern" then env.modernControls() end
  if profile == "input" then env.templates.SearchBoxTemplate = nil end
  if profile == "bare" then env.templates = {} end
  if profile == "no-registry" then
    env.C_XMLUtil = nil
    env.templates.SearchBoxTemplate, env.templates.InputBoxTemplate = nil, nil
  end
  local ns = loadAddon(env)
  local Book, db = ns.UI.Book, ns.App.db
  db.players = {
    A = { name = "Amy", guild = "Pride", realm = "Away", kills = 0, deaths = 3 },
    B = { name = "Bob", guild = "Raiders", realm = "Home", kills = 2, deaths = 0 },
    C = { name = "Cy%[-", guild = "Pride", realm = "Away", kills = 1, deaths = 0 },
  }
  db.ledger = {
    { guid = "A", kind = "death", zone = "Forest", t = 100 },
    { guid = "B", kind = "kill", zone = "Forest", t = 101 },
    { guid = "C", kind = "kill", zone = "Desert", t = 102 },
    { guid = "missing", kind = "death", zone = "Unknown zone", t = 103 },
  }
  Book.open("nemeses")
  local book = env.TomeOfVengeanceBook
  check(#book.leftPage.rows == 1, profile .. " empty query keeps nemeses")
  local search = book.leftPage.search
  check(search and search:IsShown(), profile .. " search box exists")
  local template = profile == "modern" and "SearchBoxTemplate" or profile == "input" and "InputBoxTemplate" or nil
  check(search._template == template, profile .. " search template fallback")
  search:SetFocus()
  search:HighlightText(0, 0)
  search:SetText("b")
  check(search:HasFocus() and not search._highlighted, profile .. " typing never reselects query")
  check(#book.leftPage.rows == 1 and book.leftPage.rows[1].key == "B", profile .. " finds ordinary foe")
  if profile == "modern" then
    check(search.clearButton:IsShown(), "native search handler shows clear button")
    search.clearButton:Click()
    check(search:GetText() == "" and #book.leftPage.rows == 1, "native clear button restores nemeses")
    check(not search.clearButton:IsShown(), "native search handler hides clear button")
  end
  search:SetText("bo")
  check(search:HasFocus(), profile .. " typing keeps focus across rebuild")
  search:SetText("%[-")
  check(#book.leftPage.rows == 1 and book.leftPage.rows[1].key == "C", profile .. " literal query")
  book.leftPage.rows[1]:Click()
  check(book.key == "C" and book.leftPage.search:GetText() == "%[-", profile .. " result opens foe with query")
  Book.open("guilds")
  search = book.leftPage.search
  check(search:GetText() == "" and #book.leftPage.rows == 2, profile .. " guild query independent")
  search:SetText("PRIDE")
  check(#book.leftPage.rows == 1 and book.leftPage.rows[1].label:GetText() == "Pride", profile .. " guild name filter")
  search:SetText("home")
  check(#book.leftPage.rows == 1 and book.leftPage.rows[1].label:GetText() == "Raiders", profile .. " guild realm filter")
  Book.open("ledger")
  search = book.leftPage.search
  search:SetText("FOREST")
  check(#book.leftPage.rows == 2, profile .. " ledger zone filter")
  local function selectKind(label)
    local picker = book.leftPage.kindPicker
    check(picker and picker:IsShown(), profile .. " ledger dropdown exists")
    if picker.label then
      for _ = 1, 3 do
        if picker.label:GetText():find(label, 1, true) then return end
        picker:Click()
        picker = book.leftPage.kindPicker
      end
      error("kind absent: " .. label)
    else
      for _, item in ipairs(env.openMenu(picker)) do
        if item.text == label then item.func(); return end
      end
      error("kind absent: " .. label)
    end
  end
  selectKind("Kills")
  check(#book.leftPage.rows == 1 and book.leftPage.rows[1].event.guid == "B", profile .. " Kills hides deaths")
  search:SetText("amy")
  check(#book.leftPage.rows == 0, profile .. " text and kind combine")
  selectKind("Deaths")
  check(#book.leftPage.rows == 1 and book.leftPage.rows[1].event.guid == "A", profile .. " ledger enemy name filter")
  selectKind("All")
  search:SetText("")
  check(#book.leftPage.rows == 4, profile .. " clearing filters restores ledger including missing foe")
  selectKind("Kills")
  Book.open("nemeses")
  check(book.leftPage.search:GetText() == "%[-", profile .. " section query retained")
  Book.open("guilds")
  check(book.leftPage.search:GetText() == "home", profile .. " guild query retained")
  book:Hide()
  Book.open("nemeses")
  check(book.leftPage.search:GetText() == "" and #book.leftPage.rows == 1, profile .. " close clears queries")
  Book.open("guilds")
  check(book.leftPage.search:GetText() == "" and #book.leftPage.rows == 2, profile .. " close clears every query")
  Book.open("ledger")
  check(#book.leftPage.rows == 4, profile .. " reopening ledger shows all")
  local count = #env.frames
  local fills = book.leftPage.search.pool and book.leftPage.search.pool.Texture
  local fillCount = fills and #fills
  for _ = 1, 10 do Book.open("ledger") end
  check(not fills or #fills == fillCount, profile .. " search fallback reuses inset textures")
  check(#env.frames == count, profile .. " search and dropdown reuse pools")
  print("PASS smoke Search " .. profile)
end

-- History must follow every real controller ending path, using live scores only.
for _, ending in ipairs({ "stop", "timeout", "leave-event", "leave-tick", "E", "S", "T" }) do
  local env = dofile("tests/wow_stub.lua")
  env.homeGroup, env.homeRaid, env.leader = true, true, true
  env.roster = { { name = "Hero", guild = true, leader = true }, { name = "Bob", guild = true, leader = true } }
  local ns = loadAddon(env)
  ns.App.startOuting()
  local state, db = ns.App.outingState(), ns.App.db
  local id = state.id
  ns.Outing.credit(state, "kills")
  db.outing.me.kills = 999 -- SavedVariables must never supply the archived board.
  local function receive(kind, target, seq)
    env.fire("CHAT_MSG_ADDON", "TOVOUT", outingWire(ns, kind, target, 0, 0, "Bob-Home", seq), "RAID", "Bob-Home")
  end
  if ending == "stop" then ns.App.stopOuting(); ns.App.stopOuting()
  elseif ending == "timeout" then env.elapse(ns.Outing.TIMEOUT)
  elseif ending == "leave-event" then
    env.homeGroup, env.homeRaid = false, false; env.fire("GROUP_LEFT"); env.elapse(ns.Outing.GROUP_GRACE + 1)
  elseif ending == "leave-tick" then env.homeGroup, env.homeRaid = false, false; env.elapse(ns.Outing.GROUP_GRACE + 1)
  elseif ending == "E" then receive("E", id, 1); receive("E", id, 2)
  else
    receive(ending, "Bob-Home:999", 1)
    check(#db.outingHistory == 0, "rejected older replacement not archived")
    receive(ending, "Bob-Home:1001", 2)
    receive(ending, "Bob-Home:1001", 2)
  end
  check(#db.outingHistory == 1, ending .. " records exactly once")
  check(db.outingHistory[1].id == id and db.outingHistory[1].members["Hero-Home"].kills == 1,
    ending .. " archives validated live state")
  check(ns.History.verify(db), ending .. " seals history")
  if ending ~= "S" and ending ~= "T" then
    ns.App.refreshOuting("ended")
    check(#db.outingHistory == 1, ending .. " refresh deduped")
  end
  print("PASS smoke History end " .. ending)
end

for _, restore in ipairs({ "ended", "expired", "ungrouped", "tampered" }) do
  local env = dofile("tests/wow_stub.lua")
  local saved = { id = "Hero-Home:100", startedAt = 100, starter = "Hero-Home", meName = "Hero-Home",
    lastOther = 100, me = { kills = 7, deaths = 2, best = 3 }, members = {} }
  if restore == "ended" or restore == "tampered" then saved.endedAt = 200 end
  saved = sealFixture(saved)
  if restore == "tampered" then saved.me.kills = 999 end
  if restore == "expired" then
    env.homeGroup, env.homeRaid, env.leader = true, true, true
    env.roster = { { name = "Hero", guild = true, leader = true } }
    saved.lastOther = 0
    saved = sealFixture(saved)
    env.GetServerTime = function() return 2000 end
  end
  env.TomeOfVengeanceDB = { outing = saved }
  local ns = loadAddon(env)
  if restore == "ungrouped" then
    check(#ns.App.db.outingHistory == 0, "ungrouped restore waits for group info")
    env.elapse(ns.Outing.GROUP_GRACE + 1)
  end
  check(#ns.App.db.outingHistory == (restore == "tampered" and 0 or 1), restore .. " restore history")
  if restore ~= "tampered" then
    local again = dofile("tests/wow_stub.lua")
    again.TomeOfVengeanceDB = ns.App.db
    local reloaded = loadAddon(again)
    check(#reloaded.App.db.outingHistory == 1, restore .. " reload deduped")
  end
  print("PASS smoke History restore " .. restore)
end

do
  local env = dofile("tests/wow_stub.lua")
  env.TomeOfVengeanceDB = { outingHistory = { { id = "forged", members = {} } } }
  local ns = loadAddon(env)
  check(#ns.App.db.outingHistory == 0 and ns.History.verify(ns.App.db), "bad history cleared and resealed")
  local notices = 0
  for _, message in ipairs(env.messages) do
    if message:find("outing history failed", 1, true) then notices = notices + 1 end
  end
  check(notices == 1, "bad history prints one notice")
  local again = dofile("tests/wow_stub.lua")
  again.TomeOfVengeanceDB = ns.App.db
  loadAddon(again)
  for _, message in ipairs(again.messages) do check(not message:find("outing history failed", 1, true), "notice not repeated") end
  check(env.History == nil and env.OutingIntegrity == nil and env.CoreUtil == nil, "signing never global")
  print("PASS smoke History integrity")
end

for _, profile in ipairs({ "modern", "legacy", "bare" }) do
  local env = dofile("tests/wow_stub.lua")
  if profile == "modern" then env.modernControls() end
  if profile == "bare" then env.templates = {} end
  local now = os.time({ year = 2026, month = 12, day = 4, hour = 12 })
  env.GetServerTime = function() return now end
  env.time = os.time
  env.homeGroup, env.homeRaid, env.leader = true, true, true
  env.roster = { { name = "Hero", guild = true, leader = true } }
  local ns = loadAddon(env)
  local Book, db = ns.UI.Book, ns.App.db
  Book.open("outing")
  local book = env.TomeOfVengeanceBook
  check(book.leftPage.history and book.leftPage.standings, profile .. " history navigation")
  book.leftPage.history:Click()
  check(#book.leftPage.rows == 0 and book.rightPage.prompt, profile .. " history empty state")
  book.leftPage.history:Click()
  ns.App.startOuting()
  ns.Outing.credit(ns.App.outingState(), "kills")
  ns.App.stopOuting()
  book.leftPage.history:Click()
  check(#book.leftPage.rows == 1, profile .. " stopped outing in history")
  local row = book.leftPage.rows[1]
  check(row.label:GetText():find("2026-12-04", 1, true), profile .. " history date")
  check(row.sub:GetText():find("0h 0m", 1, true) and row.sub:GetText():find("Rank 1", 1, true), profile .. " duration and rank")
  check(not row.sub:GetText():find("Hero", 1, true), profile .. " single character label omitted")
  row:Click()
  check(book.rightPage.action == nil and #book.rightPage.rows == 1, profile .. " final board without start/stop")
  check(book.rightPage.badge.label:GetText() == "FINAL" and book.rightPage.rows[1].label:GetText():find("Hero", 1, true),
    profile .. " historical leaderboard")
  local subtitle = book.rightPage.duration:GetText()
  env.elapse(2)
  check(book.rightPage.duration:GetText() == subtitle, profile .. " tick preserves historical duration")
  for _, fixture in ipairs({ { "Alt-Away", now - 10 * 86400 }, { "Hero-Home", now - 50 * 86400 } }) do
    local state = {}
    ns.Outing.start(state, fixture[1], fixture[2])
    ns.Outing.credit(state, "kills"); ns.Outing.credit(state, "kills")
    ns.Outing.stop(state, fixture[2] + 120)
    ns.History.record(db, state, fixture[1])
  end
  ns.UI.OutingPage.refresh()
  check(#book.leftPage.rows == 3 and book.leftPage.rows[1].sub:GetText():find("Hero", 1, true), profile .. " multi character labels")
  book.leftPage.rows[2]:Click()
  check(book.rightPage.rows[1].label:GetText():find("Alt-Away (you)", 1, true), profile .. " archived character owns row")
  book.leftPage.standings:Click()
  check(#book.rightPage.rows == 2, profile .. " standings aggregates characters")
  check(book.rightPage.rows[1].sub:GetText():find("from 2 outings", 1, true), profile .. " standings outing count")
  local function selectSeason(label)
    local picker = book.leftPage.seasonPicker
    check(picker and picker:IsShown(), profile .. " season dropdown")
    if picker.label then
      for _ = 1, 3 do
        if picker.label:GetText():find(label, 1, true) then return end
        picker:Click(); picker = book.leftPage.seasonPicker
      end
    else
      for _, item in ipairs(env.openMenu(picker)) do if item.text == label then item.func(); return end end
    end
    error("season absent: " .. label)
  end
  selectSeason("Last 30 days")
  check(#book.rightPage.rows == 2 and book.rightPage.rows[1].label:GetText():find("Alt-Away", 1, true), profile .. " last 30 days")
  selectSeason("This month")
  check(#book.rightPage.rows == 1 and book.rightPage.rows[1].sub:GetText():find("from 1 outings", 1, true), profile .. " this month")
  selectSeason("All time")
  check(#book.rightPage.rows == 2, profile .. " all time restored")
  book.leftPage.grudges:Click()
  check(book.rightPage.grudgeRows, profile .. " grudges retained")
  book.leftPage.grudges:Click()
  check(book.rightPage.action, profile .. " board retained")
  for _ = 1, 2 do book.leftPage.history:Click(); book.leftPage.standings:Click(); book.leftPage.standings:Click() end
  local count = #env.frames
  for _ = 1, 3 do book.leftPage.history:Click(); book.leftPage.standings:Click(); book.leftPage.standings:Click() end
  check(#env.frames == count, profile .. " history widgets pooled")
  print("PASS smoke History UI " .. profile)
end

do
  local env = dofile("tests/wow_stub.lua")
  env.homeGroup, env.homeRaid, env.leader = true, true, true
  env.roster = { { name = "Hero", guild = true, leader = true } }
  local ns = loadAddon(env)
  ns.App.startOuting()
  ns.Outing.credit(ns.App.outingState(), "kills")
  ns.App.stopOuting()
  local db = ns.App.db
  db.outingHistory[1].members["Hero-Home"].kills = 999
  env.elapse(1)
  ns.App.startOuting(); env.elapse(1); ns.App.stopOuting()
  check(ns.History.verify(db) and #db.outingHistory == 2, "new history sealed")
  check(ns.History.standings(db)[1].kills == 1, "saved history edits never resealed as live history")
  env.StaticPopupDialogs.TOMEOFVENGEANCE_RESET.OnAccept()
  env.elapse(1)
  ns.App.startOuting(); env.elapse(1); ns.App.stopOuting()
  check(#ns.App.db.outingHistory == 1 and ns.History.standings(ns.App.db)[1].kills == 0, "reset clears live history")
  print("PASS smoke History saved isolation and reset")
end

-- Live feed uses real credit, signed transport and board widgets.
for _, profile in ipairs({ "modern", "bare" }) do
  local env = dofile("tests/wow_stub.lua")
  if profile == "modern" then env.modernControls() else env.templates = {} end
  env.bit = { band = bit.band, bor = bit.bor, bxor = bit.bxor }
  env.homeGroup, env.homeRaid, env.leader = true, true, true
  env.roster = { { name = "Hero", guild = true, leader = true }, { name = "Bob", guild = true },
    { name = "Pug", guild = false } }
  local ns = loadAddon(env)
  ns.App.startOuting()
  local O, state, Board = ns.Outing, ns.App.outingState(), ns.UI.OutingBoard
  check(type(Board.feed) == "table", "live feed memory missing")
  env.fire("CHAT_MSG_ADDON", O.PREFIX, outingWire(ns, "T", state.id, 0, 0, "Bob-Home", 1), "RAID", "Bob")
  local remote = { id = state.id, seq = 1, endedAt = nil }
  local function receive(kind, enemy, class, sender, channel)
    local msg = O.feedMessage(remote, kind, enemy, class)
    env.fire("CHAT_MSG_ADDON", O.PREFIX, O.encode(msg, sender or "Bob-Home"), channel or "RAID", sender or "Bob")
  end
  local savedBeforeFeed = ns.App.db.outing
  receive("k", "Goma-Home", "MAGE")
  check(ns.App.db.outing == savedBeforeFeed, "accepted K must not copy and seal outing")
  check(state.sequences["Bob-Home"] == remote.seq, "accepted K advances live sequence")
  check(savedBeforeFeed.sequences["Bob-Home"] ~= remote.seq, "K sequence waits for next save")
  env.fire("PLAYER_LOGOUT")
  local restored = O.restore(ns.App.db.outing)
  check(restored.sequences["Bob-Home"] == remote.seq, "logout saves deferred K sequence")
  check(#Board.feed == 1 and Board.frame.feedRows[1]:GetText():find("Bob slew", 1, true), "remote feed rendered")
  local text = Board.frame.feedRows[1]:GetText()
  check(text:find("Goma", 1, true) and not text:find("Goma-Home", 1, true) and text:find("|c", 1, true), "enemy class colour and realm")
  local before = ns.CoreUtil.copy(state.members)
  receive("d", "Enemy", "WARRIOR")
  receive("k", "Pug event", "MAGE", "Pug-Home")
  receive("k", "Wrong channel", "MAGE", "Bob-Home", "INSTANCE_CHAT")
  check(#Board.feed == 1, "flood, pug and wrong channel ignored")
  check(ns.CoreUtil.canonical(before) == ns.CoreUtil.canonical(state.members), "feed preserves tally and spree")
  env.elapse(2)
  receive("d", "Enemy", "WARRIOR")
  check(#Board.feed == 2 and Board.frame.feedRows[2]:GetText():find("slew Bob", 1, true), "death direction")
  env.cleu = { 0, "PARTY_KILL", false, "ME", "Hero", 0x511, nil, "E1", "Fizz", 0x10548 }
  env.fire("COMBAT_LOG_EVENT_UNFILTERED")
  check(#Board.feed == 3 and Board.feed[3].actor == "Hero-Home", "own credited kill shown immediately")
  env.elapse(2)
  local sent = 0
  for _, wire in ipairs(env.sent) do
    local msg = O.decode(wire.text, "Hero-Home")
    if msg and msg.kind == "K" then sent = sent + 1; check(wire.channel == "RAID", "feed home transport") end
  end
  check(sent == 1, "credited kill sends signed K")
  env.cleu = { 0, "SWING_DAMAGE", false, "E1", "Fizz", 0x10548, nil, "ME", "Hero", 0x511 }
  env.fire("COMBAT_LOG_EVENT_UNFILTERED"); env.die(); env.fire("PLAYER_DEAD")
  check(#Board.feed == 4 and Board.feed[4].kind == "d", "one own death feed")
  ns.UI.Book.open("settings")
  local control = settingsControl(env.TomeOfVengeanceBook, "killFeed")
  check(control and control:GetChecked(), "feed checkbox defaults on")
  control:Click()
  check(not Board.frame.feedRows[1]:IsShown(), "feed toggle hides lines")
  control:Click()
  check(Board.frame.feedRows[1]:IsShown(), "feed toggle restores lines")
  for i = 1, 6 do env.elapse(2); receive("k", "Enemy" .. i, "MAGE") end
  check(#Board.feed == 5 and Board.feed[1].enemy == "Enemy2", "feed keeps latest five")
  env.elapse(61)
  check(#Board.feed == 0 and not Board.frame.feedRows[1]:IsShown(), "feed expires after sixty seconds")
  check(ns.App.db.outing.feed == nil, "feed never saved")
  ns.App.stopOuting(); env.elapse(1); ns.App.startOuting()
  check(#Board.feed == 0, "new outing clears feed")
  print("PASS smoke live feed " .. profile)
end

do
  local env = dofile("tests/wow_stub.lua")
  env.bit = { band = bit.band, bor = bit.bor, bxor = bit.bxor }
  env.homeGroup, env.homeRaid, env.leader = true, true, true
  env.roster = { { name = "Hero", guild = true, leader = true } }
  env.TomeOfVengeanceDB = { settings = { killFeed = false } }
  local ns = loadAddon(env)
  check(ns.App.db.settings.killFeed == false, "feed toggle persists across sessions")
  ns.App.db.settings.killFeed = true
  ns.App.startOuting()
  local Board, state = ns.UI.OutingBoard, ns.App.outingState()
  for _ = 1, 3 do
    env.cleu = { 0, "PARTY_KILL", false, "ME", "Hero", 0x511, nil, "E1", "Fizz", 0x10548 }
    env.fire("COMBAT_LOG_EVENT_UNFILTERED")
  end
  local function feedMessages()
    local result = {}
    for _, wire in ipairs(env.sent) do
      local msg = ns.Outing.decode(wire.text, "Hero-Home")
      if msg and msg.kind == "K" then result[#result + 1] = msg end
    end
    return result
  end
  check(#Board.feed == 3 and #feedMessages() == 1, "own burst visible with paced transport")
  env.elapse(1); check(#feedMessages() == 1, "feed send pacing holds")
  env.elapse(1); check(#feedMessages() == 2, "feed queue drains after two seconds")
  env.elapse(2); check(#feedMessages() == 3, "feed queue completes")
  local seq = 0
  for _, wire in ipairs(env.sent) do
    local msg = ns.Outing.decode(wire.text, "Hero-Home")
    if msg then check(msg.seq > seq, "shared outing sequence remains ordered"); seq = msg.seq end
  end
  local count = #Board.feed
  Board.addFeed({ actor = "Bob-Home", enemy = "|Hitem:1|h", classFile = "MAGE", kind = "k", at = ns.Compat.outingTime() })
  Board.addFeed({ actor = "Bob-Home", enemy = "Goma", classFile = "MAGE\n", kind = "k", at = ns.Compat.outingTime() })
  check(#Board.feed == count, "display rejects unsafe text")
  check(state.me.kills == 3 and state.me.streak == 3, "feed leaves own tally and spree intact")
  ns.App.stopOuting()
  env.elapse(61)
  check(#Board.feed == 0, "ended outing feed still expires")
  print("PASS smoke live feed pacing and session state")
end

-- Midnight-engine sprees advance only on battleground scoreboard killing blows.
do
  local env = dofile("tests/wow_stub.lua")
  env.C_Secrets = { HasSecretRestrictions = function() return true end }
  local honors, kb, secretKb, requests = 0, 7, false, 0
  env.GetPVPSessionStats = function() return honors end
  env.issecretvalue = function(value) return value == "SECRET" end
  env.C_PvP = { GetScoreInfoByPlayerGuid = function(guid)
    if guid == "ME" then return { killingBlows = secretKb and "SECRET" or kb } end
  end }
  env.RequestBattlefieldScoreData = function() requests = requests + 1 end
  env.homeGroup, env.homeRaid, env.leader = true, true, true
  env.roster = { { name = "Hero", guild = true, leader = true }, { name = "Bob", guild = true } }
  local ns = loadAddon(env)
  strictCalls(env)
  env.setAPI("IsInInstance", function() return true, "pvp" end)
  ns.App.startOuting()
  local state, db = ns.App.outingState(), ns.App.db
  local anns, show = {}, ns.UI.Toast.show
  ns.UI.Toast.show = function(ann)
    if ann.kind == "spree" then anns[#anns + 1] = ann end
    return show(ann)
  end
  local function kill(blow)
    env.fire("PLAYER_TARGET_CHANGED")
    env.fire("UNIT_DIED", "E1")
    honors = honors + 1; env.fire("PLAYER_PVP_KILLS_CHANGED")
    if blow then kb = kb + 1; env.fire("UPDATE_BATTLEFIELD_SCORE") end
  end
  env.fire("UPDATE_BATTLEFIELD_SCORE")
  check(state.me.kills == 0, "first scoreboard reading only sets the baseline")
  for _ = 1, 3 do kill(false) end
  check(db.total.kills == 3 and state.me.kills == 0, "held kills record personally while the outing waits")
  check(requests > 0, "held kill asks for fresh scores")
  env.elapse(6)
  check(state.me.kills == 3 and state.me.streak == 0 and #anns == 0, "assists credit the outing without a spree")
  for _ = 1, 3 do kill(true) end
  check(state.me.kills == 6 and state.me.streak == 3, "killing blows advance the outing streak")
  check(anns[1] and anns[1].title == "Killing Spree! (3)", "killing blows build the spree")

  kill(false)
  env.setAPI("GetDeathRecapLink", function() return "|cff71d5ff|Hdeath:18|h[You died.]|h" end)
  env.setAPI("C_DeathRecap.GetRecapEvents", function()
    return { { sourceGUID = "E2", sourceName = "Foe", sourceFlags = 0x10548, timestamp = 5 } }
  end)
  env.die()
  check(state.me.kills == 7 and state.me.deaths == 1 and state.me.streak == 0, "death settles held kills first")

  env.setAPI("IsInInstance", function() return false, "none" end)
  for _ = 1, 3 do kill(false) end
  check(state.me.kills == 10 and state.me.streak == 0 and #anns == 1, "world kills credit at once without a spree")
  env.setAPI("IsInInstance", function() return true, "pvp" end)
  secretKb = true
  kill(false)
  check(state.me.kills == 11 and state.me.streak == 0, "secret scoreboard credits at once without a spree")
  secretKb = false

  -- A kill held past the window is credited even if another kill arrives first.
  local heldAt = state.me.kills
  kill(false)
  env.skip(5.5)
  kill(false)
  check(state.me.kills == heldAt + 1, "new hold settles the expired kill")
  local asked = requests
  env.skip(0.5)
  env.elapse(1)
  check(requests > asked, "ticker asks for scores again while kills are held")
  env.elapse(10)
  check(state.me.kills == heldAt + 2, "both assists credit the outing")

  asked = requests
  kb = kb + 5
  env.fire("PLAYER_ENTERING_WORLD")
  check(requests > asked, "entering a battleground asks for scores")
  local streak = state.me.streak
  kill(true)
  check(state.me.streak == streak + 1, "first blow after entering confirms against the entry baseline")
  ns.App.stopOuting()
  env.fire("PLAYER_ENTERING_WORLD")
  kb = kb + 5
  env.fire("UPDATE_BATTLEFIELD_SCORE")
  for _ = 1, 3 do kill(true) end
  check(#anns == 2 and anns[2].title == "Killing Spree! (3)", "personal spree confirms without an outing")
  -- Before any score data the scoreboard reads nil; the ticker keeps asking.
  local blank = true
  env.C_PvP.GetScoreInfoByPlayerGuid = function(guid)
    if guid == "ME" and not blank then return { killingBlows = kb } end
  end
  env.fire("PLAYER_ENTERING_WORLD")
  asked = requests
  env.elapse(2)
  check(requests > asked, "ticker asks for scores until a baseline exists")
  blank = false
  env.fire("UPDATE_BATTLEFIELD_SCORE")
  for _ = 1, 3 do kill(true) end
  check(#anns == 3, "sprees start once the scoreboard fills")
  print("PASS smoke Midnight sprees need killing blows")
end

-- Killing blows take a screenshot only while the setting is on.
do
  local env = dofile("tests/wow_stub.lua")
  env.C_Secrets = { HasSecretRestrictions = function() return true end }
  local shots, honors, kb = 0, 0, 7
  env.Screenshot = function() shots = shots + 1 end
  env.GetPVPSessionStats = function() return honors end
  env.C_PvP = { GetScoreInfoByPlayerGuid = function(guid)
    if guid == "ME" then return { killingBlows = kb } end
  end }
  env.RequestBattlefieldScoreData = function() end
  local ns = loadAddon(env)
  env.setAPI("IsInInstance", function() return true, "pvp" end)
  local settings = ns.App.db.settings
  local function kill(blow)
    env.fire("PLAYER_TARGET_CHANGED")
    env.fire("UNIT_DIED", "E1")
    honors = honors + 1; env.fire("PLAYER_PVP_KILLS_CHANGED")
    if blow then kb = kb + 1; env.fire("UPDATE_BATTLEFIELD_SCORE") end
    env.skip(1.5)
  end
  env.fire("UPDATE_BATTLEFIELD_SCORE")
  kill(true)
  check(shots == 0, "no screenshot while the setting is off")
  settings.killScreenshot = true
  kill(false)
  env.elapse(6)
  check(shots == 0, "assists take no screenshot")
  kill(true)
  check(shots == 1, "killing blow takes a screenshot when enabled")
  settings.killScreenshot = false
  kill(true)
  check(shots == 1, "turning the setting off stops screenshots")
  print("PASS smoke killing blow screenshot")
end

print(smokeProfiles .. " smoke profiles passed, 0 failed")
