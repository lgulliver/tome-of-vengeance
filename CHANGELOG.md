# Changelog

## 0.3.0

- Add an optional **Screenshot on killing blows** setting (Settings → General, off by default). It saves a screenshot to the game's Screenshots folder about 0.3 seconds after each confirmed killing blow, at most one per second. Assists never trigger it.

## 0.2.1

- Track WoW Forever's Skyborne race. Kills and deaths against Skyborne players were saved per foe but never reached the race tally, so the race never unlocked. Skyborne now appears in the Races section on Forever only, and existing saves backfill the tally on first login from foes already recorded.

## 0.2.0

- Killing sprees and outing streaks count killing blows only. On Midnight-engine clients (Retail 12.x, Forever), where assists are recorded as kills, a kill advances a spree only when the battleground scoreboard's killing blows rise within 5 seconds; world PvP and arena kills there still count as kills but never advance a spree. Kills, ledger, titles and outing kill totals are unchanged.

- Fix guild outings ending when you die and release: zoning can briefly report no home group, so the outing now only ends after 10 seconds out of the group while alive. Group roster events and login no longer end an outing on a single reading.

- Organize Settings into General, Sounds, Outing board and Data groups. Centre wrapping checkbox labels, align slider hints, and fix narrow list rows and Outing navigation/summary tiles. Add layout smoke audits across all pages and the floating board.

- Add separate Killing Spree, Rampage, Unstoppable and Godlike sound pickers for personal and guildmate tier-up toasts. Preserve the previous spree choice across all four tiers when upgrading; spree-ended toasts remain silent.

- Replace partial outing history with later final totals after resuming. Count each outing once in standings across local characters, preferring the latest final snapshot and then character name. Skip empty zero-duration legacy results.
- Tolerate integer-second jitter in received outing feeds without accepting same-second bursts. Defer received feed saves until the next tally or logout, and copy only visible player search results.
- Continue login silently when pruning encounters a malformed record.

- Add a signed, display-only outing kill feed: the floating board shows the latest five kills/deaths for 60 seconds, including your own. Board settings include a Show kill feed toggle (default on).

- Save up to 100 sealed outing results across characters, once per outing and character, including timeout, departure and replacement. Add Outing History final boards and Standings for All time, Last 30 days and This month, with participation counts. Invalid history resets with one notice.

- Add Hotspots after Ledger: rank zones by kills/deaths, with detail tiles, subzone tallies and counting dates. Track new encounters beyond the ledger limit; seed existing saves from retained ledger events after duplicate-death cleanup. Keep up to 50 subzones per zone.

- Add per-section search to Nemeses, Guilds and Ledger. Search all recorded foes from Nemeses (up to 100 matches), filter guilds by name/realm and encounters by enemy/zone plus All/Kills/Deaths. Queries clear when the Tome closes; Blizzard search boxes and dropdowns fall back on older clients.

- At login, tidy old one-off foes when more than 2000 are saved, aiming for 1800. Preserve ledger entries, killer/nemesis marks and open grudges; retain pruned foes' guild totals in an archive.

- Add player-installed OpenPeon / CESP 1.0 sound packs: a source-only Python converter validates untrusted manifests, paths, audio signatures and hashes, converts WAV with ffmpeg, and generates separate WoW addons without distributing audio.
- Validate pack data at login, add per-pack clip and random-category choices with no immediate repeats, filter unknown files, and fall back to built-in defaults when packs disappear. Cover converter security, pack validation and UI integration in CI.

- Add five external custom sound slots and optional LibSharedMedia sound-pack choices for all four alert pickers. Filter known files, preview missing-file hints, refresh registered sounds, and fall back to each alert's built-in default when a pack is missing. Preserve existing saved sound keys.
- Load unmodified embedded libraries before addon files, document their licenses, and add a source-only sound-pack template without audio. Verify all five release archives include complete Libs and exclude tools.

- Fix outing join authority, timestamp bounds, equal-sequence replays and reset; seal the whole outing including sprees, replay state and ended IDs, bounded to 20. Retain authenticated local fields when upgrading older seals.
- Cache scoring, time, identity, detection and authorisation APIs at load; preserve recorded kill/death credit before isolated UI refreshes.
- Bound grudge timestamps, gossip and recent tombstone sync; throttle seals and sender alerts, preserve monotonic sequences through resets, and converge revenge across independently created grudges. Speed up arithmetic FNV-1a without changing output.
- Make explicit floating-board toggles work outside outings, update idle duration text without rebuilding pages, and keep nemesis lists from mutating saved records. Clarify integrity guarantees and share Core/UI helpers.

- Add killing spree tiers at 3/5/10/15 recorded kills, local tier toasts and a configurable built-in spree sound. Personal session streak resets on death/reload; best-ever persists and appears on Titles.
- Extend signed outing TALLYs with current streak, best of outing and a bounded, pipe-free killer name. Enforce streak/counter consistency, seal saved spree fields and preserve older sealed outing scores during upgrade. Outing streaks resume with the outing across reload to retain the death-only shared reset rule.
- Add guildmate tier and spree-ended toasts with a per-member five-second cooldown and an opt-out setting, fire texture streak columns with best-of-outing tooltips, and an Outing Best spree tile.

- Fixed deaths counting twice when the client fires its death event twice; existing doubled deaths are removed once on load where the ledger still records them.
- Add persistent guild grudges from outing deaths, cleared by confirmed own kills inside or outside outings. Sync signed grudge/revenge records over the existing home-group outing transport with jitter, gossip suppression, replay rejection and retries; seal saved state independently of personal records and outing scores.
- Add red banner nameplate markers below personal killer/nemesis precedence, creation and revenge toasts, and an Outing Grudges view showing open targets and the last 20 avenged entries. Bound open grudges to 50 and revenge tombstones to 200.
- Cover grudge merges, signatures, payload limits, caps, tombstones, reload integrity, event wiring, sync rate, missing APIs, UI and Forever-style honour confirmation. Count executed smoke profiles dynamically.

- Add revenge nameplate markers: crossed swords for outstanding kills owed and skulls for nemeses, clearing as soon as the score evens. Add a saved, default-on “Mark revenge targets on nameplates” checkbox using the existing Blizzard control fallbacks; apply toggle and threshold changes live.
- Keep marker textures on addon-owned frames anchored beside base nameplates, skip secret GUIDs silently, and tolerate missing nameplate/texture APIs. Cover marker classification, combat refresh, settings, plate reuse/removal and missing APIs with tests.

- Use Blizzard scrollbars on both Tome panes, sound dropdowns, checkboxes, sliders with steppers and red action buttons while keeping the dark panels. Feature-detect templates and APIs, with legacy controls and wheel/cycle/texture fallbacks; preserve live settings and reset confirmation.
- Exercise controls under modern and legacy APIs for Retail, Forever, Era, BC Anniversary and Mists, including missing templates/methods/dependencies and stable pooled rebuilds.

- Hide local and unknown realms in guild/player details, collection names, ledger and outing displays without changing stored identities or guild grouping.
- Move the outing Start/Stop action into the detail header, use matching LIVE/FINAL/NEMESIS pills, compact the outing summary and rows, keep stat labels on one line, and show no MVP until someone has a kill.
- Add minimap right-click access to Outing or the active floating board, with guild/personal tallies and click hints in the tooltip.
- Add saved, live floating-board background opacity (20–100%, default 90%), scale (70–150%, default 100%), position lock (default off), and outing-only visibility (default on).
- Tidy count-column spacing, pooled text sizing, empty row sublines, title wrapping and Settings spacing; keep growing floating-board tallies readable.

- Hardened guild outings with sender-bound message signatures, monotonic and rate-limited tallies, private live state and sealed saved scores.

- Added guild outings: home-party/raid tally sync, live Tome leaderboard, movable floating board, saved final result and optional guild-chat summary.

- Redesigned the Tome with Blizzard-style panels, a section sidebar, icons and stat tiles

- Added Guilds page ranking enemy guilds

## 0.1.3

- On Midnight-engine clients, an engaged enemy's death only counts as a kill once your honorable-kill count rises, so foes who die to someone else without you earning credit are no longer recorded. Kills that award no honor are not recorded.
- Releases now publish to Wago as well as CurseForge and GitHub.

## 0.1.2

- Release packaging only: CurseForge now gets a single file tagged for every client. It rejected the per-client files as duplicates of the Retail one. No addon changes.

## 0.1.1

- Release packaging only: CurseForge uploads now match game versions by patch name and type, so every client's zip is published. No addon changes.

## 0.1.0

First release, for Retail, Forever, Classic Era, Burning Crusade Anniversary and Mists of Pandaria Classic.

- Record every enemy player you slay and every enemy player who slays you, account-wide, with per-character, world, battleground and arena counts.
- Open-book Tome with race and class pages that unlock as you slay foes, class icons and a movable frame.
- Milestone, overall and special titles, with an epithet you can display in the Tome.
- Unlock toasts, nemesis alerts after repeated deaths to the same foe, and built-in WoW sounds.
- Recent encounters ledger and per-nemesis history pages.
- Settings inside the Tome and in the game's AddOns settings, plus a minimap launcher.
- On Midnight-engine clients (Retail 12.x, Forever), where addons cannot read the combat log, kills come from engaged enemies dying and deaths from Blizzard's death recap.
