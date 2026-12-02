# OpenPeon sound pack support design

Approved 2026-12-02 (user: "support those sound packs so someone could install them themselves"). Extends `2026-12-02-custom-sounds-design.md`.

## Intent

Let players use any OpenPeon / CESP v1.0 pack (https://openpeon.com, spec `PeonPing/openpeon/spec/cesp-v1.md`) for Tome of Vengeance alerts, installed by themselves. We distribute only our own MIT tool and addon code; no third-party audio passes through us.

## Why a converter

WoW addons can't read the filesystem, parse a pack's `openpeon.json`, or play `.wav`. So a pack is converted once, outside the game, into a small WoW addon.

## Converter: `tools/peon2tov/peon2tov.py`

- Python 3, standard library only; `ffmpeg` on PATH required only when the pack has `.wav` files (clear error otherwise).
- Usage: `python3 peon2tov.py <pack-dir> [--out <AddOns-dir>]` (default out: `./build`). Prints where to copy and the "restart the game client fully" note.
- Reads `<pack-dir>/openpeon.json`. Validates required fields (`cesp_version == "1.0"`, `name` matching `^[a-z0-9][a-z0-9_-]*$`, `display_name`, `version`, `categories`). Rejects unsafe paths: absolute, `..`, backslashes, or filename not matching `[a-zA-Z0-9._-]+`. Checks magic bytes (RIFF/WAVE, ID3 or 0xFF sync, OggS), 1 MB per file, and `sha256` when present. Skips bad sounds with a warning; fails only if nothing usable remains.
- Converts `.wav` → `.ogg` (ffmpeg, mono or stereo preserved, quality ~5); copies `.ogg`/`.mp3` as is.
- Writes addon folder `TomeOfVengeance_Peon_<name>/`:
  - `TomeOfVengeance_Peon_<name>.toc`: same `## Interface:` list as the main addon's TOC (read from `TomeOfVengeance/TomeOfVengeance.toc` at tool runtime if found, else a built-in copy), `## Title: Tome of Vengeance – <display_name> (OpenPeon)`, `## OptionalDeps: LibSharedMedia-3.0, TomeOfVengeance`, `## X-License: <license or "unspecified">`, `## X-Source: OpenPeon pack <name> <version>`.
  - `pack.lua` (generated): registers each clip with LibSharedMedia when present (`LSM:Register("sound", "<display_name> · <label>", path)`), and appends a **data-only** entry to the global table `TomeOfVengeancePacks` (`{ name, display_name, license, categories = { [cesp_category] = { { label, path }, ... } } }`).
  - `sounds/` converted files; `LICENSE`/`README.md` copied from the pack when present.
- **Lua generation must be injection-safe:** every manifest-derived string (labels, names, license, paths) is emitted through a single escaping function producing a valid Lua long-safe quoted string (escape `\`, quotes, control chars, newlines; reject NUL). Unit tests cover hostile labels (quotes, `]]`, newlines, `--`, `\`).
- WoW path in Lua: `Interface\\AddOns\\TomeOfVengeance_Peon_<name>\\sounds\\<file>`.

## Addon side

- `TomeOfVengeancePacks` is the one new global (data table written by pack addons; documented in `.luacheckrc` globals). The main addon reads it at `PLAYER_LOGIN` (packs may load in any order) and never executes anything from it; validate each entry's shape and that paths start with `Interface\AddOns\TomeOfVengeance_Peon_`.
- Every sound dropdown gains, per installed pack, a group `<display_name>` with: one item per clip, plus one **"Random: <category>"** item per non-empty CESP category (CESP players pick randomly and avoid immediate repeats; do the same).
- Selection value shape: `{ kind = "peon", pack = <name>, category = <cesp_category> }` or `{ kind = "peon", pack = <name>, path = <path> }`. Missing pack later → fall back to default built-in sound, no error.
- Where `C_UIFileAsset.IsKnownFile` exists, skip clips whose file isn't known.
- Sound packs registered via LSM by other means keep working through the custom-sounds design.

## Docs and rights

- README section "Using OpenPeon sound packs": steps (download a pack, run the tool, copy the folder into `Interface/AddOns`, restart the client, pick sounds in Settings). State clearly: **packs are installed by the player; many contain audio owned by game studios; you are responsible for having the right to use any pack; Tome of Vengeance does not distribute pack audio.**
- `tools/` excluded from release zips (already in the custom sounds design).

## Tests

- `tools/peon2tov/test_peon2tov.py` (unittest): manifest validation, unsafe paths, magic bytes, sha256 mismatch, size limit, Lua escaping with hostile strings, output layout, TOC contents. Generate tiny fixture `.ogg`/`.wav` in the test (or skip wav conversion test if ffmpeg missing). Run in CI next to the Lua checks.
- Addon smoke tests: a stubbed `TomeOfVengeancePacks` entry appears in dropdowns; random category plays a valid clip and avoids repeats; malformed entries/paths ignored; missing pack falls back.

## Non-goals

- Fetching packs from the internet; running peon-ping; shipping any pack audio; auto-mapping CESP categories to Tome events (users choose in Settings).
