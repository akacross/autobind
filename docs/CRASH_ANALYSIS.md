# Crash analysis

Crash triage moved to its own repo: **https://gitlab.com/akacross/crashtriage**
(local clone: `/mnt/data/Projects/crashtriage`).

It holds the raw dumps, the findings for each, a tool that names the faulting
module from a SA-MP crash report despite ASLR, and a catalogue to check *before*
working a new one.

## Where the old content went

The four families this file used to track, plus the two worked since:

| was | now | resolved to |
| --- | --- | --- |
| Crashes #1-#5, HQ dispatch | `reports/2026-07-18-hq-dispatch/` | `lua51.dll+0x4C713` |
| Crash #6, render-time fault | `reports/2026-07-19-samp-textdraw/` | `samp.dll+0xF6E3` |
| Crashes #7-#9, D3DX render | `reports/2026-07-22-d3dx-render/` | `d3dx9_43.dll+0x1C77F1` |
| Crash #10, open.mp spawn | `reports/2026-07-31-ompclient-spawn/` | `omp-client.dll+0xC463E` |
| - | `reports/2026-08-31-wolly-startup/` | `modloader.asi+0xA34E` |
| - | `reports/2026-08-31-wolly-present/` | unidentified, not reproducing |

**Two conclusions changed when the dumps were re-checked against the binaries**,
so prefer the repo over anything remembered from this file:

- The HQ dispatch fault is a `strlen` loop reading through a **null C string** -
  `ffi.string(NULL)` from the unguarded player-pool scan. The competing
  colour-path theory does not fit the machine code. `lua51.dll` was the right
  module; the mechanism is now confirmed rather than theorised.
- Crash #6's `0x03F20000` was never an unidentified module. That is the crash
  report's own **samp.dll base**, so the fault was inside SA-MP the whole time,
  called from `modloader.asi`.

The full history remains in this repo's git log if you need the superseded
reasoning.

## What still lives here

Nothing about crash triage. Two mod-side conventions that came out of it are
documented with the crash that motivated them, in
`reports/2026-07-22-d3dx-render/FINDINGS.md`:

- **Render callbacks are gated on terminate** - this is the "step 0" that the
  `terminating` flag comments in `autobind.lua`, `hud.lua`, `fastmap.lua`,
  `wanted.lua`, `driving.lua`, `reports.lua`, `autofps.lua`, `autologin.lua`,
  `vstorage.lua` and `snipertoys.lua` refer to. Every script in the root that
  draws carries a file-local `terminating` flag, set as the *first* statement of
  `onScriptTerminate` and checked in the render condition, so nothing draws while
  the D3D device is being released on `/q`. Verify the flag is a real upvalue
  with `luajit -bl <script> | grep 'G\(GET\|SET\).*"terminating"'` - it must
  print nothing, or the gate silently does nothing.
- **Player ids go through the `utils.lua` chokepoint** -
  `isValidPlayerId` / `resolvePlayerId` / `safeGetPlayerColor` - because `-1` is
  truthy in Lua and walks straight through `if playerId then` into a pool index
  of `[-1]`.

## Sending a new crash report for triage

Ask for the raw report text **verbatim** - never a summary, and never a tidied
copy; a dropped line loses a stack slot. Then ask for a zip of every loose
`.asi` and `.dll` in their GTA folder. Byte matching cannot bridge a version
difference, so their own binaries are the whole game.
