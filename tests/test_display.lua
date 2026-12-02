local ns, T = ...

T.test("realm_display_hides_local_and_unknown", function()
  T.ok(ns.Display, "pure display helper exists")
  for _, realm in ipairs({ "Home", " home ", "Unknown realm", "Unknown", "" }) do
    T.eq(ns.Display.realm(realm, "Home"), "")
  end
  T.eq(ns.Display.realm(nil, "Home"), "")
  T.eq(ns.Display.realm("Silver Moon", "SilverMoon"), "")
  T.eq(ns.Display.realm("Away", "Home"), "Away")
  T.eq(ns.Display.realm("Away", nil), "Away")
end)

T.test("player_display_preserves_foreign_identity_without_mutation", function()
  T.ok(ns.Display, "pure display helper exists")
  T.eq(ns.Display.name("Randy-Hellshaft", nil, "Hellshaft"), "Randy")
  T.eq(ns.Display.name("Randy", "Unknown realm", "Home"), "Randy")
  T.eq(ns.Display.name("Randy-Unknown realm", nil, "Home"), "Randy")
  T.eq(ns.Display.name("Randy-Away", nil, "Home"), "Randy-Away")
  T.eq(ns.Display.name("Randy", "Away", "Home"), "Randy-Away")
  T.eq(ns.Display.name(nil, nil, "Home"), "Unknown")
end)
