# Enemy Guilds Page Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add a "Guilds" section to the Tome that ranks enemy guilds by encounters, computed live from existing player records.

**Architecture:** Pure aggregator `ns.Guilds` in `Core/Guilds.lua` groups `db.players` by guild + realm. New UI page `UI/Pages/Guilds.lua` registers a Book section (index + entry) following `UI/Pages/Nemeses.lua`. No SavedVariables change.

**Tech Stack:** Lua 5.1 WoW addon, LuaJIT test runner (`tests/run.lua`), UI smoke test (`tests/smoke_ui.lua`), luacheck.

**Spec:** `docs/superpowers/specs/2026-12-02-enemy-guilds-design.md`

## Global Constraints

- `Core/` never calls WoW APIs. Two-space indent, Lua 5.1, files start `local _, ns = ...`, export via `ns`.
- No SavedVariables schema change, no migration, aggregator must not write to `db`.
- Group key = guild name + realm. Records without `guild` skipped. Missing `realm` → `"Unknown realm"`.
- New files added to `TomeOfVengeance/TomeOfVengeance.toc` in dependency order.
- Failing tests first. Conventional Commits. No Claude attribution trailers in commits.
- Checks: `luajit tests/run.lua`, `luajit tests/syntax.lua`, `luacheck TomeOfVengeance`, `luajit tests/smoke_ui.lua` all pass.

## Review Focus

1. Same guild name on two realms → two separate entries, never merged. (Task 1 test `same_name_other_realm`.)
2. Players with no `guild` field (older records, guildless) → ignored, no "nil" entry, no error. (Task 1 test `skips_unguilded`.)
3. Empty `db.players` or no guilded foes → index shows empty-state text, no error. (Task 1 `empty`, Task 2 smoke check.)
4. Seventh tab still fits the tab bar without overlapping the book edge. (Task 2 smoke check on tab count and last tab right edge.)
5. Opening a stale/unknown guild key (e.g. after `/tov reset`) → entry shows prompt text, no error. (Task 1 `get_unknown`, Task 2 smoke check.)

---

### Task 1: Guild aggregator

**Files:**
- Create: `TomeOfVengeance/Core/Guilds.lua`
- Modify: `TomeOfVengeance/TomeOfVengeance.toc` (add `Core/Guilds.lua` after `Core/Nemesis.lua`)
- Test: `tests/test_guilds.lua`

**Interfaces:**
- Produces:
  - `ns.Guilds.key(guild, realm) -> string` — `guild .. "\t" .. (realm or "Unknown realm")`.
  - `ns.Guilds.list(db) -> { group, ... }` sorted by `kills + deaths` desc, then `kills` desc, then `name` asc, then `realm` asc.
  - `ns.Guilds.get(db, key) -> group | nil`.
  - `group = { key = string, name = string, realm = string, kills = n, deaths = n, ctx = { world = { k, d }, battleground = { k, d }, arena = { k, d } }, members = { rec, ... } }`; `members` sorted by `kills + deaths` desc then `name` asc; each member rec gets `rec.guid = guid` (same convention as `Nemesis.list`). Missing `rec.ctx` treated as zeros.

- [ ] **Step 1: Write failing tests** in `tests/test_guilds.lua` (pattern of `tests/test_nemesis.lua`, `local ns, T = ...`, db via `ns.Store.migrate({})`):
  - `empty`: `T.eq(ns.Guilds.list(db), {})`.
  - `skips_unguilded`: players `G1 {guild=nil}`, `G2 {guild="Horde Pride", realm="Silvermoon", kills=2, deaths=1}` → list length 1, `list[1].name == "Horde Pride"`.
  - `aggregates_members`: two players same guild/realm with kills 3/1 deaths 0/2 and ctx world `{k=3,d=0}`, battleground `{k=1,d=2}` → group `kills==4`, `deaths==2`, `ctx.world == {k=3,d=0}`, `ctx.battleground == {k=1,d=2}`, `ctx.arena == {k=0,d=0}`, `#members==2`, `members[1].guid` is the higher-total player.
  - `same_name_other_realm`: "Vanguard"/"Ragnaros" and "Vanguard"/"Kazzak" → 2 groups, distinct keys.
  - `missing_realm`: guild set, realm nil → `realm == "Unknown realm"`.
  - `sorted`: totals 5, 5 (kills 4 vs 2), 9 → order 9, then the 5 with kills 4, then kills 2.
  - `get_unknown`: `ns.Guilds.get(db, "nope") == nil`; `get(db, list[1].key)` equals `list[1].name` group.
  - `no_db_writes`: snapshot count of keys in `db` before/after `list`; `db.guilds == nil`.

- [ ] **Step 2: Run** `luajit tests/run.lua test_guilds` — Expected: FAIL (`ns.Guilds` nil).

- [ ] **Step 3: Implement** `Core/Guilds.lua` per Interfaces, add TOC line.

- [ ] **Step 4: Run** `luajit tests/run.lua && luacheck TomeOfVengeance` — Expected: all PASS, 0 warnings.

- [ ] **Step 5: Commit** `feat: aggregate enemy players by guild`

### Task 2: Guilds page

**Files:**
- Create: `TomeOfVengeance/UI/Pages/Guilds.lua`
- Modify: `TomeOfVengeance/TomeOfVengeance.toc` (add `UI/Pages/Guilds.lua` after `UI/Pages/Nemeses.lua`)
- Modify: `tests/smoke_ui.lua` (tab count 6 → 7, add guilds checks)
- Modify: `README.md` (Features bullet + note in "How kills and deaths are counted" that guild totals only include foes whose guild was seen), `CHANGELOG.md` (Unreleased: "Added Guilds page ranking enemy guilds")

**Interfaces:**
- Consumes: `ns.Guilds.list`, `ns.Guilds.get` (Task 1); `Book.registerSection`, `Book.text`, `Book.region`, `Book.highlight`, `Book.open`, `Theme.BLOOD` as used in `UI/Pages/Nemeses.lua`; `ns.Nemesis.is`.
- Produces: Book section id `"guilds"`, `label = "guilds"`, `order = 3.5` (between nemeses and ledger).

- [ ] **Step 1: Write failing smoke checks** in `tests/smoke_ui.lua`:
  - `#book.tabs == 7`, message `"seven top section links"`; add `"guilds"` to the section-open loop.
  - Last tab's right edge (`x + width`) ≤ book frame width.
  - With an empty players table: `Book.open("guilds")` shows `"No guilded foes recorded yet."`.
  - With seeded players in guild `"Horde Pride"`/`"Silvermoon"`: index has a row whose key is `ns.Guilds.key("Horde Pride", "Silvermoon")`; `Book.open("guilds", thatKey)` sets `book.section == "guilds"`.
  - `Book.open("guilds", "stale")` does not error and shows `"Choose a guild to read its tally."`.

- [ ] **Step 2: Run** `luajit tests/smoke_ui.lua` — Expected: FAIL on tab count.

- [ ] **Step 3: Implement** `UI/Pages/Guilds.lua` mirroring Nemeses:
  - Index: heading `"Guilds"` (BLOOD), rows `name .. "   " .. kills .. " / " .. deaths` and sub-line `realm .. " · " .. #members .. " met"`, row height/spacing as Nemeses; click → `Book.open("guilds", key)`.
  - Entry: name (BLOOD), realm, `"Slain: n"`, `"Slain by: n"`, world/battleground/arena `k / d` lines as Nemeses, then `"Members met"` and one line per member `name   k / d`; members who satisfy `ns.Nemesis.is(rec, db.settings.nemesisThreshold)` are buttons opening `Book.open("nemeses", rec.guid)`, others plain text. Set host height to fit.
  - If tabs overflow, shorten nothing else; report it instead of restyling the tab bar.

- [ ] **Step 4: Run all checks** — `luajit tests/run.lua && luajit tests/syntax.lua && luacheck TomeOfVengeance && luajit tests/smoke_ui.lua` — Expected: all pass.

- [ ] **Step 5: Commit** `feat: add Guilds page to the Tome`
