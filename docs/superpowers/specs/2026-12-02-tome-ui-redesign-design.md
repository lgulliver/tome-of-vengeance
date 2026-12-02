# Tome UI redesign design

Approved 2026-12-02. Mockups: `2026-12-02-tome-ui-mockups.html` (chosen screens) and `2026-12-02-tome-ui-layout-options.html` (options A/B/C; A chosen). Open them in a browser.

## Intent

The user finds the Tome hard to read and "a bit naff": in-game screenshots show pages that are mostly empty parchment, flat "Label: value" text with no hierarchy, tiny low-contrast tabs, no race icons, and counts far from their names. Replace the parchment book with Blizzard-style dark panels in an Achievements-window layout.

## Goals

- **Layout A:** title bar (addon name left, active title right, close button), then three columns:
  - **Sidebar** (~110 px): one entry per section, gold text, active entry highlighted (gold wash, white text). Replaces the tab row and scales to 8+ sections (Races, Classes, Nemeses, Guilds, Ledger, Titles, Outing, Settings).
  - **List pane** (~230 px): the section's index (`buildIndex`).
  - **Detail pane** (rest): the section's entry (`buildEntry`).
- **Dark palette:** near-black panels with a metallic-grey border and dark inset panes. Headings in WoW gold `#ffd100`, body text white or light grey, secondary text grey `#9a9a9a`. Kills green, deaths red.
- **Class colours used as-is** (RAID_CLASS_COLORS) on names. `Theme.onParchment` is no longer used for them.
- **Icons:** race and class icons on list rows and detail headers. Locked entries show a dimmed `?` placeholder.
- **Stat tiles:** each detail page leads with 2–4 tiles (big number + small uppercase label), e.g. Slain / Slain by / K/D, or You slew / Slew you / Still owed on Nemeses.
- **Grouped sections** under small uppercase gold headings with a hairline divider ("Where", "Met", "Most slain", "Members met", "Titles earned").
- **Right-aligned numbers sit in the row with their name** (the row spans the pane), not at the far edge of a wide page.
- **Every existing section restyled:** Races, Classes, Nemeses, Guilds, Ledger, Titles, Settings. The screens in the mockup are the reference for Races, Nemeses and Guilds; Ledger, Titles and Settings follow the same vocabulary.
- **Nemesis badge** next to nemesis names wherever players are listed (Nemeses detail header, Guilds members).

## Non-goals

- The Outing section and floating board. Those are built in the guild outings work on top of this layout, using the helpers it adds.
- Toast restyle. Toasts are already dark. Only align colour tokens if trivial.
- New data or saved-variable changes.
- Custom texture assets. Use Blizzard textures, flat colour textures and existing media only.

## Anti-goals

- Losing any information the current pages show.
- Text below 12 px or grey-on-grey contrast.
- Breaking the section API, which other features (Guilds, Outing) build on.

## Approaches

- **A: Achievements style. Sidebar sections, list pane, detail pane with stat tiles (chosen).** Has room for 8+ sections, and the tiles fix the hierarchy problem.
- B: Classic Blizzard frame with bottom tabs and two panes. Smallest change, but eight tabs is cramped.
- C: Collection grid of icon cards. Good for unlock progress, but the detail needs a click and it doesn't fit Nemeses, Ledger or Settings.
- A richer parchment book was rejected by the user in favour of Blizzard-style panels.

## Decided structure

- Keep `Book.registerSection(id, { label, order, buildIndex(host, db), buildEntry(host, db, key) })` unchanged. `buildIndex` renders into the list pane and `buildEntry` into the detail pane. The sidebar is built from registered sections sorted by `order`, as tabs are today.
- Add shared helpers to `Book` (names are the builder's call) for: section heading with divider, stat tiles row, icon row (icon + name + subline + right-aligned value), key/value line, nemesis badge, race/class icon lookup.
- Race icons: prefer a Retail atlas (e.g. `raceicon-<race>-male`, checked via `C_Texture.GetAtlasInfo`), then `RACE_ICON_TCOORDS` on the Classic race-icon texture, then no icon. Never error when an icon is missing.
- Frame stays movable with saved position, ESC closes it, and the active title shows in the title bar.

## Constraints

- CONTRIBUTING applies: Lua 5.1, `local _, ns = ...`, new WoW globals added to `.luacheckrc`, README/CHANGELOG updated.
- `tests/smoke_ui.lua` must be updated to the new structure (sidebar entries instead of tabs, pane names) and keep its coverage, including all three smoke profiles (Retail, Classic, Restricted).
- Must work on every client the TOC targets. Guard any API missing on some clients.

## Left to the builder

- Exact pixel sizes, spacing, border texture choice and frame size, within the mockup's look.
- Helper names and file split. A new `UI/Widgets.lua` is fine.
- Ledger, Titles and Settings layouts, in the same style.
