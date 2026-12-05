local ns, T = ...

T.test("sound_values_preserve_custom_and_pack_selections", function()
  for _, kind in ipairs({ "unlock", "title", "nemesis", "spree3", "spree5", "spree10", "spree15" }) do
    for _, value in ipairs({ { kind = "custom", slot = 3 }, { kind = "lsm", name = "ToV: Test" } }) do
      T.eq(ns.Data.Sounds.forKind(kind, { sounds = { [kind] = value } }), value)
    end
  end
end)

T.test("invalid_sound_values_use_kind_default", function()
  for _, value in ipairs({ "invalid", { kind = "custom", slot = 0 }, { kind = "custom", slot = 6 },
    { kind = "custom", slot = 1.5 }, { kind = "custom", slot = "1" }, { kind = "lsm" }, { kind = "lsm", name = "" } }) do
    T.eq(ns.Data.Sounds.forKind("title", { sounds = { title = value } }), "PVP_THROUGH_QUEUE")
  end
end)

T.test("sound_resolution_carries_kind_default_for_runtime_fallback", function()
  local value, fallback = ns.Data.Sounds.forKind("unlock", { sounds = { unlock = { kind = "lsm", name = "Gone" } } })
  T.eq(value, { kind = "lsm", name = "Gone" }); T.eq(fallback, "READY_CHECK")
end)

T.test("migration_copies_legacy_spree_choices_once", function()
  for _, version in ipairs({ 1, 2, 3 }) do
    for _, choice in ipairs({ "READY_CHECK", { kind = "custom", slot = 2 },
      { kind = "lsm", name = "ToV: Test" }, { kind = "peon", pack = "peon", category = "task.complete" } }) do
      local db = ns.Store.migrate({ version = version, settings = { sounds = { spree = choice } } })
      T.eq(db.version, 5)
      T.eq(db.settings.sounds.spree, nil)
      for _, kind in ipairs({ "spree3", "spree5", "spree10", "spree15" }) do
        T.eq(db.settings.sounds[kind], choice)
      end
      db.settings.sounds.spree5 = "PVP_THROUGH_QUEUE"
      ns.Store.migrate(db)
      T.eq(db.settings.sounds.spree5, "PVP_THROUGH_QUEUE")
      T.eq(db.settings.sounds.spree3, choice)
    end
  end
end)

T.test("tier_sounds_accept_all_previous_spree_builtins", function()
  for _, kind in ipairs({ "spree3", "spree5", "spree10", "spree15" }) do
    for _, choice in ipairs({ "RAID_WARNING", "PVP_THROUGH_QUEUE", "READY_CHECK" }) do
      T.eq(ns.Data.Sounds.forKind(kind, { sounds = { [kind] = choice } }), choice)
    end
    T.eq(ns.Data.Sounds.forKind(kind, { sounds = { [kind] = "invalid" } }), "RAID_WARNING")
  end
end)

local S = ns.Data.Sounds
local prefix = "Interface\\AddOns\\TomeOfVengeance_Peon_peon\\sounds\\"
local function pack()
  return { name = "peon", display_name = "Orc Peon", license = "MIT", categories = {
    ["task.complete"] = { { label = "Done", path = prefix .. "one.ogg" },
      { label = "Again", path = prefix .. "two.mp3" } },
  } }
end

T.test("peon_registry_validates_copies_and_filters", function()
  local good = pack()
  local hostile = pack(); hostile.name = "../escape"
  local badPath = pack(); badPath.categories["task.complete"][1].path = prefix .. "..\\evil.ogg"
  badPath.categories["task.complete"][2].path = "Interface\\AddOns\\Other\\two.ogg"
  S.loadPacks({ hostile, badPath, good }, function(path) return path ~= prefix .. "two.mp3" end)
  T.eq(#S.packs, 1)
  T.eq(#S.packs[1].categories["task.complete"], 1)
  good.display_name = "Changed"; good.categories["task.complete"][1].path = "evil"
  T.eq(S.packs[1].display_name, "Orc Peon")
  T.eq(S.peonPath({ pack = "peon", path = prefix .. "one.ogg" }), prefix .. "one.ogg")
  S.loadPacks(nil)
end)

T.test("peon_random_avoids_repeat_and_preserves_values", function()
  S.loadPacks({ pack() })
  local value = { kind = "peon", pack = "peon", category = "task.complete" }
  T.eq(S.forKind("title", { sounds = { title = value } }), value)
  local last
  for _ = 1, 20 do
    local path = S.peonPath(value, function() return 1 end)
    T.ok(path == prefix .. "one.ogg" or path == prefix .. "two.mp3")
    T.ok(path ~= last); last = path
  end
  T.ok(not S.same(value, { kind = "peon", pack = "other", category = "task.complete" }))
  T.ok(not S.same(value, { kind = "peon", pack = "peon", path = prefix .. "one.ogg" }))
  T.eq(S.peonPath({ pack = "peon", path = "evil" }), nil)
  S.loadPacks({})
  T.eq(S.peonPath(value), nil)
  T.eq(S.forKind("title", { sounds = { title = value } }), "PVP_THROUGH_QUEUE")
end)

T.test("peon_hostile_types_metatables_caps_and_duplicates", function()
  local called = false
  local meta = setmetatable({}, { __index = function() called = true; error("executed") end })
  local bad = pack(); bad.categories = meta
  S.loadPacks({ meta, bad, false, pack(), pack() })
  T.eq(called, false); T.eq(#S.packs, 1)
  local many = {}
  for i = 1, 60 do local p = pack(); p.name = "p" .. i
    p.categories["task.complete"][1].path = "Interface\\AddOns\\TomeOfVengeance_Peon_" .. p.name .. "\\one.ogg"
    p.categories["task.complete"][2] = nil; many[i] = p
  end
  S.loadPacks(many); T.eq(#S.packs, 50)
  local p = pack(); p.categories["task.complete"] = {}
  for i = 1, 600 do p.categories["task.complete"][i] = { label = "clip", path = prefix .. i .. ".ogg" } end
  S.loadPacks({ p }); T.eq(#S.packs[1].categories["task.complete"], 100)
  for _, path in ipairs({ prefix .. "a..ogg", prefix .. "a/one.ogg", prefix .. "bad;.ogg", prefix .. "bad.wav" }) do
    local h = pack(); h.categories["task.complete"] = { { label = "bad", path = path } }
    S.loadPacks({ h }); T.eq(#S.packs, 0)
  end
  for _, label in ipairs({ "bad\000", "bad\n", "|Hplayer:evil|h", string.rep("x", 257) }) do
    local h = pack(); h.categories["task.complete"] = { { label = label, path = prefix .. "one.ogg" } }
    S.loadPacks({ h }); T.eq(#S.packs, 0)
  end
  S.loadPacks(meta); T.eq(called, false)
  S.loadPacks({})
end)

T.test("peon_shared_clip_stays_in_each_category_and_single_clip_repeats", function()
  local p = pack()
  p.categories["task.error"] = { { label = "Same file", path = prefix .. "one.ogg" } }
  S.loadPacks({ p })
  T.eq(S.packs[1].categories["task.error"], p.categories["task.error"])
  local value = { kind = "peon", pack = "peon", category = "task.error" }
  T.eq(S.peonPath(value), prefix .. "one.ogg")
  T.eq(S.peonPath(value), prefix .. "one.ogg")
  S.loadPacks({ p }, function() error("unavailable") end)
  T.eq(#S.packs, 0)
  S.loadPacks({})
end)

T.test("peon_budget_leaves_room_for_later_packs", function()
  local registry = {}
  for i = 1, 6 do
    local p = pack(); p.name = "fair" .. i; p.categories = { ["task.complete"] = {} }
    for j = 1, 500 do
      p.categories["task.complete"][j] = { label = "clip",
        path = "Interface\\AddOns\\TomeOfVengeance_Peon_" .. p.name .. "\\" .. j .. ".ogg" }
    end
    registry[i] = p
  end
  S.loadPacks(registry)
  T.eq(#S.packs, 5)
  for _, p in ipairs(S.packs) do T.eq(#p.categories["task.complete"], 100) end
  -- Invalid entries also cannot consume later packs' share.
  registry[1].categories["task.complete"] = {}
  for j = 1, 500 do registry[1].categories["task.complete"][j] = false end
  S.loadPacks(registry)
  T.eq(S.packs[1].name, "fair2")
  T.eq(#S.packs, 4)
  S.loadPacks({})
end)
