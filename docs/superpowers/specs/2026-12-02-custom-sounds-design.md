# Custom sounds design

Approved 2026-12-02 (user picked custom slots + LibSharedMedia, with sound packs as separate addons).

## Intent

Let the guild use its own sounds for unlock/title/nemesis/spree/grudge alerts, and let us publish optional sound-pack addons, without shipping audio we don't hold rights to in the main addon.

## Decisions

- **Custom slots:** dropdown entries `Custom 1`–`Custom 5` play `Interface\AddOns\TomeOfVengeance_CustomSounds\customN.ogg` via `PlaySoundFile(path, "Master")`. Folder is outside the main addon so updates don't delete it; it does not need a TOC. Where `C_UIFileAsset.IsKnownFile` exists (confirmed on Forever 2026-12-02), list only slots whose file exists; otherwise list all five. If `PlaySoundFile` reports it won't play, the Settings Play button shows a short inline hint `customN.ogg not found in TomeOfVengeance_CustomSounds`.
- **LibSharedMedia-3.0:** embedded (`Libs/LibStub`, `Libs/CallbackHandler-1.0`, `Libs/LibSharedMedia-3.0`), loaded first in the TOC, `## OptionalDeps: LibSharedMedia-3.0`. Every sound dropdown gains an "Installed packs" group listing `LSM:List("sound")` (excluding LSM's "None"). Listen for `LibSharedMedia_Registered` to refresh. Selection stored as `{ kind = "lsm", name = <name> }`; if the name later disappears, fall back to the default built-in sound without error.
- **Sound packs:** separate addons register clips via LSM (`LSM:Register("sound", "ToV: <Pack> - <Clip>", path)`). Ship a copyable example pack in `tools/TomeOfVengeance_SoundPack_Example/` (TOC, Lua registration, README on folder layout, `.ogg` format, ≤5 s clips, rights requirement, full-client-restart note). Not included in release zips.
- **Settings value shape:** sound settings may be a built-in key (existing), `{ kind = "custom", slot = N }`, or `{ kind = "lsm", name = ... }`. `Store.migrate` keeps existing string values. `Data/Sounds.forKind` / `Compat.playSound` resolve all three.
- **Licensing:** add each library's license file under `Libs/` and a `NOTICE` listing them. LSM is LGPL-2.1 (unmodified, shipped as a separate file); LibStub public domain; CallbackHandler BSD-style. Maintainer to confirm before release.

## Constraints

- Feature-detect `PlaySoundFile`, LibStub and LSM; nothing may error when missing (fallback: built-in sounds only).
- Release packaging (`.github` workflow / package scripts) must include `Libs/` and exclude `tools/`.
- Dropdowns use the existing Blizzard-dropdown-with-fallback code; cycle-button fallback lists all choices too.
- `Core/` stays pure; resolution of sound values to play calls lives in Compat/UI.

## Left to the builder

- Dropdown grouping/labels, hint placement, how LSM is vendored (exact upstream versions noted in NOTICE).
