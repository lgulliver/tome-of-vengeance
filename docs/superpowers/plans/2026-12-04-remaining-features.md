# Remaining Features (4–8) Implementation Plan

> **For agentic workers:** Execute task by task, in order. Steps use checkbox (`- [ ]`) syntax. TDD: failing test first, then code. Do not commit (the orchestrator verifies and commits).

**Goal:** Ship pruning, search/filter, hotspots, outing history/standings and the live kill feed.

**Architecture:** Each feature is a pure `Core/` module with unit tests in `tests/test_<module>.lua`, thin glue in `TomeOfVengeance.lua`/`Compat.lua`, and UI in `UI/` covered by `tests/smoke_ui.lua` profiles. New Core files are added to `TomeOfVengeance.toc` in dependency order (the test runner loads Core/Data in TOC order).

**Tech Stack:** Lua 5.1 (WoW), LuaJIT test runner, luacheck.

**Spec:** `docs/superpowers/specs/2026-12-04-remaining-features-design.md`

## Global Constraints

- `Core/` never calls WoW APIs; every file starts with `local _, ns = ...` and exports via `ns`.
- Every WoW API feature-detected and cached as a file-level local at load (nil-safe). Forever: no `bit`, no achievements, combat log blocked.
- Signing/sealing uses the shared hash in `Core/Util.lua`; never expose signing through `_G`.
- Must not break personal tracking, outing scoring, grudges, sprees, signing or sealing.
- Names via `W.name`/`ns.Display` (home realm hidden).
- Match surrounding code style and comment density. Conventional Commits.
- Checks after every task: `luajit tests/run.lua`, `luajit tests/syntax.lua`, `luacheck TomeOfVengeance` (0 warnings), `luajit tests/smoke_ui.lua`, all passing.

## Review Focus

- Prune with a record lacking `last`, `guild`, `realm` or `ctx` (old saves) → treated as oldest/safe, no error. Test in Task 1.
- Search query containing Lua pattern characters (`%`, `[`, `-`) → literal match, no error. Test in Task 2.
- Hotspot event with empty/nil zone or subzone → counted under "Unknown zone" / zone only. Test in Task 3.
- Outing ended by timeout or leaving the group (not just STOP) → still recorded once in history; same outing finishing twice (restore + end) → deduped. Test in Task 4.
- Kill feed message for a stale/other outing id, from a non-member, or flooding → dropped; never changes scores. Test in Task 5.

---

### Task 1: Pruning (feature 8)

**Files:** Create `Core/Prune.lua`, `tests/test_prune.lua`. Modify `Core/Guilds.lua`, `Core/Store.lua` (DEFAULTS `guildArchive = {}`), `TomeOfVengeance.toc` (after `Core/Guilds.lua`), `TomeOfVengeance.lua` (login hook), `tests/test_guilds.lua`.

**Interfaces:**
- Produces: `Prune.CAP = 2000`, `Prune.TARGET = 1800`, `Prune.AGE = 90 * 86400`; `Prune.run(db, now, protected) -> removed:number` where `protected` is a set `{ [guid] = true }`.
- `Guilds.list/get` include `db.guildArchive[key] = { kills, deaths, members }` in group totals (`group.archived = members count`); a group may exist from archive only (no listed members).

- [ ] Tests (`test_prune.lua`): `under_cap_noop` (2000 records → 0 removed); `prunes_oldest_eligible_to_target` (2100 eligible → 300 removed, newest kept); `keeps_ineligible` (records with kills+deaths ≥ 2, seen within 90 days, in ledger, nemesis/killer per `ns.Nemesis.mark`, or in `protected` never removed even if still over cap); `archives_guild_totals` (Guilds.list totals equal before/after prune); `tolerates_partial_records` (missing `last`/`guild`/`realm`/`ctx`). Guild test: `archive_only_guild_listed`.
- [ ] Run → fail. Implement. Run → pass.
- [ ] Glue: after migrate + grudge restore on login, build `protected` from open grudge GUIDs, call `Prune.run(db, now, protected)`; if removed > 0 print `Tome of Vengeance: tidied N old one-off foes.` Smoke profile: login with 2100 old one-offs prints the line and leaves 1800.

### Task 2: Search and filter (feature 7)

**Files:** Create `Core/Search.lua`, `tests/test_search.lua`. Modify `UI/Book.lua` (search box helper), `UI/Pages/Nemeses.lua`, `UI/Pages/Guilds.lua`, `UI/Pages/Ledger.lua`, `TomeOfVengeance.toc`, `tests/smoke_ui.lua`.

**Interfaces:**
- `Search.matches(query, ...) -> boolean` — case-insensitive plain substring over any non-nil string field; empty/nil query → true.
- `Search.players(db, query, limit) -> list` of copied records with `.guid`, matching name/guild/realm, sorted by kills+deaths desc then name; `limit` default 100.
- `Book.searchBox(host, section, onChange)` — feature-detects `SearchBoxTemplate` → `InputBoxTemplate` → plain EditBox; stores query per section in `Book.queries[section]`, cleared when the Tome hides.

- [ ] Tests: `empty_query_matches`, `case_insensitive`, `pattern_chars_literal` (`"a%[-"`), `players_searches_all_foes_limit_and_order`, `nil_fields_ignored`.
- [ ] Run → fail. Implement Core. Run → pass.
- [ ] UI: search box above each list; Nemeses with a query lists `Search.players`; Guilds filters name/realm; Ledger filters enemy name/zone plus All/Kills/Deaths dropdown via existing `Book.control` dropdown pattern. Smoke: typing filters rows on each page; dropdown "Kills" hides deaths; works when templates are absent.

### Task 3: Hotspots (feature 6)

**Files:** Create `Core/Hotspots.lua`, `tests/test_hotspots.lua`, `UI/Pages/Hotspots.lua`. Modify `Core/Record.lua`, `Core/Store.lua` (version 3, `zones = {}`, migration), `TomeOfVengeance.toc`, `tests/test_store.lua`, `tests/test_record.lua`, `tests/smoke_ui.lua`.

**Interfaces:**
- `Hotspots.add(db, zone, subzone, counter, now)` (`counter` = `"k"`/`"d"`); `db.zones[zone] = { k, d, since, sub = { [subzone] = { k, d } } }`; nil/empty zone → `"Unknown zone"`; empty subzone → zone only; 50-subzone cap drops the least active (excluding the one being added).
- `Hotspots.list(db) -> rows { zone, k, d, since }` sorted by k+d desc then zone; `Hotspots.get(db, zone) -> { zone, k, d, since, subs = sorted rows }`.
- `Record` calls `Hotspots.add` and stores `sub = ctx.subzone` on ledger entries.
- `Store.migrate`: version 3; v<3 seeds `zones` from ledger once (zone only, `since` = earliest event t). Fresh DB (version nil) gets no seeding.

- [ ] Tests: `adds_zone_and_subzone`, `unknown_zone`, `subzone_cap_50`, `list_sorted`, `migrate_v2_seeds_from_ledger`, `migrate_fresh_no_seed`, record test `kill_updates_hotspot`.
- [ ] Run → fail. Implement. Run → pass.
- [ ] UI section `hotspots` (order after ledger): list rows zone + `W.tally`; detail tiles kills/deaths/ratio + subzones; footer "Counting from <date>"; empty "No blood spilled yet." Smoke profile renders both panes and empty state.

### Task 4: Outing history and standings (feature 4)

**Files:** Create `Core/History.lua`, `tests/test_history.lua`. Modify `Core/Store.lua` (`outingHistory = {}`), `TomeOfVengeance.lua` (record on stop/timeout/leave/receive-E; seal check at load), `UI/Pages/Outing.lua`, `TomeOfVengeance.toc`, `tests/smoke_ui.lua`.

**Interfaces:**
- `History.MAX = 100`; `History.record(db, state, me) -> boolean` copies a finished outing (`state.endedAt` set) from `ns.Outing.board(state, me)` into `db.outingHistory` as `{ id, meName, startedAt, endedAt, starter, members = { [name] = { kills, deaths, best } } }`; deduped by `id .. meName`; oldest dropped past MAX; reseals.
- `History.seal(db)` / `History.verify(db) -> boolean` using `ns.Util` hash over a canonical serialisation; glue clears history with one chat line when verify fails.
- `History.standings(db, since) -> rows { name, kills, deaths, outings, best }` sorted kills desc, deaths asc, name; `since` nil = all time.
- `History.list(db) -> entries` newest first.

- [ ] Tests: `records_finished_only`, `dedupes_same_outing`, `cap_100`, `standings_aggregate_and_sort`, `standings_since_filter`, `tampered_history_fails_verify`, `timeout_end_recorded` (end via `Outing.tick` then record).
- [ ] Run → fail. Implement. Run → pass.
- [ ] Glue: call `History.record` wherever an outing transitions to ended (local stop, tick "ended", leave group, received E/S replacing). UI: Outing section gets History (rows: date, duration, guild kills, your rank, character label when >1 char; click → final board in detail pane) and Standings (dropdown All time / Last 30 days / This month; "from N outings"). Smoke: stop an outing → appears in History and Standings; tampered seal clears with chat line.

### Task 5: Live kill feed (feature 5)

**Files:** Modify `Core/Outing.lua` (K encode/decode/receive), `Compat.lua` (send), `TomeOfVengeance.lua` (send on credited kill/death during outing; settings default), `Core/Store.lua` (`settings.killFeed = true`), `UI/OutingBoard.lua`, `UI/Pages/Settings.lua`, `tests/test_outing.lua`, `tests/smoke_ui.lua`.

**Interfaces:**
- Wire format: `K|1|<outingId>|<kind>|<enemyName>|<classFile>|<seq>|<signature>`, kind `k`/`d`; ≤255 bytes (truncate enemyName); fields must not contain `|`.
- `O.feedMessage(state, kind, enemyName, classFile) -> msg` (uses the sender's outing seq); `O.receiveFeed(state, msg, sender, auth, now) -> entry|nil` returning `{ actor, kind, enemy, classFile, at }` only when signed, guild-authed, matching active `state.id`, sender is a member, seq > last, and within the existing per-sender kill rate cap. Never touches tallies.
- Feed kept in memory only (`OutingBoard.feed`, last 5, entries older than 60 s fade/drop).

- [ ] Tests: `feed_roundtrip`, `feed_wrong_outing_dropped`, `feed_non_member_dropped`, `feed_replay_dropped`, `feed_rate_capped`, `feed_never_changes_tally`, `feed_truncates_long_name`.
- [ ] Run → fail. Implement. Run → pass.
- [ ] UI: board shows up to 5 lines (`Bob slew Goma` KILL colour / `Goma slew Bob` DEATH colour, enemy class-coloured); own events shown; Settings checkbox "Show kill feed". Smoke: two simulated members exchange K; board lists lines; toggling setting hides them; lines expire after 60 s.
