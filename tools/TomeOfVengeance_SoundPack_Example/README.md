# Example sound pack

Copy this folder into your client's `Interface/AddOns/` beside `TomeOfVengeance/`.
This is a template: **no audio is included**. Supply your own clips before enabling
it; registering missing files can produce LibSharedMedia errors.

```text
Interface/AddOns/
  TomeOfVengeance/
  TomeOfVengeance_SoundPack_Example/
    TomeOfVengeance_SoundPack_Example.toc
    register.lua
    Sounds/
      unlock.ogg       # placeholder: supply this clip
      spree.mp3        # placeholder: supply this clip
```

Use `.ogg` or `.mp3` clips, each at most 5 seconds. You must own the clips or hold
permission to use and redistribute them. Game/movie audio is not automatically
free to share. Keep license and attribution notices with your pack as required.

Edit `register.lua` to match your filenames. Registrations use
`LSM:Register("sound", "ToV: Example - <Clip>", path)`; choose a unique pack name.
If renaming the folder, rename the TOC to match and update all registered paths.
The TOC depends on TomeOfVengeance so its embedded LibSharedMedia loads first;
the Lua safely returns if LibStub or LibSharedMedia is unavailable.

Fully exit and restart the WoW client after adding or changing audio files or
installing the pack. `/reload` does not discover new files reliably. Open
`/tov settings` and select the clip under **Installed packs**, then press **Play**.

This folder is source-only tooling and is excluded from addon release zips.
