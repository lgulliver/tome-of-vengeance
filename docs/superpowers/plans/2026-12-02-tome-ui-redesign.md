# Tome UI Redesign Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the parchment book with Blizzard-style dark panels in an Achievements layout (sidebar, list pane, detail pane with stat tiles).

**Architecture:** `UI/Book.lua` keeps its section API but builds a title bar, a sidebar from registered sections, and two dark inset panes in place of the tab row and parchment pages. New `UI/Widgets.lua` holds shared drawing helpers. Each page file is restyled with those helpers. No data changes.

**Tech Stack:** Lua 5.1 WoW addon; `tests/smoke_ui.lua` with `tests/wow_stub.lua`; luacheck.

**Spec:** `docs/superpowers/specs/2026-12-02-tome-ui-redesign-design.md`. Visual reference: `docs/superpowers/specs/2026-12-02-tome-ui-mockups.html`.

## Global Constraints

- Section API unchanged: `Book.registerSection(id, { label, order, buildIndex(host, db), buildEntry(host, db, key) })`.
- Palette: headings `#ffd100`, body white/light grey, secondary `#9a9a9a`, kills green, deaths red, near-black panels, metallic-grey border, dark insets. Class colours raw from `RAID_CLASS_COLORS`.
- No text under 12 px. Blizzard and flat textures only, no new asset files.
- All smoke profiles (Retail, Classic, Restricted) pass. New globals go in `.luacheckrc`.
- Checks before every commit: `luajit tests/run.lua && luajit tests/syntax.lua && luacheck TomeOfVengeance && luajit tests/smoke_ui.lua`.
- Conventional Commits, no AI attribution trailers.

## Review Focus

1. Missing race icon atlas/coords on a client → row renders without icon, no error. (Task 2 smoke check with atlas API absent.)
2. Long names (e.g. "Benjamin Hammertime-Argent Dawn") → truncated within row, value column still visible. (Task 2 smoke check on label width.)
3. Eight sidebar entries all visible and clickable within the frame height. (Task 1 smoke check.)
4. Empty states (no nemeses, no guilds, locked race) still show their prompt text. (Existing smoke checks kept, Task 3.)
5. Opening a section with a stale key keeps working. (Existing checks kept.)

---

### Task 1: Frame shell, sidebar and theme

**Files:** Modify `TomeOfVengeance/UI/Theme.lua`, `TomeOfVengeance/UI/Book.lua`, `tests/smoke_ui.lua`.

**Interfaces — Produces:**
- `Theme` colour tokens: `Theme.HEADING`, `Theme.TEXT`, `Theme.MUTED`, `Theme.KILL`, `Theme.DEATH`, `Theme.PANEL`, `Theme.INSET`, `Theme.EDGE`. Old parchment tokens may remain only while still referenced; remove them by Task 4.
- `frame.sidebar.entries` (one button per section, `.id`), `frame.leftPage` = list pane host, `frame.rightPage` = detail pane host (same names as today so pages and tests keep working).
- `Book.open(section, key)` highlights the active sidebar entry.

- [ ] Step 1: Update smoke checks: replace the tab checks ("six top section links", "tabs sized to their labels") with `#book.sidebar.entries == <registered count>`, every entry inside frame bounds, and the active entry highlighted after `Book.open(id)`. Run smoke → FAIL.
- [ ] Step 2: Implement the shell in Book.lua: title bar (name left, active title right, close button), sidebar, list pane (~230 px) and detail pane, all scrollable as today. Run all checks → PASS.
- [ ] Step 3: Commit `feat: dark panel Tome shell with section sidebar`.

### Task 2: Widgets plus Races and Classes

**Files:** Create `TomeOfVengeance/UI/Widgets.lua` (TOC after `UI/Theme.lua`, before `UI/Book.lua`, or attach to Book; builder's call). Modify `UI/Book.lua` (`Book.collection`), `tests/smoke_ui.lua`.

**Interfaces — Produces** (on `ns.UI.Widgets` or `Book`; pick one and use it consistently):
- `heading(host, text, y) -> y'`: small uppercase gold heading with hairline divider.
- `tiles(host, y, { { value, label, color }, ... }) -> y'`: 2–4 stat tiles.
- `iconRow(host, y, { icon, name, nameColor, sub, value, onClick, key }) -> row`: row spans the pane, value right-aligned in-row, name truncated.
- `kv(host, y, label, value, muted) -> y'`.
- `badge(parent, text)`: e.g. "NEMESIS".
- `raceIcon(raceFile) -> texture, coords | atlas | nil` and `classIcon(classFile)`: as the spec's fallback chain describes.

- [ ] Step 1: Smoke checks: race rows have an icon when the stub provides an atlas and none (no error) when `C_Texture` is absent; race detail shows tiles with values "28"/"11" for seeded data; long name label width ≤ row width minus value column. Run → FAIL.
- [ ] Step 2: Implement widgets and restyle Races and Classes list and detail to match the mockup's style (header with icon, tiles Slain / Slain by / K/D, progress bar, Titles earned, Most slain). Run all checks → PASS.
- [ ] Step 3: Commit `feat: icon rows and stat tiles for races and classes`.

### Task 3: Nemeses and Guilds

**Files:** Modify `UI/Pages/Nemeses.lua`, `UI/Pages/Guilds.lua`, `tests/smoke_ui.lua`.

- [ ] Step 1: Smoke checks: nemesis detail tiles "You slew" / "Slew you" / "Still owed" (still owed = `max(deaths - kills, 0)`), NEMESIS badge shown on the detail header; guild member that is a nemesis shows the badge; existing empty-state texts unchanged. Run → FAIL.
- [ ] Step 2: Restyle both pages per the mockup (list rows with class-coloured names, sub-line "Race Class · level" or "Realm · N met", in-row `kills / deaths`; detail with header, tiles, "Where" and "Met" groups for Nemeses, members list for Guilds). Run all checks → PASS.
- [ ] Step 3: Commit `feat: restyle nemeses and guilds pages`.

### Task 4: Ledger, Titles, Settings, cleanup and docs

**Files:** Modify `UI/Pages/Ledger.lua`, `UI/Pages/Titles.lua`, `UI/Pages/Settings.lua`, `UI/Theme.lua` (drop unused parchment tokens and `onParchment` if unused), `tests/smoke_ui.lua`, `README.md` (Features wording), `CHANGELOG.md` (Unreleased: "Redesigned the Tome with Blizzard-style panels, a section sidebar, icons and stat tiles").

- [ ] Step 1: Smoke checks kept or updated for ledger rows, titles list and active-title selection, and settings controls (toggles, threshold, sounds, reset) still operable. Run → FAIL where the structure changed.
- [ ] Step 2: Restyle the three pages in the same vocabulary. Ledger rows are icon rows with time, zone, and kill/death colour. Titles get headings per group. Settings controls go on dark insets. Remove dead parchment code. Run all checks → PASS.
- [ ] Step 3: Commit `feat: restyle ledger, titles and settings`.
