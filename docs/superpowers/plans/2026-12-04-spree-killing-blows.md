# Spree Killing Blows Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Personal spree and outing streak advance only on confirmed killing blows.

**Architecture:** Combat-log kills (PARTY_KILL) are already killing blows. On Midnight-engine clients, a credited kill in a battleground waits up to 5 s in a pure confirmation queue for the scoreboard's killing blows to rise. Its outing credit and spree step then land together, with or without the streak step.

**Tech Stack:** Lua 5.1 WoW addon; `luajit tests/run.lua`, `luajit tests/smoke_ui.lua`, `luacheck TomeOfVengeance`.

**Spec:** `docs/superpowers/specs/2026-12-04-spree-killing-blows-design.md`

## Global Constraints

- `Core/` is pure (no WoW APIs). Every file starts `local _, ns = ...`.
- WoW APIs are cached at load and feature-detected. Secret values are checked with `C.isSecret` before use.
- Kills, ledger, titles, unlocks, hotspots, grudges, outing kills and the feed are unchanged.
- A tally must never raise streak without raising kills (`Core/Outing.lua:280`).
- Commit as `128083+lgulliver@users.noreply.github.com`, no Claude trailers, push main.

## Review Focus

- A held kill followed by your death within 5 s: outing kills +1 then deaths +1, streak 0, no tier toast. Smoke test in Task 3.
- A scoreboard blow that arrives before the kill is credited (honour tick lag): it waits as a spare and confirms the kill. Confirm test in Task 1.
- Scoreboard first read, or after a zone change: sets the baseline only and never confirms. Smoke test in Task 3.
- A held kill when no outing is active: personal spree still steps on confirm. Smoke test in Task 3.
- Secret or missing scoreboard: kills credit without blow at once, nothing is held. Smoke test in Task 3.

---

### Task 1: Confirmation queue

**Files:**
- Create: `TomeOfVengeance/Core/Confirm.lua`; add to the TOC before `Core/Outing.lua`.
- Test: `tests/test_confirm.lua` (register it wherever `tests/run.lua` lists test files).

**Interfaces:**
- Produces `ns.Confirm`:
  - `new(window) -> q`
  - `hold(q, item, clock) -> item|nil`: returns the item at once if an unexpired spare exists, and consumes it.
  - `tick(q, count, clock) -> {items}`: FIFO; extra count becomes spares stamped `clock`.
  - `expire(q, clock) -> {items}`: held items older than the window, oldest first; also drops stale spares.
  - `drain(q) -> {items}`: all held items, clears spares.

- [ ] Tests:
  - `confirm_tick_confirms_fifo`: hold a then b, `tick(q,1,1)` gives `{a}`.
  - `confirm_spare_blow_confirms_later_hold`: `tick(q,1,0)`, then `hold(q,a,1) == a`; after the window, a spare no longer confirms.
  - `confirm_expire_returns_stale_holds`: window 5, hold at 0, `expire(q,5)` gives `{}`, `expire(q,5.1)` gives `{a}`.
  - `confirm_drain_returns_all_and_clears`.
- [ ] Implement, run `luajit tests/run.lua confirm`, PASS.

### Task 2: Outing credit without streak

**Files:** Modify `TomeOfVengeance/Core/Outing.lua:317` (`O.credit`); Test `tests/test_outing.lua`.

**Interfaces:** `O.credit(state, field, killer, blow)`. For `field == "kills"` with `blow == false`, kills +1 and streak and best are unchanged. `nil` or `true` behaves as today.

- [ ] Test `credit_kill_without_blow_keeps_streak`: start, credit kills (streak 1), credit kills with blow false gives `kills=2, streak=1, best=1`; then a tally from it is accepted by a fresh receiver (`O.tallyMessage` / `O.receive` path used in existing tests).
- [ ] Implement, run `luajit tests/run.lua outing`, PASS.

### Task 3: Scoreboard source, glue, docs

**Files:**
- Modify `TomeOfVengeance/Compat.lua`: add `Compat.killingBlows()` and `Compat.requestScores()`.
- Modify `TomeOfVengeance/TomeOfVengeance.lua`: `credit`, `recordDeath`, `outingTick`, the event handler, and Midnight event registration.
- Modify `tests/wow_stub.lua`: register stub API paths `C_PvP.GetScoreInfoByPlayerGuid`, `GetNumBattlefieldScores`, `RequestBattlefieldScoreData`.
- Modify `tests/smoke_ui.lua`; update the existing Midnight spree expectations if any assert toasts.
- Docs: `README.md` lines 86 and 109, `CHANGELOG.md` (Unreleased), `docs/verification.md`.

**Interfaces:**
- `Compat.killingBlows() -> number|nil`:
  - Returns nil unless `IsInInstance()` kind is `"pvp"`.
  - Lookup order: `C_PvP.GetScoreInfoByPlayerGuid(playerGUID).killingBlows`, else scan `C_PvP.GetScoreInfo(i)` for i in `1..GetNumBattlefieldScores()` matching `guid`, else `GetBattlefieldScore(i)` whose name equals `UnitName("player")` (2nd return).
  - Every call is pcall'd. A secret or non-number value gives nil.
- `Compat.requestScores()`: pcall `RequestBattlefieldScoreData` if present.
- Glue state:
  - `blows = ns.Confirm.new(5)`.
  - `blowBase` holds the last scoreboard reading, or nil.
  - `requestedAt` throttles score requests to 1 s.
- `credit(held, blow)`:
  - `blow == true` (the CLEU path): today's behaviour.
  - Midnight path: if `C.killingBlows()` is non-nil, call `Record.kill` now and `Confirm.hold` the outing and spree step, then request scores. Otherwise call `O.credit(..., false)` and skip the spree.
  - A confirmed item runs `S.kill`, the tier toast, and `O.credit(outing, "kills", nil, true)`. An expired or drained item runs `O.credit(outing, "kills", nil, false)`.
  - Feed, grudges and announcements fire when the kill is recorded, as today.
  - `saveOuting()` runs after each outing credit.
- `UPDATE_BATTLEFIELD_SCORE` (registered only when not `cleuRegistered`):
  - Read `C.killingBlows()`. If nil, set `blowBase = nil` and return.
  - If `blowBase` is nil, set it to the reading and return.
  - Otherwise confirm the positive delta via `Confirm.tick`, then set `blowBase` to the reading.
- Expiry and draining:
  - `outingTick` resolves `Confirm.expire` items without blow.
  - `recordDeath` drains before `S.death`.
  - `PLAYER_LOGOUT` and `PLAYER_ENTERING_WORLD` drain and set `blowBase = nil`.

- [ ] Smoke tests (Midnight env, stub `IsInInstance` returning `true, "pvp"`, scoreboard stub returning a variable `kb`):
  - Three engaged honour-confirmed kills with no kb rise: `db.total.kills == 3`, outing kills 3, outing streak 0, no spree toast. After 6 ticker steps, outing kills are still 3.
  - Three kills each followed by kb +1 and `UPDATE_BATTLEFIELD_SCORE`: "Killing Spree" toast shown, outing streak 3.
  - The first `UPDATE_BATTLEFIELD_SCORE` with kb 7 sets the baseline only.
  - A held kill, then a death: outing kills +1, deaths +1, streak 0.
  - Outside a battleground (`IsInInstance` → `false, "none"`): kill recorded, outing kills +1, streak 0, no spree toast.
  - Secret kb: same as outside a battleground.
- [ ] Implement. Run `luajit tests/run.lua && luajit tests/smoke_ui.lua && luajit tests/syntax.lua && luacheck TomeOfVengeance`; all pass, 0 warnings.
- [ ] Docs: sprees need killing blows; on Retail 12.x and Forever only battleground scoreboard killing blows advance sprees, and world PvP and arena kills don't.
- [ ] Commit `fix: sprees count killing blows only` and push main.
