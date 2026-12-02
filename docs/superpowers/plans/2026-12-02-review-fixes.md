# Review fixes (security + bugs + quality)

From the 2026-12-02 security and code reviews of efac194..e3cd4df. Re-check line numbers against current code (killing sprees landed after the review). TDD: add a failing test for each bug/security item first.

## Security

1. **Outing hijack/lock (High).** Only an authorised S (guild leader/assist) may create or replace an outing. A T may join only an outing whose starter (from `identity(msg.id)`) is the sender or currently passes `senderAuth(starter)` leader check; otherwise drop. Reject `startedAt > now + 300` or `< now - 43200` for S and T. Compare against `state.startedAt` only while the outing is active. First-tally rate baseline = `max(msg.startedAt, now - 43200)`. `/tov reset` clears outing state too. Tests: non-leader T with new id ignored; far-future S/T ignored; ended outing doesn't block a newer legit S; reset clears outing.
2. **Cache WoW APIs at load (High).** Every WoW global used by Compat.lua, TomeOfVengeance.lua and Core-adjacent glue that affects scoring, auth, time or kill/death detection (CombatLogGetCurrentEventInfo, GetServerTime, time, GetTime, UnitIsInMyGuild, UnitIsGroupLeader, UnitIsGroupAssistant, UnitGUID, UnitName, GetPVPSessionStats, C_DeathRecap.*, C_ChatInfo.*, IsInRaid, IsInGroup, GetNumGroupMembers, GetPlayerInfoByGUID, etc.) is captured into file-level locals at load (nil-safe). /run overrides after load must not affect behaviour. Smoke test: overriding a global after load doesn't change results.
3. **Honest guarantee wording.** README Limitations and both specs: signatures/seals deter casual in-game edits (raw /run messages, SavedVariables edits, API overrides); a determined player who ports the public hash can still forge, so plausibility rules are the real limit. Remove any claim that in-game changes are impossible.
4. **Grudge seal cost (Medium).** Don't re-seal on every message: mark dirty, seal at most every 10 s and on PLAYER_LOGOUT; don't save on "heard". Replace bitwise xor8 loop with a 256×256-free approach (e.g. precomputed 16×16 nibble table) in the shared hash; keep output identical (FNV-1a test vectors "a" → e40c292c, "foobar" → bf9cf968).
5. **Clamp grudge timestamps (Medium).** `at`, `createdAt`, `avengedAt` must be within now ± 300 s on receive (synced older entries allowed back to 30 days, never future). Rate-limit grudge/avenge toasts and sounds per sender (max 1 per 5 s).
6. **Seal whole outing (Low).** Seal canonically covers members, starter, endedAt, endedIds, sequences, me, id, startedAt, seq.
7. **Cap endedIds (Low)** to the last 20.
8. Hardening: outing `msg.seq <= last` rejected (not `<`); cap per-session gossip "heard" set (e.g. 1000).

## Bugs

9. **Grudge sequence restarts after reset/integrity failure** so guildmates drop your messages. Start sequence from server time (seconds × 1000 + counter) and keep it monotonic across resets.
10. **Avenge/grudge convergence.** On A or local avenge: close any open grudge for that GUID with `at <= avengedAt`. On G: ignore if a tombstone for that GUID has `avengedAt >= msg.at`; if key tombstoned but `msg.at` newer, treat as fresh grudge. Tests with 3 simulated clients converging.
11. **UI errors losing outing credit.** In kill/death paths: credit + save first, then pcall UI refreshes; remove duplicate plate refresh.
12. **Toggle floating board does nothing outside an outing** with default settings: explicit toggle/`/tov outing` shows the board (final/empty card) regardless of only-during-outing.
13. **Grudge sync traffic:** sync open grudges + tombstones from the last 7 days capped at history size (20), not all 200.
14. `/tov reset` clears local outing state (covered by 1). Gossip key uses the same truncated enemy name as encode.
15. `Compat.normalizeName` returns only the string (`return (name:gsub(...))`).
16. `bit.band` in TomeOfVengeance.lua CLEU path guarded (`bit and bit.band`).

## Quality

17. Deduplicate `copy`/`integer` (Outing/Grudges) into a shared private Core util; export the tombstone key helper instead of rebuilding it; drop `Board.button` passthrough; reuse the checkbox builder for Settings' board toggles.
18. `Nemesis.list` must not write `rec.guid` into saved records (copy like Guilds).
19. `outingTick` must not re-save/rebuild the Outing page every second: refresh only on change; update duration text only.
20. Remove stale TOC scaffolding comments.
21. Fix misleading tests: `restore_active_outing` should exercise `O.restore` with a sealed save; `reordered_tallies_never_reduce_counters` should deliver genuinely out-of-order sequences; remove or make meaningful the grudge "no bit library" test.

All checks must pass: luajit tests/run.lua, luajit tests/syntax.lua, luacheck TomeOfVengeance, luajit tests/smoke_ui.lua. Never break personal tracking, outing scoring, grudges or sprees.
