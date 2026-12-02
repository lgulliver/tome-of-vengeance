# Killing sprees design

Approved 2026-12-02. Feature 3 of the post-0.1.3 wave. Builds on guild outings and guild grudges.

## Intent

For fun on guild nights: streak announcements and a spree column so the guild can see who's on fire and laugh when a spree gets ended.

## Rules

- **Streak** = kills since your last death, from the existing `Record.kill` / `Record.death` paths (same detection, so assists count on Midnight clients). Death resets to 0. Logout/reload resets to 0 (streak is session-only; not persisted). **Best streak ever** is persisted in `db` (new field via `Store.migrate` defaults) and shown on the Titles page near the epithet.
- **Tiers:** 3 `Killing Spree`, 5 `Rampage`, 10 `Unstoppable`, 15 `Godlike`. Crossing into a new tier shows a toast and plays the spree sound (new picker "spree" in Settings sounds, choices from built-in SOUNDKIT like the others; add to `Data/Sounds.lua`).
- **Outing announce (user decision):** during an active outing, your current streak and best-of-outing ride in the existing signed TALLY. Every member's addon:
  - toasts `<Name> is on a <Tier>! (<n>)` when a member's announced streak enters a new tier;
  - toasts `<Name>'s <Tier> was ended by <Killer>` when a member whose streak was ≥3 announces streak 0 after a death. The killer name comes from that member's death detection and travels in the TALLY (new optional field, `|`-free, truncated so the message stays ≤255 bytes);
  - your own tier toast stays local (no duplicate from your own broadcast).
- **Board:** Outing leaderboard and floating board gain a 🔥 streak column (current; best-of-outing in a tooltip). Use a texture or text that exists on all clients if the emoji glyph doesn't render in WoW fonts (it won't: use a small fire icon texture, e.g. `Interface\Icons\Spell_Fire_Fire`, or text "Streak"). Outing page gains a "Best spree" tile (name + n).
- **Setting:** "Announce guildmates' sprees" (default on). Off drops remote spree toasts; columns stay.
- **Anti-spam:** toasts only on tier changes and spree-ended, max one remote spree toast per member per 5 s.

## Integrity

- Streak fields are covered by the TALLY signature and the saved seal (best-of-outing is part of outing state). Rate rule: announced streak may only rise when kills rise, and never exceeds that member's outing kills; violating tallies are dropped. Streak may drop to 0 only when deaths rose in the same tally.

## Approaches

1. **Extend the signed TALLY (chosen):** no new traffic, one rate rule set.
2. Separate spree messages: more traffic, a second rate limit, no gain. Rejected.

## Constraints

- `Core/` pure. Streak/tier logic in a Core module (e.g. `Core/Sprees.lua`) with unit tests.
- Feature-detect every WoW API; never error when missing (Forever lacks some APIs, e.g. `bit.tobit`). No `bit` beyond band/bor/bxor.
- Must not break personal tracking, outing scoring/signing/sealing, or grudges.

## Left to the builder

- Icon choice, column width, exact toast wording beyond the above, where best-ever shows on the Titles page.
