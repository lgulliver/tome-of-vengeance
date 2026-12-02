# Enemy guilds page design

Approved 2026-12-02. Part 1 of "guild stats"; part 2 (pooling stats across the player's own guild via addon comms) is a separate design.

## Intent

Show which enemy guilds the player fights most: who they slay and who slays them, rolled up per guild. Enemy guild is already captured on each player record (`Compat.lua` `GetGuildInfo`, `Store` identity field `guild`) but only shown on a single Nemeses entry.

## Goals

- New "Guilds" section/tab in the Tome, same index + entry pattern as Nemeses.
- Index: enemy guilds ranked by total encounters (kills + deaths), each row `Guild name` with realm, `slain / slain by`, and members met.
- Entry: guild name and realm, totals, world / battleground / arena split (`k / d`), list of members met with their `slain / slain by`.
- Empty state text when no guilded foes recorded.

## Non-goals

- No SavedVariables change, no migration, no incremental guild counters.
- No guild sync or addon comms (part 2).
- No backfill of guild for records captured before the guild was known.

## Constraints

- Aggregation is a pure function in new `Core/Guilds.lua` (`Core/` never calls WoW APIs), computed live from `db.players`.
- Key = guild name + realm (guild names are not unique across realms). Records without `guild` are skipped. Records without `realm` group under "Unknown realm".
- Follow CONTRIBUTING: failing tests first, two-space Lua 5.1, `local _, ns = ...`, add files to the TOC in dependency order, update CHANGELOG "Unreleased" and README features.
- Guild only recorded when `GetGuildInfo(unit)` returned it, so older history undercounts. Note this in README.

## Approaches

1. **Live aggregation from `db.players` (chosen).** No data changes, cannot drift, cheap at expected record counts.
2. Incremental guild totals in `Record`: needs migration, duplicates player data, can drift. Rejected.
3. Guild shown only on Nemeses entry: already exists. Rejected as insufficient.

## Left to the builder

- Exact tab order/label (suggest `order` after Nemeses, label "guilds").
- Tie-break ordering (suggest kills desc, then name).
- Whether member rows click through to Nemeses entry (only if they're a nemesis; otherwise plain text).
- Smoke test coverage in `tests/smoke_ui.lua` mirroring existing sections.
