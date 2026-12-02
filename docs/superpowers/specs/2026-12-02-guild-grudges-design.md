# Guild grudges design

Approved 2026-12-02. Feature 2 of the post-0.1.3 wave. Builds on guild outings (`2026-12-02-guild-outings-design.md`) and nameplate revenge markers (`2026-11-27-nameplate-revenge-markers-design.md`).

## Intent

For fun and revenge. During guild outings, an enemy player who kills a guildmate becomes a **guild grudge**: marked on every guildmate's nameplates until any guildmate kills them, then "Avenged!" for everyone.

## Decided rules (user)

- Grudges are **created only during outings** and **shared only over the outing channel** (home RAID/PARTY via prefix `TOVOUT`). No GUILD-channel traffic.
- A grudge **persists across outings and sessions until avenged**.

## Rules (proposed and approved)

- **Created** when a guildmate on the active outing (including you) is killed by an enemy player. The victim's addon knows the killer from the existing death detection (`Record.death` path) and broadcasts a signed grudge message.
- **One open grudge per enemy GUID.** A repeat kill by the same enemy updates `victim`, `at` and increments `count`.
- **Avenged** when any guildmate kills that enemy, **with or without an outing running**. Own kills (existing `Record.kill` path, same detection rules) clear locally immediately. Inside an outing the avenged message is broadcast at once ("Avenged Bob!" toast for all). Outside, it's held and sent at the next outing.
- **Avenged wins:** an avenged tombstone closes every open copy for that GUID with `at <= avengedAt`, even across different `createdAt` lineages; later gossip with `at <= avengedAt` is ignored. A newer `at` may reopen even a tombstoned key. A *new* kill by that enemy after avenging creates a fresh grudge (new `createdAt`).
- **Sync on outing:** when you join or start an outing, you broadcast your open grudges and at most 20 tombstones from the last seven days at ≈1 message/s after a random 0–10 s delay. **Gossip suppression:** skip any entry you've already received from someone else during this outing. Receivers merge.
- **Caps:** at most **50 open grudges** (drop oldest by `at`); keep the last **20 avenged** for display and tombstones for the last **200** avenged entries.
- **Authority and integrity:** same as outing tallies. Only accept from guildmates in the home group (`Compat.senderAuth(...).guild`); all messages signed with the outing module's private keyed hash over the actual sender; unknown/malformed/bad-signature messages dropped. New grudges are only accepted while the receiver has an active outing. Synced entries are accepted only during an active outing too. Grudge state is part of saved data and **sealed** like outing tallies; a bad seal clears grudge state once with a chat line.
- **Nameplates:** a third marker kind `"grudge"` (red guild-banner style icon; texture builder's call, present on all clients). Precedence: own `nemesis` > own `killer` > `grudge`. Re-evaluated on grudge create/avenge.
- **Toasts:** `Guild grudge: <Enemy> slew <Victim>` on creation (skip the toast for your own death; your death already shows); `Avenged <Victim>!` with a sound on avenge, crediting `<Avenger>`.

## Protocol additions (prefix `TOVOUT`, VERSION 1, unreleased so format is free)

- `G|1|<enemyGuid>|<createdAt>|<at>|<count>|<victim>|<enemyName>|<classFile>|<seq>|<signature>`
- `A|1|<enemyGuid>|<createdAt>|<avengedAt>|<avenger>|<seq>|<signature>`
- `victim`/`avenger` are `Name-Realm`. Fields must not contain `|`; drop if they do. Keep each message ≤255 bytes; truncate `enemyName` if needed.
- Signature as for S/E/T: the outing module's private keyed FNV-1a (plain arithmetic, no `bit`) over `key|sender|kind|...fields...|seq`. Expose signing/verifying to other Core modules only through the private `ns` (never `_G`).
- Sequence: shares the sender's existing per-outing sequence, or a separate monotonic grudge sequence; builder's call, but receivers must drop replays. Use server seconds × 1000 plus a counter, monotonic across local resets.

## UI

- Tome **Outing** section gains a **Grudges** view (tab within the section or a list block; builder's call within the dark panel style): open grudges list (enemy class-coloured short name, "slew <victim>", relative time, count if >1), then "Avenged" history (last 20: "<enemy> — avenged by <avenger>").
- Realm display follows the existing `Display` rules (home realm hidden).

## Non-goals

- GUILD-channel sync; grudges from deaths outside outings; bounties/rewards; manual add/remove of grudges.

## Constraints

- `Core/` pure (no WoW API). New `Core/Grudges.lua` for state, merge, caps, encode/decode, using the outing signer.
- Feature-detect every WoW API; nothing may error when missing (Forever lacks some APIs, e.g. `bit.tobit`). Tests stub absence.
- Must not break personal tracking, outing scoring, signing or sealing.

## Left to the builder

- Exact icon texture/size; how the Grudges view sits inside the Outing section; whether grudge messages share the tally sequence.

## Review hardening (2026-12-02)

Signatures, saved seals and cached WoW APIs deter casual in-game edits (raw `/run` messages, SavedVariables edits and API overrides). A determined player can port the public hash and forge messages or seals, even in game. Guild/leader checks and timestamp, monotonicity and rate plausibility rules provide the real limit; no tamper-proof guarantee is made.

Received `createdAt`, `at` and `avengedAt` allow at most 300 seconds of future skew and at most 30 days of synced history. Remote grudge/avenge toasts and sounds share a five-second per-sender cooldown. Seal dirty state at most every ten seconds and on logout; hearing unchanged gossip does not immediately save or refresh UI. Bound session gossip keys to 1000.
