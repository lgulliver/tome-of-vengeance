local ns, T = ...

T.test("adds_zone_and_subzone", function()
  local db = ns.Store.migrate({})
  ns.Hotspots.add(db, "Duskwood", "Darkshire", "k", 20)
  ns.Hotspots.add(db, "Duskwood", "Darkshire", "d", 10)
  ns.Hotspots.add(db, "Duskwood", "", "k", 30)
  T.eq(db.zones.Duskwood, { k = 2, d = 1, since = 10, sub = { Darkshire = { k = 1, d = 1 } } })
  T.eq(ns.Hotspots.get(db, "Duskwood"), {
    zone = "Duskwood", k = 2, d = 1, since = 10, subs = { { zone = "Darkshire", k = 1, d = 1 } },
  })
  T.eq(ns.Hotspots.get(db, "Missing"), nil)
end)

T.test("unknown_zone", function()
  local db = ns.Store.migrate({})
  ns.Hotspots.add(db, nil, nil, "k", 1)
  ns.Hotspots.add(db, "", "", "d", 2)
  T.eq(db.zones, { ["Unknown zone"] = { k = 1, d = 1, since = 1, sub = {} } })
end)

T.test("subzone_cap_50", function()
  local db = ns.Store.migrate({})
  for i = 1, 50 do
    ns.Hotspots.add(db, "Zone", "Sub" .. i, "k", i)
    if i > 1 then ns.Hotspots.add(db, "Zone", "Sub" .. i, "d", i) end
  end
  ns.Hotspots.add(db, "Zone", "New", "d", 51)
  local row = ns.Hotspots.get(db, "Zone")
  T.eq(#row.subs, 50)
  T.eq(db.zones.Zone.sub.Sub1, nil)
  T.eq(db.zones.Zone.sub.New, { k = 0, d = 1 })
  T.eq({ row.k, row.d, row.since }, { 50, 50, 1 })
  ns.Hotspots.add(db, "Zone", "New", "k", 52)
  T.eq(#ns.Hotspots.get(db, "Zone").subs, 50)
end)

T.test("list_sorted", function()
  local db = ns.Store.migrate({})
  ns.Hotspots.add(db, "Z", "Zulu", "k", 1)
  ns.Hotspots.add(db, "A", nil, "d", 2)
  ns.Hotspots.add(db, "Z", "Alpha", "d", 3)
  ns.Hotspots.add(db, "Z", "Busy", "d", 4)
  ns.Hotspots.add(db, "Z", "Busy", "k", 5)
  T.eq(ns.Hotspots.list(db), { { zone = "Z", k = 2, d = 2, since = 1 }, { zone = "A", k = 0, d = 1, since = 2 } })
  local row = ns.Hotspots.get(db, "Z")
  T.eq(row.subs, { { zone = "Busy", k = 1, d = 1 }, { zone = "Alpha", k = 0, d = 1 }, { zone = "Zulu", k = 1, d = 0 } })
  row.subs[1].k = 999
  T.eq(db.zones.Z.sub.Busy.k, 1)
end)
