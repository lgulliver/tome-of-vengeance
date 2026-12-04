# Remaining features design (4–8)

Short designs for the last five features from the post-0.1.3 list. Build order agreed with the user: 8 pruning → 7 search/filter → 6 hotspots → 4 outing history/standings → 5 live kill feed. Each ships as its own commit set with tests.

Global constraints (unchanged): `Core/` pure; every WoW API feature-detected and cached at load; Forever has no `bit`, no achievements, blocked combat log; nothing may break personal tracking, outing scoring, grudges, sprees, signing or sealing. Realm display follows `Display` rules.

## 8. Pruning saved data

**Why:** `players` grows forever; keep the SavedVariables file small.

- New `Core/Prune.lua`: `Prune.run(db, now, protected) -> removedCount`. Runs once at login (after migrate and grudge restore).
- Only prunes when `#players > 2000` (cap). Prunes down to 1800.
- **Eligible** records only: `kills + deaths <= 1`, last seen more than 90 days ago, not referenced by the ledger, not a nemesis/killer mark, no open grudge (`protected` set of GUIDs passed in by glue). Oldest `last.t` pruned first. Never prunes ineligible records even if still over cap.
- Totals, race/class counts and titles are untouched (stored separately).
- **Guild totals preserved:** pruned records' kills/deaths fold into `db.guildArchive[Guilds.key(guild, realm)] = { kills, deaths, members }`; `Guilds.list/get` add the archive to their totals (archived members aren't listed individually).
- One chat line when anything is pruned: `Tome of Vengeance: tidied N old one-off foes.`

## 7. Search and filter

**Why:** lists scroll now and get long.

- A search box at the top of the list pane for **Nemeses**, **Guilds** and **Ledger** (Blizzard `SearchBoxTemplate`, fallback `InputBoxTemplate`, fallback plain EditBox). Case-insensitive plain substring (no patterns; `string.find(..., 1, true)`).
- **Nemeses:** empty query shows nemeses as today; any query searches **all recorded foes** by name, guild or realm (shows up to 100 matches, sorted by kills+deaths). This doubles as the "find any player" view.
- **Guilds:** filter by guild name or realm.
- **Ledger:** filter by enemy name or zone, plus a dropdown All / Kills / Deaths (uses the existing dropdown control).
- Query is per-section, kept while the Tome is open, cleared on close. Filtering is pure Core (`Core/Search.lua`: `Search.matches(query, ...fields)`, `Search.players(db, query, limit)`).

## 6. Hotspots

**Why:** see where you kill and die most.

- Record subzone going forward: `db.zones[zone] = { k, d, sub = { [subzone] = { k, d } } }`, updated in `Record` from `ctx.zone` / `ctx.subzone` (empty subzone → zone only). Ledger entries also gain `sub`.
- Store version 3 migration seeds `db.zones` once from the existing ledger (zone only; ledger holds up to 200 events). Footnote on the page: "Counting from <date of first counted event>".
- New Tome section **Hotspots** (sidebar, after Ledger): list pane of zones sorted by kills+deaths with K/D tally; detail pane shows tiles (kills, deaths, ratio) and subzones sorted by total. Empty state: "No blood spilled yet."
- Caps: 50 subzones per zone (least active dropped on overflow); no zone cap (finite).

## 4. Outing history and season standings

**Decided (user):** approach A — each player keeps the outings they were on; standings say "from N outings".

- On outing end (stop, timeout, leave group), the final board is appended to `db.outingHistory` (account-wide list, each entry tagged with `meName`): `{ id, startedAt, endedAt, starter, members = { [name] = { kills, deaths, best } } }`. Deduped by id. Cap 100 entries (oldest dropped).
- **Sealed** like the outing and grudge state (shared `Util` hash). Entries are copied only from the already-validated live state. Bad seal clears history once with a chat line.
- `Core/History.lua`: `History.record(db, finalState, me)`, `History.standings(db, sinceT) -> rows { name, kills, deaths, outings, best }` sorted by kills then fewest deaths.
- **Season:** standings default to "All time"; dropdown All time / Last 30 days / This month. No season resets to manage.
- UI: the Outing section gains **History** (list of past outings: date, duration, guild kills, your rank; click → final board in detail pane) and **Standings** (season leaderboard) views alongside the existing board and Grudges views.
- Per-character outing state stays as is; history is shown for all your characters, each row labelled with the character when you have more than one.

## 5. Live kill feed

**Why:** "Bob killed Goma Sio" on the floating board during outings.

- New signed message on `TOVOUT`: `K|1|<outingId>|<kind>|<enemyName>|<classFile>|<seq>|<signature>` where kind is `k` (I killed) or `d` (killed me). Sent by the actor's own addon at the moment of its credited kill/death. Same signer, guild/home-group auth, sequence/replay rules and ≤255 bytes (truncate enemy name).
- Accepted only for the active outing id from a current member; rate-capped per sender (same cap as tallies); feed lines are display-only and never change scores.
- Floating board shows the last 5 lines under the scoreboard, oldest fading after 60 s: `Bob slew Goma` (kill colour) / `Goma slew Bob` (death colour), class-coloured enemy name. Own events show too.
- Setting: **Show kill feed** (default on) in the board settings group. Feed lines are kept in memory only; the setting is saved.

## Approaches considered

- History: A (local) chosen over B (sharing past outings) — B's finished results are easy to forge and need more traffic.
- Hotspots: new forward counter chosen over ledger-only (ledger caps at 200) and over a full event log (file size).
- Pruning: archive-to-guild totals chosen over plain deletion (would shrink guild stats) and over a user-set cap (YAGNI).
- Kill feed: new K message chosen over extending T (T is a running total; mixing events breaks replay rules).

## Left to the builder

Exact widget placement, text, colours within Theme tokens, and test names.
