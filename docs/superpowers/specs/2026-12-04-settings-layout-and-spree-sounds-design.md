# Settings layout, layout checks and per-tier spree sounds

Approved 2026-12-04 after an in-game screenshot of Settings showed: checkbox labels sitting below their boxes, labels truncated in the narrow list pane, the threshold hint clipped, and a lopsided layout.

## 1. Per-tier spree sounds

- Replace the single `spree` sound with one per tier: `spree3` (Killing Spree), `spree5` (Rampage), `spree10` (Unstoppable), `spree15` (Godlike).
- Each tier offers the same choices as today's spree list (built-in, custom slots, LSM, OpenPeon packs).
- Migration (Store version 4): an existing `settings.sounds.spree` choice is copied to all four tiers, then `spree` is removed. Fresh saves default every tier to `RAID_WARNING`.
- Your own tier-up toast and a guildmate's tier-up toast play that tier's sound. "Spree ended" stays silent.

## 2. Settings layout

Settings works like the other sections: the left pane lists groups and the right pane shows the selected group's controls at full width.

- **General:** nemesis alerts, alert sounds, minimap button, nameplate markers, announce guildmates' sprees, nemesis threshold slider with its range hint.
- **Sounds:** a picker and Play button for unlock, title and nemesis, plus the four spree tiers.
- **Outing board:** show outing board, show only during an outing, background opacity, board scale, lock position, show kill feed, post outing summary to guild chat.
- **Data:** saved foe, guild and outing counts, and "Erase the Tome".
- General is the default group. The left pane highlights the selected group.
- Checkbox rows: the label is vertically centred on the box and wraps to at most two lines. Row height grows to fit. Slider label, slider and hint share one left edge.
- The Blizzard Settings panel launcher is unchanged.

## 3. Automated layout checks

A smoke-test layout audit runs on every Tome section (index and entry panes, including empty and populated states) and on the floating board. It fails when:

- a FontString's estimated text width exceeds its width without wrapping, or wrapped text needs more lines than its height allows (truncation);
- a checkbox label's vertical centre is more than 2px off its box's centre;
- two visible interactive controls (buttons, checkboxes, sliders, dropdowns, edit boxes) overlap;
- a visible element extends outside its pane horizontally, or below the scroll child's height.

The stub estimates text width from character count and font size. The audit resolves anchors well enough for the TOPLEFT/TOPRIGHT/LEFT/RIGHT/CENTER patterns the addon uses. Any page the audit flags is fixed.

## Left to the builder

Exact spacing and the text-width estimate constant (keep it conservative, so real truncation is caught).
