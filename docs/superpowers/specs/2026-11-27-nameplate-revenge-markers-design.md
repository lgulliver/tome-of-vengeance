# Nameplate Revenge Markers

## Intent

Flag revenge targets in the world. When an enemy player's nameplate appears and you owe them a kill, show a marker beside the plate. Nemeses get a distinct marker from ordinary killers.

## Rules

- **Killer:** `rec.deaths > rec.kills` and not a nemesis.
- **Nemesis:** `Nemesis.is(rec, threshold)` (deaths ≥ threshold and kills < deaths).
- **No marker:** score even or in your favour, or no record.
- The marker clears the moment revenge evens the score, while the plate is still visible.

## Goals / non-goals

- Goal: glanceable marker on hostile player nameplates, all supported clients.
- Goal: setting to turn it off.
- Non-goal: per-addon integrations (Plater mod, ElvUI tags). Possible later.
- Non-goal: avenged/third marker state.
- Anti-goal: errors or taint on plates; anything that breaks default or replacement nameplates.

## Constraints

- Midnight clients (Retail 12.x, Forever) may return secret GUIDs, mostly in instances. Skip those plates silently; markers will often be absent in BGs/arenas there.
- Replacement nameplate addons parent to Blizzard's base plate frame, so anchoring there survives them, with approximate placement.

## Approaches

1. **Marker on the base nameplate frame (picked).** One UI file, works everywhere, survives most plate addons. Placement approximate with replacement addons.
2. Anchor to Blizzard's name text. Tighter, but breaks with Plater/ElvUI and Retail 12 restrictions on plate children.
3. Option 1 plus per-addon integrations. Best fit, several times the work. Deferred.

Text glyphs in the name were ruled out: WoW fonts lack the glyphs and name text is secret-protected on Midnight.

## Design

- **Core:** `Nemesis.mark(rec, threshold)` returns `"nemesis"`, `"killer"` or `nil`. Pure, unit-tested in `tests/test_nemesis.lua`.
- **UI:** new `UI/Plates.lua` (after `UI/Toast.lua` in the TOC).
  - `Plates.show(unit)`: get the GUID (skip secret or missing), get `C_NamePlate.GetNamePlateForUnit(unit)`, lazily create one texture per plate frame, set the icon from `mark`, anchor it to the plate's left, show or hide.
  - `Plates.hide(unit)` on `NAME_PLATE_UNIT_REMOVED`.
  - `Plates.refresh()` re-evaluates all visible plates (`C_NamePlate.GetNamePlates()`). Called after every recorded kill/death and when the setting changes.
- **Events:** `TomeOfVengeance.lua` registers `NAME_PLATE_UNIT_REMOVED`. `NAME_PLATE_UNIT_ADDED` calls `Plates.show` alongside the existing `unitSight`. All calls go through the existing `pcall` guard.
- **Setting:** `settings.plateMarkers = true` in `Store.DEFAULTS`, toggle "Mark revenge targets on nameplates" on the Settings page.
- **Icons (builder's call, swappable):** nemesis = raid-target skull (`Interface\TargetingFrame\UI-RaidTargetingIcon_8`), ~20px. Killer = crossed-swords icon (e.g. `Interface\Icons\Ability_DualWield`), ~16px. Use only textures present on every client.

## Left to the builder

Exact icon size and offset, texture choice for the killer marker, stub additions in `tests/wow_stub.lua` for smoke coverage, README feature line.
