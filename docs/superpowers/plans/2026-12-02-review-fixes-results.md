# Review fixes results — 2026-12-02

All 21 items implemented. No commits or other `.git` writes were performed. Read CONTRIBUTING.md and all seven `2026-12-02-*.md` specs before implementation. The referenced RTK.md was absent from this checkout.

Paths below are relative to `TomeOfVengeance/` unless prefixed with `tests/`, `docs/`, or a root filename.

| Item | Status and result | Tests added or corrected | Files touched |
| --- | --- | --- | --- |
| 1 | Done. S requires guild leader/assist; a joining T requires its sender to be the named starter or that starter to pass current guild leader/assist checks. S/T start times are bounded to now − 12 hours through now + 300 seconds. Only active outings participate in start-time comparison. Reset clears live and saved outing state. | `review_outing_join_authority_and_time_bounds`; reset smoke regressions. Existing guild, start, join and rate tests retained. | `Core/Outing.lua`, `TomeOfVengeance.lua`, `tests/test_outing.lua`, `tests/smoke_ui.lua` |
| 2 | Done. Capture scoring, identity, time, authorisation, combat, recap, timer and chat APIs at file load, including namespace functions rather than mutable namespace tables. Deliberate API variations use test-only stub hooks or configuration before module load. | Post-load overrides of GetServerTime, UnitIsGroupLeader, CombatLogGetCurrentEventInfo and C_ChatInfo.SendAddonMessage leave real controller behaviour intact. Existing missing-API/recap/honour profiles remain active. | `Compat.lua`, `TomeOfVengeance.lua`, `tests/wow_stub.lua`, `tests/smoke_ui.lua` |
| 3 | Done. README and both specs describe casual-edit deterrence, public-hash forgery and plausibility limits. Removed impossible-in-game-edit claim. | Documentation review; no executable prose test. | `README.md`, both guild outing/grudge design specs |
| 4 | Done. Dirty grudges seal at most every ten seconds, plus forced initial/reset/logout saves. Heard gossip does not immediately seal or refresh UI. Shared FNV uses a 16×16 nibble XOR table. | Seal-throttle/logout smoke; `review_fnv_known_vectors` checks `a → e40c292c`, `foobar → bf9cf968`. | `Core/Util.lua`, `Core/Outing.lua`, `Core/Grudges.lua`, `TomeOfVengeance.lua`, `tests/test_grudges.lua`, `tests/smoke_ui.lua` |
| 5 | Done. Receive checks createdAt and the signed event timestamp against the 30-day history bound and 300-second future skew. Remote grudge/avenge sounds and toasts share one five-second cooldown per sender. | `review_grudge_timestamp_bounds`, `review_avenge_time_check_uses_signed_avengedAt`; alert-cooldown smoke. | `Core/Grudges.lua`, `TomeOfVengeance.lua`, `tests/test_grudges.lua`, `tests/smoke_ui.lua` |
| 6 | Changed. Canonical length-delimited sealing covers every outing field, including members, starter, endedAt, endedIds, sequences, me, id, startedAt, seq and all spree fields. Legacy migration retains authenticated local fields only; see tradeoffs below. | `review_seal_covers_entire_outing`, previous-spree-seal migration, legacy-final and unsigned-local-field regressions; existing spree seal tests. Character-selection regression prevents modifying a sealed snapshot before restore. | `Core/Util.lua`, `Core/Outing.lua`, `Core/Store.lua`, `TomeOfVengeance.lua`, `tests/test_outing.lua`, `tests/test_store.lua`, `tests/smoke_ui.lua` |
| 7 | Done. Retain only the latest 20 ended IDs, including delayed STOPs. | `review_ended_ids_bounded_and_latest_stop_final`; existing STOP-final tests. | `Core/Outing.lua`, `tests/test_outing.lua` |
| 8 | Done. Reject equal as well as lower outing sequences. Session gossip cache keeps at most 1000 keys. | `review_equal_sequences_do_not_extend_timeout`, `review_heard_cache_bounded_to_latest_thousand`. | `Core/Outing.lua`, `Core/Grudges.lua`, `TomeOfVengeance.lua`, both Core test files |
| 9 | Done. Grudge sequence uses server seconds × 1000 and a module-private monotonic counter; reset/integrity failure cannot rewind it during the session. | `review_grudge_sequence_survives_reset_and_bad_seal`, `review_sequence_monotonic_on_same_second_reset`. | `Core/Grudges.lua`, `TomeOfVengeance.lua`, `tests/test_grudges.lua` |
| 10 | Done. Revenge closes older open copies across different creation lineages. Tombstones reject G when avengedAt ≥ at; a later at can reopen a tombstoned key. Local revenge also preserves records dated after its event. | `review_three_clients_converge_across_grudge_lineages`, `review_local_avenge_preserves_later_grudge`; existing arrival-order tests. | `Core/Grudges.lua`, `tests/test_grudges.lua` |
| 11 | Done. Kill/death scoring, spree updates and outing persistence precede UI calls; refreshes use pcall. Grudge refresh and fallback plate refresh are mutually exclusive. | Smoke injects failing plate/page refreshes and verifies saved outing death/kill credit and personal spree. | `TomeOfVengeance.lua`, `tests/smoke_ui.lua` |
| 12 | Done. Explicit toggle shows empty/final board despite default outing-only setting. Automatic visibility still follows settings. | Explicit `/tov outing` outside-outing smoke; existing board preference profiles. | `UI/OutingBoard.lua`, `tests/smoke_ui.lua` |
| 13 | Done. Sync open grudges and at most 20 tombstones from the last seven days, tombstones first. Stored 200-entry tombstone cap remains intact. | `review_sync_caps_recent_tombstones`; existing jitter, retries and one-message-per-second integration smoke. | `Core/Grudges.lua`, `TomeOfVengeance.lua`, `tests/test_grudges.lua` |
| 14 | Done. Reset covered by item 1. Gossip keys use encoded/truncated enemy names. Reserve 16 sequence digits so truncation stays stable across senders and sequence widths. | `review_gossip_keys_match_truncated_wire`; old untruncated key reproduced failure, corrected key passes. Reset/new-outing gossip smoke retained. | `Core/Grudges.lua`, `TomeOfVengeance.lua`, `tests/test_grudges.lua`, `tests/smoke_ui.lua` |
| 15 | Done. normalizeName returns one string, without gsub's replacement count. | Single-return smoke regression. | `Compat.lua`, `tests/smoke_ui.lua` |
| 16 | Done. Cached CLEU band is nil-safe. Core combat detection also has a pure arithmetic fallback when both bit and require are absent. | Missing-bit CLEU smoke; `missing_bit_and_require_still_detects_player_kill`. Stub exposes only band/bor/bxor. | `Core/CombatLog.lua`, `TomeOfVengeance.lua`, `tests/test_combatlog.lua`, `tests/smoke_ui.lua`, `tests/wow_stub.lua` |
| 17 | Done. Shared private Core integer/copy/canonical/hash utilities; exported private tombstone key helper; removed Board.button passthrough; Settings toggles share one builder. | Existing unit and UI/control profiles cover consumers. | `Core/Util.lua`, `Core/Outing.lua`, `Core/Grudges.lua`, `TomeOfVengeance.lua`, `TomeOfVengeance.toc`, `UI/OutingBoard.lua`, `UI/Pages/Outing.lua`, `UI/Pages/Settings.lua` |
| 18 | Done. Nemesis.list returns detached records, adding guid to copies. | `review_nemesis_list_does_not_mutate_saved_record`; corrected old identity assertion. | `Core/Nemesis.lua`, `tests/test_nemesis.lua` |
| 19 | Done. Idle ticks update duration text only. Heartbeats persist sequence changes without rebuilding unchanged outing pages. Changed counters/events refresh the board/page. | Smoke checks saved snapshot identity on idle tick, no page rebuild through 60 seconds/heartbeats, and changing duration text. | `TomeOfVengeance.lua`, `UI/Book.lua`, `UI/OutingBoard.lua`, `UI/Pages/Outing.lua`, `tests/smoke_ui.lua` |
| 20 | Done. Removed obsolete TOC scaffolding comment; Util loads before dependent Core files. | Syntax/TOC-driven unit and smoke loaders. | `TomeOfVengeance.toc` |
| 21 | Done. restore_active_outing now saves/restores through O.restore. Reordered tally test delivers sequence 2 then 1. No-bit tests load required private modules and exercise actual signing/persistence; missing bit/require detection test adds real coverage. | Corrected named tests and isolated module fixtures. | `tests/test_outing.lua`, `tests/test_grudges.lua`, `tests/test_combatlog.lua`, `tests/smoke_ui.lua` |

No items skipped. Added 21 unit regressions and ten smoke regression cases, alongside corrections to existing tests. Security/bug regressions were exercised failing before their final fixes. Existing one-death-per-life guard, Store version-2 duplicate-death cleanup and `env.die()` remain intact. No new production globals were introduced.

## Migration and implementation decisions

- Legacy seals cannot authenticate fields they never covered. Preserve authenticated local kill/death/spree fields; discard old unsigned remote board/auth/replay metadata. Fresh tallies repair remote rows. Existing legacy final results remain final, with their duration conservatively set to zero rather than trusting an unsigned end timestamp. Risk/cost: old remote rows are temporarily absent and legacy final durations lose their historical value.
- Grudge name truncation reserves the full 16-digit exact sequence width. Risk/cost: unusually long enemy names truncate slightly sooner; gossip keys remain stable across sequence widths and senders.
- Timestamp handling uses the plan's explicit 300-second skew allowance and permits synced history back to 30 days. Risk/cost: plausible timestamps inside that skew window remain accepted.
- Tests vary cached API responses through hooks owned only by tests/wow_stub.lua. Actual API-absence tests configure the environment before loading modules. The override regression changes real globals after load and confirms unchanged controller behaviour. No addon hook or global was added.
- Work remained in the supplied checkout, without commits/worktrees, following the user's explicit `.git` restriction.

A fresh-context read-only review found the local future-grudge avenge issue and legacy-final revival issue; both received failing regressions and fixes. An additional regression verifies that legacy migration does not retain unsigned extra local fields.

## Final checks

All commands exited 0:

```text
$ luajit tests/run.lua
171 passed, 0 failed

$ luajit tests/syntax.lua
34 files checked

$ luacheck TomeOfVengeance
Total: 0 warnings / 0 errors in 34 files

$ luajit tests/smoke_ui.lua
65 smoke profiles passed, 0 failed
```

`git diff --check` was clean. Verification was headless; no live WoW client test was performed.

## Complete file inventory

```text
CHANGELOG.md
README.md
TomeOfVengeance/Compat.lua
TomeOfVengeance/Core/CombatLog.lua
TomeOfVengeance/Core/Grudges.lua
TomeOfVengeance/Core/Nemesis.lua
TomeOfVengeance/Core/Outing.lua
TomeOfVengeance/Core/Store.lua
TomeOfVengeance/Core/Util.lua (new)
TomeOfVengeance/TomeOfVengeance.lua
TomeOfVengeance/TomeOfVengeance.toc
TomeOfVengeance/UI/Book.lua
TomeOfVengeance/UI/OutingBoard.lua
TomeOfVengeance/UI/Pages/Outing.lua
TomeOfVengeance/UI/Pages/Settings.lua
docs/superpowers/specs/2026-12-02-guild-grudges-design.md
docs/superpowers/specs/2026-12-02-guild-outings-design.md
docs/superpowers/plans/2026-12-02-review-fixes-results.md (new)
tests/smoke_ui.lua
tests/test_combatlog.lua
tests/test_grudges.lua
tests/test_nemesis.lua
tests/test_outing.lua
tests/test_store.lua
tests/wow_stub.lua
```
