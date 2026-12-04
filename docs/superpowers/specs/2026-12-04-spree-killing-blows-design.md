# Sprees count killing blows only

Approved approach (option 1), 2026-12-04, after the user saw a Killing Spree fire on three kills that were not all killing blows.

## Why

On Midnight-engine clients (Retail 12.x, Forever) the combat log is blocked, so a kill is "engaged enemy died and my honorable-kill count rose". Assists raise that count, so assists build sprees. A spree should mean killing blows.

## Goals

- Personal spree and outing streak advance only on a confirmed killing blow.
- Kills, ledger, titles, unlocks, hotspots, grudges, outing kills and the kill feed are unchanged: they still count honour-confirmed assists on Midnight clients.
- Combat-log clients (PARTY_KILL) are unchanged: every recorded kill is already a killing blow.

## Non-goals

- No killing-blow detection in world PvP or arenas on Midnight clients. There is no source, so recorded kills there never advance a spree.

## Design

- **Killing-blow source:** `Compat.killingBlows()` returns your battleground scoreboard killing blows, or nil when not in a battleground, the scoreboard is missing, or the value is secret. Uses `C_PvP.GetScoreInfoByPlayerGuid`, else scans `C_PvP.GetScoreInfo(i)` by GUID, else `GetBattlefieldScore(i)` by name. All feature-detected.
- **Confirmation queue:** new pure `Core/Confirm.lua`, same shape as the honour hold: `new(window)`, `hold(q, item, clock)` (returns the item at once if a spare blow is waiting), `tick(q, count, clock)` (returns confirmed items; extra blows wait as spares), `expire(q, clock)` (returns expired items). Window 5 s.
- **Glue (Midnight path, battleground, scoreboard readable):** a credited kill records personally at once as today, but its outing credit and spree step wait in the queue. Each `UPDATE_BATTLEFIELD_SCORE` diffs killing blows against the last reading and confirms that many held kills. Holding a kill calls `RequestBattlefieldScoreData` (throttled). A timer flushes expired kills.
- **Outing credit:** `O.credit(state, "kills", nil, blow)`. When `blow == false` kills rise but streak and best do not change. A held kill's outing credit lands in one tally with its streak step, so receivers' rule "a streak may only rise when kills rise" still holds and older versions accept it.
- **Confirmed:** outing credit with blow, `S.kill`, tier toast. **Expired, or flushed on death, zone change or logout:** outing credit without blow, no spree step. A death flushes held kills before the death is credited.
- **Midnight outside a battleground, or no scoreboard:** outing credit without blow at once; no spree step.

## Left to the builder

Throttle interval, timer wiring, test names. README (Killing sprees, Midnight notes), CHANGELOG and `docs/verification.md` updated to say sprees need killing blows and that Midnight world PvP kills don't advance sprees.
