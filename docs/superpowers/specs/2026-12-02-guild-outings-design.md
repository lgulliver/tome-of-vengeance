# Guild outings design

2026-12-02. Part 2 of "guild stats" (part 1: `2026-12-02-enemy-guilds-design.md`).

## Intent

For fun. When the guild heads out for world PvP together in one raid group, everyone running the addon sees a shared, live leaderboard for that outing and can laugh about it afterwards. Not a competitive ladder, not anti-cheat.

## Goals

- An **outing** is a bounded session: started, scored live, stopped, last result kept.
- **Start/stop by button and command.** Button in a new Tome "Outing" section and on the floating board; `/tov outing start`, `/tov outing stop`, `/tov outing` (toggle floating board).
- **Leaderboard** of guild members on the outing, ranked by kills (then fewer deaths, then name), showing kills / deaths, plus outing totals and duration.
- **Floating board:** small movable window, auto-shown while an outing is active, position saved, has Stop button (enabled only for those allowed to stop).
- **Last outing kept** after it ends, viewable in the Tome "Outing" section.
- **Optional guild chat summary** on stop, setting off by default: e.g. `Tome of Vengeance outing: 47 kills, 12 deaths in 1h 32m. Top: Bob (14).` Posted only by the player who pressed Stop.

## Non-goals

- All-time guild standings, outing history beyond the last one (later).
- Live per-kill feed / "who killed whom" (later; approach 3 below).
- Anti-cheat or verification of reported tallies. Self-reported is fine.
- Tracking guildies who don't run the addon.

## Anti-goals

- Spamming guildies who aren't on the outing (no GUILD-channel traffic except the opt-in summary).
- A pug, or a guildie who isn't leader/assist, ending the night for everyone.
- Breaking existing personal kill/death tracking in any way.

## Decided rules

- **Who's on the outing:** members of your current party/raid group. Comms channel `RAID` when `IsInRaid()`, else `PARTY`. Not in a group → cannot start or join.
- **Who can start/stop:** a member of the receiver's own guild who is raid leader or assistant (party leader in a party), checked by each receiver against the sender's unit at receipt time. No guild-rank check. Messages from others are ignored. *(Builder-check call: guild membership added so a pug leader/assist can't start or stop.)*
- **Who appears on the board:** only senders in the receiver's own guild (raid roster unit for the sender name → `UnitIsInMyGuild`). Pugs with the addon are ignored.
- **All traffic from non-guild senders is ignored**, including TALLYs. A TALLY can only join or replace an outing when its sender is a guildmate in the group. *(Builder-check call.)*
- **What counts:** a member's own kills and deaths recorded by the existing `Record.kill` / `Record.death` paths while their outing is active, any context (world/battleground/arena). Same detection rules as personal tracking, including the Midnight honour-confirmation.
- **Joining:** automatic. Any group member's addon that hears a START or a TALLY for an outing it isn't in joins it (toast "Guild outing started" / "Joined guild outing"). One active outing at a time; a newer outing (later start time) replaces an older one.
- **Ending:** STOP from an authorised sender; or you leave the group (you leave the outing, final board kept); or 30 minutes with no START/TALLY traffic for this outing from any *other* member (handles leader disconnect and missed STOPs).
- **STOP is final.** An ended `outingId` is remembered (the saved last outing's id plus `endedAt`); TALLY or START for an ended id is ignored, so a client that missed STOP can't revive it. That stale client keeps its outing until the 30-minute inactivity rule ends it; that rule therefore counts only traffic from *other* group members for the current `outingId`, never your own heartbeats. *(Builder-check call.)*
- **Leave and rejoin:** if you rejoin the group while the same `outingId` is still active, you continue with your saved tally; a different outing starts you from zero. *(Builder-check call.)*
- **Battlegrounds/arenas:** queuing into an instance does not end the outing; your home group still exists. Comms always target the home group (`LE_PARTY_CATEGORY_HOME`: `RAID`/`PARTY`), never `INSTANCE_CHAT`, so strangers get nothing. Kills inside still add to your local tally; while sends are blocked in the instance they fail silently and the next heartbeat after leaving syncs. "Leaving the group" means leaving the home group only. *(Builder-check call.)*
- **Reload/relog:** active outing state and own tally persist in SavedVariables, so `/reload` mid-outing keeps your score; on load, if still grouped, resume and broadcast.

## Approaches

1. **Each member broadcasts their own running total (chosen).** TALLY with full own kills/deaths on change (throttled) and every 30 s heartbeat. Each client's board = latest TALLY per member. Lost messages self-heal; late joiners and reloaders catch up within 30 s; no host, so anyone disconnecting breaks nothing. Picked by the user.
2. Starter as host: members report to host, host broadcasts board. Identical boards, but host reload/DC kills the board. Rejected.
3. Per-kill events summed locally: enables a kill feed but boards drift on loss and need reconciliation. Rejected for now; may come later as an add-on.

## Protocol

- Prefix: `TOVOUT` (≤16 chars), registered via `C_ChatInfo.RegisterAddonMessagePrefix`. Sent via `C_ChatInfo.SendAddonMessage`.
- Plain `|`-delimited text, version field first, ≤255 bytes:
  - `S|1|<outingId>|<startedAt>` — start.
  - `E|1|<outingId>` — stop.
  - `T|1|<outingId>|<startedAt>|<kills>|<deaths>` — tally.
- `outingId` = starter's `Name-Realm` + `:` + `startedAt`. `startedAt` = `GetServerTime()` at start.
- Every TALLY carries `outingId` + `startedAt`, so any client can join from a TALLY alone. Authority to *start* applies to S only; a client may join via T without having seen S (the outing was already legitimately running).
- Unknown version → ignore message. Malformed → ignore.
- Throttle: on change at most one TALLY per 2 s per client; heartbeat 30 s while active. Leader sends S again with each own heartbeat for the first 2 minutes to catch slow loaders (cheap, idempotent).

## Constraints

- `Core/` never calls WoW APIs (CONTRIBUTING). Outing state machine, message encode/decode and board sorting live in pure `Core/Outing.lua`; comms, roster, guild and timer calls live in `Compat.lua` / `TomeOfVengeance.lua` / UI.
- Midnight-engine clients restrict addon comms inside instances; open-world is fine. Sends that fail are dropped silently; the heartbeat resyncs once back in the world. Check `C_ChatInfo` exists before use (all target clients have it, but guard anyway).
- SavedVariables: add `db.outing` (active or last outing) without breaking older saves; `Store.migrate` fills defaults. No version bump needed if the default is an empty table.
- Saved shape (proposal): `db.outing = { id, startedAt, starter, endedAt, me = { k, d }, members = { [Name-Realm] = { k, d, classFile, last } } }`. Members map stores last-seen tally for the board and final result.
- Floating board position saved in `db.settings.outingBoard`.
- Settings additions: "Show outing board" (default on), "Post outing summary to guild chat" (default off).
- Follow CONTRIBUTING: tests first, luacheck globals added, TOC order, README commands + CHANGELOG.

## Left to the builder

- Exact layout of the floating board and Tome section, within the existing Theme/Book helpers.
- Toast wording beyond the two given.
- Internal module split beyond `Core/Outing.lua` (e.g. `UI/Outing.lua` for the floating board, `UI/Pages/Outing.lua` for the Tome section).
- How the smoke test stubs `C_ChatInfo` and group/guild APIs (`tests/wow_stub.lua`).
