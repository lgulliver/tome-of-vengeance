# Tome of Vengeance

Remember every enemy player you've slain and every foe who slew you, in a PvP journal.

## Features

- Blizzard-style dark panels with a section sidebar, race and class icons, and clear stat tiles.

- Account-wide enemy history with per-character, world, battleground and arena counts.
- Race and class pages that unlock as you slay foes.
- Milestone titles, unlock toasts and built-in WoW sounds.
- Nemesis alerts and a recent encounters ledger. Search Nemeses to find any recorded foe (up to 100 matches); search guild names/realms and ledger enemy names/zones, with All/Kills/Deaths filtering. Searches ignore case, match literal text and clear when the Tome closes.
- Revenge markers beside hostile player nameplates: crossed swords while you owe a kill, skulls for nemeses; clear when the score is even.
- Hotspots page ranks zones by total encounters, with kill/death/ratio tiles, subzone tallies and a counting date. Existing saves start from retained ledger events; new counters persist beyond the 200-event ledger. Each zone keeps up to 50 subzones, dropping the least active on overflow.
- Guilds page ranking enemy guilds by encounters, with totals, context breakdowns and members met.
- Movable Tome window, minimap launcher and settings inside the Tome.
- Guild outings with a live leaderboard, movable top-five board and saved last result.
- Persistent guild grudges created during outings, shared revenge markers, avenged history and toasts.
- Killing sprees at 3/5/10/15 kills, signed guild outing announcements, streak columns and a saved personal best.

## Screenshots

Screenshots will be added after in-game verification on supported clients.

## Install

Download the zip matching your client, extract it, then copy the `TomeOfVengeance/` folder into the directory below. The TOC must sit directly inside that folder. Restart the client or enable the addon at character selection.

| Client | Release asset suffix | AddOns directory under World of Warcraft |
|--------|----------------------|------------------------------------------|
| Retail | `.zip` (no client suffix) | `_retail_/Interface/AddOns/` |
| Forever | `-forever.zip` | `_forever_/Interface/AddOns/` |
| Classic Era / Hardcore | `-classic.zip` | `_classic_era_/Interface/AddOns/` |
| Burning Crusade Anniversary | `-bc.zip` | `_anniversary_/Interface/AddOns/` |
| Mists of Pandaria Classic | `-mists.zip` | `_classic_/Interface/AddOns/` |

If your launcher uses a different installation location, open that client's installation folder and use its `Interface/AddOns/` directory.

## Usage

| Command | Action |
|---------|--------|
| `/tov` | Toggle the Tome |
| `/tov settings` | Open settings |
| `/tov outing` | Toggle the floating outing board |
| `/tov outing start` | Start a guild outing as home-group leader or raid assistant |
| `/tov outing stop` | Stop the outing as home-group leader or raid assistant |
| `/tov reset` | Ask for confirmation before erasing the Tome |
| `/tov debug` | Print client flavour, expansion, kill/death data source and record counts |

The `/tome` alias is dropped because [DungeonTome](https://www.curseforge.com/wow/addons/dungeontome-forever) and [Chronicle Tome](https://www.curseforge.com/wow/addons/chronicle-tome) already document it. CurseForge and Wago slash-clash searches on 2026-11-07 found no documented `/tov` conflict; search indexing is incomplete.

The minimap button opens or closes the Tome on left-click. Right-click opens the Outing section when no outing is active, or toggles the floating board during an outing. While active, its tooltip shows guild and personal kills/deaths, plus both click hints.

## Guild outings

Gather guildmates in one home party or raid. A guildmate who leads the group (or is a raid assistant) starts the outing from the Tome's Outing section or `/tov outing start`. Members running the addon join automatically when they receive a start or tally. Pugs are ignored.

Each member broadcasts their own running kills and deaths, using the same recording rules as personal tracking. The Tome shows totals, duration, MVP and the full leaderboard; the floating board shows the top five plus your row. Drag it to save its position when unlocked. Its close button hides it for the current outing; a new outing shows it again. “Show outing board” in settings controls automatic display. Start/Stop sits at the top right of the Tome's outing detail pane; the list pane shows the current or last outing summary. MVP stays “—” until someone records a kill.

The floating board also shows the last five outing kill/death events, with class-coloured enemy names, fading out after 60 seconds. This signed feed is display-only; scores, grudges and sprees use their existing recording paths. **Show kill feed** in the floating-board settings hides these lines (default on). Feed sends use the home-group transport and two-second pacing; receivers allow one-second gaps for integer-clock jitter and reject same-second bursts; lost or blocked events are not replayed by heartbeats.

The Tome panes show Blizzard scrollbars when content overflows and support the mouse wheel. Settings lists General, Sounds, Outing board and Data groups on the left, with the selected group’s controls on the right. General opens by default; Data shows saved record counts and Erase the Tome. Settings uses Blizzard checkboxes, sliders and sound dropdowns, with a Play button beside each sound. Controls select modern or legacy Blizzard templates by availability, falling back to wheel scrolling, sound cycling and textured controls when unavailable. Erase the Tome still asks for confirmation.

“Mark revenge targets on nameplates” in Settings is on by default and applies immediately. Markers anchor beside Blizzard's base plate and may sit approximately with replacement nameplate addons. Plates with secret GUIDs are silently skipped on Midnight-engine clients (Retail 12.x and Forever), so markers may be absent in battlegrounds and arenas. Missing nameplate or texture APIs disable affected markers safely.

The dark Settings page includes saved floating-board preferences, applied immediately:

- Background opacity: 20–100%, default 90%. Text remains fully opaque.
- Board scale: 70–150%, default 100%.
- Lock position: off by default; prevents dragging when enabled.
- Show board only during outing: on by default. Turn it off to view the final floating card after Stop; the last result always remains in the Tome. This filter also applies to manual board toggles.

Realm labels disappear for your own realm and missing/unknown realms, including names on the leaderboard. Foreign realms remain visible where shown. Stored identities, guild grouping by guild plus realm, and outing message identities retain full realm information.

An authorized Stop keeps the final result and prevents that outing from restarting through stale messages. Leaving the home group ends your local participation after 10 seconds out of it; dying, releasing and loading screens never end an outing; rejoining the same running outing keeps your tally. An outing also ends after 30 minutes without another member's traffic. Reloading retains your active tally and resumes broadcasts while grouped. Participation belongs to each character, so logging an alt does not reuse the previous character’s score.

Open **Outing → History** for up to 100 saved final boards across your characters, with date, duration, guild tally and your rank. Character labels appear when history covers multiple characters. Each outing is recorded once per character on stop, timeout, departure or replacement, including ended outings restored on reload. Later endings replace partial results from a resumed outing; empty zero-duration results are skipped. History has its own integrity seal; invalid history clears with one chat notice. **Standings** counts each outing ID once across local characters, choosing the latest ending and then the alphabetically first character name on ties. It totals recorded participation, shows “from N outings”, and filters by **All time** (default), **Last 30 days** or **This month**, using outing start dates. Results cover outings recorded locally.

Outing messages use only home PARTY/RAID channels. Joining from a tally requires its sender to be the named starter or the starter to be a current guild leader/assistant in the home group. Start times must fall between 12 hours ago and five minutes ahead. Explicit `/tov outing` toggles the floating board even outside an outing; `/tov reset` clears outing state too. Instance kills still count locally; blocked sends are dropped, and full tallies retry on the 30-second heartbeat. While an instance group shadows home roster units, incoming outing traffic and assistant controls wait until return; the home leader can still manage locally. Client API availability and restrictions need in-game verification on each supported client.

“Post outing summary to guild chat” defaults off. When enabled, only the member pressing Stop posts one line with totals, duration and top scorer. No other outing traffic uses guild chat. Stop flushes your final tally before ending; transport-rejected final tally/Stop messages retry every 30 seconds while you remain in the home group.

### Killing sprees

Killing blows build your personal session streak; a recorded death resets it. Reloading or logging out starts a fresh personal streak. Titles shows your account-wide best spree ever. Tiers are **Killing Spree** (3), **Rampage** (5), **Unstoppable** (10) and **Godlike** (15). Entering a tier shows a local toast and plays that tier's selected sound; the existing Alert sounds toggle controls playback. Settings has a separate picker for each tier, including built-in, custom, LibSharedMedia and OpenPeon choices. Upgrading copies your previous spree sound to all four tiers; fresh saves use Raid warning. On Midnight-engine clients a kill only counts towards a spree once your battleground scoreboard killing blows rise within 5 seconds of it; world PvP and arena kills there are still recorded but never advance a spree.

During an outing, a separate outing streak starts at zero, stays within your outing kills, and resets on a recorded death. Signed tallies carry current streak, best of outing and the last killer. Guildmates see tier and spree-ended toasts, limited to one per member per five seconds. Guildmate tier-up toasts use the matching tier sound; spree-ended toasts stay silent. Your own broadcasts never duplicate your local tier toast. Turn off **Announce guildmates' sprees** to hide remote spree toasts while keeping the board columns. No extra addon messages or guild-chat announcements are sent.

Both boards show a fire texture column; hover a row for that member's best of outing. The Outing page adds a **Best spree** tile. Outing streaks and bests survive reload with the sealed outing score; this preserves the rule that a shared streak can reset only when recorded deaths increase. Personal session streak still resets on reload. Existing sealed outings retain authenticated local counters and spree fields during upgrade; old unsigned remote board metadata is discarded and repaired by fresh tallies.

## Guild grudges

An enemy who kills you during an active outing becomes a guild grudge. Repeat deaths update the latest victim, time and count. Grudges persist across outings and reloads until a guildmate records a kill against that enemy. Your own kill clears the grudge immediately, even outside an outing; that revenge is saved and shared at the next outing. Kill confirmation follows the same rules as personal tracking.

**Screenshot on killing blows** in Settings (off by default) saves a screenshot to the game's Screenshots folder, about 0.3 s after each confirmed killing blow, at most one per second. Assists never trigger it.

Open **Outing → View grudges** for open enemies, their latest victims and repeat counts, followed by the last 20 avenged entries. **View outing** returns to the leaderboard. Hostile nameplates use a red banner for guild grudges; your own nemesis skull or killer swords take precedence. New shared grudges show a toast, except for your own death. Revenge shows “Avenged <victim>!” and credits the avenger, with sound when enabled. If a revenge arrives before the matching grudge, its packet has no victim/name: the toast says “Avenged!” and the history uses the enemy GUID until matching metadata is available.

Grudge messages use the outing's signed home PARTY/RAID transport and accept only guildmates in that group during an active outing. Joining, starting or resuming syncs saved open grudges and at most 20 tombstones from the last seven days after a random 0–10 second delay, at roughly one message per second. Entries already heard during that outing are skipped; blocked sends retry through the existing ticker. Live changes bypass the initial delay, and revenge during an outing sends immediately. No grudge traffic uses GUILD or INSTANCE_CHAT.

Saved grudge state has its own integrity seal and stays separate from live state. A failed seal clears grudges with one chat notice and preserves personal records and outing scores. Keep at most 50 open grudges (oldest updated dropped), 20 avenged display entries and 200 recent revenge tombstones. Tombstones prevent a retained grudge generation from reopening through stale gossip; a later death creates a fresh generation. Concurrent copies merge without adding gossip counts together. Revenge closes all known older open copies for that enemy, even when their creation timestamps differ. Received timestamps tolerate five minutes of clock skew and synced history up to 30 days old. Remote grudge/revenge alerts share a five-second cooldown per sender. Dirty grudge state is sealed at most once per ten seconds and always on logout.


## How kills and deaths are counted

Only your killing blow counts, including blows from your own pet or guardian. Group members' killing blows, NPCs, enemy pets and duels do not count.

Your killer is the last hostile player to damage you within 12 seconds before death. Without a qualifying attacker, no PvP death is recorded.

Midnight-engine clients (Retail 12.x and Forever) block addons from the combat log, so there kills and deaths come from other sources. A kill is any hostile player you targeted, moused over or saw on a nameplate in the last 15 seconds who then dies, provided your honorable-kill count rises with it. Assists count too, but kills that award no honor do not. Sprees and outing streaks use only battleground scoreboard killing blows. Your killer is the last hostile player in Blizzard's death recap.

Enemy records are keyed by GUID. Race and class totals receive credit only once that identity is known; later discovery does not retroactively credit earlier kills or deaths. Account history is shared across characters, with per-character breakdowns. The ledger keeps the latest 200 events.

At login, more than 2000 saved foes triggers pruning toward 1800. Only foes with at most one kill/death combined and last seen more than 90 days ago qualify. Ledger references, killer/nemesis marks and open grudges protect foes. Overall totals, race/class counts and titles stay unchanged; archived guild totals remain, without individual member records. A chat line reports how many foes were tidied.

Guild totals only include foes whose guild was seen. Older history and foes whose guild was never captured are not backfilled.

Classic and Forever show races from opposing factions the account has played, plus playable neutral races. Retail shows all playable races.

## Limitations

- Signatures, saved seals and cached WoW APIs deter casual in-game edits: raw `/run` messages, SavedVariables edits and API overrides. A determined player can port the public hash and forge signed messages or seals, even in game. Guild/leader checks, timestamp bounds, monotonic counters and rate plausibility rules provide the real limit; this is not tamper-proof anti-cheat.
- Retail arena and rated-battleground tracking is best-effort. Restricted or secret combat-log events are skipped.
- Titles are addon-only; they do not grant Blizzard character titles. Title text is English in v1.
- Death attribution uses the last qualifying attacker, not a replay of the fight.
- Classic release metadata still needs the checks listed in [CONTRIBUTING.md](CONTRIBUTING.md).

## Development

See [CONTRIBUTING.md](CONTRIBUTING.md) for checks, packaging and release configuration. Released under the [MIT licence](LICENSE).

## Using OpenPeon sound packs

1. Download and extract an OpenPeon / CESP v1.0 pack from [OpenPeon](https://openpeon.com). Its root must contain `openpeon.json`.
2. Get this repository's source and run the converter with Python 3.9 or newer:

   ```sh
   python3 tools/peon2tov/peon2tov.py /path/to/extracted-pack --out ./build
   ```

   Install `ffmpeg` on PATH if the pack contains `.wav` files. `.mp3` and `.ogg` files need no extra tools. `--out` defaults to `./build`; it may also point directly to your client's `Interface/AddOns` directory. Existing pack folders are never overwritten: move or remove the old folder yourself before converting an update.
3. Copy the generated `TomeOfVengeance_Peon_<name>/` folder into your client's `Interface/AddOns/` directory, alongside `TomeOfVengeance/`. Keep each TOC directly inside its addon folder.
4. **Restart the game client fully.** `/reload` cannot discover newly installed addon files.
5. Open `/tov settings`. Each pack has its own group in every sound picker. Choose a clip or `Random: <category>`; random choices avoid immediate repeats when multiple clips exist. Categories are not assigned to alerts automatically. The Play button previews your choice.

The converter checks CESP 1.0 metadata, relative paths, file signatures, the 1 MB per-file limit and SHA-256 hashes when supplied. Invalid clips and unknown categories produce warnings; no usable clips means conversion fails. WAV files become Ogg Vorbis; MP3 and Ogg files are copied. Pack `LICENSE` and `README.md` files are retained when safe. The generated TOC uses this source checkout's interface list, with a built-in fallback when the tool is copied elsewhere.

At login, Tome accepts up to 50 pack entries and examines up to 500 clips total. It rejects malformed data, control text and unsafe paths; unavailable files are hidden where the client supports file checks. Removing a pack restores the alert's built-in default. LibSharedMedia registrations remain available through the existing Installed packs group.

**Packs are installed by the player; many contain audio owned by game studios; you are responsible for having the right to use any pack; Tome of Vengeance does not distribute pack audio.**

The converter ships in repository source under `tools/`, excluded from addon release zips. It does not download packs or run peon-ping.

## Custom sounds

Open `/tov settings` and select **Sounds** to choose and preview unlock, title, nemesis and each of the four spree tier sounds.
Existing built-in choices remain saved. Each picker offers **Built-in**, **Custom**
and **Installed packs** groups when available; clients without dropdown support
cycle through the same choices.

Create `Interface/AddOns/TomeOfVengeance_CustomSounds/` beside the main addon and
place `custom1.ogg` through `custom5.ogg` there. No TOC is needed. This separate
folder survives main-addon updates. Use clips at most 5 seconds long that you
have rights to use. Fully exit and restart the client after adding or changing
files; `/reload` is insufficient. Where the client can check file existence,
only existing slots appear; otherwise all five appear. **Play** shows an inline
missing-file hint if a custom clip cannot play. Playback uses the Master channel.
Clients without `PlaySoundFile` offer built-in sounds only.

## Sound packs

Separate sound-pack addons register `.ogg` or `.mp3` files with LibSharedMedia-3.0
and appear under **Installed packs**. Install packs beside TomeOfVengeance, fully
restart the client, then choose and preview a clip in settings. New sound
registrations refresh the pickers. If a selected pack name disappears, that alert
uses its default built-in sound; its saved selection is retained for reinstall.
Missing LibSharedMedia leaves built-in and supported custom-slot sounds usable.

Copy [the example pack](tools/TomeOfVengeance_SoundPack_Example/README.md) to create
a pack. It contains placeholder filenames, no audio. Only distribute clips you
own or have permission to redistribute, and keep clips at most 5 seconds long.
Example tools are excluded from release zips.

Embedded LibSharedMedia-3.0 is LGPL-2.1 and shipped as a separate, unmodified
library; LibStub and CallbackHandler have their own licenses. See
[Libs/NOTICE.md](TomeOfVengeance/Libs/NOTICE.md) for versions, sources and license
information. Tome of Vengeance's own code remains MIT licensed.
