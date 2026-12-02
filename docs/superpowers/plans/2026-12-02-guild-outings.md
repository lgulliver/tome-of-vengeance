# Guild Outings Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Shared live leaderboard for a guild world-PvP outing inside one raid group, synced by each member broadcasting their own running tally.

**Architecture:** Pure `Core/Outing.lua` owns protocol encode/decode, the outing state machine and board sorting. `Compat.lua` wraps addon-comms, group and guild APIs. `TomeOfVengeance.lua` wires events, timers, kill/death hooks and slash commands. UI: Tome "Outing" section plus floating board, built on the redesigned layout's widgets. **Prerequisite:** the Tome UI redesign plan is complete.

**Tech Stack:** Lua 5.1 WoW addon; LuaJIT tests; smoke UI; luacheck.

**Spec:** `docs/superpowers/specs/2026-12-02-guild-outings-design.md`. Visual reference: screens 3 and 4 in `docs/superpowers/specs/2026-12-02-tome-ui-mockups.html`.

## Global Constraints

- Prefix `TOVOUT`. Messages `S|1|<id>|<startedAt>`, `E|1|<id>`, `T|1|<id>|<startedAt>|<kills>|<deaths>`. Unknown version or malformed → ignored.
- `id` = starter `Name-Realm` + `:` + `startedAt` (`GetServerTime()`).
- Throttle 2 s on change, heartbeat 30 s, starter re-sends S on its heartbeat for the first 120 s, inactivity timeout 1800 s counting only *other* members' traffic for the current id.
- Authority: S/E only from a guildmate who is leader or assistant (party leader in a party). All non-guild senders ignored. Comms channel: home group only (`RAID` if in raid, else `PARTY`), never `INSTANCE_CHAT`.
- STOP is final: ended id remembered, its later S/T ignored. Rejoining the same active id keeps your tally.
- `Core/` has no WoW API calls. Saved state: `db.outing` (default `{}`), `db.settings.outingBoard` (position + shown), `db.settings.outingBoardEnabled = true`, `db.settings.outingSummary = false`.
- Checks before each commit: `luajit tests/run.lua && luajit tests/syntax.lua && luacheck TomeOfVengeance && luajit tests/smoke_ui.lua`. Conventional Commits, no AI trailers.

## Review Focus

1. A pug (non-guild) leader sends S → ignored, no join. (Task 1 test `ignores_non_guild_start`.)
2. A client that missed E keeps heartbeating → others ignore it; it times out after 1800 s of no other traffic. (Task 1 tests `stop_is_final`, `timeout_ignores_own_heartbeats`.)
3. `/reload` mid-outing → tally and active state survive and broadcast resumes. (Task 2 test `restore_active_outing`.)
4. A send fails inside an instance (SendAddonMessage returns false or errors) → no Lua error; the next heartbeat after leaving resends. (Task 3 smoke check with the stub forcing failure.)
5. Player not in a group presses Start → button disabled or no-op with a chat hint, no message sent. (Task 3 and Task 4 checks.)

---

### Task 1: Outing core (protocol + state machine)

**Files:** Create `TomeOfVengeance/Core/Outing.lua` (TOC after `Core/Record.lua`), `tests/test_outing.lua`.

**Interfaces — Produces** (`ns.Outing`):
- Constants: `PREFIX = "TOVOUT"`, `VERSION = 1`, `THROTTLE = 2`, `HEARTBEAT = 30`, `RESEND_START = 120`, `TIMEOUT = 1800`.
- `encode(msg) -> string`, `decode(str) -> msg | nil`; `msg = { kind = "S"|"E"|"T", id, startedAt, kills, deaths }`.
- `start(state, me, now) -> msg` (me = `Name-Realm`), `stop(state, now) -> msg | nil`.
- `receive(state, msg, sender, auth, now) -> event | nil`; `auth = { guild = bool, leader = bool }`; events `"started"`, `"joined"`, `"ended"`, `"updated"`.
- `credit(state, field)`: field `"kills"|"deaths"`, no-op if no active outing.
- `tick(state, now) -> "ended" | nil` (timeout).
- `leaveGroup(state, now)`.
- `isActive(state) -> bool`, `board(state, me) -> rows` sorted kills desc, deaths asc, name asc; each row `{ name, kills, deaths, last, me = bool }`; own row from `state.me`.
- `state` is `db.outing`: `{ id, startedAt, starter, endedAt, endedId, me = { kills, deaths }, members = { [name] = { kills, deaths, last } }, lastOther }`.

- [ ] Step 1: Write failing tests: `roundtrip_encode_decode`, `decode_rejects_bad_version_and_garbage`, `start_sets_active`, `join_from_start_requires_guild_leader`, `ignores_non_guild_start`, `ignores_non_guild_tally`, `join_from_guild_tally`, `newer_outing_replaces_older`, `stop_requires_authority`, `stop_is_final`, `rejoin_same_id_keeps_tally`, `credit_only_when_active`, `timeout_ignores_own_heartbeats`, `board_sorted_with_me`.
- [ ] Step 2: Run `luajit tests/run.lua test_outing` → FAIL.
- [ ] Step 3: Implement. Run all checks → PASS.
- [ ] Step 4: Commit `feat: guild outing protocol and state machine`.

### Task 2: Saved state and kill/death hook

**Files:** Modify `Core/Store.lua` (defaults), `TomeOfVengeance.lua` (call `ns.Outing.credit(App.db.outing, "kills"|"deaths")` wherever `Record.kill` / `Record.death` result is recorded), `tests/test_store.lua`, `tests/test_outing.lua`.

- [ ] Step 1: Failing tests: `store_defaults_outing` (migrate of an old save gains `outing = {}` and the three settings with defaults), `restore_active_outing` (state table with active id stays active after migrate).
- [ ] Step 2: Implement defaults and hook. Run all checks → PASS.
- [ ] Step 3: Commit `feat: persist outing state and credit outing tallies`.

### Task 3: Comms wiring

**Files:** Modify `Compat.lua` (`Compat.groupChannel()`, `Compat.sendOuting(text) -> bool` pcall-wrapped, `Compat.registerOutingPrefix()`, `Compat.senderAuth(sender) -> { guild, leader }` via roster lookup + `UnitIsInMyGuild` + `UnitIsGroupLeader`/`UnitIsGroupAssistant`, `Compat.me() -> Name-Realm`), `TomeOfVengeance.lua` (events `CHAT_MSG_ADDON`, `GROUP_ROSTER_UPDATE`, `GROUP_LEFT`; a `C_Timer.NewTicker` 1 s driving throttle, heartbeat, resend and timeout; slash `/tov outing start|stop` and bare `/tov outing` toggles the board), `.luacheckrc`, `tests/wow_stub.lua` (stub `C_ChatInfo`, group and guild APIs, capture sent messages, optional forced send failure), `tests/smoke_ui.lua`.

- [ ] Step 1: Smoke checks: as leader in a raid, `/tov outing start` sends an `S|1|…` on `RAID`; a recorded kill triggers a `T` within the throttle; an incoming guild `T` from another member puts them on the board; a forced send failure raises no error; out of group, start sends nothing and prints a hint; leaving the group ends the outing locally.
- [ ] Step 2: Implement. Run all checks → PASS.
- [ ] Step 3: Commit `feat: sync guild outings over the group addon channel`.

### Task 4: Outing UI

**Files:** Create `TomeOfVengeance/UI/Pages/Outing.lua` (section `"outing"`, order after Titles), `TomeOfVengeance/UI/OutingBoard.lua` (floating board; TOC after `UI/Book.lua`); modify `UI/Pages/Settings.lua` (toggles "Show outing board", "Post outing summary to guild chat"), `tests/smoke_ui.lua`, `README.md` (outing section and `/tov outing` commands), `CHANGELOG.md`.

- [ ] Step 1: Smoke checks: Outing section shows LIVE badge, tiles (guild kills, guild deaths, on the board, MVP) and a leaderboard table with own row highlighted; Start/Stop button disabled when not leader/assist or not grouped; when no outing is active it shows the last result or `"No outing yet. Gather your guild and press Start."`; floating board auto-shows on start (when enabled), lists top 5 + own row + guild total, Stop button, switches to the final card on end, and keeps its dragged position; with summary enabled, Stop sends one `GUILD` chat line in the spec's format, and with it off sends none.
- [ ] Step 2: Implement per mockup screens 3 and 4. Run all checks → PASS.
- [ ] Step 3: Commit `feat: outing leaderboard section and floating board`.
