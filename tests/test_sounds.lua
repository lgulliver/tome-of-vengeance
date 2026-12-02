local ns, T = ...

T.test("sound_values_preserve_custom_and_pack_selections", function()
  for _, kind in ipairs({ "unlock", "title", "nemesis", "spree" }) do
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

T.test("migration_preserves_old_strings_and_new_sound_tables", function()
  local db = ns.Store.migrate({ settings = { sounds = { unlock = "READY_CHECK", title = "RAID_WARNING",
    nemesis = { kind = "custom", slot = 2 }, spree = { kind = "lsm", name = "ToV: Test" } } } })
  T.eq(db.settings.sounds, { unlock = "READY_CHECK", title = "RAID_WARNING",
    nemesis = { kind = "custom", slot = 2 }, spree = { kind = "lsm", name = "ToV: Test" } })
end)
