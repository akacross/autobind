# Mod changelogs

This workspace contains several MoonLoader mods. Autobind has the detailed
release history in [CHANGELOG.md](../CHANGELOG.md) and the in-game
[JSON changelog](../changelog.json). The other mods currently share the
workspace's runtime and do not have separate release-history files, so this
page records the current version inventory and shared changes without inventing
per-mod version bumps.

## Current versions

| Mod | Entry file | Current version | Changelog source |
| --- | --- | --- | --- |
| autobind | `autobind.lua` | `1.8.32b67` | [CHANGELOG.md](../CHANGELOG.md) |
| autofps | `autofps.lua` | `0.5.2` | this file |
| autologin | `autologin.lua` | `0.3.2` | this file |
| badge | `badge.lua` | `0.4.4` | this file |
| camera | `camera.lua` | `0.1.2` | this file |
| carbCrosshair | `carbCrosshair.lua` | `1.2` | this file |
| litefoot | `csgo.lua` | `3.0` | this file |
| driving | `driving.lua` | `0.1.8` | this file |
| fastmap | `fastmap.lua` | `0.2.2` | this file |
| gamesettings | `gamesettings.lua` | `0.2.0` | this file |
| hud | `hud.lua` | `1.4.49` | this file |
| hitinformer | `hitinformer.lua` | `2.0.0` | this file |
| scriptHelper | `scriptHelper.lua` | `1.6` | this file |
| sensitivity | `sensitivity.lua` | `0.5.0` | this file |
| sprint | `sprint.lua` | `1.2` | this file |
| snipertoys | `snipertoys.lua` | `0.1.4` | this file |
| vstorage | `vstorage.lua` | `0.1.6` | this file |
| wanted | `wanted.lua` | `0.2.6` | this file |

Versions are the values declared by each entry script on 2026-10-01. A shared
runtime change does not automatically mean a mod's own version should be
bumped; bump the entry only when that mod's published behavior or release
payload changes.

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
