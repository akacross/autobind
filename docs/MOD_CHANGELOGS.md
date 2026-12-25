# Mod changelogs

This workspace contains several MoonLoader mods. Autobind has the detailed
release history in [CHANGELOG.md](../CHANGELOG.md) and the in-game
[JSON changelog](../changelog.json). The other mods currently share the
workspace's runtime and do not have separate release-history files, so this
page records the current version inventory and shared changes without inventing
per-mod version bumps.

## 2026-12-25: runtime 1.5.0 and every mod on it runs in ReSAMP (not yet released)

One tree now serves both games. `akacross.platform` (new, 0.3.0) says which
one the mods run in; on 64-bit the libraries live in `lib64` and the release
files are `update64.json` and `lib64/<mod>/manifest.lua` ([RELEASE.md](../RELEASE.md)).
`akacross.deps` 0.14.0 and `akacross.updater` 0.7.0 refuse the other game's
manifests and DLLs. A shared file that several mods miss at once is staged per
script, so their repairs no longer clash. `imgui_funcs.loadFontIcons` keeps
its range table until the atlas is built, which was what turned icons into
question marks. The api stays 2.

Versions: autobind 1.8.32b83, autologin 0.3.13, badge 0.4.14, driving 0.1.20,
fastmap 0.2.16, hitinformer 2.1.7, hud 1.4.60, keybinds 0.2.11, Script-Helper
1.15, sensitivity 0.5.9, sprint 1.4, vstorage 0.1.15 and wanted 0.2.15 here;
radio 2.2.8, autofps 0.5.9 and snipertoys 0.2.2 in their own clones. They need
runtime 1.5.0, so it ships first. camera did not change.

**sprint 1.4.** The move speed is read through `akacross.platform`, so sprint
runs in ReSAMP as well. On 32-bit it is the same address as before.

## 2026-11-29 releases: runtime 1.3.0 and every mod on the 1.93.1 API

Runtime 1.3.0 ships `akacross.net` (net.dll: static libcurl over Schannel,
then LuaSocket lanes, then `downloadUrlToFile`) under `downloads` 1.2.0, and
`mimgui/compat193`, which runs code written for the Dear ImGui 1.93.1 API on
the 1.72 and 1.92.8 builds. The 1.93.1 build itself (`mimgui/v1_93_1`) ships
as a third choice in `mimgui/settings.lua`; the default stays 1.72. The 1.92.8 cdefs
pack `ImGuiBoxSelectState.KeyMods` as MS bitfields now, so later
`ImGuiContext` fields line up.

Released on it, each with its UI code ported to the 1.93.1 API:
autobind 1.8.32b78 (error reports through `akacross.net`, feature scan and
deathtrace without per-frame allocation), autologin 0.3.9, badge 0.4.11
(the label redraws only when it changes), driving 0.1.16, fastmap 0.2.12
(the minimap holds unless a 3D GPS route draws), hitinformer 2.1.4, hud
1.4.57, keybinds 0.2.7, Script-Helper 1.12, sensitivity 0.5.6, radio 2.2.6,
vstorage 0.1.12 and wanted 0.2.12.

## fixes 0.27.6, and the work on top of it (2026-11-24)

`fixes.lua` is `script_version("0.27.6")`. There is no 0.26.2 through 0.26.7
in this tree: 0.26.1 is followed by 0.27.0. The four commits after 0.27.6 are
not a new version yet. Detail of the patches is in
[MEMORY_FIXES.md](MEMORY_FIXES.md). The frame-cost notes are in
[PERF.md](PERF.md).

**0.27.6.** Car glass stays. A car that found the 200-link alpha list full
was drawn at once and lost its glass and light covers. `glasslist` grows
that list (`alpha7`, `alpha8`). `glassdepth` draws the opaque meshes, then
the blended ones without depth writes. `glasssort` keys each part by its own
distance. `farsideparts` stops cars past 20 m from skipping the far-side
parts. `widesky` widens the sky quads with the field of view. `mirroraa`
builds the mirror buffer without multisampling. `lightslot` moves the
car-paint specular light to slot 7, and stands down when SilentPatch already
moved it to slot 8.

**Not versioned yet.**

- The single-player wasted respawn does not run. Three seconds after a fall
  death the game teleported the player to the closest hospital. That list is
  kept empty, so the point was unset and the next life started at 0, 0,
  falling from the sky, with health refilled (2026-11-24 16:38, after a death
  at 1288.6, -1399.5). A dead ped (`0x442CEF`) and a dying ped that is stuck
  (`0x442CFD`) jump to the arrest test instead. The server's respawn stands.
- A known player teleport is kept. The position guard was storing 0, 0, 0,
  where a ped is born, and putting the ped back there over a `SetPlayerPos`
  or `SetPlayerPosFindZ` that had passed the range check. That origin is not
  stored over a real position. The teleport is written into the slot before
  SA-MP applies it.
- A NaN ped is put back to its last finite position before the follow camera
  runs, including after a respawn replaces the ped. The camera is placed
  behind that position.
- Deathtrace reads the player ped from a cached pointer and no longer
  allocates a timer cast every frame.

**0.27.0 through 0.27.5.**

- **0.27.5.** `rollwheels` scales the push that puts a slow car back onto its
  wheels, so a car on its side does not flip over at a high frame rate.
- **0.27.4.** `poollimits` raises the object-instance list from 12000 to 90000.
- **0.27.3.** `misc39` follows a mod's hook inside `FindTextureCB`, so wheels
  textured from `vehicle2.txd` and the like keep their textures. The square
  weapon icon ships off.
- **0.27.2.** `poollimits.asi` raises 23 pool sizes before the game builds
  them, and again inside `CPools::Initialise` where SA-MP writes its own
  smaller sizes. Anisotropic textures magnify linearly. Widescreen modes are
  the `widemodes` option.
- **0.27.1.** `planesteer4` hooks only the rudder's `fmul`, so it no longer
  covers a jump target and faults every plane but the Vortex.
- **0.27.0.** HighFpsFixes' frame-rate rows (timers, vehicles, cameras,
  weapons, effects), standing down when that ASI already fixes the same
  thing. The spectate camera does not fault when the followed ped has no
  primary task.

## Current versions

| Mod | Entry file | Current version | Changelog source |
| --- | --- | --- | --- |
| autobind | `autobind.lua` | `1.8.32b78` | [CHANGELOG.md](../CHANGELOG.md) |
| autofps | `autofps.lua` | `0.5.7` | this file |
| autologin | `autologin.lua` | `0.3.9` | this file |
| badge | `badge.lua` | `0.4.11` | this file |
| camera | `camera.lua` | `0.1.3` | this file |
| carbCrosshair | `carbCrosshair.lua` | `1.2.1` | this file |
| litefoot | `csgo.lua` | `3.0` | this file |
| driving | `driving.lua` | `0.1.16` | this file |
| fastmap | `fastmap.lua` | `0.2.12` | this file |
| gamesettings | `gamesettings.lua` | `0.2.1` | this file |
| hud | `hud.lua` | `1.4.57` | this file |
| hitinformer | `hitinformer.lua` | `2.1.4` | this file |
| keybinds | `keybinds.lua` | `0.2.7` | this file |
| radio | `radio.lua` | `2.2.6` | [CHANGELOG.md](../CHANGELOG.md) |
| scriptHelper | `!scriptHelper.lua` | `1.12` | this file |
| sensitivity | `sensitivity.lua` | `0.5.6` | this file |
| sprint | `sprint.lua` | `1.3` | this file |
| snipertoys | `snipertoys.lua` | `0.2.0` | this file |
| vstorage | `vstorage.lua` | `0.1.12` | this file |
| wanted | `wanted.lua` | `0.2.12` | this file |
| admintools | `admintools.lua` | `1.5.2` | `/mnt/data/Projects/samp/admintools` |

Versions are the values declared by each entry script on 2026-11-29. A shared
runtime change does not automatically mean a mod's own version should be
bumped; bump the entry only when that mod's published behavior or release
payload changes.

## 2026-11-15: a modifier key can be a bind by itself (not yet released)

`akacross.keybinds` 0.4.4 and `akacross.hotkeys` 0.3.2. Rebinding used to
wait forever on Shift, Ctrl or Alt, because a modifier only counted once
another key followed it. Releasing the modifier with nothing else held now
saves that key. Holding it and pressing another key is still a chord.
Left and right are separate: the scan code tells the two Shifts apart, and
the extended bit tells the two Ctrls and the two Alts apart.

## 2026-11-15: runtime helpers from admintools (not yet released)

- `akacross.player.timestep()` (CTimer::ms_fTimeStep) and
  `akacross.player.bonePosition(ped, bone)` (CPed::GetBonePosition, one
  reused buffer).
- `akacross.hotkeys.repeatSteps(key)` / `clearRepeat(key)`: a held key's
  repeat, one step on the press, a pause, then a ramp; a list of keys
  shares one state.

admintools uses them, and MoonLoader's `game.weapons` for weapon names;
`utils/memory`, `utils/math`, `utils/strings` and `utils/tables` are gone.

## 2026-11-15: mimgui is the only renderer (not yet released)

MoonLoader's native drawing is gone; everything draws through mimgui
(`akacross.draw` and its ImDrawList backend). Without mimgui nothing is
drawn and the error is logged once; there is no native fallback.

**Native functions no longer called anywhere:** `renderDrawBox`,
`renderDrawBoxWithBorder`, `renderDrawLine`, `renderDrawPolygon`,
`renderDrawTexture`, `renderLoadTextureFromFile`, `renderReleaseTexture`,
`renderCreateFont`, `renderReleaseFont`, `renderFontDrawText`,
`renderGetFontDrawTextLength`, `renderGetFontDrawHeight`.

**Removed from the runtime:**
- `akacross.draw`'s native backend; `draw.use('native')` is refused.
  New primitives `draw.line` and `draw.circle` (laser aim, the GPS ribbon),
  `draw.describeFont`, and text takes an optional `align`.
- `akacross.render`'s font cache and drawing (`acquire`, `release`, `swap`,
  `releaseAll`, `stats`, `describe`, `measure`, `height`, `draw`,
  `drawAligned`). Flags, `plain` and alignment helpers stay.
- draw_imgui sizes text from GDI directly (what MoonLoader's fonts were
  built on), so text keeps its size without `renderCreateFont`.
- The overlay host paints every stream with ImGui (a producer that still says
  `native` is drawn the same way, with square corners); its `/layout` banner
  and the `/perf` overlay draw with mimgui.

**Removed options** (an old config that still has the key loads without an
error and the key is dropped):
- hud: `renderer` in `settings.json`, and the "ImGui renderer" checkbox.
  `/hud render` reports the mimgui metrics only.
- hitinformer: `Renderer` in the damage config, and its "ImGui renderer"
  checkbox.
- autobind: `imguiText` in the settings, and its "ImGui renderer" toggle.
  Screen text goes to the overlay host as ImGui; without the host it is not
  drawn.

**Other scripts:** admintools' laser aim and fastmap's GPS world ribbon draw
with mimgui.

**Files:** `lib/akacross/{draw, draw_imgui, render, overlay_host,
overlay_painter, overlay_queue, perf_host}.lua`; `hud.lua`,
`lib/hud/settings.lua`; `hitinformer.lua`, `lib/hitinformer/settings.lua`;
`autobind.lua`, `lib/autobind/{hud, ui/menus}.lua`; `fastmap.lua`,
`lib/fastmap/gps/{init, render_map}.lua`; `admintools.lua`,
`admintools/hacks/{laseraim}.lua`, `admintools/hacks.lua`; tests, with a
shared stand-in backend in `lib/akacross/test/fake_draw.lua`.

## 2026-11-15: admintools 1.3.0 on the shared runtime

`admintools.lua` now boots, logs, saves and draws the way the other mods do:
`deps.boot`, `akacross.config` (with a one-time copy of `config/pgrpadmin.ini`),
the window registry, shared keybinds, and the offer-only updater. Duty still
comes from the server's on-duty and off-duty SUCCESS lines. Not published.

## 2026-10-24: a changed overlay frame costs a tenth of the garbage (not yet released)

Every animated HUD overlay (hitinformer's hit numbers, the HUD's clock and
stats) resends its frame to the overlay host when it changes. In the
2026-10-24 /perf run that was 71 packets a second, and the host made about
23 KB of garbage per packet: it rebuilt and re-sorted every stream's rows
(the HUD's 26 commands too) and prepared all of them again. Measured on a
HUD-plus-hitinformer frame, per changed packet:

| | before | after, one of three lines moved | after, all three moved |
| --- | --- | --- | --- |
| host collect + prepare | 14.9 us, 22.7 KB | 4.0 us, 1.4 KB | 4.3 us, 2.2 KB |
| producer send, with the host's decode | 7.5 us, 3.9 KB | 3.0 us, 1.2 KB | 4.5 us, 2.9 KB |

- overlay_client 0.2.0 sends only the changed commands (a patch of the last
  packet), and every packet in a flat text format: encoding it is about five
  times faster than JSON. An older host gets JSON and full packets, as before.
- overlay_host 0.7.0 / overlay_queue 0.4.0 keep one row per command until it
  changes and merge the streams in paint order instead of sorting them.
  JSON from an older client is still read.
- overlay_painter 0.4.0 reuses what it prepared for an unchanged row.

In game (/perf in a fight, 12:58 against 13:48, per packet): the host's collect
went from 19.8 KB to 1.5 KB and its prepare from 11.3 KB to 5.1 KB, and
hitinformer's send from 2.4 KB and 0.14 ms to 1.1 KB and 0.08 ms. The overlay
host's garbage fell from 2673 to 1132 KB/s while it took 1.8 times the
packets.

What is drawn is unchanged: moondev screenshots of two overlapping producers
are pixel-identical before and after.

## 2026-10-24: hitinformer's hit numbers sit on whole pixels (not yet released)

hitinformer.effects 0.2.2. Damage numbers and hitmarkers (and their settings
template) are drawn at whole-pixel positions. The overlay resends a frame only
when something changed. The camera's sub-pixel drift and the 0.28 px a frame
the numbers rise at 214 fps used to count as a change every time: in the
2026-10-24 /perf run, 71 packets a second for a few lines of text, each one
JSON-encoded here and decoded into new tables by the overlay host (most of
its 1.8 MB/s of garbage). Text on a pixel is also sharper.

## 2026-10-23: "cannot resume non-suspended coroutine" no longer loses the mod (not yet released)

MoonLoader sometimes kills a script from its own C code with `cannot resume
non-suspended coroutine`. No pcall in the script can catch it. Seen three
times, each inside an unrelated C call (`script.find`, `imgui.GetIO`,
`lfs.attributes` in autobind's integrity check on 2026-10-22).

- perf_host 0.5.0: when a script dies that way (and the game is not
  quitting), it is loaded again from its own path half a second later, at
  most three times per script per session. Ordinary errors and unloads are
  left alone. Each restart is a warning in akacross.log (area perf).
- akacross.perf 0.2.4, the thread probe: every `wait()` return and every event
  handler checks the OS thread. The first time a script runs on a thread
  other than the game's, it logs `thread probe:` with that thread's start
  module. That tests the working theory that another thread is driving
  MoonLoader's script loop.

## 2026-10-21: fastmap minimap does less per draw (not yet released)

`/perf` (2026-10-21 13:42) put a minimap draw at about 0.42 ms of Lua and
12.7 KB allocated, at 77 draws a second.

- `fastmap.lua` (lib) 0.6.5: the radar-trace passes (icons, coordBlips,
  off-stream players) decode a blip's display/type/appearance without the
  table of flag names each call built and dropped.
- Gang zones wholly outside the map's clip rect, or outside the round
  minimap's disc, are skipped before their colour is worked out.
- The rotating minimap skips tiles whose centre lies farther from the pivot
  than the farthest visible point plus half a tile diagonal, instead of
  clipping them away.
- The entry stays 0.2.7 until the release: a script_version without a
  matching local manifest makes deps fetch one that is not published yet.
- `/perf` 2026-10-22 07:32: 0.27 ms and 1.8 KB a draw (tiles 0.104 -> 0.060
  ms, gang zones 0.104 -> 0.039 ms).

## 2026-10-21: one updater thread and one message handler per script (not yet released)

`/perf` (2026-10-21 01:37, 23 scripts) put each mod's cursor guard thread at
7-14 us a frame (0.140 ms over 15 mods) and its `onWindowMessage` handler at
about 2 us (668 messages/s), next to mimgui's updater thread and handler
doing the same rounds in the same Lua state.

- mimgui wrappers 1.7.8 / 1.92.8.6: `mimgui.OnUpdate(cb)` runs `cb` at the
  start of the updater tick, before the Conditions; `mimgui.OnWindowMessage(cb)`
  runs `cb` first in mimgui's message handler, registered when it is called.
- `akacross.cursor` 0.2.12 uses both: `update()` runs in mimgui's updater,
  so HideCursor/LockPlayer are fresh the tick mimgui reads them, and the
  focus latch and `lastInput()` are fed from mimgui's handler. Its own thread
  runs only until mimgui's updater starts (or for good with a mimgui without
  `OnUpdate`, such as stock).
- `akacross.mimgui.gate` 0.1.3 reads the cursor position only for wheel
  messages.
- Tests: `cursor_test.lua` (11 new checks), `mimgui_gate_runtime_test.lua`
  (5 new per build: one handler per state, update before Conditions).

## 2026-10-17: a lua_thread no longer outlives its creator (not yet released)

Fixes a crash at `lua51.dll+0x77D6`/`+0x77D8`, seen twice on 2026-10-17
about 15 s after autobind started. MoonLoader's thread object keeps the
lua_State of the coroutine that called `lua_thread.create`, and it unrefs
through that state when the object is collected. Autobind's startup thread
made one through `deps.ensureAssets` ("nothing to fetch"). The startup thread
finished first and was freed, so the unref read freed memory.

- `deps.thread(fn, ...)`: `lua_thread.create` with a body that holds the
  creating coroutine, so the registry keeps it alive until the unref. Every
  thread in `deps.lua` uses it.
- The same hold is in autobind's `safeThread` and `later`, `updater.fetch`'s
  settle, cursor's update thread and `reconnectToServer`.
- Threads made from `main()`, events, commands or render callbacks are safe
  as they are: their creator lives as long as the script.

## 2026-10-17: comments say what the code cannot (not yet released)

Developer-only: no behaviour changes. Across our own Lua (vendored libraries
excluded), comment lines went from 26,994 to 13,884 with the 60,327 code lines
untouched. The rule is in `docs/runtime-master.prompt.json` (`style.comments`):
short, present tense, about the code as it is - a constraint, a hazard, units,
an address and its source. History lives in git, `changelog.json` and this
page; `_VERSION` carries the version only; no commented-out code. A long design
moves to the mod's page (the sensitivity camera math is now in
[SENSITIVITY.md](SENSITIVITY.md)).

- Every edit compiles to the same stripped bytecode (`string.dump(f, "sd")`),
  checked per file before it was written. The boot block and generated files
  (`signature_scanner/fields.lua`, manifests) are unchanged.
- Each shipped lib file that changed has a patch bump over its last released
  version, so the release check sees new bytes under a new version. The mods'
  own versions are unchanged: the DRIFT each check reports is expected until
  that mod's next release.
- Removed dead code that only lived in comments: carbCrosshair's SF console
  commands and recoil patch, a commented-out damage handler in
  `autobind.features`, a `WM_SIZE` branch in `autobind.lua`.

## 2026-10-16: the shared runtime is its own release (not yet released)

Two fleet releases in three days (omp_browser 0.1.1, cursor 0.2.10) were each
a one-file runtime fix: every mod's repo carried `lib/akacross`, its manifest
pinned those files to the mod's own tag, so a runtime change was a new
version of every mod. `lib/akacross` is now released on its own:
`gitlab.com/akacross/runtime`, version = the newest entry of
`lib/akacross/changelog.json` (**runtime 1.0.0**), tags `v<version>`, a
manifest (mod `akacross`, no entry) and update.json.

- **Mods** still list every akacross file they need, with its minimum
  version, but at the runtime tag they were built against; their repos stop
  carrying `lib/akacross` (sync_release.sh removes it). A mod gets a new
  version only for its own files, or when it needs a newer runtime file.
  Every mod ships `akacross/changelog.json`, which tells the runtime's
  version on an install that never installed the runtime by itself.
- **Players** get runtime releases from any mod's Interface tab > Updates
  (Shared runtime, `updater` 0.4.0 / `update_ui` 0.2.0); installing one
  reloads every akacross script. Offers stay quiet at startup.
- **The bootstrap** finds `deps.lua` through the release's manifest (the
  runtime's tag), since the mod's repo no longer has it - and is a stub now:
  everything after that is one `deps.boot{...}` call (deps 0.11.0), which
  builds the tag-pinned URLs, marker, reload and reinstall link the block
  used to spell out in every entry. A change to booting is a runtime
  release; the block keeps only the deps.lua fetch and the two lines a
  library cannot do (park while repairing, end the chunk on a failed load).
- `deps` 0.10.0 (the runtime's identity, entryless installs, fallback URLs),
  `manifest.lua akacross` (82 files: the union of every mod's akacross
  closure), `release.py` (a mod's zip adds its runtime files from the
  runtime clone), `release_check.py` (a runtime row), a shared-runtime stage
  in autobind's check.
- **Publishing order** from now on: the runtime first, then any mod built
  against it (RELEASE.md, gitlab-sync prompt 1.3.0). The first publish
  creates `akacross/runtime` and releases every mod once more, with
  manifests pointing at runtime v1.0.0.

## 2026-10-16: entries list no files and carry no changelog (not yet released)

A one-file runtime fix touched every entry twice over: each entry listed every
file its release ships (`OWN_FILES`, 270 lines across 16 entries; adding
`omp_browser.lua` meant editing all of them) and carried its in-game
changelog as a table (487 lines), so every release edited the entry beyond
its version line.

- **No `OWN_FILES`.** It was only the no-manifest fallback of `deps.sync`, and
  the manifest generator read it. What ships now comes from the code: the
  require closure, plus `local SHIPS = {...}` in the module that loads a file
  the scan cannot see - `perf.lua` (0.2.3) -> `perf_host.lua`,
  `overlay_client.lua` (0.1.8) -> `overlay_host.lua`, `chat_gate_client.lua`
  (0.2.1) -> `chat_gate.lua` (each `import()`s it), and
  `lib/autobind/core.lua` (0.5.2) -> the third-party libraries autobind
  serves. Every mod's shipped list is a superset of what it was (checked per
  mod against HEAD): nine mods (autofps, autologin, badge, gamesettings,
  hitinformer, radio, scriptHelper, sensitivity, snipertoys) require
  `overlay_client` but never shipped the host it imports, and now do.
- **`deps` 0.9.8**: without a manifest for the running version, selfHeal's
  list is `deps.fallbackFiles` - a stale manifest's files, else the
  akacross/<mod> modules `DEPENDENCIES` names. A `changelog.json` is
  versioned by its newest entry, so an update fetches the new one.
- **In-game changelogs are `lib/<mod>/changelog.json`** (15 mods), in the
  shape autobind publishes, newest first. `updater` 0.3.2 reads it when no
  `changeLog` table is passed. keybinds had two tables and passed both to
  `release{}` (the later key won, so `/keybinds version` showed nothing for
  0.2.3/0.2.4); they are merged, and its unreachable `version` branch is gone.
- `entry_check.lua`: an entry with `OWN_FILES` fails; META-4 reads the file
  and wants the running version as its first entry. The bootstrap block
  (`boot_block.lua`) loses its `files = OWN_FILES` line - the last edit it
  needed for this.
- A release prep now changes one line of an entry (`script_version`) and adds
  one entry to `lib/<mod>/changelog.json`.

## 2026-10-16 releases

Published to GitLab from the workspace: autobind 1.8.32b70 (beta), autofps
0.5.5, autologin 0.3.6, badge 0.4.7, driving 0.1.11, fastmap 0.2.7,
hitinformer 2.0.3, hud 1.4.52, keybinds 0.2.4, radio 2.2.3, scriptHelper 1.9,
sensitivity 0.5.3, snipertoys 0.1.7, vstorage 0.1.9 and wanted 0.2.9. camera
and sprint ship no changed file and stay at 0.1.3 and 1.3.

- Every mod: hidden under open.mp's in-game server browser again with open.mp
  launcher 1.7 (`omp_browser` 0.1.1, the 2026-10-16 entry below), and
  `cursor` 0.2.10 (the 2026-10-14 entry below), which fastmap, driving, radio
  and hitinformer notice most: their overlays are up most of the time.
- autobind: see [CHANGELOG.md](../CHANGELOG.md); radio 2.2.3 likewise.

## 2026-10-16: omp_browser 0.1.1 - the browser of open.mp launcher 1.7's client

open.mp launcher 1.7 ships a rebuilt omp-client.dll. Its F9 check compares the
message in memory (`cmp dword [ebp+0Ch], WM_KEYDOWN`) and the key in another
register, so 0.1.0's pattern, written against omp-client 0.2.2, matched
nothing: moonloader.log said "its browser flag was not found" and every mod
drew over the browser again.

- The pattern is now the check's tail, common to both builds:
  `cmp <key>, VK_F9` / `jne` / `cmp byte [flag], 0` / `sete al`. omp-client
  0.2.2: base+0x1D1690 as before; launcher 1.7's client: base+0x1DBD00,
  which its toggle sets to 1 on open and 0 on close. One match in each.
- Tests: `omp_browser_test.lua` (29): the 1.7 layout, and the real-DLL test
  takes several DLLs and checks both builds by size.

## 2026-10-14: cursor 0.2.10 - guards read every frame only for a pointer or lock

`/perf` (2026-10-13) put each mod's cursor thread at about 16 us a frame
while an overlay is up (fastmap, driving, radio, hitinformer) against about
6 us with nothing on screen: a visible overlay counted as a request, and a
request read all nine guards (pause, chat, dialog, scoreboard, SA-MP's
cursor, console, spawn ...) every frame.

- While a consumer wants the pointer or the lock, the guards are still read
  every update: the pointer gives way to chat or a dialog on the frame it
  opens.
- While only overlays are up, they are read at most 0.1 s apart; they then
  decide only whether an overlay is clickable under another pointer and
  whether pause or alt-tab took its input.
- Each consumer's condition is asked once per update, and the scope walk runs
  over the guards that fired. `cursor_test.lua` adds 15 checks for the
  interval and now runs from autobind's check.

## 2026-10-14 releases

Published to GitLab from the workspace: autobind 1.8.32b69 (beta), autofps
0.5.4, autologin 0.3.5, badge 0.4.6, driving 0.1.10, fastmap 0.2.6,
hitinformer 2.0.2, hud 1.4.51, keybinds 0.2.3, radio 2.2.2, scriptHelper 1.8,
sensitivity 0.5.2, snipertoys 0.1.6, vstorage 0.1.8 and wanted 0.2.8. camera
and sprint ship no changed file and stay at 0.1.3 and 1.3.

- Every mod: hidden while open.mp's in-game server browser is open (the
  2026-10-13 entry below); each ships `akacross/omp_browser.lua` and
  `window` 0.10.4.
- fastmap 0.2.6 carries the held 0.2.5 (a reset pack's tiles outlive the
  frames that draw them) and the mini map grab (`window` 0.10.3).
- keybinds 0.2.3: binds do not fire while the browser is open.
- autobind 1.8.32b69, driving 0.1.10, vstorage 0.1.8: game keys through
  `akacross.pad` (the 2026-10-12 entry below). autobind: see
  [CHANGELOG.md](../CHANGELOG.md); radio 2.2.2 likewise.

## 2026-10-13: every mod steps aside for open.mp's in-game server browser

omp-client.dll draws its F9 server browser with its own ImGui before
MoonLoader draws, so every mod's HUD, overlays, windows and toasts landed on
top of it. The browser takes the screen and the input while it is up, like
the pause menu.

- `akacross.omp_browser` 0.1.0 (new, in every mod's `OWN_FILES`): reads
  omp-client's own "browser open" byte, found through its F9 check in the
  window procedure (`cmp edi, WM_KEYDOWN` / `cmp ebx, VK_F9` /
  `cmp byte [flag], 0`) rather than a fixed offset; omp-client 0.2.2 has it
  at base+0x1D1690. Every match must name the same byte inside the image.
  Without omp-client, or without a match (logged once), it is never open.
- `window` 0.10.4: every window counts as hidden while it is up - no drawing,
  clicks, cursor or player lock, `open` untouched, so each comes back as it
  was - and nothing is handed to the overlay host, toasts included.
- `overlay_host` 0.6.1: no foreign frames or HUD text either.
- `extra_funcs` 0.2.3: `checkChatDialogScoreboardConsolePause`'s scoreboard
  guard covers it, so keybinds (and autobind's and fastmap's guarded paths)
  do not act while you type into the browser's search box.
- Tests: `omp_browser_test.lua` (23, including the real omp-client.dll from
  the game folder; run by autobind's check), `window_test.lua` (219).

## 2026-10-13: window 0.10.3 - the mini map grabs wherever nothing is on top of it

A `dragOverWindows` overlay (fastmap's mini map) asked the overlay host's
occluder, which answers "does a higher window from another mod overlap this
one anywhere". The mini map is on the bottom layer, so one element over a
corner of it - hitinformer's damage boxes sit at its left and right edges -
made the whole mini map ungrabbable, in `/layout` and in fastmap's own layout
edit. It now asks the host's `coveredAt` for the point under the cursor, the
question mimgui's mouse filter already asks; under the other mod's box the
grab still goes to that box.

## 2026-10-12: game keys through akacross.pad (autobind, driving, vstorage)

`setGameKeyState` only writes CPad's NewState, so a tap needed a press, a
wait of a frame or more and a release. `akacross.pad` writes NewState and
OldState together, so the game sees a fresh press on the same frame.

- autobind: the bike bind runs from the game tick (render is a frame late for
  vehicle controls) and presses every frame while held; farming (`chat`
  0.4.12) and the Sprunk machine (`features` 0.2.11) press within one frame.
- vstorage: the storage window's enter/exit button is pressed on the next
  game tick instead of a thread waiting 100 ms, and not while the game has
  the player's controls disabled.
- driving: Realistic Reverse releases the brake/accelerate key through it
  (`gearbox` 0.4.1); no change in behaviour.

## 2026-10-12: fixes 0.7.0 - a skin change mid-fall no longer leaves the fall task on freed memory (workspace only)

The crash: `gta_sa.exe+0x41214A` reading `0xC100001C`, about 30 s after
reconnecting from open.mp's in-game browser, which deleted the player's car.
The dump showed a car model's material list overwritten with -8.0, 1,
0x4D1390 and 0. That is exactly what `CTaskSimpleInAir::MakeAbortable` writes
into its fall animation when it blends it out. It wrote them through a
pointer to an animation that had already been deleted.

SA deletes all of a ped's animations at once when its clump is destroyed (a
skin change, `CPed::SetModelIndex`) through
`RpAnimBlendClumpRemoveAllAssociations` (0x4D6C00). Unlike GTA III and VC, it
never runs the delete callbacks through which tasks clear their pointers.
`fixAnimationWipe()` makes that function jump to a copy of its loop that first
runs the delete callback, if it is one of the 9 the game itself registers.
Each of those only clears its task's pointer or sets a flag. Everything else
is deleted exactly as before. The whole stock function is checked first.
Another mod's hook there is named and left alone. `/fixes` shows how many
callbacks have run. Details:
[MEMORY_FIXES.md](MEMORY_FIXES.md#20-wiping-a-peds-animations-leaves-its-tasks-pointing-at-freed-memory).

Tests: `fixes_test.lua` 81 checks (21 new). `anim_wipe_test.c` runs the new
code under Wine (25 checks). Given gta_sa.exe, it also runs the stock
function, which leaves the falling task on the deleted animation, and then
the patch with the game's own `CTaskSimpleInAir::DeleteAnimCB`, which clears
it. Not yet run in game.

## 2026-10-12: fixes 0.6.1 - stands down for open.mp's client by name (workspace only)

With `omp-client.dll` loaded, open.mp replaces SA-MP's whole removed-building
handler (0x9D3D0) and its lookup (0x9D050) with jmps into its own code, which
keeps its own table. SA-MP's count stays 0. Read from the running game on
2026-10-12. fixes 0.6.0 already left that code alone, but it logged a
"refusing ... found E9" line. Now a jmp at the start of either function is
recognised. fixes logs the module that owns it ("replaced by
omp-client.dll, which keeps its own table; standing down"), and `/fixes` says
the removals are left to that module.

Forced on Unity RP with several reconnects: no crash with fixes 0.6.0 alone,
and none with open.mp, where its own fix handled it. `fixes_test.lua`: 60
checks. In MoonLoader's `lua51.dll`, a jmp planted at the lookup is named by
its module.

## 2026-10-12: fixes 0.6.0 - more than 1000 removed buildings no longer crash the game (workspace only: fixes is never published)

SA-MP keeps every `RemoveBuildingForPlayer` in a table of exactly 1000
entries with no bounds check, and its count and other globals sit right after
the table. A server that removes more than 1000 buildings overwrites them.
Entry 1028's Y coordinate lands on an object pointer, and the game dies at
`samp.dll+0x12A80` reading a float, e.g. `0xC37A01FF`. Unity RP sends about
1240 (1235 and 1242 in two forced crashes, read from sampcmd's full dumps).
SA-MP also never resets the count, so a reconnect in the same game run stores
the same removals again.

`fixRemovedBuildings()` runs as soon as SA-MP is up, before a server can send
any. It moves the table into a block of its own with room for 5000 entries.
The store becomes a jmp to 117 bytes of new code that keeps each entry only
once and stops at 5000. The lookup (SA-MP's hook on
`CFileLoader::LoadObjectInstance`) is pointed at the new table. Entries
already stored are carried over.

Both sites are found by signature, with a per-build table as fallback
(`RemoveBuildingStore`/`RemoveBuildingLookup` in
`lib/signature_scanner/patterns.lua`). Each is checked against the stock code
before anything is written. That code is the same on DL, R1, R3-1 and R5, and
it is the only code that touches the table: every relocation into it, on all
four builds. A reload finds the patch in place and leaves it. `/fixes` shows
how many removals are stored. Details:
[MEMORY_FIXES.md](MEMORY_FIXES.md#19-sa-mps-removed-building-table-overflow-sampdll).

Tests:
- `lib/fixes/test/fixes_test.lua` (53 checks) runs the real script against
  R5's store and lookup bytes, at its own base and relocated.
- `lib/fixes/test/rb_store_test.c` runs the new store as x86 code under Wine
  (16 checks). Given R5's samp.dll, it also runs SA-MP's own handler and
  lookup (18 more): the stock code puts `0xC37A01FF` on the pointer at
  `samp+0x14FFAC`; with the patch, 1500 removals sent twice store 1503
  entries, SA-MP's memory is untouched, and its lookup finds entries past 1000.
- The real fixes.lua also ran in MoonLoader's own `lua51.dll` against that
  samp.dll, both through the signature scanner and through the fallback table.

## 2026-10-12: fastmap 0.2.5 - a reset pack's tiles outlive the frames that draw them

(Built and held for testing, never published on its own: it ships in
fastmap 0.2.6.)

`fastmap.tiles.reset(key)` (0.2.0, for a pack's switch, an install or a
removal) released the pack's tile textures at the next pump. Unlike an
evicted tile - never one the last render drew - those may be in the last
frame, and the overlay host paints a held frame again without the script
re-rendering it (mimgui HOLD): a frame pointing at released textures, a
use-after-free inside DXVK - the shape of the d3d9.dll+0x1A63E9 heap
corruption, though not shown to be its cause. `fastmap.tiles` 0.2.1 takes a
reset pack's textures off every table at once (nothing hands them out again)
and parks them in a graveyard, freed at the first pump after a render that
followed the drop, or after a second without one. An in-flight tile whose
texture already exists is parked the same way (get() draws it before the
next pump calls it resident). `tiles_test.lua`: 69 checks, both release
paths.

## 2026-10-12: fastmap 0.2.4 - detail tiles are opt-in upgrades

The detail packs were fetched on their own the first time the map was zoomed
in far enough (`fetchTilePack`, wired to `fastmap.tiles`' fetch). Now they
are upgrades the player starts: Interface > Detail tiles has a row per pack
with its own switch (`FastMap.TilesMap512`, `TilesHD512`, `TilesHD1024`, on
by default so a pack 0.2.3 fetched keeps working) and Download with byte
progress, a check (size, `tiles.check`, SHA-256 hashed 64 KB a slice between
frames) and then the install over `<pack>.part`, a `<pack>.sha256` record,
Update when the bytes are not the published ones, and Remove. The base
overviews still come in on their own. The packs left `ASSETS` (the updater
and the update window never see them) for `TILE_PACKS`, which pins each
pack's URL, size and SHA-256; the 1024 px pack is served from
`https://akacross.com/download?file=sa_map_hd_tiles_1024.pak` (verified
byte for byte against the built pack, 5477b686...). `fastmap.tiles` 0.2.0:
`reset(key)` drops a pack's tiles from the next pump (`tiles_test.lua`, 60
checks). Checked in moondev with a fake downloader: a good pack installs and
records its hash; a pack with one byte changed fails its checksum and
installs nothing; the settings rows show Installed, Update and Download.

## 2026-10-11: autologin 0.3.4 - a saved password can be fixed, and open.mp logins

Released the same night as 0.3.3, on top of it.

- Saving a password on the Save tab replaces the answer already saved for
  that dialog (`accounts.saveAnswer`, accounts 0.1.1); the old code kept the
  first answer saved for a dialog and ignored every later Save, so a wrong or
  changed password could not be fixed in the menu.
- A login dialog shown again after its saved answer was sent means the
  server refused it: it is left to the player for the rest of the connection
  instead of being answered (and hidden) again until the server kicks
  (`accounts.nextAnswer` / `answerSent`, one session table per connection). A
  duplicate show before the answer went out is covered by that answer.
- The dialog response is sent with list item -1, as the client itself sends
  for an input or password box: open.mp dropped the old 0 without a word, so
  the login dialog never closed there. SA-MP ignores the field.
- `logs\akacross.log` says why each login dialog was or was not answered
  (name, server, dialog id; never the password).
- Test: `lib/autologin/test/autologin_test.lua` (46 checks).

## 2026-10-11 releases

Published to GitLab from the workspace: autobind 1.8.32b68 (beta, and
promoted to main), autofps 0.5.3, autologin 0.3.3 and then 0.3.4, badge 0.4.5, camera
0.1.3, driving 0.1.9, fastmap 0.2.3, hitinformer 2.0.1, hud 1.4.50,
keybinds 0.2.2, radio 2.2.1, scriptHelper 1.7, sensitivity 0.5.1,
snipertoys 0.1.5, sprint 1.3, vstorage 0.1.7 and wanted 0.2.7. fastmap's two
512 px tile packs (`sa_map_tiles_512.pak`, `sa_map_hd_tiles_512.pak`) are
published to akacross/assets with this release and hashed in its manifest;
the 1024 px pack stays unpublished and is listed without a hash. Every entry
below dated 2026-10-03 to 2026-10-11 is part of these releases, except the
fixes entry (fixes is never published).

- Every mod ships the shared runtime as of this date: one bootstrap, logger,
  config set, UI half, bind set and update flow (2026-10-06/07), `/perf` and
  rendering only what changed (2026-10-09/10), the crash, input and command
  fixes (2026-10-10), the layout edit (2026-10-11) and the window registry's
  `displayHz`.
- autobind 1.8.32b68: see [CHANGELOG.md](../CHANGELOG.md).
- radio 2.2.1: see [CHANGELOG.md](../CHANGELOG.md) and its own clone's
  CHANGELOG.
- On-screen elements show with sample data while they are placed (wanted,
  hitinformer, driving, fastmap, vstorage, radio, hud, badge, autobind), and
  the mini map, speedometer, radio player, hit feeds and HUD can redraw at
  the monitor's refresh rate (off by default).
- camera 0.1.3, sprint 1.3: profiled by `/perf`; no change of their own.

## 2026-10-11: overlays that move can redraw at the monitor's refresh rate

The mini map was held to a fixed 60 Hz (`refresh = 60`) while nothing
interacted with it. On a 144 Hz screen that is 60 map updates against 144
world frames - a judder when driving or turning - and on a 60 Hz screen it
was already the right number by coincidence. `akacross.window` 0.10.1 adds
`displayHz()`: `EnumDisplaySettingsA(ENUM_CURRENT_SETTINGS)`'s
`dmDisplayFrequency` (offsets checked against the mingw headers: dmSize 36,
dmDisplayFrequency 120, 156 bytes), re-read at most every 5 s, 60 where it
cannot be read or reads 0/1. Under Wine on this machine it reads 144.

It is an option, off by default (the old fixed rate), on the overlays where
something moves between frames, and nowhere else:

- fastmap: Match Refresh Rate (`FastMap.MatchRefresh`, settings 0.3.2), one
  switch shown on both the Full Map and Mini Map tabs: the mini map (60 Hz)
  and the full map while it sits open (its idle 30 Hz; players and cars move
  on it).
- driving: Speedometer > Match Refresh Rate (`Speedo.MatchRefresh`, settings
  0.2.3): the needle (60 Hz).
- radio: Interface > Player > Match refresh rate (`prefs.matchRefresh` in
  `interface.json`): the player and the settings window's idle rate (30 Hz),
  for the scrolling title and the progress bar.
- hitinformer: Hit feed > Match refresh rate (`Overlays.MatchRefresh`,
  settings 0.2.1): the two feeds (30 Hz) - their fades, and a new hit shows
  within a frame instead of up to 33 ms later. The statistics stay at 30.
- hud: Renderer > Match refresh rate (`settings.matchRefresh` in
  settings.json, hud settings 0.1.5): the HUD's recording rate (60 Hz,
  `hudRefresh`) for the draining bars - sprint, breath. The last /perf had
  it recorded ~47 times a second with most of its draw list kept unchanged
  between recordings, so the extra cost is small. Still every frame while
  elements can be dragged. Test: 60 off, the monitor's rate on, every frame
  while editing.

Left alone, because nothing on them moves: wanted's list and vstorage's
window (15 Hz: names, levels, rows and buttons), hitinformer's statistics,
badge and autobind's elements (static text, sent on change).
Already every frame: hitinformer's damage numbers and hitmarkers, and
carbCrosshair. `akacross.window` 0.10.2 lets `spec.idle` be a function (the
full map's and radio's menu idle rates), which `window_test.lua` covers.

On, the window's refresh is `displayHz()`, so every frame the screen shows
is fresh, while a game running faster than the screen (317 fps in the last
/perf) still holds in between. Checked in moondev with displayHz faked to 144:
fastmap's mini map refresh reads 60 by default, 60 off, 144 on (the others
are the same one-line function; their registries are not reachable from the
probe). The switches drawn in fastmap's, driving's and hitinformer's tabs in
moondev; radio's sits below the fold of its Interface tab and ran there
without errors. Cost from that /perf: the map
drew 48.8 times a second at about 0.5 ms a draw (0.077 ms per game frame);
at 144 draws a second that is about 0.23 ms per game frame, ~0.15 ms more.
`window_test.lua`: the fallback, and a `refresh = window.displayHz` window
held inside 1/60 s and due after it.

## 2026-10-11: every on-screen element shows while it is placed, with sample data

What wanted got below, for the rest: while a mod's settings window is open or
the layout is edited (this mod, Edit all mods, `/layout`), each on-screen
element shows even when it is switched off or has nothing to show, with
sample data in place of the empty or stale real data, so it can be placed.
Real data is shown as it is. Hidden still: another copy owning the element
(it draws its own), and the transient screens (pause menu, scoreboard, the
chat hidden, F10).

- hitinformer: the three overlays keep an always-true `open` and read their
  Overlays switch by key in `conditions`; switched off (or the mod off) they
  show while placing, the caption says "(off)", and "drag to move" only while
  the layout is edited (it said so whenever the menu was open, since the
  layout edit made that untrue). Empty feeds already showed sample lines.
- driving (speedo 0.3.0): shown while placing even switched off or on foot;
  on foot `renderSpeedo(true)` draws a sample reading (third gear, about 85
  km/h at the default factor). The MANUAL/AUTO badge follows the gearbox switch. The
  `whileEditing` it had is folded into the conditions.
- fastmap: the mini map shows while placing even switched off or with the
  radar hidden (indoors: the disc and blips the radar would show).
- vstorage (panel 0.3.0, settings 0.1.4): the storage window keeps an
  always-true `open` and reads `Windows.states.Storage` in its conditions, so
  it shows while placing even closed; with nothing stored (or switched off)
  it draws `panel.SAMPLE_ROWS` (moved from settings) with `opts.sample`: the
  header says "- sample" and the rows swallow clicks and tooltips, so a sample
  row can never send /v. The corner buttons stay live.
- radio (ui): the player shows while placing even with Show controls off;
  with nothing loaded its lines read "Station name" / "Artist - Song title"
  (the state glyph and the controls stay the player's own).
- hud (settings 0.1.4): `placingHud()` - the settings window or the layout
  edit from any mod - replaces `menu.settings[0]` for the demo values and the
  sometimes-shown elements (armor joins sprint, vehicle, breath and badge),
  and shows the HUD while switched off. The card's "nothing is being drawn"
  now says it is shown while the window is open. A switched-off part - text,
  bar, weapon icon or stars - draws too while placing (`partShown`), is
  outlined in grey during the layout edit and can be dragged (`hudMove`); placing includes the on-screen
  text editor, whose items are `shown` (hud.element_editor 0.1.1), so the
  shared editor boxes them and tags them "(hidden)". The server textdraw rows
  follow the same rule (`srvRowShown`): a switched-off turf, turf owner,
  wristwatch, logo, HP bar or HP/armour readout is put at its configured place
  rather than off screen (or blanked) while placing, and `hudValues`
  re-applies every row when placing starts or ends. The readouts now keep the
  server's string while blanked (`srvReadoutText`, as the HP bar already
  did), so one shown again has its number at once rather than after the
  server's next update. Rows the server is not drawing (the turf name outside
  a turf) have nothing to show. moondev draws no HUD at
  all (in play either), so this one is checked by its suite only
  (`hud_test.lua`: a hidden text part, bar, icon and stars drawn in play
  no, with the menu yes; grey outlines; a hidden part dragged; a hidden turf
  row at its place and the HP readout's string back while placing, both
  re-applied by hudValues when placing starts and ends).
- badge: shown while the settings window is open too, switched off or with
  no badge of your own, as a sample: the first server table's first entry
  (LSPD in its colour) instead of the white word "BADGE".
- autobind (hud 0.7.3, ui.element_editor 0.2.2; shared element_editor
  0.2.0): its elements already showed sample text while placing; a
  switched-off one now draws its text too instead of only a ghost label. The
  editor takes a descriptor field `shown` (the consumer draws this item's
  text while it is off): such an item is boxed on its measured text like a
  live one and tagged "(hidden)" above it, rather than a ghost label written
  over the text. hud's adapter does not set it, so hud is unchanged. moondev
  draws no autobind element text (in play either), so this is covered by
  `element_editor_test` and `autobind/test/hud_test.lua`.

Checked in moondev with each element switched off, the menu open and closed,
and for hitinformer and radio during a layout edit; each mod's
check.sh passes.

## 2026-10-11: wanted - a sample list to place it by

The wanted list was only on screen once a listing had arrived, so with nobody
wanted (the one-line "No current wanted suspects."), before the first
listing, on a character without /wanted, on a server with no source or with
the list switched off there was nothing the right size to put where it
belongs. While the settings window
is open or the layout is edited it now shows in all of those cases, with the
Preview tab's six sample entries (moved to `wanted.wanted`, now 0.2.0, as
`demoEntries` / `overlayLines(true)`; settings 0.2.5 reads them from there).
A list with real people on it is shown as it is; switched off, the sample
shows instead (the source stops reading /wanted then, so what is left is
stale). Only a list owned by another copy stays hidden. The status card says "- showing a sample
list" when it is. The AFK line never replaces the sample: its timer runs on
keys, and placing the list with only the mouse sets it off. Checked in moondev
with the menu open and closed, with no listing and with two suspects, switched
off, and during a global layout edit; `wanted_test.lua` 178 checks.

## 2026-10-11: fixes 0.5.0 - the plate patches are optional, off by default (workspace only: fixes is never published)

A crash one second after a server restart (`samp.dll+0xA4487`) read SA-MP R5's
shared number-plate raster after it had been freed: SA-MP draws every custom
plate from one raster of its own and hooks the plate code right beside
fixes.lua's two "custom plates on every vehicle type" patches (gta 0x6D6517,
0x6D0E43), which it was written without. Not proven to be the cause, but the
only thing of ours on that path, so the pair is now an option:
`config/fixes.json` (`{"plates": false}`), off by default. `/fixes` lists the
options; `/fixes plates on|off` applies or reverts both sites at once (off
writes the stock bytes back, and leaves a site alone that holds another mod's
bytes) and saves. A reload with the option off reverts sites an earlier run
patched. Test: `lib/fixes/test/fixes_test.lua` (12 checks). Bikes, boats,
planes and trailers show stock plates until it is switched on.

## 2026-10-11: one layout edit for every mod's on-screen elements

Nothing on screen moves by a stray click any more, and nothing moves just
because a settings window is open. On-screen elements move and resize while
the layout is being **edited**:

- **Edit layout** (Interface tab, Layout): this mod's elements.
- **Edit all mods** (any mod's Interface tab) or **`/layout`** (the overlay
  host): every mod's elements at once. The switch is a process environment
  variable, so every Lua state sees it with no host involved.

While editing, each element takes the pointer, gets an amber outline and a
name tag (the mod's name in a global edit) with its scale, drags from anywhere
that is not a control, and resizes with the wheel - the same value as its own
slider in that mod's menu, committed (a font re-bake) once the wheel rests.
Elements that would be hidden (an empty feed, a gauge while on foot) show so
they can be placed. Escape ends an edit before it closes any menu; the mod that
started it shows a Done bar, the overlay host a banner during a global edit.
Each mod's own way of adjusting its elements stays: its sliders, hud's
element and anchor editors, autobind's element panel.

- **Shared runtime:** `akacross.window` 0.10.0 (`movable`, `resize`,
  `whileEditing`, `setEditing`/`editing`/`editScope`, `addEditable` for an
  editor of a mod's own, the Done bar, the edit's cursor and lock);
  `akacross.interface` 0.2.0 (the Layout section, `layout()`);
  `akacross.element_editor` 0.1.2 (`editWhen`: edit in place during the layout
  edit, amber outlines, the wheel steps a text element's size); overlay host
  0.6.0 (`/layout`, the banner); `akacross.app` 0.3.4 (the mod's name for the
  tags). Test: `layout_edit_test` (39 checks).
- **Per mod:** radio's player, fastmap's mini map, hitinformer's feeds and
  statistics, wanted's list, driving's speedometer (shown on foot while
  editing), vstorage's storage window (its pin button now starts and ends a
  local edit), the badge (dragged; the wheel sets its font size; a stand-in
  when there is no badge to show), hud's elements (outlined; the Anchors tab's
  move buttons unchanged), autobind's text boxes (its element editor in place,
  no longer whenever its menu is open).
- `smoke.sh`: `SMOKE_EVAL=<lua>` runs in the probe after the menu command,
  with `mod(name)` returning a script's modules - a shot in edit mode.

## 2026-10-10: crash, input and command fixes

What testing the frame work in game turned up, all fixed in the shared
runtime (every mod), with the evidence trail in
[crashtriage](https://gitlab.com/akacross/crashtriage) (known crash 8).

- **A crash ~30 s after joining.** sampcmd reported `__fastfail at
  core.dll+0xFAC1`; a new `debug break` line (sampcmd c128747) named it:
  lanes' `CreateThread() failed ... 'Not enough memory'`. `akacross.textures`
  started a lane per file read, and a finished lane keeps its Lua state and
  the bytes it read until the GC collects its tiny handle - which, with the
  frame work cutting allocation almost to nothing, it did not. fastmap's tile
  streaming exhausted the address space. 0.3.1: one reader lane per loader
  (300 reads: 1.2 GB -> 13 MB, measured under Proton).
- **A crash on exit** in DXVK (a reference count decremented on freed memory
  as the last script unloaded). The mimgui wrappers (1.7.5 / 1.92.8.3)
  disarm every D3D finalizer on quit; a reload still releases everything.
- **Alt-tab crash** (`d3d9.dll`): a held frame's draw data pointed at
  textures the device reset had released. No hold until a fresh frame
  renders, and the overlay host forgets stored frames on device lost/reset.
- **Overlays not clickable with chat open, menus ignoring clicks, the cursor
  jumping to the centre, text boxes ignoring typing** - all from frame
  holding, all fixed before any release: a window with input under somebody
  else's pointer is interactive (`akacross.cursor` 0.2.7-0.2.8); a held
  script's windows stay declared for clicks (overlay host 0.4.9); a held
  frame keeps the pointer (1.7.6) and routes input (1.7.7).
- **A freshly bound key fired on the press that bound it** (radio's Menu key
  closed the menu being edited): the chord settles until its keys are
  released (`akacross.keybinds` 0.4.1, `akacross.hotkeys` 0.2.2).
- **`/hud` dead after a scriptHelper reload-all**: SAMPFUNCS refused it
  ("already exists") because the old instance never terminated, and the
  shared helper took `true` for success. `akacross.commands` 0.2.0 records
  each command's holder and takes over a name a dead or older instance of
  the same mod left behind; refusals are reported.
- **radio: every audio output selectable.** Only devices someone had already
  initialized counted, and SA-MP initializes only BASS "Default"; the chosen
  device is now initialized on demand, the game thread's device put back.
- **The chat gate hooks four samp.dll builds** (`akacross.chat_hook` 0.2.0):
  0.3.7-R1, R3-1 and 0.3.DL-R1 besides R5. Each was found and checked in its
  own DLL: the ScrClientMessage handler is the same function in all four
  (registered as RPC 93; R1 registers it inside its protector), with the same
  `CChat::AddClientMessage(pChat, colour, text)` call, so one stub serves them.
  On those builds lines hidden by autobind, vstorage and wanted reach every
  other mod again instead of being hidden the old way.
- **radio: SA-MP's BASS can be updated, on request.** Stock SA-MP runs BASS
  2.4.7.0 (2010); radio ships the official 2.4.18.3 and installs it over the
  game's `bass.dll` only when asked (`/radio bass update`, Settings > Playback),
  for the next start, keeping `bass.dll.bak` (`/radio bass restore`). Shared
  `akacross.bass` 0.1.0. Both versions open HTTPS streams and load all five
  add-ons under Proton; the case for 2.4.18 is the add-ons' 2.4.13
  recommendation and eight years of fixes. Found on the way: radio's release
  list held only Lua, so a sync would have dropped its DLLs - `radio.audio`
  now declares them (`SHIPS`).
- **Long chat lines wrap** (`akacross.chat` 0.3.0): SA-MP's chat keeps 144
  characters of a line, colour tags included, so radio's BASS notice lost its
  end. Every mod's `say` now splits a long message at spaces into lines that
  fit, each with the mod's prefix, never inside a colour tag, carrying the
  colour onto the next line.
- **`/perf report` covers the whole run** (`perf_host` 0.4.0), from `/perf`
  or `/perf reset` to the report; the overlay keeps the last second. A report
  used to be the last second alone - the one spent typing `/perf report` with
  chat open - so a minute of aiming showed carbCrosshair drawing nothing.
- **radio: the on-screen player** moves in the layout edit (2026-10-11; the
  Move controls mode is gone), has its own **Player scale**
  (resolution x its slider, its own font face and spacing - the helpers it
  shares with the window size themselves through a `unit` that is the menu's
  scale except while it draws), and puts its controls **below or above** the
  title; above, it is anchored at its bottom edge and grows upward.
- **Windows are drawn on screen, their saved position left alone**
  (`akacross.window` 0.9.2, refined): the per-frame clamp now applies to what
  is drawn and dragged from, so an auto-resize window that grows for a moment
  near an edge (radio's volume row) is not pushed for good. `smoke.sh` takes
  `SMOKE_PREP=<shell>` to put a setting in place before a shot.
- **A crash tabbing back in** (2026-10-11, `d3d9.dll+0x1A63E9`, "reading
  0xFFFFFFFF"): a misaligned `movaps` on a node DXVK had just popped off one
  of its free lists - heap corruption from earlier, surfacing when alt-tab
  rebuilt the swapchain. Cause not pinned. The one way our code could write
  past DXVK's memory is now closed: overlay host 0.5.2 checks every frame's
  lists against its totals (ImGui's DX9 renderer sizes the vertex buffer by
  the totals and copies every list) and skips, logs and forgets a frame that
  disagrees, and sizes the merged buffer by what it counted.
- **UI scale: hud's menu text ignored the scale** (`akacross.app` 0.3.3).
  hud draws its menu in mimgui's own face (its atlas belongs to the HUD's
  text), scaled with FontGlobalScale - from the UI scale recorded as the
  factor that face was baked at, when mimgui bakes it at 14 px x DPI. So the
  text started at 1.0 inside widgets sized for the slider: at 0.85 combo
  labels cut off, at 0.5 tabs overflowed and the icons (baked at the scale)
  shrank beside full-size text - until an Apply, and again every restart.
  The face's real bake is recorded and the icons merge at its size.
- **Menus shrink with the slider to its 0.5 minimum** (`akacross.scale`
  0.1.3): the font floor was 8 px, so the menu faces stopped shrinking (14 px
  at 0.57, autobind's 12 px at 0.67) while the widgets kept going - autobind's
  tabs read "Auto…", "Body…" at 0.5. It is 6 px now. `smoke.sh` takes
  `SMOKE_UI_SCALE=<f>` to shoot any menu at any scale; every menu was shot at
  0.5 and 2.0.
- **autofps at 2.0:** its columns were raw pixels (labels cut to "Swimmin",
  "Sniper sc"); they scale now and the label column fits the widest label.
- **Windows stay on screen as they open** (`akacross.window` 0.9.2): the
  clamp ran only when sizes were rebuilt, so an `onOpen` restoring a saved
  position (autofps) opened a grown window past the screen edge, its close
  button out of reach. Placement clamps every frame, with the drag's maths.
- **Errors outlive the session.** MoonLoader and SAMPFUNCS start their logs
  over at every launch; `perf_host` 0.3.1 archives each `(error)` with the
  12 lines before it to `logs/errors.log`. Open: badge died once with
  MoonLoader's "cannot resume non-suspended coroutine" inside `script.find`.
- Versions unchanged; each mod's in-game changelog says what a player notices.

## 2026-10-09 to 10-10: `/perf`, and nothing renders that did not change

One command profiles every akacross mod at once, and what it found was fixed:
on Unity Roleplay the frame went from 6.5 ms (154 fps) to 2.25 ms (444 fps).
Details and numbers: [PERF.md](PERF.md).

- **`/perf`** (`akacross.perf` 0.2.2, `perf_host`): per mod, per loop,
  handler and window - time per frame, worst call, Lua allocation;
  `/perf report` to `logs/perf.log`. Every entry loads it first (PERF-1).
- **No frame with nothing on screen** (`akacross.app` 0.2.0) - an idle mod
  cost 0.13-0.18 ms just building an empty ImGui frame.
- **Frame HOLD** (mimgui wrappers, `akacross.window` 0.9.0): a passive
  window redraws at its own rate (`refresh`) and the overlay host repaints its
  last frame in between - minimap and speedometer 60 Hz, radio's controls and
  hitinformer 30, vstorage and wanted 15. **Menus idle** at 15 Hz while not
  touched (window 0.9.1, app 0.3.2; radio's settings and fastmap's full map
  30). hud's elements record at 60 Hz (`akacross.draw` 0.5.0 `refresh`).
- **The overlay host**: unchanged frames are kept, not resent
  (`overlay_client` `send`), the sorted list is reused, every mod's windows
  are drawn in ONE render call (0.5.0) and its own frame is held while its
  streams are unchanged (0.5.1): 0.37 -> 0.12 ms.
- **Hotkeys** test the trigger key first (`akacross.hotkeys` 0.2.1): the
  chat/dialog gate and full match ran for every mod every frame.
- **Config** change detection compares values in place (`akacross.config`
  0.5.0) instead of encoding every table twice a second.
- **Per mod:** fastmap's minimap passes (scratch tables, vehicles at 10 Hz,
  per-pass rows) and main-loop rows; radio's cover art decoded in the read
  lane (157 ms render-thread hitch gone), cached menu rows, loop rows;
  carbCrosshair 1.2.1 builds a frame only while the crosshair shows;
  VehicleExplosionTimer reads the burn timer first (0.21 -> 0.04 ms).
- **Fixes found on the way:** fastmap re-downloaded `sa_map.png` every
  launch (an installed manifest for another version was trusted -
  `akacross.deps` 0.9.4-0.9.6); hud crashed at startup when an asset
  callback ran its initializer synchronously (deps 0.9.3).

## 2026-10-08: Unity Roleplay replaces Paraiso

Paraiso (PGRP) support is removed everywhere. Unity Roleplay (URP) takes its
place as a **mock**: every mod recognises it, and nothing server-specific runs
there until it has been captured from the live server. Unity runs NGG's script,
not Horizon Gaming's, so nothing is carried over from Horizon, Paraiso or
Lawless. The slots and how to fill them: [URP.md](URP.md).

- **Shared runtime.** `akacross.rp` 0.3.0: `profiles.urp` (matches
  `Unity Roleplay`) replaces `profiles.prp`. It has no mute, welcome, org or
  stats patterns and no stats command. `akacross.login` 0.1.4 sends no `/stats`
  for a profile without one, so a reload on Unity does not put an unreadable
  reply in chat. `akacross.badges` 0.2.0: `lists.urp` is empty and the Paraiso
  colours are gone.
- **autobind** (`autobind.chat` 0.4.11): Paraiso's two handlers out, an empty
  Unity table in.
- **badge** (`badge.servers` 0.2.0): the second pin is URP. The config goes to
  layout 2, and a pin saved as 2 (PGRP) goes back to Auto. A detected Unity
  says "no badge colours for it yet" rather than "0 loaded".
- **hud**: Paraiso's signature entry, layout defaults and the `pgaming -> prp`
  key rename are gone; a saved `prp` layout is dropped as a stale key. Unity has
  no entry, so hud leaves Unity's own text alone and passes its health figure
  through raw.
- **vstorage, wanted**: `source/prp.lua` deleted from both and unwired from
  `DEPENDENCIES`, the repair lists and the registries. On Unity both report
  "no source" and send nothing.
- hitinformer was already Unity-aware and is unchanged.
- Tests: rp, login, badge, hud, vstorage, wanted and source suites updated.
  The Paraiso sections are replaced by Unity ones (recognised, nothing
  borrowed, nothing sent).
- Versions unchanged (all still ahead of their tags); each mod's in-game
  changelog for its current version says what changed.

## 2026-10-08: assets by hash, one badge table, a host suite and a page for every mod

The last rows of the master prompt for every mod but sprint and camera
(BOOT-5, CO-7, CO-8, TEST-2, REL-2; CFG-4 was already done).

- **Assets by hash (BOOT-5).** `akacross.deps` 0.9.2 `syncAssets{mod}`: a
  mod's installed manifest against `resource/` - missing or REPUBLISHED files
  are fetched. autobind's own helper is now this one (`autobind.core` 0.5.1);
  fastmap syncs its map and icon atlases at startup (a republished overview
  DDS used to stay old forever); hud lists its 46 per-icon files and the
  atlas, which nothing ever fetched; hitinformer ships `ASSETS` for its
  hitmarker, two sounds and fonts, which used to arrive only in the zip. A
  working copy (no manifest) keeps the fetch-when-missing path.
- **One badge table (CO-8).** autobind's FactionBadge reads `akacross.badges`
  per server (`autobind.hud` 0.7.1) instead of its guarded-faction colours
  plus `extraBadges`: your own faction's badge, on Paraiso too.
- **Badge through the overlay host (CO-7).** badge draws its D3D font through
  `akacross.draw` as `badge:text` (150, between hud and autobind). Checked in
  moondev on a mock Horizon server with an LSPD colour.
- **A host suite for every mod (TEST-2).** The pure logic of six entries moved
  into `lib/<mod>/` with a plain-luajit suite each: `sensitivity.look` (31
  checks - the moondev probe's maths), `badge.servers` (17), `autofps.pacing`
  (27 - the signature scan against a fake samp.dll), `autologin.accounts` (30
  - a stand-in for the AES DLL), `keybinds.lines` (23), `scriptHelper.scripts`
  (14).
- **Found on the way.** autologin answered the change-password dialog (5) when
  it came as an input box - `style == 1 or style == 3 and id ~= 5` is
  `style == 1 or (...)` in Lua. badge's "unrecognised server" notice could
  never fire (it ran only on a change, and unknown is nil before and after).
  `manifest.lua` used the entry's file name as the mod's own lib root, so
  `lib/scriptHelper/` was invisible to the checks (`!scriptHelper.lua`); it
  reads `MOD_ID` now, and `release_check.py` maps the entry name the same way.
  gamesettings, hitinformer and sensitivity hard-coded their version as a
  fallback (META-1 forbids it now).
- **A docs page for every mod (REL-2):** [AUTOFPS.md](AUTOFPS.md) (+
  [AUTOFPS_FRAME_PACING.md](AUTOFPS_FRAME_PACING.md)),
  [AUTOLOGIN.md](AUTOLOGIN.md), [BADGE.md](BADGE.md),
  [GAMESETTINGS.md](GAMESETTINGS.md), [HITINFORMER.md](HITINFORMER.md),
  [RADIO.md](RADIO.md), [SCRIPTHELPER.md](SCRIPTHELPER.md),
  [SENSITIVITY.md](SENSITIVITY.md).
- entry_check: BOOT-5 (ASSETS are synced), CO-7 (no render* natives outside
  `akacross.draw`; fastmap's GPS road line is the named exception), META-1
  (no hard-coded version).
- Versions unchanged (all still ahead of their tags).

## 2026-10-08: one header, one changelog command, commands handed back

The edges of every entry (META-1..4, LOG-3, LIFE-1/2/4, BOOT-6), every mod
but sprint and camera; `entry_check.lua` holds them.

- **Header (META-1/2).** The same six lines on top of every entry:
  `-- SPDX-License-Identifier: GPL-3.0-or-later`, `script_name(<mod id>)`, a
  description, the version, `script_authors("akacross")` and
  `script_url(<repo>)`. radio was `Radio` and scriptHelper `Script-Helper`;
  both are their mod ids now. Nothing on disk was keyed on those names except
  a saved log level, which `akacross.log` 0.2.2 (`formerly =`) carries over
  once; scriptHelper still shows "Script-Helper" in chat. autobind's branch
  URLs keep their trailing slash although its `script_url` lost it.
- **`/<cmd> version` (META-4).** Every entry has a `CHANGELOG` table with
  player-facing lines for the version it runs, handed to its release;
  `akacross.updater` 0.3.1 answers `/<cmd> version` with the version (and
  channel), then those lines - the same ones the "updated to" notice shows.
  autobind's own `/ab version` became the shared one (it publishes
  `changelog.json`). hud's table gained the missing 1.4.44-1.4.49 entries.
- **`ready - ...` (LOG-3)** in every mod's log once startup is done (new:
  autofps, autologin, radio, scriptHelper).
- **SA-MP gate (LIFE-1).** hud and radio waited for SA-MP without checking it
  was loaded, spinning forever in single-player. Every mod requires
  SAMPFUNCS.asi + CLEO.asi and says so in its log when it is missing
  (decided 2026-10-08: SAMPFUNCS is the SA-MP API; RakLua/SF.lua/sampapi is
  an unmaintained stand-in). The RakLua fallback block that autobind,
  autologin and scriptHelper carry is one verbatim block (`samp_layer.lua`).
- **Chat commands (LIFE-4, LIFE-2).** New `akacross.commands` 0.1.0: every
  mod registers through it and `onScriptTerminate` hands back exactly what it
  registered, nothing while the game quits. radio, scriptHelper and autobind
  called SA-MP during a quit to unregister theirs; autobind walked its command
  table (which would also remove a name it had left to a claim's owner) and
  never handed back `/ab` and `/autobind`; most mods handed back nothing.
  `autobind.commands` 0.4.9.
- Every entry reads `thisScriptRef` after its identity locals (META-3; no
  `script.this` / `thisScript()` left).
- Checked: every check.sh (`commands_test` 15, `release_test` 39, `log_test`
  97), entry_check mutation-tested per new rule, and every entry started in
  moondev with its menu open on 1.72 and 1.92.8. moondev reports the version
  as empty, so `/<cmd> version` there is covered by the host test only.
- Versions unchanged (all still ahead of their tags).

## 2026-10-07: one coordination shape, a smoke run and a release check

The sixth part of the shared entry shape (CO-1..4), plus the test wrapper
everywhere (TEST-1) and the release rule made checkable (REL-1). Every mod but
sprint and camera; `entry_check.lua` holds the CO rules.

- **One claim set per entry (CO-1).** `akacross.claims` 0.3.0 `join{}`:
  setup, the claims, a cached `owns`, `want(name, on)`, the two-second
  refresh (`tick()`), `loaded()` for `onScriptLoad` and `shutdown()` - the
  code eight mods each carried. The claims row is required now (a single
  file the bootstrap repairs), and every claimant refreshes when another
  script loads (LIFE-3), which badge, hud and autobind did not.
- **The game-radio patch has one writer.** radio's No Radio and autobind's
  both write the instruction at 0x4EB9A0 and restored each other's bytes.
  Both claim `game.radio` while on; radio supersedes autobind, and autobind
  re-checks every tick, so it writes again once radio lets go - unloaded, or
  its own toggle off - and turning autobind's off still brings the radio back
  (`lib/autobind/test/radio_claim_test.lua`, 7 checks).
- **Server detection is akacross.rp's (CO-4).** `rp` 0.2.8 `tick()` is the
  once-a-second attach every mod wrote (hud, vstorage, wanted, keybinds and
  autobind each had their own); `serverName()` keeps the name even when no
  profile matches. badge's hostname table is gone - its colour tables are
  chosen by rp's profile, and the /bsettings pin still wins. hitinformer's
  `servers.lua` 0.3.0 reads `rp.serverName()` instead of polling; leaving a
  listed server for an unlisted one keeps the names hidden until a reload
  (the safe direction). autobind's chat handlers follow `rp.onProfile`; on an
  unknown server they are left alone, as before.
- **Dialogs and the chat gate (CO-2, CO-3)** have one shape: autobind's gate
  comes from its entry's optional `chatGateM` row like vstorage's and wanted's.
- **Tests (TEST-1).** Script-Helper has a `check.sh` (every mod but sprint and
  camera does); hud's element-editor suite runs (fixed for the akacross.app
  frame - it had been failing since the UI pass), badge runs `rp_test`. New
  `SMOKE=1` stage (`lib/akacross/test/smoke.sh`): the entry runs in moondev in
  a throwaway sandbox, opens its menu and fails on any runtime error (moondev's
  own gaps - lanes, `mem.hex2bin`, Win32, `crypto_lua` - are listed and
  skipped). All 16 pass on 1.72 and 1.92.8.
- **Releases (REL-1).** `release_check.py` (check.sh stage 4c) compares every
  shipped file with the release clone's tag: a tagged version whose bytes
  changed fails. None does - every mod is ahead of its tag. The release
  manifest stage now uses the clone's newest tag as its baseline by default,
  which caught five files that removed exports without raising `_COMPAT`
  (`autobind.core`, `autobind.hud`, `autobind.keybinds`, `autobind.ui.menus`,
  `fastmap.settings`) and `autobind.errors` changed under 0.1.2 (now 0.1.3).
- Also: `autobind.chat` 0.4.10, `autobind.hud` 0.7.0, `autobind.features`
  0.2.10; autobind's never-read server name/IP buffers are gone.
- Nothing was synced, tagged or pushed. Versions unchanged (all already ahead
  of their tags).

## 2026-10-07: one update flow for every mod

The fifth part of the shared entry shape (UPD-1..3): every mod but sprint and
camera updates through one `akacross.updater` release, drawn by one
`akacross.update_ui` window, and `entry_check.lua` proves it. Before this,
13 mods had no updater at all, radio installed without asking, hud had no
typed `/hud update`, and only autobind showed what an update would do.

- **autobind's update system, promoted.** Main and beta channels picked by the
  check (beta only when opted in and level with or ahead of main), the ahead
  state (a development or beta build) with its opt-in downgrade, Reinstall,
  the per-file plan read before anything runs (conflicts with another
  installed mod refused), the integrity check against the local manifest, and
  the published changelog - every mod has them now. autobind's own copy
  (`autobind.core` -500 lines, its update and changelog windows) is gone.
- **Offer only, everywhere.** A check offers: a chat line, a toast and a
  banner at the top of the menu. Install, the update window or a typed
  `/<cmd> update` installs. radio's Auto-update setting is gone.
- **The startup check is OFF by default** in every mod (Interface tab >
  Updates). keybinds and autobind used to check by default; that preference is
  not carried over. Beta (hud, autobind) and an update in flight are carried
  over once, so the "updated from" notice survives the switch.
- **Updated from X to Y (UPD-3)** after every update, with that version's
  changes (the entry's changelog, else the published `changelog.json`).
- State lives in `config/<mod>/update.json` (`checkForUpdates`, `beta`,
  `branch`, `lastVersion`, `updateInProgress`).
- **Publishing (not done here):** a repo is checkable once its main branch
  serves `update.json` (`manifest.lua <mod> --update-json`) or `<entry>.txt`.
  keybinds, hud and radio do; the other twelve need it on their next release.
  Until then their check is silent unless asked.
- `lib/hud/files.lua` 0.1.2 (its update prompt went to the shared window),
  `autobind.ui.menus` 0.4.0, `autobind.ui.style` 0.3.5, `autobind.commands`
  0.4.8. autobind's `release_plan_test` moved into `release_test` (35 checks).
- Checked: every check.sh, the menus under moondev on 1.72 and 1.92.8
  (unchanged but for autobind's update button and the new Updates sections),
  the update window, and the carry-over reader on tagged and plain values.
- Versions unchanged (none released since 2026-10-06).

## 2026-10-07: one bind set for every mod

The fourth part of the shared entry shape (KEY-1..3): every mod but sprint and
camera keeps its binds through one `akacross.hotkeys` set, and
`entry_check.lua` proves it. The entry declares its binds, rows and actions;
the set snapshots the shipped chords, repairs a file in which every bind is
empty, polls behind one gate (no rebind armed, no text field focused, no chat,
dialog, scoreboard, console or pause menu, then the mod's own), routes an
armed capture ahead of Escape, draws the shared row editor and restores the
chords on a reset. Gone from the entries: four poll gates, three repairs, two
spellings of the same calls, and a cancel by hand at every tab change, close,
reset and terminate (`akacross.keybinds` 0.4.0 lets an armed rebind lapse once
its editor is not drawn).

- **Menu key everywhere (KEY-3).** New, unbound: autobind, autofps, autologin,
  badge, driving, fastmap, hitinformer, radio, scriptHelper, vstorage and
  wanted. hud (ALT+J), sensitivity and gamesettings (F6) and keybinds keep
  theirs; keybinds' `MenuKey` is `Menu` now (`interface.json` layout 2 moves a
  saved chord over).
- **autobind** uses the shared row editor on its Keybinds page and for each
  locker kit; its card editor and its own dispatch loop are gone.
- **radio** keeps its hotkeys in `keybinds.json` (moved once from
  `settings.json`, layout 2) and polls them like every mod, mouse buttons
  included, instead of matching window messages.
- **One chord, one action.** A chord that fires claims its last key for that
  pass, so ALT+V no longer also fires a bind on V (autobind's locker rule,
  every mod's now).
- **Typing is never a bind.** A focused ImGui text field in any mod blocks
  every mod's binds (fastmap's rule, every mod's now).
- autofps, autologin, hitinformer and scriptHelper loop every frame so a key
  press is seen; their own work keeps its old interval (100 ms, 1 s, 100 ms,
  the dirty save). radio's loop keeps its 50 ms beat behind a frame-rate poll.
- `akacross.config` 0.4.1: a migration step gets the raw file text (a renamed
  key never loads); `hotkeys.chordFromRaw` reads a saved bind from it.
- Checked: every check.sh, `hotkeys_test` (26), the menus under moondev on
  1.72 and 1.92.8 (unchanged outside the Keybinds/Interface tabs), and the
  `MenuKey` -> `Menu` move on a real saved `interface.json`.
- Versions unchanged (none released since 2026-10-06).

## 2026-10-07: one UI half for every mod

The third part of the shared entry shape: every mod with a menu (all but
sprint and camera) builds it with the same library, `akacross.app` 0.1.0, and
`entry_check.lua` proves it (UI-1..11). The entry declares what is its own -
its accent, its windows, its font faces, a few hooks - and the app does the rest
in one order: `OnInitialize` (no `imgui.ini`, scale, DPI, a font atlas
REBUILD, theme, window sizes), the UI-scale commit before the next frame, the
registry with the shared `#1A2029` title bar, the frame (toasts, windows,
modals) and its cursor and cross-mod layer wiring. Gone from the entries: 15
copies of that code, which had drifted.

- **Fonts at boot.** driving, fastmap and autobind appended their fonts at
  boot, so their toasts (and driving's menu) drew in mimgui's face until the
  first Apply. All three use the family face from the first frame now.
- **Title bar.** badge (ImGui's purple bar) and gamesettings (a left-aligned
  bar of its own) wear the shared bar.
- **Interface tab** (the shared UI scale behind Apply/Revert), new in autofps,
  autologin, snipertoys and scriptHelper, each with a persisted `uiScale`.
  autobind's own slider is the shared tab now (`akacross.interface` 0.1.2 adds
  `min`/`max`; autobind keeps 0.5-5.0x, and its schema range follows).
- **Font atlas**, new in autofps, autologin, badge (was its own rebuild),
  snipertoys and scriptHelper (was an appended face pushed per window). hud
  keeps `fonts = false`: `akacross.draw_imgui` owns that state's atlas.
- **Cross-mod layers** (z-order and click arbitration), new in autofps,
  autologin and badge. **Toasts**, new in badge. **Escape** closes
  `/bsettings` (badge had no `onWindowMessage`).
- **Exit gate.** scriptHelper drew through teardown (`return true`); its frame
  checks `terminating` now, set first in `onScriptTerminate`.
- badge loads `akacross.mimgui` instead of stock `mimgui`.
- autologin's manager window opens centred; it used to start in the corner
  (its own screen size read 0x0 on the first frame).
- autologin and scriptHelper keep their core job without `lib/akacross`: the
  UI rows are one all-or-nothing group of `required = false` rows, like
  snipertoys, sensitivity and gamesettings.
- `akacross.app` absorbs a scale request made before the renderer exists (a
  config load) into the boot bake. Radio's layout moved 3-5 px without it:
  mimgui floors the style after `OnInitialize`, and a second bake on the first
  frame put the unrounded sizes back.
- Checked under moondev: every menu drawn before and after; keybinds, hud,
  vstorage, wanted, radio, sensitivity and scriptHelper (outside its new tab)
  are pixel-identical. New: `lib/sensitivity/test/check.sh`.
- Versions unchanged (none released since 2026-10-06).

## 2026-10-07: one logger and one config path for every mod

The second half of the shared entry shape: every mod but sprint and camera now
logs and keeps its settings with the same lines, and `entry_check.lua` (was
`boot_check.lua`; the "entry shape" stage of every `check.sh`) proves it.

- **Logger (LOG-1/2).** Every entry has `local log = logM.setup{name =
  scriptName}` and one `/<command> log [level|area]` subcommand of the same two
  lines, answered before anything else is parsed. New: badge (`/bsettings
  log`), radio (`/radio log`), scriptHelper (`/sh log`; `/sh.log` still
  works). The chat-helper mods (hitinformer, snipertoys, sensitivity,
  gamesettings, radio) take only `say` from `akacross.chat`. `print()` is left
  only where it must be - before any library loads, "cannot start", and output
  a command asked for - each marked `-- print: <why>`; badge's six prints and
  autobind's "has initialized" line go through the logger now.
- **Config (CFG-1/2).** Every mod has one `cfg = configM.open(...)` set with
  `cfg:autosave{quiet = 2000}`, `cfg:poll(getGameTimer())` in its loop and
  `cfg:flush()` in `onScriptTerminate`, the game quitting included (the writes
  are staged with a `.bak`). Gone: hitinformer's 1 s save timer, sensitivity's
  edit watcher, vstorage's window-position timer, the save-on-close paths, and
  vstorage/wanted/snipertoys losing edits on `/q`. New sets: autofps
  (`config/autofps/`, importing `config/autofps.json` once), autologin (its
  AppData settings, importing `autologin.json` once; `account.base` is now
  written staged with a `.bak`), and autobind's set moved from
  `autobind.core` into the entry. hud's HUD file and badge still autosave only
  while the player's own Auto-save toggle is on.
- **Schema (CFG-3), `akacross.config` 0.4.0.** keybinds' schema engine moved
  into the library, so no mod carries its own: each registration declares
  `schema = {version, migrations, wipeBelow, ranges, ...}`. The layout is read
  from the raw bytes (in the file for keybinds and hud, else
  `<dir>/layouts.txt`); a newer or too-old layout is never loaded but kept as
  `<name>.schema<N>.json`, with a note shown once in chat. Every load repairs
  against the registered defaults - a wrong type or NaN goes back to its
  default, absent keys stay absent - and `ranges` replace the hand-written
  clamp functions of hitinformer, snipertoys, sensitivity and autofps. hud's
  own version gate and keybinds' engine are gone (keybinds -240 lines).
- `akacross.config` 0.4.0 also throttles `poll()` itself (`every = 500`) and
  adds `touch()`, `notes()`, `outcome()`. `autobind.core` 0.4.6,
  `autobind.commands` 0.4.7, `fastmap.gps` 0.1.1 (logs instead of print).
- Checked on a copy of a real `config/` under moondev: no file repaired or
  wiped, every bind and setting carried across. The first version of the repair
  re-added autovest skins the player had deleted (a clear hook empties those
  lists); absent keys are never filled in now, and a host test holds it.
- Versions unchanged from 2026-10-06 (none released since); vstorage 0.1.7
  and wanted 0.2.7 still carry it unreleased.

## 2026-10-06: one bootstrap for every mod

Every mod except sprint and camera now starts through the same block of code,
byte for byte: fetch `lib/akacross/deps.lua` when it is missing or too old,
sync against this release's manifest, repair missing files, then load the
mod's `DEPENDENCIES`. The block cannot live in a library (it is what repairs
the library), so each entry carries a copy, and
`lib/akacross/test/entry_check.lua` (stage "entry shape" of every `check.sh`)
fails any copy that drifts from `lib/akacross/test/boot_block.lua`, any second
loader left beside it, and any self-heal list (`OWN_FILES`) that misses a file
the release ships. Only three identity locals differ per mod: `MOD_ID`,
`REPO_URL` and `RELEASE_REF`.

- Repairs are pinned to the running version's tag (`v<version>`, autobind's
  plain `<version>`), never a branch: a repair can no longer install newer
  code than the version that is running. Before: driving, fastmap, hud,
  vstorage and wanted repaired from `main` first; autobind from its channel
  branch.
- New to self-heal and release manifests: autofps 0.5.3, badge 0.4.5,
  hitinformer 2.0.1, snipertoys 0.1.5, sensitivity 0.5.1, gamesettings 0.2.1,
  radio 2.2.1, autologin 0.3.3 and scriptHelper 1.7. Each used to stop with
  "missing module" (or a stack trace, for radio) when part of `lib/` was
  absent; each now fetches what it ships. Their REQUIRED/UI_MODULES lists and
  inline fallback loops are gone; the optional UI groups of snipertoys,
  sensitivity and gamesettings stay all-or-nothing, over `DEPENDENCIES` rows
  marked `required = false`.
- autologin and scriptHelper keep their promise to run without
  `lib/akacross`: every akacross row is `required = false`. What changes is
  that a missing file is now fetched instead of only being done without.
- autobind 1.8.32b68: its own downloader (dependency scan, native progress
  window, in-place init, `deps.sync` call, require loop) is replaced by the
  shared block. Its fonts became hash-checked `ASSETS`; see
  [CHANGELOG.md](../CHANGELOG.md).
- Self-heal lists completed: driving, vstorage, wanted, fastmap, hud and
  autobind were missing files their releases ship (`draw`, `draw_imgui`,
  `fonts`, `render`, `overlay_toasts`, `ui`, `element_editor`).
- radio 2.2.1 gains `script_version` (it had only `VERSION_TEXT`) and a
  `_VERSION` in each `lib/radio` file, which the release manifest needs.
- keybinds 0.2.2, driving 0.1.9, fastmap 0.2.3, hud 1.4.50: the block above,
  nothing else. vstorage 0.1.7 and wanted 0.2.7 carry it unreleased.
- Tooling: `lib/akacross/test/exports.lua` reads `M.a, M.b = ...` exports and
  no longer mistakes `require('m').new{}` for the module; new check wrappers
  for radio, autologin and keybinds.

## 2026-10-03: vstorage 0.1.7, wanted 0.2.7 - the chat gate

- Both: lines they hide or rewrite go through the shared chat gate
  (`akacross.chat_gate`), so every script loaded after them still reads the
  line as the server sent it - vstorage's storage lines no longer vanish for
  wanted. Without the gate they hide lines the old way. Optional dependency;
  both self-heal lists include its three files.
- Both ship `rp` 0.2.5: the character name drops colour codes, so vstorage no
  longer files garages under autobind's greyed `{afafaf}Name`.
- Both ship `login` 0.1.1: a `/stats` another script sent no longer cancels
  ours unless its reply actually reached us. PE-MENU hides the replies to its
  own login `/stats`, so wanted never learned the lawyer job, never sent
  `/wanted` and never showed the list; now the owner asks once more.
- The chat gate (0.2.0) now hides lines inside samp.dll's chat-message
  handler (`akacross.chat_hook`, 0.3.7-R5 only), after every script has had
  the line, instead of relying on script order. Both self-heal lists gain
  `akacross/chat_hook.lua`.
- Reloading wanted or vstorage mid-session no longer leaves it dead
  (`login` 0.1.3, `rp` 0.2.7): a script that loads already spawned resumes the
  login with the name from the game and asks `/stats` once - at once if it
  owns the request, otherwise only if no other script asks within 6 seconds.
- The login `/stats` reply is hidden again when vstorage or wanted sent it:
  through the gate, for the client only (`rp` 0.2.6 knows Horizon's eight
  reply lines, `login` 0.1.2 marks only the reply to our own request).

## 2026-10-01 releases

Published to GitLab from the workspace: autobind 1.8.32b67 (beta), autofps
0.5.2, autologin 0.3.2, badge 0.4.4, camera 0.1.2, driving 0.1.8, fastmap
0.2.2, hitinformer 2.0.0 (new project), hud 1.4.49, scriptHelper 1.6,
sensitivity 0.5.0, snipertoys 0.1.4, vstorage 0.1.6 and wanted 0.2.6. Each
ships the shared runtime as of this date: the `akacross.log` file and `log`
subcommands, the shared toast stack (notifications 2.1.0), drawn text
widths, login command sequencing and claim arbitration. The entries below
that were written before publishing are part of these releases.

- autobind 1.8.32b66-b67: the faction badge has one owner, the screen text
  is edited on screen, and the game radio command is `/gameradio`. See
  [CHANGELOG.md](../CHANGELOG.md).
- hud 1.4.49: "Edit Text On Screen" in the Elements tab, on the shared
  on-screen text editor (`akacross.element_editor`, `hud.element_editor`).
- badge 0.4.4: the badge is drawn by one script at a time; it takes over as
  soon as autobind's own Badge element is switched off (akacross.claims).
- scriptHelper 1.6: the menu has Lua, CLEO, ASI and SAMPFUNCS tabs, with
  Load, Unload and Reload for SAMPFUNCS plugins and a refresh of the plugin
  folders.
- autofps 0.5.2, autologin 0.3.2, camera 0.1.2, snipertoys 0.1.4: on the
  shared logger (a `log` subcommand, logs\akacross.log) and the shared
  runtime above; no change of their own.
- fastmap 0.2.2: also ships `fastmap.gps.config` and `fastmap.gps.render_map`
  0.1.2, whose content had changed under 0.1.1.

## 2026-09-27: vstorage 0.1.6, wanted 0.2.6 - login command sequencing

- vstorage: read storage once after login, behind spawn/streaming, dialog,
  mute, focus and AFK guards. The new Read storage once after login setting
  defaults on; a missing reply times out without resending or eating the next
  manual dialog.
- wanted: wait for the shared login sequence before Horizon's first /wanted,
  then retry on the normal timer until a list (including an empty one) arrives.
  First /wanted after login defaults to 20 seconds, adjustable from 10 to 60.
- Both mods can send the bounded shared /stats request when they own rp.stats.
  wanted was already 0.2.6 in this workspace; the requested version is retained.
- See [LOGIN_SEQUENCING.md](LOGIN_SEQUENCING.md) for verification and the limit
  of predicting another script's send without observing its private guards.

## 2026-09-26: fastmap 0.2.2 - the full map zooms to 4x

- The full map's wheel zoom stops at 4x instead of 3x: a cell 1024 px across,
  which the satellite map's 1024 px detail tiles fill at about 1:1. The drawn
  map's source has 512 px a cell, so it is magnified about 2x at the top.
- The Start zoom slider (Full Map tab) goes to the same limit; it reads the
  wheel's maximum instead of repeating the number.
- Tested in moondev: the wheel stops at exactly 4.00 from 2x in seven notches,
  and both maps draw there from their top detail level.

## 2026-09-26: fastmap 0.2.1 - mimgui 1.92.8 fixes, compass and style settings

- Triangle markers drew twice as heavy under mimgui 1.92.8: the height arrows
  of checkpoints, vehicles and players, and your own arrow. ImGui 1.72 clamped
  the mitre at every corner sharper than 90 degrees (`IM_FIXNORMAL2F` held the
  averaged normal's squared length at 0.5 or more), so a closed triangle's
  outline came out at (1 - cos corner) of the width asked for, about half. The
  map asked for double to make up for it. ImGui 1.92.8 mitres exactly, so it
  drew what was asked. Every outlined triangle now goes through one helper
  (`outlinedTriangle`) that takes the width to show and passes 1.72 double;
  nothing changes on 1.72.
- The full map no longer drifts off centre. Its position was a saved,
  draggable anchor, set to the screen centre once and never put back, so a
  drag or a clamp at another resolution left it against the edge bound: a
  1920x1080 config holding 942, 522 is the map 18 px up and left. It is now
  always the middle of the screen, derived whenever the sizes are rebuilt, and
  not draggable; the edge gap is at least half the frame. A resolution change
  is noticed (the screen size is read each tick) and rebuilds the sizes, the
  scale factor and the fonts.
- New Compass tab, per map: show, north only, size, letter size, border width,
  rounding, distance from the edge, opacity, box/border/letter colours with
  alpha, and the letters' font. The font is one face for both maps, picked
  from the shared font list; only a listed family is baked.
- New Style tab, per map: marker outline width and colour, your arrow's
  colour, empty vehicles' colour, gang zone opacity (times the alpha the
  server gave each zone; 0 hides them), and the map image's brightness and
  opacity (markers, turfs and the route stay as they are). Each tab has a
  reset for the map it is on.
- Saved in `config/fastmap/style.json`. The defaults are the old look.
- mimgui 1.92.8 differences found on the way: `AddRect`, `AddPolyline` and
  `PathStroke` take `thickness` before `flags` (akacross.mimgui.compat72 keeps
  the 1.72 order); `AddTriangle` is unchanged, but its stroke mitres as above,
  so a very sharp turn in a thick GPS route can now draw a spike (read from
  the source, not seen in testing); the DX9
  backend sets linear min/mag filtering and CLAMP addressing but not
  `D3DSAMP_MIPFILTER`.
- Tested in moondev on 1.92.8 and 1.72: markers at every height against the
  1.72 look, the full map centred from the saved 942, 522 and after a
  resolution change, both tabs, each style option on both maps, the compass
  font re-bake, and a style.json save/load round trip.

## 2026-09-26: fastmap 0.2.0 - sharp maps up close

- Both map images are rebuilt from new sources: the drawn map from a
  6144 px original (was a softer 4096 px copy with ringing on every edge), the
  satellite map from a 48000 px version of the same image the old
  4096 px atlas was made from. Same layout; the drawn map's greens and water are the
  source's (slightly lighter). `lib/fastmap/test/build_map_assets.py` builds
  everything from the two images.
- The overviews (`sa_map.dds`, `sa_map_hd.dds`) stay 4096 px DXT1 with a full
  mip chain, so memory and load time are unchanged. Past the zoom where a
  cell of the overview would be magnified (341 px a cell on screen), each cell
  is drawn from a detail tile instead: new `fastmap.tiles` 0.1.0 streams them
  out of three packs, `sa_map_tiles_512.pak` (25 MB, 6048 px across),
  `sa_map_hd_tiles_512.pak` (25 MB) and `sa_map_hd_tiles_1024.pak` (101 MB,
  12192 px across, 3x the old atlas). Only the cells on screen load, nearest
  the middle first, four reads at a time and one texture a frame; a cell draws
  the overview (or the level below) until its tile is in. Tiles are freed 15 s
  after they were last drawn, and at most 48 MB are resident.
- The satellite map has two tile levels because the game draws ImGui without
  mipmapping (the DX9 backend never sets `D3DSAMP_MIPFILTER`): a texture
  shrunk past 2x shimmers, so no level is drawn at under half its size, and
  the 512 level covers the zooms where the 1024 one would be.
- Each tile carries 4 px of its neighbours so bilinear filtering is seamless
  across cells under both mimgui builds (1.72 WRAP, 1.92.8 CLAMP).
- The packs are `lazy` in ASSETS: fetched the first time the map is zoomed in
  far enough to want them, the satellite's only with HD on. A download lands
  as `<pack>.part`, is checked to be a whole pack, then renamed into place.
- `akacross.textures` 0.2.0 (shared, backward compatible): byte-range reads
  (`path` may return `path, offset, size`), `want(name, priority)`,
  `cancel(name)`, `release(name)`, and a lane that fails to start switches the
  loader to sync reads once instead of per texture.
- Also in 0.2.0, from 95111e4: the mini map follows the game radar (range,
  visibility flags, Blips Only, flashing), zooms with presets on Z, and pins
  edge icons to the rim.
- Tested in moondev (1.92.8 and 1.72): full map at zoom 1-3 and the mini map
  at every preset, fixed north and rotated, on both maps; tiles against the
  old atlas at the same positions; no seams at cell edges; idle release after
  closing the full map. `lib/fastmap/test/tiles_test.lua` (49 checks) runs in
  `check.sh`.

## 2026-09-25: hitinformer 2.0.0 - joins the shared runtime

- New to the workspace: a rebuild of Musaigen's "Absolute Damage Informer"
  1.0.3 (recovered from its stripped LuaJIT bytecode), rewritten on the shared
  runtime in the snipertoys/sensitivity entry shape with driving/wanted's UI
  stack: `akacross.window` menu and overlays, `akacross.style` (red accent
  pair #E85D4F / #793029), `akacross.cursor`, the shared Interface tab and font
  atlas, `akacross.config` JSON in `config/hitinformer/`, `akacross.log`, and
  `akacross.draw` (submitted through the overlay host at priority 110, above
  hud's 100) for the native damage numbers and hitmarkers with fonts from
  `akacross.render`'s refcounted cache.
- Files moved out of the old `Hit Informer/` folder: hitmarkers in
  `resource/hitmarkers/`, sounds in `resource/audio/hitsounds/`, the damage log
  in `logs/hitinformer/<date>.log`.
- Removed on purpose: bullet tracers (other players' shot origins), the
  other-player hit log, and names/ids in the damage log on any server. Only
  our own bullet sync and damage RPCs are read.
- Roleplay servers: on Unity Roleplay, Horizon and Lawless (a constant in
  `lib/hitinformer/servers.lua`, not a setting) the hit feed leaves out names,
  ids and an attacker's distance - the metagaming information that gets
  players banned there. Everything else works as on any server. Until the
  server name has been read, the feed treats the server as listed.
- While the settings window is open every drawing shows a template: a sample
  number and hitmarker loop at the aiming crosshair (TheCamera
  m_f3rdPersonCHairMultX/Y, 0xB6EC14/0xB6EC10), and the overlays get a caption,
  an accent outline and sample lines matching the Lines setting.
- Damage numbers and hitmarkers pair the damage RPC (real damage) with our
  bullet sync hit point (exact position) instead of estimating damage from a
  weapon table; without lag compensation they fall back to a bone of the
  reported body part. Accuracy no longer counts player hits twice.
- `lib/hitinformer/test/check.sh` runs the shared audits plus a 110-check host
  suite (pairing, who-goes-where formatting, feeds, log writes, the
  roleplay-server gate, the draw pass and the template).
- Licensing: GPL-3.0 like the other public mods, `script_authors("akacross")`,
  and a "based on Musaigen's Absolute Damage Informer (2019)" credit in the
  header, the About tab and the README. No code or assets from the original
  ship: the hitmarker (`resource/hitmarkers/cross.png`) and hit sounds
  (`resource/audio/hitsounds/tick.wav`, `thud.wav`) were generated for this
  release. The release repo adds `THIRD-PARTY.md` (MIT notices for mimgui,
  cimgui, Dear ImGui, SAMP.Lua and the MoonLoader libraries; Font Awesome's
  OFL), which release.py puts in the zip. Release clone:
  `/mnt/data/Projects/samp/hitinformer`, tag `v2.0.0`.

## 2026-09-25: sensitivity 0.5.0 - one main sensitivity, multipliers, real cm/360

- One main sensitivity (1.00 = the game's own speed at the Options slider)
  with multipliers on top: vehicle = main x Vehicle, aiming = main x ADS x
  the held gun. Every multiplier defaults to 1.00. Vehicle is new; vehicles
  used Normal before, so it starts at 1.00.
- Per weapon is one multiplier per gun (13 guns in five classes) with a
  "To class" button, replacing six groups with tick-to-override rows.
- Sliders keep a fixed linear range (main 0.01-2.00, multipliers 0.10-2.00)
  instead of re-centring around the value after each drag. Drags land on
  0.01; the box beside each slider keeps typed values to 0.001 (typing no
  longer snaps to the nudge step), and takes values past the track (main to
  10, multipliers 0.01-10). Ctrl+click or double-click a track to type; each
  row has Reset. The nudge-step setting is gone: scroll is 0.01, Shift 0.001.
- DPI now drives cm/360 and in/360 (shown on the main, ADS and per-gun
  tracks), eDPI and a CS2 equivalent, from the camera math read out of
  gta_sa.exe (yaw per count = 2.5 x FOV/80 x m_fMouseAccelHorzntl on foot
  and aiming; AK/M4 aim at FOV 50, country rifle 35). Changing DPI offers to
  rescale main to keep the same cm/360; main can be set from a cm/360 or a
  CS2 sensitivity.
- `/sens measure` counts raw mouse counts against the camera's own yaw over
  a full turn and prints measured vs predicted cm/360.
- Holding RMB in a vehicle no longer counts as aiming (drive-by keeps its
  own aim camera). Adjust keys are now 1 main, 2 ADS, 3 vehicle, 4 held gun.
- Config schema 5 (`look.json`, `weapons.json`). 0.4.x files are converted
  so every speed stays the same (ADS = Aiming / Normal, gun = override /
  Aiming), and they are left in place for downgrades.

## 2026-09-24: `akacross.log` 0.2.1 - a log file, and every mod on it

- The logger wrote to chat and to the console (moonloader.log) only; there
  was never a file of its own, which is why no `akacross.log` existed. A
  shared logger now also appends to `moonloader/logs/akacross.log`, one file
  for every script that uses it, each line stamped with the time, script and
  area. It takes what the console takes and never less than info, opens when
  the saved levels load (a header per session), flushes per line, and is
  rotated to `akacross.old.log` past 1 MB. `logger.record(...)` writes to the
  file only. Natives are looked up as ordinary globals, not through
  `rawget(_G, ...)`, so a host that provides them through the script's
  environment (moondev) finds them.
- Every mod logs through it now (akacross.log 0.2.1): hud, fastmap, wanted,
  driving, vstorage, autofps, gamesettings, sensitivity, snipertoys, camera,
  scriptHelper and autologin, and the overlay host as its own script. Each
  entry makes its logger with `require('akacross.log').setup{name = ...}`
  (no startup buffer - these mods have no saved log settings) or, for the
  three on `akacross.chat`, gets it from `chat.helpers()`, whose third return
  is the logger (chat 0.2.0). What each printed is levelled: "ready", server
  and migration lines are info, missing fonts or icons and restored defaults
  are warnings, bind and window failures are errors.
- The shared libraries that printed (fonts, draw_imgui, gangzones, hotkeys,
  scale, downloads, deps, functions' reconnect, textures, carbJsonConfig,
  notifications) log to their own area, and those whose `log` option
  defaulted to `print` (claims, config, source, textdraw, dialog, cursor,
  updater, window, rp, deps, font_atlas, overlay_client) default to it too.
  Every library soft-requires akacross.log and prints as before without it.
- `scope.line(text)` takes one finished line (a `log = print` hook) and
  guesses its level from its words, so a failure a library reports that way
  still reaches moonloader.log; it drops a leading `[TAG]` or
  `akacross.<lib>:`. A logger used before the script has set one up (deps
  repairing files at startup) writes the file itself, so those lines are on
  record even for a mod that stops in its repair stage.
- Every mod has a `log` subcommand, the same one autobind has as `/ab log`:
  `/hud log`, `/fastmap log` (`/fm log`), `/wtd log`, `/driving log`,
  `/v log`, `/afps log`, `/gs log`, `/sens log`, `/stoys log`, `/cam log`,
  `/sh.log` and `/accman log`. With nothing after it, it says what is showing
  in chat and where the file is; `<off|error|warn|info|debug|trace>` sets
  what reaches chat, and `<area>` toggles one part (`/hud log claims`).
  The choice is kept per script in `config/akacross/log.txt` (setup() loads
  and saves it; autobind keeps its own in its settings). `logger.reply(args,
  usage)` is the one call a mod's subcommand makes.
- What moonloader.log gets changes: warnings and errors only. Info lines
  ("ready - /cmd", "server: ...") are in logs\akacross.log instead. Kept as
  plain prints on purpose: the self-repair bootstrap before any library can
  load, "cannot start - X is missing" at startup, and output a command asks
  for (/hud render, /hud td, hud's changelog, sensitivity's settings copy).

## 2026-09-24: shared runtime - drawn text widths, frames with no open window

- `overlay_host` 0.4.0, `overlay_queue` 0.2.0, `overlay_painter` 0.3.0: text
  commands can carry an anchor and alignment, and the host aligns them with
  the width of the renderer that actually draws them and reports those widths
  back (`overlay_client:widths`, `client:supports`). A native producer's
  text drawn by the host through ImGui (any time another HUD in the frame is
  on ImGui) is narrower than its GDI measurement, so right-aligned text
  stopped short of its anchor and drag boxes were too wide.
- `akacross.window` 0.6.0: the compositor used to drop a script's whole ImGui
  frame when none of its registered windows was visible, which also dropped
  anything else drawn into it - a toast raised with every menu closed, once a
  menu had been opened that session. Active toasts now keep the frame, and
  `window.addContent(fn)` lets a script declare other content.

## 2026-09-24: shared `akacross.notifications` 2.1.0, `overlay_host` 0.3.0+

- Toasts no longer open ImGui windows. The old version opened two uniquely
  named windows per toast, and ImGui never frees a window, so every toast of
  a session stayed in the mod's ImGui context for good (1,210 windows after
  600 toasts in moondev). Toasts are now draw-list geometry only: no windows,
  reused scratch vectors, integer colours, and text measured once per toast.
  Measured in moondev with 5 toasts on screen: 126 -> 48 µs of Lua per frame
  on 1.92.8, 74 -> 44 µs on 1.72, and 3.2 -> 0.6 KB of garbage per frame.
- The four icons are one 256x256 DXT5 atlas, `lib/akacross/notifications.dds`
  (87 KB), instead of four PNGs embedded in the Lua file (83 KB of source
  every mod's Lua state parsed). They are re-rendered from the bundled Font
  Awesome 5 glyphs as white masks and tinted per style. Rebuild with
  `python3 lib/akacross/test/build_notifications_atlas.py`. The atlas ships
  through each mod's lib manifest: a module can now declare
  `local SHIPS = {...}` and `manifest.lua` adds those files to every mod
  whose closure includes it.
- Redesigned cards: icon, title, wrapped body, a countdown line, and slide/fade
  in and out with the stack closing smoothly. A repeated message restarts the
  toast on screen and shows a count (`x3`) instead of stacking copies. At most
  5 toasts show; a new one pushes the oldest out. A toast's timer starts when
  it is first drawn, so one raised while the mod's frame is hidden is not
  lost.
- Modals queue and show one at a time in a single reused window (they used to
  open on top of each other). A modal with no duration stays until its button
  is pressed; the default button reads "Close".
- New: `Dismiss(id)`, `Clear()`, `SetOptions{position, width, maxVisible, ...}`.
  The existing API is unchanged.
- Toasts from different mods share one stack (notifications 2.1.0). Every mod
  used to stack from the same corner on its own, so two mods toasting at once
  drew their cards over each other. The overlay host (0.3.0) now keeps one
  stack for all of them (`akacross.overlay_toasts`, `overlay_client` 0.1.4's
  `toasts`): the newest toast of any mod sits at the corner and the rest stack
  above it, closing up as each leaves. Without the host, each mod stacks alone
  as before. autofps, gamesettings, sensitivity, snipertoys, scriptHelper and
  autologin do not ship the host themselves; they share the stack whenever one
  of the mods that does is installed.

## 2026-09-24: autobind 1.8.32b64

- shared runtime: new `akacross.log` 0.1.0 - leveled output (off, error,
  warn, info, debug, trace) with per-area toggles, repeat folding and a
  startup buffer. A module takes `require('akacross.log').scope('<area>')`;
  the entry makes the shared logger. Only autobind uses it so far; fastmap's
  own `debugMessage` and the shared libraries' direct prints could move onto
  it later.
- autobind: `/ab debug`'s on/off switch became a log level, set in Settings >
  Display > Logging or with `/ab log`, and every print was audited. See
  [CHANGELOG.md](../CHANGELOG.md).

## 2026-09-24: autobind 1.8.32b63, hud 1.4.48

- shared runtime (`akacross.render` 0.4.1): a font height of 0 is no longer
  cached. Some MoonLoader builds (seen under Wine) answer
  `renderGetFontDrawHeight` with 0 outside the present path, and the cached
  0 stayed for the life of the font.
- autobind: this is what made the on-screen text elements undraggable; their
  drag boxes were zero pixels tall. `autobind.hud` 0.4.1 also re-reads a
  zero height on its 250 ms refresh until the real one arrives. See
  [CHANGELOG.md](../CHANGELOG.md).
- hud: ships the same `akacross.render`, whose native backend reads line
  heights through it.

## 2026-09-24: driving 0.1.8, wanted 0.2.6

- driving: the speedometer can only be dragged while the Driving Settings
  menu is open, so a stray click while driving no longer moves it. Closing
  the menu ends a drag in progress.
- wanted: the same gate for the wanted list, behind the Wanted Settings
  menu. The Charges and Settings windows still drag by their title bars.

## 2026-09-24 releases

driving 0.1.7, fastmap 0.1.9, hud 1.4.47, vstorage 0.1.5 and wanted 0.2.5
ship the shared runtime below; autobind shipped it in 1.8.32b61 and
1.8.32b62 (beta).

### Shared runtime

- Mods from before the shared mimgui selector load again beside these
  releases. Such a mod loads stock `mimgui` itself, and every shared UI
  module then failed with "another ImGui binding is already loaded"; the
  loader now shares that stock 1.72 binding instead (loader 0.1.3).
- Clicks no longer pass through overlapping windows from different mods. The
  mimgui loader installs a mouse gate (`akacross.mimgui.gate`, loader 0.1.2)
  that asks the overlay host (`coveredAt`, overlay_host 0.2.4) whether another
  script's window is on top at the cursor. If so, that script's ImGui sees no
  click, wheel or position there. A drag keeps its route until release.
- The host ranks windows by the layer each script was actually painted at, so
  hit-testing matches the screen (overlay_windows 0.1.1, overlay_client 0.1.2,
  window 0.5.3).
- The vendored runtimes (`lib/akacross/mimgui/v1_72`, `v1_92_8`) are
  unchanged: the gate wraps them from the loader, because the updater only
  installs those bundles when they are missing.

### Menus

Every settings menu is sized to its tallest real content with ~20px above
the footer, measured in moondev at 1.00x.

- wanted and vstorage: each live preview moved to its own Preview tab, so the
  Window tab no longer sets the menu height. wanted 650 -> 568, vstorage
  700 -> 618.
- driving: Rev Needle split out of Transmission into its own tab. 540 -> 512.
- fastmap: 580 -> 553 (Route Line is tallest; Routing scrolls a little only
  while GPS data is missing).
- autobind: 480 -> 456 (Black Market's weapon rows are tallest). Shipped in
  1.8.32b61 (beta).
- hud: unchanged at 600; its Server tab already fits with ~20px.

## 2026-09-22 workspace update

### Shared runtime

- Cross-mod window ownership and layering now use one shared overlay host, so
  HUD, FastMap, Wanted, VStorage, and other mimgui windows agree on draw order,
  focus, cursor ownership, and input suppression.
- Clicking any mod's menu raises it over other mods' menus on the same layer,
  arbitrated by the overlay host (`overlay_host` 0.2.3). Before this, a menu
  that already held focus in its own script could not be raised again until
  every script's windows lost focus by clicking empty space.
- Notifications, font selection, UI scaling, keybind polling, and window state
  use shared akacross modules rather than drifting per-mod implementations.
- The mimgui bridge supports the preserved 1.72 API while the versioned 1.92.8
  bundle remains selectable for validation. `akacross.carbJsonConfig` keeps
  persisted vector settings readable across both bindings.
- Shared download, dependency, hash, and staged-update logic validates release
  files before installation and refuses incompatible library plans.

### 2026-09-23 releases

Every mod below shipped the shared runtime above to its own GitLab repo, with
a patch bump so the in-game updater offers it: vstorage 0.1.4, driving 0.1.6,
fastmap 0.1.8, wanted 0.2.4, snipertoys 0.1.3, autofps 0.5.1, autologin 0.3.1,
sensitivity 0.4.1, camera 0.1.1, sprint 1.2, scriptHelper 1.5, hud 1.4.46 and
autobind 1.8.32b60 (beta). Release clones live in
`/mnt/data/Projects/samp/<mod>` and are filled with
`lib/akacross/test/sync_release.sh <mod> <clone>`.

### Affected mods

These changes affect the UI/runtime contract used by `autobind`, `hud`,
`fastmap`, `wanted`, `vstorage`, `driving`, `gamesettings`, `snipertoys`, and
other scripts that load the shared akacross modules. Their entry versions were
bumped for the 2026-09-23 releases listed above.

### Autobind

- `1.8.32b60` adds the latest FastMap/MiniMap behavior notes, shared overlay
  documentation, mimgui/carbJsonConfig rationale, and menu layout cleanup.
- The MiniMap remains visible above the fullscreen map but can be dragged only
  while the FastMap settings window is open.
- Autobind's release manifest and `update.json` must be regenerated from the
  final immutable GitLab ref before publishing b60.

## Release rule

When one mod is released independently, add a dated entry for that mod to its
release changelog and update its entry version. When a shared library changes,
run the affected mod checks and update every release manifest that ships the
library. Do not describe a workspace-only shared change as a published release
until the corresponding GitLab artifact and manifest exist.
