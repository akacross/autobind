# Changelog

Notable changes to autobind and the standalone Radio mod are recorded here.
Autobind versions follow the
project's `major.minor.revision` + prerelease scheme (e.g. `1.8.32b7` =
1.8.32, beta 7).

## [1.8.32b83] - 2026-12-25 - runs in the 64-bit game too

### Added
- autobind also runs in ReSAMP, the 64-bit game, from the same release: the
  64-bit files are downloaded and repaired there, the 32-bit files here.
  Nothing changes on 32-bit. Built on shared runtime 1.5.0.

## [1.8.32b82] - 2026-12-05 - an Updates tab of its own

### Changed
- Checking for updates, the beta channel and the shared runtime moved out of
  Display into an Updates tab of their own. It also says when autobind runs
  on an older copy of the shared runtime until it updates. Built on shared
  runtime 1.4.4.
- Telling when you are AFK comes from the shared runtime (`akacross.player`),
  the same timer wanted and vstorage use. It works as before: 90 seconds
  without moving, firing, typing or driving.
- The skin pictures in the settings come from a shared lookup
  (`akacross.textures.atlasRect`) that makes no garbage per picture drawn.
- The buttons under the settings are the shared row every mod uses
  (`akacross.style.footer`): Save, Reload, Reset and a new Close button, then
  Update, the mode and the leaf as before. Save and Reset still cover every
  configuration file.

## [1.8.32b81] - 2026-12-03 - fewer stutters

### Changed
- The HUD elements, chat display, lockers and settings menus build far less
  garbage each frame, so there are fewer short stutters. Built on shared
  runtime 1.4.3.

## [1.8.32b80] - 2026-11-30 - opt-in error reports to akacross.com

### Added
- `/ab errors on` shares error reports with akacross.com so they can be
  fixed; `/ab errors off` stops it and `/ab errors test` sends a test report.
  Reports are off until you turn them on, and the choice covers every
  akacross mod.

### Changed
- Error reporting moved into the shared runtime (1.4.2); errors are still
  written to `logs\autobind\` either way.

## [1.8.32b79] - 2026-11-29 - updates from updates.akacross.com

### Changed
- Updates and repairs now come from updates.akacross.com, with GitHub as
  the fallback when it is down; GitLab is no longer used. Built on shared
  runtime 1.4.0.

## [1.8.32b78] - 2026-11-29 - built on runtime 1.3.0

### Changed
- Error reports go through the shared runtime's HTTPS client instead of a
  lane of their own.
- The feature scan skips items that run every 50 ms or slower between their
  turns, and deathtrace no longer allocates memory every frame.
- Built on shared runtime 1.3.0: the interface code uses the Dear ImGui
  1.93.1 API and runs on whichever mimgui build you picked.

## [1.8.32b77] - 2026-11-19 - built on runtime 1.2.0

### Changed
- Built on shared runtime 1.2.0, so it runs on the shared runtime again
  instead of a pinned copy of 1.1.0.

## [1.8.32b76] - 2026-11-18 - built on runtime 1.1.0

### Changed
- Screen text (Offered To/From, Peds, Auto Find, Last Backup, Badge) always
  draws through ImGui. The renderer setting is gone; a saved choice is dropped.
- Unchanged screen text costs nothing per frame, and the slower main-loop
  steps run 20 times a second instead of every frame.
- Editing the screen text layout no longer allocates memory every frame.
- Keybinds: left and right Shift, Ctrl and Alt are separate keys, and a
  modifier on its own can be a bind.
- Built on shared runtime 1.1.0: if a later runtime drops something this
  version needs, it keeps running on its own copy of the older files.

### Fixed
- Textdraws with a model preview read their colors correctly.

## [1.8.32b75] - 2026-11-06 - its screen text can be drawn through ImGui

### Added
- Settings > Display > Screen text > ImGui renderer: the screen text
  (Offered To/From, Peds, Auto Find, Last Backup, Badge) is drawn through
  ImGui instead of the game renderer, as hud's ImGui renderer does. It needs
  the shared overlay host; without it the game renderer draws the text.

## [1.8.32b74] - 2026-11-01 - the time and weather overrides apply again

### Fixed
- Modify Time and Modify Weather did nothing: the server's time and weather
  went through unchanged. Its SetPlayerTime and SetWeather handlers return
  the replacement values as the table `samp.events` writes back.
- Modify Time also holds against the server's SetWorldTime, which set the
  hour on its own.

## [1.8.32b73] - 2026-11-01 - its screen text joins the layout edit with the menu closed

### Fixed
- In a layout edit (/layout, or Edit all mods in any akacross mod), autobind's
  screen text (Offered To/From, Peds, Auto Find, Last Backup, Badge) could
  only be moved while autobind's menu was open: with it closed the text
  showed its preview but had no outline and could not be grabbed. It is
  outlined and editable in layout mode whether the menu is open or not.

## [1.8.32b72] - 2026-11-01 - one notice while editing every mod's layout

### Fixed
- Edit all mods (Interface > Display > Layout) showed two notices at the top
  of the screen: autobind's Done bar and the overlay host's /layout banner.
  An edit of every mod's layout now has the banner alone, however it was
  started; the Done bar is for editing autobind's layout by itself
  (shared `window` 0.10.6).

## [1.8.32b71] - 2026-10-26 - the shared runtime updates on its own

### Changed
- The akacross libraries autobind shares with the other akacross mods are
  their own release (`gitlab.com/akacross/runtime`, 1.0.0): a fix to them
  arrives as Shared runtime in Interface > Updates, without a new autobind.
- The SetSpawnInfo memory patch at `0x460773` is no longer applied by
  autobind: fixes.lua applies it (CRestart::AddHospitalRestartPoint
  overflow), so keep fixes.lua installed for it.

### Fixed
- A rare crash in lua51.dll when a background task was cleaned up after the
  task that started it had finished: `safeThread` keeps its creator alive.

## [1.8.32b70] - 2026-10-16 - out of the way of open.mp launcher 1.7's server browser

### Fixed
- With open.mp launcher 1.7, autobind's menus and on-screen elements drew
  over the in-game server browser (F9) again: the launcher's rebuilt
  omp-client was not recognised. They hide while it is open again (shared
  `omp_browser` 0.1.1, which finds the browser state in both clients).

### Changed
- With only on-screen elements up and no menu open, the shared cursor checks
  the game's pause, chat and dialog state at most ten times a second instead
  of every frame; with a menu open it still checks every frame (`cursor`
  0.2.10).

## [Radio 2.2.3] - 2026-10-16

### Fixed
- With open.mp launcher 1.7, the player and the settings window drew over the
  in-game server browser (F9) again: the launcher's rebuilt omp-client was not
  recognised. They hide while it is open again (shared `omp_browser` 0.1.1).

### Changed
- The player costs less per frame while it is on screen: the game's chat,
  dialog and pause state is checked at most ten times a second instead of
  every frame, and still every frame while a menu is open (`cursor` 0.2.10).

## [1.8.32b69] - 2026-10-14 - out of the way of open.mp's server browser, keys pressed in one frame

### Fixed
- Autobind's menus and on-screen elements drew over open.mp's in-game server
  browser (F9). They now hide while it is open and come back when it closes,
  like every akacross mod (shared `window` 0.10.4, `overlay_host` 0.6.1,
  `extra_funcs` 0.2.3, new `omp_browser` 0.1.0, which reads omp-client's own
  browser state). Without open.mp nothing changes.

### Changed
- Game keys go through the shared `akacross.pad` (CPad's new and old state
  written directly). The bike bind runs from the game tick and presses its
  key as a fresh press every frame while held (it used to press and release
  on a timer from the render callback); farming (`chat` 0.4.12) and the
  Sprunk machine (`features` 0.2.11) press their keys within one frame.

## [Radio 2.2.2] - 2026-10-14

### Fixed
- The player and the settings window hide while open.mp's in-game server
  browser (F9) is open, instead of drawing over it, and come back when it
  closes (shared `window` 0.10.4, new `omp_browser` 0.1.0).

## [1.8.32b68] - 2026-10-11 - /perf, one runtime for every mod, other mods see the login /stats again

### Fixed
- Autobind hid every `/stats` reply from the welcome line onward, not only its
  own. A hidden line never reaches scripts loaded after autobind, so PE-MENU
  (which asks the moment you spawn) lost its reply and stayed unauthorized,
  and vstorage and wanted lost the org line. Autobind now hides only replies
  to its own request or `/ab detectmode`, and still reads Faction/Family mode
  from the first reply after login whoever asked; it no longer misses its mode
  when vstorage or wanted sends the login `/stats`.
- New shared chat gate (`akacross.chat_gate`): a host script dispatched after
  every mod. Lines autobind hides or recolours now reach every other mod as
  the server sent them, and are hidden or recoloured for the client only.
  Without the gate (or before it connects) autobind hides lines the old way.
  vstorage 0.1.7 and wanted 0.2.7 route their hidden lines through it too.
  Gate 0.2.0 acts in samp.dll where the line is added to the chat window,
  after every script: MoonLoader's script order proved unreliable. Hooked
  builds: 0.3.7-R1, R3-1, R5 and 0.3.DL-R1 (`chat_hook` 0.2.0); on any other
  build mods hide lines the old way.
- Shared `rp` 0.2.5: the character name drops colour codes. Scripts loaded after
  autobind receive its greyed welcome line, and vstorage filed garages under
  the name with the colour code still in it.
- **`logs/akacross.log` holds one game session** (shared `log` 0.3.0). It used
  to append forever and only moved aside past 1 MB at startup, so it mixed
  sessions. Now the last session moves to
  `logs/akacross/<date>_<time>.log` when the game starts, and the newest 30
  are kept. An old `akacross.old.log` moves there too. One session's file
  stops taking info lines past 8 MB, and stops taking anything past 16 MB.
- The log is readable: lines written before a mod finished loading were signed
  `?`, because MoonLoader's script object was read as a table. Server text
  (CP1251) showed as `?` boxes and is now converted to UTF-8. The columns
  line up. Each mod writes a `START` line with its version, not a
  header of its own. The 20-40 module names each mod printed at startup are
  now a count; the full list is at debug (shared `deps` 0.9.7). Tracebacks
  are indented under their first line.

### Changed
- **The on-screen text elements move with the layout edit** (Interface:
  Edit layout for autobind, Edit all mods, or `/layout`), and only then: drag
  to move, scroll over one to resize. While the settings window is open or
  the layout is edited, a switched-off element shows its sample text too, so
  it can be placed before it is switched back on; the editor boxes it and
  tags it "(hidden)" instead of writing a label over the text (shared
  `element_editor` 0.2.0, `autobind.hud` 0.7.3, `autobind.ui.element_editor`
  0.2.2).

### Performance (1.8.32b68)
- **`/perf` profiles every akacross mod at once** (`akacross.perf` 0.2.2,
  `perf_host` 0.3.1): per mod, per loop, handler and window - time per frame,
  worst call and Lua allocation; `/perf report` writes `logs/perf.log`. It
  found where the frames went: on Unity Roleplay the frame went from 6.5 ms
  (154 fps) to 2.25 ms (444 fps) over the pass. `/ab perf` still shows
  autobind's own ImGui detail. See [docs/PERF.md](docs/PERF.md).
- **Nothing renders that did not change.** A mod builds no ImGui frame with
  nothing on screen (`akacross.app` 0.2.0); a passive overlay redraws at its
  own rate and the overlay host repaints its last frame in between (mimgui
  HOLD, `akacross.window` refresh); an open menu redraws at 15 Hz while it is
  not touched and every frame while it is used (window IDLE, app 0.3.2).
- autobind's on-screen elements go through `overlay:send`: an unchanged frame
  is a keep, not a resubmission, and the host reuses its sorted list. The main
  loop's steps are their own `/perf` rows (`thread:autobind/<step>`).
- The overlay host draws every mod's windows in one render call (0.5.0: one
  state-block capture instead of one per mod) and holds its own frame while
  its streams are unchanged (0.5.1).
- Hotkeys test each chord's trigger key first and run the chat/dialog gate
  and the full match only when one is down (`akacross.hotkeys` 0.2.1).
- Config change detection compares values in place instead of encoding every
  table as JSON twice a second (`akacross.config` 0.5.0).

### Fixed (1.8.32b68)
- A key just bound no longer fires on the press that bound it
  (`akacross.keybinds` 0.4.1, `akacross.hotkeys` 0.2.2).
- Closing the game releases no D3D object: every mod's mimgui disarms its
  renderer and texture finalizers on quit (wrappers 1.7.5 / 1.92.8.3), after
  DXVK crashed decrementing a reference count on freed memory at exit.
- The shared texture loader reads through one lane per loader (`akacross.
  textures` 0.3.1). A lane per read kept each finished lane's Lua state alive
  until the GC got to it; with little else allocating, address space ran out
  and lanes aborted the game (`__fastfail` at `core.dll+0xFAC1`).
- A chat command left registered by a script instance that never terminated
  (a reload-all) is taken over by the next instance of the same mod, and a
  registration SAMPFUNCS refuses is reported (`akacross.commands` 0.2.0).
- After an alt-tab, no frame drawn before the device reset is painted again
  (overlay host 0.4.8, mimgui `mustRender`).

### Changed (1.8.32b68)
- **Unity Roleplay replaces Paraiso.** Paraiso's two chat handlers are gone
  (`autobind.chat` 0.4.11). Unity is recognised by the shared `akacross.rp`
  (0.3.0) and gets an empty handler table: Unity runs NGG's script, not
  Horizon Gaming's, so no Horizon pattern is assumed to hold there, and with
  no captured `/stats` reply no `/stats` is sent (`akacross.login` 0.1.4). The
  Faction Badge draws nothing on Unity until its colours are captured. What
  is left to capture is in [docs/URP.md](docs/URP.md).
- Startup uses the bootstrap every akacross mod shares, byte for byte
  (`lib/akacross/test/entry_check.lua` proves it): fetch `deps.lua` if it is
  missing, sync against this release's manifest, repair missing files, then
  load. Repairs come from this version's tag, never from the beta or main
  branch, so a repair cannot install an update. The native progress window of
  the old downloader is gone; repairs are logged instead.
- The two fonts the old scan fetched when missing (fa-solid-900, SamsungSans)
  are release assets now, checked against the manifest's hash at startup.
- The repair list gained `akacross/element_editor.lua`,
  `akacross/overlay_toasts.lua` and `autobind/ui/element_editor.lua`, which the
  old scan never fetched.
- The config set is the entry's now, built like every mod's: each file
  declares a schema (`config/autobind/layouts.txt` records its layout, a value
  of the wrong type goes back to its default, the UI scale is clamped), and
  changes are written two quiet seconds after they settle and flushed on
  quit - not only on Save, window close and unload. `autobind.core` 0.4.6
  keeps the cross-file migrations; `autobind.commands` 0.4.7 answers
  `/ab log` with the two lines every mod carries.
- The logger is `akacross.log`'s `setup`, as in every mod (levels still live
  in settings.json).
- The UI half is `akacross.app`'s, as in every mod: the font atlas, the boot
  and re-bake order, the window registry and the frame. The menu font is the
  family face from the first frame (toasts used to draw in mimgui's own face
  until the first Apply). The UI scale slider is the shared Interface tab's
  (`autobind.ui.menus` 0.3.19), still 0.5-5.0x, and the schema now clamps
  `uiScale` to that range instead of 2.0x.
- Binds go through the bind set every mod shares (`akacross.hotkeys` 0.2.0):
  one poll with the same gate, capture ahead of Escape, and the shared row
  editor on the Keybinds page and for each locker kit
  (`autobind.keybinds` 0.4.0, `autobind.lockers` 0.4.2). The card editor
  with per-key Tap/Hold chips is gone; saved chords keep their key types, and
  Bike-Bind is captured as a hold. A new Menu bind (unbound) opens the
  settings window. When two binds share a last key, only the longer chord
  fires: a locker kit on ALT+V no longer also offers a vest.
- Updates go through the release flow every mod shares (`akacross.updater`
  0.3.0, `akacross.update_ui`): autobind's own update system - main/beta
  channels picked by the check, the ahead state with its opt-in downgrade,
  Reinstall, the per-file plan, integrity and the changelog page - now lives
  there, for every mod. The update window is the shared one (text, no icons);
  `/ab update` installs; `autobind.core` 0.5.0 keeps only delegates. The
  startup check is OFF by default (Interface tab); Beta and an update in
  flight carry over from settings.json once, into `config/autobind/update.json`.
- Claims, the server and the chat gate the way every mod holds them: one
  `akacross.claims` set (`claimsM.join`, priority -10) refreshed by the main
  tick and on another script's load; the server profile from `akacross.rp`'s
  `tick()`, with the chat handlers switched in `rpM.onProfile` (no server list
  of its own); the chat gate from the entry's optional `chatGateM` row.
  No Radio now claims `game.radio`: with Radio 2.2.1 loaded, Radio owns the
  patch and autobind leaves it alone instead of both writing it.
- Chat commands go through `akacross.commands`, which hands back exactly
  what autobind registered when it unloads - `/ab` and `/autobind` included,
  which were never handed back - and makes no SA-MP call on a game quit.
  `/ab version` is the shared one: the version, the channel and this
  version's entry from `changelog.json`.
- The FactionBadge element reads `akacross.badges`, the table badge, hud and
  keybinds use: your faction's badge on Horizon and on Paraiso, not only for
  factions you guard, and nothing on a server it does not know.

## [Radio 2.2.1] - 2026-10-11

### Performance
- Cover art is decoded in the texture loader's read lane (`akacross.textures`
  0.3.0: WIC, box-filtered to the size it is drawn, handed over as a DDS). D3DX
  decoded it on the render thread and took 157 ms for a 344 KB cover - a
  visible hitch on every new cover; creating the texture now takes under 1 ms.
- The settings window builds each library, queue, album and history row once
  instead of every frame (0.65 -> 0.27 ms/frame with the menu open), and idles
  at 30 Hz while untouched; the controls redraw at 30 Hz while not moved.
- The main loop's steps are `/perf` rows (`thread:radio/<step>`).

### Added
- **SA-MP's BASS can be updated, on request.** Stock SA-MP runs BASS 2.4.7.0
  (2010); Radio ships the official 2.4.18.3 (`lib/radio/bass/`) and installs it
  over the game's `bass.dll` only when asked - `/radio bass update` or Settings >
  Playback - for the next start, keeping the stock file as `bass.dll.bak`
  (`/radio bass restore`). One chat notice per outdated version. Shared
  `akacross.bass` 0.1.0 (status, install, restore, tidy); checked under Proton
  against a loaded stock `bass.dll`, with the release hash.

### Fixed
- **Releases ship Radio's DLLs.** The release file list held only Lua: a sync
  would have removed `bassflac.dll` and the native connect helper from the
  release and never shipped the four newer add-ons. `radio.audio` declares every
  non-Lua file it ships (`SHIPS`).
- **Audio output:** every enabled device can be chosen, not only the one
  SA-MP initialized (BASS "Default", which follows the system output - why
  every real device read as unavailable under Proton/PipeWire). The chosen
  device is initialized on demand and the game thread's current device is
  put back, so SA-MP's own streams stay on Default. Default is labelled as
  following the system output.

### Changed
- Starts through the bootstrap every akacross mod shares: a missing
  `lib/radio` or `lib/akacross` file is fetched from this version's release
  and the script reloads, instead of stopping with a stack trace. Adds
  `script_version` and a `_VERSION` in each `lib/radio` file for the release
  manifest.
- `/radio log` (also `/stations log`, `/music log`): what Radio shows in chat,
  through `akacross.log` like every mod. Each config file declares a schema;
  the settings are polled for the autosave every tick of the main loop and
  flushed on unload.
- The UI half (font atlas, boot and re-bake order, window registry, frame,
  cursor and layer wiring) is `akacross.app`'s, as in every mod; Radio keeps
  its own faces (Cyrillic, the embedded icons, the artwork glyphs) through the
  app's build hook. No visible change.
- Hotkeys live in `config/radio/keybinds.json` and go through the bind set
  every mod shares (`akacross.hotkeys`): polled every frame instead of matched
  on window messages, mouse buttons included, with the same chat, dialog, pause
  and text-field gate as every mod. `settings.json` layout 2 moves the saved
  hotkeys over once. A Menu bind (unbound) opens the settings window.
- Updates are offered, never pushed: the Auto-update setting is gone (it
  installed a newer release the moment a check found one). A newer release
  shows a chat line, a toast and a banner; Install, the update window or
  `/radio update` installs it, with the libraries it needs. The startup check
  is off by default (Interface tab).
- Radio claims the game-radio patch (`game.radio`, `akacross.claims`): the
  in-game radio switch and autobind's No Radio write the same instruction, and
  now only one of them does - Radio while it is loaded, autobind otherwise.
- The script's name is `radio` (was `Radio`), the mod id like every akacross
  mod; a saved log level carries over. `/radio version` shows this version's
  changes. In single-player Radio no longer waits forever for SA-MP.

## [Radio 2.2.0] - 2026-09-27

### Added
- Audio output selection for initialized BASS devices, with refresh and a saved
  device preference. Switching affects only Radio's channel.
- Optional Background play keeps audio and automatic track advancement active
  while unfocused, preserving manual pauses.
- Album-based music browsing with title/artist/album search, sorted playback
  selection and detailed library/queue rows. Background tag indexing reads local
  metadata and durations without interrupting playback.
- Radio-owned BASS channels with independent volume/mute, background station
  connects, finite-stream seeking and automatic MoonLoader fallback. A bundled
  GPL native helper safely retires stalled connects after Lua reload/unload.
- Radio song and local-file metadata, title notifications, and a timestamped
  20-track session history with clipboard actions.
- Modern Now Playing controls and a rounded compact HUD with Font Awesome icons,
  seek preview, ten-second skips, hover volume, repeat modes and shuffle order.
- Optional playback/volume hotkeys, station editors, row double-click playback,
  drag ordering, filtered Add all, Play next and confirmed queue clearing.
- Now Playing shows local embedded/sidecar covers and explicitly configured
  station artwork, using bounded background discovery and generation-safe textures.

### Changed
- Refined Radio in MoonDev: evenly spaced settings columns, wider volume controls,
  right-aligned seek timing and a full-width search field aligned with rescan.
  Added an isolated visual preview fixture with sample tracks and scale options.
- Radio uses the shared Akacross theme, font atlas, scale, window/cursor registry,
  notifications and keybind editor. Settings now include seven tabs.
- Existing 2.1.0 configuration remains compatible; new fields receive validated
  defaults. Legacy selected pages restore through optional shared tab flags.

### Fixed
- Embedded FLAC covers with unset picture-tag dimensions, including the Shpongle
  collection, validate against the image header instead of being rejected.
- Artwork now starts loading in-game, folder covers resolve to image files, and
  failed lookups leave Loading. Album-named cover images are discovered too.
- Artwork preview includes cache identities and images fit without scrollbars.
- Playback settings no longer overlap; volume sliders match the original mute-button height
  in Settings, Now Playing and the HUD, and sliders fit their available width.
- Radio reroutes channels opened on BASS's no-sound device to an initialized
  audible output, falling back to MoonLoader if unavailable. Playback logs now
  identify the output device and volume levels for silence diagnostics.
- Worker setup excludes MoonLoader native preload functions that cannot transfer
  to lanes, fixing station-connection and library-indexing worker creation.
- Startup playback and automatic track advancement now have separate toggles.
  Disabling startup playback no longer prevents the next song from playing;
  saved playback state no longer overrides the startup preference.
- Queued files disappear from the Library and return immediately on removal;
  normalized-path deduplication and cached searches prevent duplicate enqueues.
- Active queue/station indices follow reordering, stale connections release their
  handles, and script termination cancels pending connects and stops owned audio.
- Local FLAC decoding uses the existing official BASSFLAC plugin; Wine paths are
  normalized while station URLs remain unchanged.
- Corrupt/missing settings can recover from the staged-write backup. Native ImGui
  text arguments and clipper lifetime respect the installed binding's ABI.

## [1.8.32b67] - 2026-09-29 - edit the screen text where it is

### Changed
- **The screen text is edited on screen.** Offered To, Offered From, Peds,
  Auto Find, Last Backup and Badge used to be edited from a row of controls
  repeated across three settings tabs. Now, with the settings window open,
  every one of them is outlined; click one and its own small panel opens
  beside it: shown, alignment, font, size, bold/italic/border/shadow/
  underline/strikethrough, colours, exact X/Y, and Reset. Drag to move it as
  before, Esc to let go. A hidden element shows as a labelled box so it can
  be found and switched back on. The panel places itself beside the column of
  text rather than on top of it.
- **"Edit screen text"** (Settings > Display) edits with the settings window
  out of the way, so it cannot cover the text; Done or Esc brings it back.
- **`/radio` is now `/gameradio`.** The game radio command clashed with the
  standalone Radio mod's `/radio`.

- **Autobind now keeps a log file: `moonloader/logs/akacross.log`.** The
  logger added in 1.8.32b64 only ever wrote to chat and to moonloader.log,
  which starts over every game session, so there was no file to read back.
  The file takes info and above (more when chat shows more), stamped with
  the time, the script and the part of the mod, and starts each session
  with a header line. It is moved to `akacross.old.log` once it passes 1 MB.
  Errors caught by the error handler add a line there pointing at their
  full traceback in `logs/autobind/errors-<date>.log`, and update and asset
  messages that used to go to separate dated files go here too. Settings >
  Display > Logging and `/ab log` say where it is.

### Fixed
- **Text can be dragged right up to the right edge of the screen.** With
  hud on its ImGui renderer the text is drawn by ImGui, which draws it
  narrower than it is measured, so the drag box was wider than the text and
  it stopped short of the edge by the difference (the longer the text, the
  bigger the gap), and right-aligned text did not line up with its position.
  The width on screen is used now.
- A click on a menu no longer grabs a text element under it.
- Toasts raised while every autobind menu was closed could be lost once a
  menu had been opened in that session.
- **The font list no longer grows across the screen.** Opening a font picker
  widened its drop-down a few pixels every frame until it reached the edge
  of the screen. It stays the width of the box now (akacross.ui 0.3.2, so
  hud's font picker is fixed too).
- **The font list is no longer empty.** When the font picker was the first
  thing to look at the Fonts folder - which in autobind it always is - the
  list threw away its own contents while it was being built and came up
  empty, with nothing in the log. (hud looks at the folder at startup, so its
  list was fine.) Building it also reads far less now: each font's name
  rather than the file up to it, 8.5 MB instead of 335 MB for one ordinary
  Fonts folder. If the list ever cannot be built, the reason goes to the log
  (akacross.fonts 0.1.3).

## [1.8.32b66] - 2026-09-29 - the faction badge has one owner

### Fixed
- **The faction badge is drawn once.** autobind, `badge.lua` and hud's Badge
  row arbitrate the badge through akacross.claims; autobind now claims it only
  while its own Badge element is enabled and releases it as soon as that is
  switched off, so the dedicated badge mod takes over straight away. The
  shared registry is merged against disk on every change, so one script
  shutting down no longer erases another's claim (akacross.claims,
  autobind.hud 0.6.0).

## [1.8.32b65] - 2026-09-27

### Fixed
- Login /stats waits for spawn and object streaming to settle, with one retry
  only after an unanswered eight-second timeout. Removed the blind two-second
  resend and the object-loading block on user commands. /ab detectmode shares
  the bounded in-flight guard, and commands-scope debug logs explain each step.
- Shared login timing spaces storage and Horizon wanted after the stats step;
  standalone owners also send /stats through the same guarded request logic.

## [1.8.32b64] - 2026-09-24 - logging levels, and far less noise

### Added
- **A Logging section in Settings > Display.** "Show in chat" picks what
  autobind prints there: Off, Errors, Warnings and errors, Info and above,
  Debug and above, or Everything. "Also show" has a checkbox per part of the
  mod (Capture, Vest, Lockers, ...) that shows everything that part reports
  without making the rest louder. Changes save straight away.
- **`/ab log`** does the same from chat: `/ab log debug` sets the level,
  `/ab log capture` toggles one part, `/ab log off` turns it all off, and
  `/ab log` on its own shows what is on. `/ab debug` still toggles debug.

### Changed
- **Errors and warnings always reach moonloader.log.** Before, every message
  was behind the one debug switch, so with it off a failing render, dialog or
  chat handler left no trace at all.
- **A message that repeats is printed once** per few seconds, with a count of
  how many were skipped, instead of once a frame.
- **Debug output was audited.** Test and leftover prints are gone: the
  download progress dumps, the "X initialized" and shutdown lines, the
  gamestate and gangzone pointer, two dialog dumps, flag echoes, and eleven
  chat handlers that only repeated a server line you had already seen. What is
  left is labelled with its level and the part of the mod it came from.
- Having debug messages on carries over as "Debug and above".

## [1.8.32b63] - 2026-09-24 - on-screen text can be dragged again

### Fixed
- **The on-screen text elements can be dragged again.** With the settings
  window open, clicking an element (Offered To, Peds Count, Last Backup and
  the rest) grabbed nothing. The elements' fonts are made at startup, and on
  some MoonLoader builds (seen under Wine) the game answers a font's height
  with 0 when asked from there. That 0 was kept for the life of the font, so
  every element's drag box was zero pixels tall. A 0 is no longer kept, and
  each element asks again until the real height arrives.

## [1.8.32b62] - 2026-09-23 - skin atlas updates, older mods load again

### Fixed
- **An out-of-date skin atlas is now replaced.** The Skins window's atlas is
  fetched when the window first needs it, but only when the file was missing:
  an install holding an older `sa_skins.dds` loaded it as-is and drew the old
  layout into the new grid, so skin icons showed the wrong images. The atlas
  is now checked against the release's hash, and a stale one is downloaded
  (and verified) before anything draws from it. If that download fails the
  old file is still used rather than no icons at all.
- **Older mods alongside this release load again.** A mod from before the
  shared mimgui selector loads stock `mimgui` itself, and every shared UI
  module then refused to load ("another ImGui binding is already loaded"), so
  those mods never started. The shared runtime now uses that same stock 1.72
  binding in such a script instead of failing.

## [1.8.32b61] - 2026-09-23 - clicks stay in the top window, shorter menu, startup guards

### Fixed
- **Clicks no longer pass through overlapping windows from different mods.**
  Every mod's menu is fed the same mouse, so a click on the menu drawn on top
  also pressed whatever sat under it in the other one - buttons fired, sliders
  moved, title bars started drags, and hover lit up through the top window.
  The overlay host now decides who owns the mouse at a point, and the window
  underneath sees no click, wheel or hover there. A drag keeps going across
  another window until the button is released, and without the overlay host
  every click is delivered exactly as before.
- **A broken download manager no longer throws on every tick.** An install
  whose `akacross.downloads` lacked the fetch methods threw from the download
  loop every 100ms and from the update check and every auto-fetch. Each call
  now checks first, logs the problem once, and fails like a failed download:
  the update check and changelog page show their normal "could not fetch"
  state.
- **Gangzones no longer throw "undeclared or implicit tag
  'stGangzonePool'".** The gangzone structs are declared one at a time, so one
  already declared by another library no longer blocks the other, and a pool
  that still cannot be read counts as "no gangzones" instead of an error on
  every refresh.

### Changed
- The settings menu is 456 tall instead of 480 (design px). It is sized to its
  tallest real content - Black Market's seven weapon rows - with ~20px to the
  footer, instead of carrying empty space under every page. Keybinds still
  scrolls, as it did.

## [1.8.32b60] - 2026-09-23 - cross-mod window order, shared runtime catch-up

### Added
- **`/overlaylayer`** orders autobind's on-screen text against other mods'
  (hud's in particular). Both are now drawn by one shared overlay owner, so
  which one is on top no longer depends on script load order. Defaults are
  `hud:main = 100` and `autobind:elements = 200`, and overrides persist in
  `config/akacross/overlay_layers.json`.
- The font picker lists only fonts that are actually installed, read from the
  font files themselves. Typing a name that was not installed could hand the
  renderer a face with no letters in it, which crashed the client.

### Changed

- FastMap and MiniMap visibility are independent; the MiniMap remains visible
  above the fullscreen map.
- MiniMap dragging is enabled only while the FastMap settings window is open,
  and closing that window ends an active drag.
- Shared overlay drawing and window ownership now keep cross-mod render order
  and input behavior consistent.
- The mimgui compatibility layer and its tests cover the supported 1.72/1.92.8
  bridge behavior.
- Release documentation now records manifest generation, SHA-256 integrity
  checks, staged updates, and the separate autobind release snapshot.
- The menu defaults no longer allow accidental scrolling, and the ATM panel
  has enough width for its action buttons without clipping.
- The versioned mimgui and carbJsonConfig compatibility decisions are now
  documented for release maintainers.
- With menus from two different mods open, clicking either one now brings it
  to the front immediately; previously the first menu stayed on top until an
  empty spot was clicked. Newly opened menus also come forward over other
  mods' menus.
- Settings saved under either mimgui build (1.72 or 1.92.8) load under the
  other; they no longer fall back to defaults after a switch.
- Notifications share the settings window's frame: toasts draw under the
  windows and confirmation modals over them, with no separate notification
  frame competing for the cursor.
- Gangzone data, hotkeys and chat helpers come from the shared runtime, and
  gangzone access refreshes safely across reconnects.

### Fixed
- A player, vehicle or place name containing `%s` (e.g. a player called
  `100%s`) no longer garbles or breaks tooltips. Names were passed to ImGui as
  a format string instead of as text.
- Text written into fixed-size fields (mode, faction type, element settings)
  no longer reads past the end of the source string, or leaves the tail of a
  longer earlier value behind a shorter one.
- The update window can no longer be grabbed through the Settings window: a
  drag only starts once ImGui has worked out which window and widget is
  actually under the cursor, and only one window owns a drag at a time.
- Newly opened windows take focus, and Escape closes the window that has it.

### Performance
- The update window no longer re-hashes the 22 MB skin atlas every session
  while showing its file list; the hashes it computes are saved.
- Update and reinstall previews are cached until the window reopens, a new
  release arrives, or Check again is pressed, and the recurring two-second
  dependency scan is gone from the render path.
- `branch.txt` is read once and cached instead of three to four times per
  frame while the update window is open.

## [1.8.32b59] - 2026-09-18 - the changelog is a page of the update window

### Changed
- **Changes opens the changelog here, not GitLab.** The button on the update
  window's link row used to `os.execute('start ...')` a browser onto the
  branch's commit list - alt-tab out of the game to read commit subjects
  written for the author, not for the person deciding whether to press Update.
  It now opens `changelog.json` (the same file the removed command fetched, and
  the one the branch publishes beside `update.json`) as a **page of the update
  window**, with **Back** where the plan was.
  - Every published release is a collapsing header, newest first. What is open
    on first sight is the part that answers "what would Update give me": the
    release you are running, tagged `installed`, and everything published after
    it, tagged `newer than yours`. Older releases are one click away, and ImGui
    remembers which the reader opened.
  - **Refresh** re-fetches, and **Commits on GitLab** is still there for the
    commit list - the old destination is a button on the page rather than the
    only thing the button did.
  - The fetch is per channel, because main and beta publish their own file. An
    answer that arrives after a channel switch is dropped rather than shown
    under the new channel's name, and a failed fetch says so and leaves Refresh
    working (`fetchJsonDataDirectlyFromURL` always fires its callback).

### Removed
- **`/ab changelog`.** It fetched the same file and printed it into a SA-MP
  dialog, which caps at ~4096 bytes - so it cut the history off at an entry
  boundary and appended "(older entries truncated)". The window has no such
  limit. The command, its `/ab help` listing and description row, and dialog id
  `22125` are gone.

### Added
- **A watermark in the bottom-right corner of every autobind window** -
  `autobind <version>` over `(C) 2026 akacross`, dim, in the 10pt face. The
  version appeared nowhere but a row inside the update window's plan, so a
  screenshot could not say which build produced it. Drawn last and positioned
  absolutely in each render function, so it costs the layout nothing and cannot
  raise a scrollbar. Settings, the update window (both pages), Skins and Names -
  not ATM, whose 350x256 body already overflows into a scrollbar and whose
  buttons reach the corner. The update window's footer buttons split the whole
  content width between them, so those two rows subtract the watermark's width
  before dividing.

- **The build checks itself against the release it came from**, and says so.
  `core.integrity()` compares every file the manifest ships - the entry and
  `lib/*` - against its `sha256`, and answers `clean`, `modified` or
  `unverified`.
  - **The predicate is the local manifest, not `releaseKind()`.** `releaseKind`
    needs a successful update check, so it is `unknown` offline and until the
    check lands. `lib/autobind/manifest.lua` ships WITH a release and records
    the version it was generated for, so `manifest.version == scriptVersion`
    already means "this is a published build, and here is what it should
    contain". A working copy has no manifest for its version and reads
    `unverified` - exempt, which is the right answer for a build nobody
    published.
  - **A shared library at a different version is not modified.**
    `lib/akacross/*` is shared with six other mods, any of which may have
    installed a newer copy. Only a file whose version is exactly what the
    manifest names, with different bytes, counts - `deps.plan`'s own rule
    applied to the whole install. The two scopes are counted separately:
    autobind's own code, and the shared runtime.
  - Computed once per session, lazily, primed from the error pump rather than
    from an error handler. Hashes are cached against size and mtime, so it is
    a stat per file after the first launch.

- **A modified build does not send error reports.** A traceback from edited
  code describes something that was never published - line numbers matching
  nothing, frames through functions that do not exist upstream - so it is
  noise at best and a wrong bug report at worst. `remoteReady()` returns false
  while `integrity` is `modified`; set `reportModified: true` in
  `config/autobind/errors.json` to send anyway.
  - **Local logging is untouched.** Whoever is editing still gets the full
    traceback in `logs/autobind/`.
  - Every event carries an `integrity` tag (`clean` / `unverified` / `own` /
    `runtime` / `own+runtime`), so a report that does arrive from an edited
    build says so, and `extra.modified_own` / `extra.modified_runtime` name the
    files.
  - `/ab errors` distinguishes "held back" from "no DSN configured" and names
    the file count; `/ab errors test` says which of the two refused it. The
    update window grows an **Integrity** row - dim for a working copy, yellow
    with the file list in its tooltip when edited.
  - **This is tamper evidence, not tamper-proofing.** It catches a half-applied
    hand edit, a stale hand-copied library, someone patching a file and then
    reporting a bug that is not autobind's. `hash.lua`, `deps.lua`, the
    manifest and the check itself are plaintext Lua in the user's own folder,
    and anyone willing to edit core code is one line from deleting the gate.

Versions: `ui.menus` 0.3.12, `core` 0.4.1, `commands` 0.4.3, `errors` 0.1.1,
`features` 0.2.4.

## [1.8.32b58] - 2026-09-17 - an update window that shows its work

### Changed
- **The update window is rebuilt (580x500).** It shows what an update will do before
  it does it: a status card (update/beta/required/up to date/failed, channel,
  publish date and author), installed/latest/stable versions and the source
  URL, and a **Files** list read from the release manifest - every file to
  download with its version change, what is new, what is already fine
  (**Show unchanged**) and any conflict with another installed mod, with a
  tooltip naming which mods need each file. **Update plan** / **Reinstall plan**
  preview either action. **Update** is enabled only when a check has found a
  release with a publish date and the plan has no conflict. The failed-check
  path used to fill in today's date, so the window showed a plausible
  "published today" and allowed Update on it. **Reinstall** (new) downloads the
  release again - the script plus its own files - without replacing a
  third-party DLL or downgrading a shared library another mod needs newer.
  **Check again**, Changes, GitLab (with copy) and Beta stay in the window.
- **Settings card.** The "Handed to other scripts: manual gearbox, speedometer,
  wanted list, fast map, vehicle storage" line is gone: those features were
  deleted from autobind in the split rather than left to stand down, so it
  listed things autobind no longer has. The card is one line (mode and server).

### Added
- **The update window knows when the installed build is NEWER than the
  release** - a development copy, or a beta build whose owner turned Beta off
  and got answered with main. Both used to read "up to date" with a live Update
  button that would install an older entry over newer modules.
  - New `ahead` status. The card says which it is: "Development build: no
    branch publishes this version" or "This is a beta build and Beta updates
    are off, so the check answered with main", with a **Turn Beta back on**
    button for the second.
  - Update becomes **Downgrade**, dead until **Allow downgrade** is ticked.
  - A downgrade pins this mod's OWN files to that release's copies
    (`deps.pinOwnFiles`, new `=<version>` exact ranges) - an entry and its
    modules are one set, and "at least" would leave newer modules under an
    older entry. Shared `akacross` libraries keep `>=`, so going back cannot
    drag one out from under another installed mod. Those rows read
    `0.3.9 -> 0.3.8 (back)`.
  - `core.releaseKind()` ("release" / "beta_build" / "development" / "unknown")
    from both branch manifests, and a development build records itself in the
    sync state so startup stops asking for a manifest no branch can serve.

- **Every file in a release is hashed (SHA-256), and the hash is what counts.**
  - **`akacross.hash` 0.1.0** (new, shared): `crypto_lua.dll`'s native sha256
    when the install has it, else a pure-LuaJIT implementation (~99 MB/s, NIST
    vectors in `hash_test.lua`). Files stream in 64 KB chunks.
  - **Downloads are verified against the manifest** before anything installs -
    a stale CDN copy or a truncated-but-valid Lua file passes "it parses" and
    fails this. A mismatch discards the whole batch.
  - **A file whose version matches but whose bytes do not is reported as
    modified here**, not overwritten: that is someone editing a library in
    place (this repo is also a game folder). An update leaves it alone and says
    so; only **Reinstall** replaces it with the published copy.
  - **Hashes are cached** in `config/akacross/hashes.lua` against each file's
    size and modification time, so a normal launch hashes nothing.
  - The generator writes `sha256`/`size` per file and for the entry, and the
    release checks compare hashes rather than text.

- **Assets are in the manifest too** (`akacross.deps` 0.7.0, `assets` section):
  the files under `resource/` a mod draws with - autobind's skin atlas today,
  fastmap's map set and hud's icons to follow.
  - They were fetched only when MISSING, so a REPUBLISHED atlas never reached
    an existing install. That is the failure the fastmap icon-atlas change ran
    into: a new DDS layout needs the new DDS. Now each asset carries a sha256
    and a size, and a changed hash is fetched.
  - **`lazy` assets** are listed but not downloaded at startup: the skin atlas
    is 20 MB and is only needed when the Skins window is first opened, so the
    texture loader asks for that one asset then.
  - A failed primary download falls back to the other variant once (the PNG
    beside a DDS), which is what the old `fallbackUrl` pair did.
  - The entry declares them in an `ASSETS` table (literal paths and URLs - the
    generator reads them out of the file), `--assets-root` hashes them into the
    manifest, and the update window lists them with their download size.

- **The skin atlas loads without the hitch.** `sa_skins.dds` was 4012x3928 -
  not power-of-two - and a mipmapped D3D9 texture with a non-POT dimension is
  decompressed AND RESCALED at load. That rescale is the cost (the fastmap icon
  strip measured 73 ms at 4096x68 against ~4 ms once padded), and the skin
  atlas was the one asset never repadded. It is 4096x4096 now, the artwork
  unmoved in the top-left and the original DXT5 blocks copied across rather
  than re-encoded, so nothing is re-compressed twice. `SKINS_ATLAS.atlas_sizes`
  follows, since the UVs are x/W and y/H.
- **fastmap and hud declare their assets too.** fastmap: the map, the icon
  strip, and the HD map as `lazy` (11 MB nobody needs until HD is turned on).
  hud: one icon atlas.
- **hud's 46 weapon icons are a DXT5 atlas** (1024x1024, 128 px cells, ids in
  order with 19-21 skipped). One read and a free GPU decode instead of 46 reads
  and 46 PNG decodes, and one file to fetch instead of 46 URLs.
  - Only the ImGui renderer can draw a cell, so `akacross.draw` grew an
    optional `textureUV` (declined by the native backend, which has no way to
    name a sub-rectangle) and a `can('atlas')` capability.
  - hud's DEFAULT renderer is the native one, so the per-icon files are DXT5
    now as well and are preferred over the PNGs - the same free decode without
    an atlas. The PNGs remain the fallback.
  - `lib/hud/test/icons_test.lua` pins hud's UV maths against the generator's
    layout (285 checks): they are two separate pieces of arithmetic and a
    mismatch would draw the wrong weapon.

### Fixed
- **Update could be pressed without a release.** The failed-check path (and the
  initial state) filled `date`/`time` with the current time, so the window read
  "published today" and the button went live on it. They are "N/A" until a
  check succeeds; `core.hasRelease()` gates both buttons and `updateScript`.

### Added
- `core.hasRelease()`, `core.releasePlan(force)` (the plan the window shows,
  cached 2 s) and `core.reinstallScript()`.
- `akacross.deps` 0.5.1: `plan` returns a row for every file (keep / update /
  install / reinstall / conflict) and takes `force = <mod>` for a reinstall;
  `deps.planRelease(cfg)` plans an update or reinstall for display, and
  `installRelease` takes `force`. Tests cover the reinstall rules: a
  presence-only third-party file is never replaced, and a shared library
  another mod needs newer is never downgraded.

### Versions
- `akacross.hash` 0.1.0 (new), `akacross.deps` 0.7.0, `akacross.draw` 0.3.0,
  `akacross.draw_imgui` 0.2.0, `autobind.core` 0.4.0, `autobind.ui.menus` 0.3.10.
- NEW ASSETS MUST BE UPLOADED BY HAND to gitlab.com/akacross/assets (it is not
  reachable from the build machine): the repadded `sa_skins.dds` and hud's
  `hud_weapons.dds`/`.png`; hud's per-icon `.dds` go to the hud repo beside the
  PNGs. The generators are `make_skins_dds.py` and `make_hud_icons_dds.py`.

## [1.8.32b57] - 2026-09-17 - skin and name profiles per username

The Skins and Names windows are rebuilt around profiles. Family and Civilian
vesting used one global skin list and "Use Names" one global name list, each
with one URL; every character on the same install shared them. The skin picker
could not actually select anything - the click handler had been commented out,
so "Edit Skins" was a read-only grid - and names were edited as a grid of
free-text boxes that renamed on Enter.

### Added
- **`akacross.profiles` 0.1.0**, in the shared runtime so any mod can use it:
  per-username list profiles, URL/Manual sources, validated fetching and the
  store format. A mod supplies a small kind table (how to parse a response and
  typed text, how to sort, the default profiles, an optional migration) and
  registers the store with its config set. Pinned as a required dependency.
- **`autobind.skins` 0.2.0**, the skin kind, which owns the skin lists. Each SA-MP
  nickname has its own profile list and its own active profile, stored in
  `config/autobind/skinprofiles.json` under `users[name]`. The logged-in name is
  polled about once a second, so switching characters switches lists without a
  reload. Until a name is known the last one seen is used, and before any name
  has ever been seen, a `default` entry.
- **Five default profiles, one URL each.** A name seen for the first time gets
  `Set 1` - `Set 5`, pointing at the akacross.com skin editor's five lists
  (`entry_number=1..5`). Each is stored as its own full URL, so any one can be
  replaced with a user's own share URL without touching the others. Profiles can
  be added, renamed and deleted; the last one cannot.
- **A source per profile.** `URL` profiles fetch their list (read-only grid,
  optional auto-fetch at startup and when the profile becomes active). `Manual`
  profiles are edited in game: type IDs with ranges (`0, 7, 280-288`) or open
  **All skins** and click cells to add or remove them. Switching URL -> Manual
  keeps the current list as the starting point.
- **Username tools.** A picker to view any stored name's profiles, **Copy from**
  to clone another name's profiles, and delete for names other than your own.
- **`autobind.names` 0.1.0 and the same editor for names.** Every nickname has
  its own name profiles in `config/autobind/nameprofiles.json`. A new name gets
  **My names** (Manual) and **Shared list** (URL, the branch's `names.json`,
  auto-fetch off). Manual editing: an Add box, an x on each name, typed names
  (commas, spaces or new lines; `[AK]` tags and dots allowed, invalid names
  reported), or **Online** - the players on the server with a filter, click to
  add or remove. URL lists accept a JSON array or `{"names": [...]}`. A
  **Use Names** toggle sits in the window. Names still match exactly as SA-MP
  reports them.
- **Faction mode note.** The faction grid now says what it is: the built-in
  skins of the factions being guarded, only checked when "Use Skins" is on.

### Changed
- The vest check reads `skins.hasSkin()` and `names.has()` (the current name's
  active profiles) instead of `AutoVest.skins` and `AutoVest.names`.
- One editor draws both windows; only the list view and picker differ.
- The first name seeded inherits the old `autovest.json` list, URL and
  auto-fetch setting into `Set 1`, unless it was still the untouched default
  (skins 123 and 124). `AutoVest.skins/skinsUrl/autoFetchSkins` stay declared
  only so that migration can read them. Names migrate the same way: the old
  list into **My names** (which stays active, since auto-fetched names were
  merged into it), a custom URL and the auto-fetch flag into **Shared list**,
  unless it was still the untouched default (Cross_Lynch, Allen_Lynch).
- A fetched name list now replaces the profile's list instead of being merged
  into it, the same as skins.
- A fetch whose URL is edited while the request is in flight is discarded, and
  a failed or malformed reply still never replaces a working list.
- **Wider scrollbars in every autobind window.** `apply_custom_style` sets a
  16px bar (grab 10px, was 2px in the Skins window, which forced 8px) after the
  shared theme is applied, so the sibling mods keep theirs.
- Skins window 640x520 (was 495x480), Names window 640x440 (was 495x218).

### Removed
- `core.applyFetchedSkins` (parsing lives in `autobind.skins`) and the dead
  Skins-window constants (`skinSelectedText`, `skinChildSize`, `skinUrlWidth`,
  `skinSelectedWidth`, `skinReturnIcon`, `skinReturnButtonSize`, `skinLinkIcon`,
  `skinBlankSize`, `skinColumns`, `skinScrollSize`, `menu.Skins.editingSkins`),
  and the Names ones (`NameBuffer`, `NameItemSpacing`, `NameLinkIcon`,
  `NameAddButtonSize`, `NameChildSize`, `NameUrlWidth`, `NameInputWidth`,
  `NameRowCount`, `NewNames`).
- `test/skins_buffer_test.lua`, replaced by `test/skins_test.lua` (parsing,
  per-username seeding, migration, profile edits, fetch handling and a
  carbJsonConfig round trip of the store), plus `test/names_test.lua`.

### Library updates: release manifests replace version pins
Pins lived in the entry and covered only what the entry itself uses. When one
library started needing a newer copy of ANOTHER library nothing asked for it,
the hand-kept pins fell behind their files twice (b54, b55, and hud again in
b56), and `update.json` `files` overwrote every listed file on update - which
could hand an older sibling mod a library it cannot use. The satellite mods'
updater replaced only their entry script, whatever the new entry needed.

- **`akacross.deps` 0.5.0 - the resolver (TIER 2).** Every release carries a
  generated manifest, `lib/<mod>/manifest.lua`: each file the mod needs with
  the version it was built against, a URL pinned to the release tag, and a
  requirement range. `deps.plan` reads every installed mod's manifest and the
  versions on disk (from file text - never `require()`, so a stale module that
  would crash on load is still inspected), keeps what satisfies every mod,
  fetches the highest offered copy that does, and reports a conflict - naming
  the mods and ranges - instead of installing something that breaks one.
- **`_COMPAT`.** A library may declare the oldest version it is still a drop-in
  for; it is raised only on a breaking change, which keeps older mods from
  receiving that copy.
- **Editable after release.** The release branch's `update.json` carries the
  same manifest as `modules`. A maintainer can cap a range (`>=0.8.0 <0.9.0`)
  or point a file at an older tag's URL, and installs follow it.
- **Startup.** autobind (before any module is required), hud, driving, fastmap,
  wanted and vstorage call `deps.sync`: repair missing, stale or incompatible
  libraries, then reload. Without a manifest for the running version they fetch
  it once (the branch copy when its version matches, else the tag's); failing
  that, the missing-files heal from before still runs. An `akacross.deps` too
  old to have `sync` is refetched once per script version.
- **Updates.** autobind's `updateScript` and `akacross.updater` 0.2.0 (hud)
  install through `deps.installRelease` when the release has a manifest: the
  new entry plus only the libraries it needs, all validated before anything is
  installed, entry last, refused with the reason on a conflict. Releases
  without one still update the old way.
- **Release tooling.** `lib/akacross/test/manifest.lua <mod>` generates
  `manifest.lua` and merges `modules` (and a `files` list safe for pre-b57
  clients, including the manifest itself) into `update.json`. Its checks run in
  every mod's `check.sh`: each owned file has a `_VERSION` and a sane
  `_COMPAT`, and with `BASELINE=<previous release tree>` a changed file must
  have a new version and a removed export must raise `_COMPAT`.
- Removed: the entry's `version =` pins, the module pin list and
  `depsync.json`. `akacross.draw_imgui` gained the `_VERSION` it lacked.

### Versions
- `akacross.profiles` 0.1.0 (new, required dependency), `autobind.skins` 0.2.0
  and `autobind.names` 0.1.0 (new, in the module manifest), `akacross.deps`
  0.5.0, `akacross.updater` 0.2.0, `akacross.draw_imgui` 0.1.0,
  `autobind.core` 0.3.8, `autobind.ui.style` 0.3.3, `autobind.ui.menus` 0.3.7,
  `autobind.vest` 0.2.1. Minimums now come from the release manifest; the b56
  hud pin drift (0.3.1 against a 0.3.2 file) is the last of its kind.

## [1.8.32b56] - 2026-09-16 - skins from akacross.com, pins that pin

### Changed
- **AutoVest skins come from the akacross.com API.** The default skin URL is
  `https://akacross.com/api/skins?user_id=...&entry_number=1&format=json`
  instead of the static `skins.json` on the GitLab branch. Installs still saved
  with the old default are moved over on load; a URL set by hand is left alone.
- **A fetch replaces the list instead of adding to it**, and only after the
  whole response validates (`status`, `skinlist`, integer IDs 0-311). An empty
  successful list clears it; a failed or malformed reply keeps the current one.
  The old handler merged `ipairs(data)` into the selection, so a skin removed
  upstream never left.
- Confirm, Names and Skins windows reworked for the shared theme; they no
  longer show stray scrollbars.
- `FactionBadge` ignores the `badge.render` claim for now and draws whenever
  its element is on. The ownership check was hiding it; to be revisited.

### Fixed
- **Buffer overflow in the Skins panel.** The selected-IDs text was copied into
  a 256-byte buffer with no size check; all 312 skins need 1138 bytes. The
  buffer grows before the copy (`test/skins_buffer_test.lua`).
- **Pins that had fallen behind their files again.** `akacross.imgui_funcs`
  0.2.1 -> 0.2.2 (the file had grown `mouseCapture`, `mouseAllUp` and
  `mouseCaptureReset` under an unchanged version) and `akacross.style` 0.7.0 ->
  0.8.0 (the second time this pin drifted).
- **A `version` on an optional dependency was never checked.** The pin loop
  only visited `required` deps, so `akacross.keybinds` - carried for the sibling
  mods, which cannot repair a stale copy themselves - could ship a fix and reach
  nobody. Optional deps with a version are now pinned when the module loads, and
  absence is still left to the downloader. `akacross.keybinds` is pinned 0.1.1.

### Shared runtime carried
- `akacross.keybinds` 0.1.1: `KEY_ABBREV` keyed on the names `vkeys` actually
  returns (eight of eleven entries never matched), plus the mouse buttons.
- `akacross.style` 0.8.0: `tabs()`; caller strings are passed to
  `Text`/`SetTooltip` as data, so a `%` in a caption cannot break formatting.
- `akacross.pad` 0.4.0: sniper zoom helpers (`ZOOM`, `sniperZoomIn`,
  `sniperZoomOut`, `getSniperZoomMode`).
- `akacross.imgui_funcs` 0.2.2: mouse capture for the rebind editors.
- `autobind.core` 0.3.6, `autobind.hud` 0.3.2.

## [1.8.32b55] - 2026-09-03 - one theme, one answer for Escape

Two things autobind had its own copy of now come from the shared runtime, so
they get fixed once for every mod instead of once per mod.

### The theme
`akacross.style` 0.7.0 is the theme. `autobind.ui.style` 0.3.0 stopped carrying
a second copy of it: `apply_custom_style` is a one-line delegation kept only so
the entry's call sites read unchanged, and the style module now takes autobind's
accent as an argument (`deriveAccentColors`, `toAccent`) rather than hardcoding
one. The pivot list and the colour editor come from `akacross.ui` with no local
fallback. What is left in `autobind.ui.style` is what is genuinely autobind's -
the `imguiRGBA` palette, its window chrome and `undoColor`.

`titleBar()` and `packABGR` moved into the shared module with it.

### Escape
`akacross.window` 0.4.1 owns Escape (`escapeTarget`, `gameOwnsEscape`,
`isEscapeScanCode`). Every mod with a menu needs Escape to close the menu
rather than open GTA's pause screen; autobind was one of five scripts each
answering that for itself. The dead `setupWindowDraggingAndSize` is gone with
it - `akacross.window` places every window now.

### Fixed
- **Five dependency pins were below the file they ship.** The pin decides
  whether an existing install redownloads a module: it refreshes only when the
  installed `_VERSION` is *lower* than the pin, so a pin that lags the shipped
  file leaves old installs satisfied and stranded on the old copy while running
  a newer entry. `akacross.style` was pinned 0.4.0 against a 0.7.0 file,
  `akacross.window` 0.4.0 against 0.4.1, `akacross.functions` 0.0.4 against
  0.1.0, `akacross.rp` 0.1.0 against 0.2.2 and `akacross.textdraw` 0.1.0
  against 0.2.0. All five now match.
- **The release manifest was not the update set.** `update.json`'s `files` list
  overrides the set the entry computes, and it was missing `akacross/style.lua`
  and `akacross/ui.lua` - so an update pulled a new entry without them. It also
  still listed `autobind/camera.lua`, which stopped being an autobind module
  when the sticky camera became its own mod; it is dropped.

### Changed
- `autobind.ui.style` 0.3.2, `autobind.chat` 0.4.3, `akacross.imgui_funcs`
  0.2.1, `akacross.pad` 0.3.2.

## [1.8.32b54] - 2026-08-28 - the badge stops drawing three times

`FactionBadge` reads the player's colour and names their faction. So does
`badge.lua`, and so does `hud`'s Badge row. None of the three asked whether
another was already doing it, so running two or three of them stacked two or
three badges in the same place.

They arbitrate through `akacross.claims` now, on the claim `badge.render`:

| script | priority |
|---|---:|
| hud | 10 |
| badge | 0 (default) |
| **autobind** | **-10** |

### Why the priority is negative
Resolution breaks a priority TIE on script name **ascending**. At the default
0, `autobind` would beat `badge` on the letter A - the copy the other two were
extracted from silently outranking the dedicated mod. -10 puts it last, which
is where the legacy copy belongs.

### Changed
- `autobind.hud` 0.3.1 owns the claim, its setup and its refresh. It lives
  beside the element that reads it rather than in the entry, because this is
  the only claim autobind makes and splitting the two is how they drift apart.
- The entry calls `hudM.setupClaims(scriptName)` at load and refreshes on a
  2 s throttle from `mainTick`, so a `hud` or `badge.lua` loaded or unloaded
  mid-session is noticed. `onScriptTerminate` drops the registry entry.
- Both calls are **guarded**, and the `hud` pin moved to 0.3.1 with them.
  `setupClaims` runs ~100 lines above the version-pin check that repairs a
  stale module, so an install on 0.3.0 would have died on a nil field before
  the pin could heal it - the guard degrades that to "does not arbitrate" and
  the pin fixes it on the next launch.
- `akacross.rp` 0.2.2: `setProfile` fires on the defaulted-to-known transition.
  `state.profile` is seeded with the Horizon profile so accessors have
  something to read before detection, so detecting Horizon handed it back the
  table it already held, its `changed` test was false, and `onProfile`
  listeners never ran. Any consumer driven purely by that listener was live on
  Paraiso and inert on Horizon.

### Not changed
- **autobind's badge MAP.** `factions.badges` is derived live from
  `factionData` as factions are captured, which is a different shape from
  `akacross.badges`' static per-server lists. Folding them together would
  change what the element displays, and that is a separate decision.

### Tests
- `lib/akacross/test/claims_test.lua` is new: 22 assertions over the
  resolution order, driving the real module through its injectable
  registry/find/codec seams. One section demonstrates the default-priority
  trap *failing*, and another walks the hand-back order as each winner
  unloads.

## [1.8.32b53] - 2026-08-28 - the split lands

Five features have left autobind. Each one is now its own MoonLoader script,
with its own repository, config folder and release, and autobind no longer
draws or drives any of them.

| feature | now lives in |
|---|---|
| fast map + GPS router | [fastmap](https://gitlab.com/akacross/fastmap) |
| wanted list + charges | [wanted](https://gitlab.com/akacross/wanted) |
| vehicle storage | [vstorage](https://gitlab.com/akacross/vstorage) |
| manual gearbox + speedometer | [driving](https://gitlab.com/akacross/driving) |
| sticky camera | [camera](https://gitlab.com/akacross/camera) |

Install the ones you want and they take over where autobind left off. Nothing
else changes if you install none of them - those features are simply gone from
autobind.

### Removed
- `autobind.fastmap` and `autobind.wanted` are no longer required by the entry.
  Vehicle storage, gearbox/speedo and the camera menu section are gone from the
  settings window along with the config sets behind them
  (`vehiclestorage`, `wanted`, `charges`, `fastmap`, `camera`).
- The map atlases are no longer autobind's. Only `sa_skins.dds` is, for the
  skins and names menus.

### Changed
- **Config sets.** `Settings` was a 26-key grab-bag read from 144 sites, mixing
  script infrastructure with per-feature toggles, and every mod split out of
  autobind would have inherited a copy of it. Radio and automation toggles now
  live in `radio.json` and `automation.json`. The moved keys stay in
  `settings.json` marked DEPRECATED for one release, because carbJsonConfig
  merges a file into its table key by key and deleting them outright would drop
  saved values on the floor; `core.migrateConfigs` copies each one across once,
  gated on `configVersion`.
- **The config files of the split features are left on disk, deliberately.**
  Each mod copies them on first run, so a user who removes a mod still finds
  their settings under `config/autobind/`. autobind stops reading and writing
  them rather than deleting them.
- **`autobind.ui.scale` is a compatibility re-export of `akacross.scale`.** Not
  a wrapper and no added behaviour: `require('autobind.ui.scale')` and
  `require('akacross.scale')` return the same table, so autobind's ~290
  `scaleM.*` call sites resolve unchanged while every mimgui mod scales through
  one file.
- **`akacross.imgui_funcs`: the black outline is drawn unconditionally.** It was
  gated on SA-MP's chat display mode and tested `== 2` (FULL), so cycling chat
  with F7 into LIGHT silently dropped the outline from every menu label and
  tooltip. The gate is removed rather than corrected: every caller draws inside
  one of autobind's own windows and never over the game world, so the chat
  setting had no bearing on legibility. The per-frame chat-mode cache went with
  it - it existed only to keep that branch off `sampGetChatDisplayMode`.

### Fixed
- **`autobind.hud` 0.3.0: the HUD settings menu leaked a Direct3D font per
  keystroke.** The font widget fires on every character typed into the font-name
  box and every repeat of the size arrows, and each one created a font that was
  never released. Fonts move onto `akacross.render`, which reference-counts them
  and frees a font when the last holder lets go. The module also takes over the
  drag state the entry used to hold in `elementDragged`.
- **HUD element text is re-derived at 4 Hz instead of 60 Hz.** Every value on
  screen is a whole-second countdown, a player name, an id or a count, so
  250 ms is fast enough that a countdown never visibly skips
  (UI_OPTIMIZATION_PLAN phase C item 9). The expensive half is the native width
  measurement, and it is taken with the text.
- **The streamed-player count no longer runs one high under SAMPFUNCS.** With
  real `SAMPFUNCS.asi` + `CLEO.asi` the count includes an extra entry; under
  SF.lua + RakLua it is already correct. Detected from the loaded modules
  rather than `isSampfuncsLoaded()`, which RakLua's compatibility shim fakes
  to true.

### Notes
- `autobind.capture` still owns the gangzone pool cache. The `fastmap` mod runs
  in its own Lua state and carries its own reader (`fastmap.capture`) rather
  than depending on this feature.
- autobind claims nothing through `akacross.claims`: every split feature was
  deleted here rather than left to arbitrate, and a deleted feature has nothing
  to contend for. The split mods declare `supersedes = {'autobind'}` and win by
  default against a script that never claims.

## [1.8.32b52] - 2026-07-31 - phantom shifting, actually fixed

b51 diagnosed this correctly but fixed it in the wrong place. Clearing
`vehicleFlags.bAudioChangingGear` from Lua does not work: the audio entity
re-raises it after our tick and before the next physics read, and nothing
guarantees where a MoonLoader tick lands inside the frame. A code patch is in
force for the whole frame, so it is immune to ordering.

### Fixed
- **The bucking on the rev limiter.** `0x6B24C9`, the `imm8` of
  `test al, 0x20` guarding the gear-change body nod in
  `CAutomobile::ProcessControl`, is patched `20` -> `00` while the manual box is
  engaged, so the block never runs. It is armed back on for the length of a
  shift, so a real gear change still kicks the body like stock.
- **The phantom shift sounds.** `CAEVehicleAudioEntity::JustFinishedAcceleration
  Loop` (`0x4F5E50`) is the "has the accel sound looped, should I change gear"
  test. Pinned on the limiter, the audio gearbox steps `m_AuGear`, gets clamped
  straight back down by `m_AuGear = clamp(min(RealGear, m_AuGear), 1, NumGears-1)`,
  and retries forever. It is stubbed to `xor eax,eax; ret` once the revs have
  been pinned for ~0.6 s (`Gearbox.QuietLimiter`).

### Notes
- Both addresses were verified by disassembling this exact build (1.0 US
  HOODLUM, md5 `ab3bcfde711302c96140e65fbfebadf5`). The same disassembly
  independently confirms `m_GasPedal` 0x49C, `m_BrakePedal` 0x4A0,
  `m_pHandlingData` 0x384 and `m_nModelFlags` 0xCC; and `0x6B210D`'s
  `and byte [esi+0x42B], 0xDE` - the `skipPhysics` path clearing
  `bAudioChangingGear` + `bVehicleColProcessed` together - pins the flag to bit 5
  of `CVehicle + 0x42B`.
- `JustFinishedAccelerationLoop` has exactly **one** caller (`0x4FC633`), inside
  the player-only engine path, so no other vehicle's audio is touched.
- The audio stub is gated on a dwell timer rather than left on, because
  `m_AuGear` can only climb through the stubbed call and the engine note's pitch
  is derived from it - stubbing it permanently would ratchet the note down to
  first-gear pitch and hold it there.
- **Both patches are reverted by `shutdown()`** from `onScriptTerminate`, the
  same contract `camera.lua` has. Leave either in and the game's gear feel and
  engine audio stay broken until it restarts.
- New **Quiet Limiter** toggle alongside **Shift Kick** in the Driving tab.

## [1.8.32b51] - 2026-07-31 - stop the phantom shifting

### Fixed
- **The car bucked as if shifting repeatedly while held on the rev limiter, with
  shift sounds to match, even though the gearbox was correctly holding its
  gear.** The gear was never the problem - `CAEVehicleAudioEntity` runs a
  *second*, independent gearbox (`m_AuGear`), stepped by its own acceleration
  sound loop rather than by `m_nCurrentGear`, and it raises
  `vehicleFlags.bAudioChangingGear` every time it thinks it shifted.
  That flag is not cosmetic: `CAutomobile::ProcessControl` reads it and applies
  `ApplyTurnForce(min(turnMass, 2500) * -0.008 * up, -forward)`, the body nod
  you feel on a gear change. Its gate - gas > 0.4, brake < 0.1, rolling forward
  - is precisely the state of a car on the limiter, so the audio box kept
  "shifting" and the nod kept firing.
- `gearbox.lua` (`_VERSION` 0.3.0) now owns that flag while the manual box is
  engaged: cleared every tick, raised for exactly one frame when the driver
  actually shifts, so a real gear change still kicks the body the way the stock
  game does and nothing else can.
- New **Shift Kick** toggle (`Gearbox.ShiftKick`, default on) to drop the nod
  entirely.

### Notes
- The flag is bit 29 of the `vehicleFlags` word at `CVehicle + 0x428`. That
  offset sits on the same cumulative chain that puts `m_GasPedal` at 0x49C and
  `m_nCurrentGear` at 0x4B4, both confirmed working in game, so it is fixed by
  construction rather than guessed.
- The engine *note* still comes from the audio entity's own state machine, which
  is left alone deliberately - it is what makes the revs track the held gear.
  Only the physical kick is taken over.

## [1.8.32b50] - 2026-07-31 - gearbox/speedo tuning from in-game frames

Driven by a 569-frame in-game capture of b49 (`speedo/`), which showed up
behaviour the headless preview could not.

### Fixed
- **The rev needle was pinned at idle for the lower half of every gear.** The
  model mapped the gear's band `[prev.max, this.max]` onto `[idle, redline]`, so
  a driver who short-shifts - who sits *below* `prev.max` - got a flat idle
  reading that then leapt. In the capture, 148 mph in top read idle and 170 mph
  read 5500. `gearbox.lua` (`_VERSION` 0.2.0) now uses `vel / gear.MaxVelocity`:
  a gear's `MaxVelocity` **is** its ratio expressed as a road speed, so this is
  engine speed directly - continuous across the gear, 1.0 exactly at the
  limiter. The same frames now read ~6.2k and ~6.4k.
- **Shift lights went full red at a standstill.** Blipping the throttle in
  neutral drove the strip from raw revs. Free revving is now capped by
  `Gearbox.FreeRevCeiling` (0.75) below the redline, and the strip, the upshift
  arrow and the over-rev state are all gated on `state.driving` - in a driving
  gear, clutch out, shift cut closed.
- **The arc was clipped by the panel's rounded corners** at the bottom-left and
  bottom-right ends. `RADIUS_FRAC` 0.45 -> 0.425 (ASPECT 0.72 -> 0.70) puts ~19
  design px of clearance there instead of ~11.
- **The gauge washed out over bright tarmac.** Added a dial-face disc inside the
  arc, a drop shadow on the speed digits, and raised the default background
  alpha 0.55 -> 0.82.
- The `MANUAL` caption hung under the gear block, which is exactly where the
  needle sweeps at high revs - it was drawn over the needle. Moved to the panel
  corner, which is dead space at every size.

### Added
- **Over-rev guard** (`Gearbox.BlockOverRev`, `Gearbox.OverRevLimit` 1.05x): a
  change into a driving gear is refused when it would land the engine past the
  limiter. Checked in both directions, not just downshifts - an upshift passes
  for free, but re-engaging out of neutral does not.
- Shifting up **out of neutral** now re-engages at the gear matching road speed
  instead of stepping to first. Without this the over-rev guard would correctly
  refuse first and strand the driver in neutral, since a sequential box only
  moves one gate at a time.
- **Upshift cue**: the gear block brightens and a chevron strobes above it once
  revs pass `Gearbox.ShiftUpAt` (0.90) with a taller gear available. Bigger gear
  glyph to go with it - it is the one thing a manual driver reads at speed.
- Driving tab gained Block Over-Rev, Over-rev allowed, Free rev ceiling and
  Shift up at.

### Notes
- Shift Messages is off by default and stays a setting, but its tooltip now says
  plainly that it fires on every shift and fills the chat log - the capture
  showed a chat window that was almost entirely `Gear: 4` lines. The gear block
  and upshift arrow are the intended feedback.

## [1.8.32b49] - 2026-07-31 - manual gearbox + NFS speedometer

### Added
- **Manual transmission** (`lib/autobind/gearbox.lua`, 0.1.0). Sequential box:
  **Gear Up** / **Gear Down** walk `R - N - 1 - 2 - ... - top`, **Clutch** is a
  hold that disengages drive. `/manual` and the **Manual Box** bind toggle it;
  settings live in the new Settings > **Driving** tab and persist to
  `config/autobind/gearbox.json`.
  - Writing `m_nCurrentGear` alone does nothing:
    `cTransmission::CalculateDriveAcceleration` (0x6D05E0) re-derives the gear
    from velocity on every physics step. So the driven vehicle's 0xE0-byte
    `tHandlingData` is cloned into a persistent ffi buffer,
    `CVehicle::m_pHandlingData` (+0x384) is repointed at the copy, and the
    selected gear's shift band is fenced open (`+/-INF`) each tick. Cloning is
    what keeps traffic of the same model out of it.
  - `gear.MaxVelocity` is left alone on purpose - the tail of that same
    function already fades drive to zero past it, so the game's own per-gear
    rev limiter does the work.
  - Neutral / clutch / the post-shift torque cut zero the clone's
    `m_EngineAcceleration`; braking is a separate field and is unaffected.
  - Realistic reverse: with a forward gear engaged the brake key no longer
    backs you up (it is suppressed only below 0.01 velocity, where the game
    already reports `brakePedal = 0`), so R has to be selected.
  - Engine audio follows the held gear for free - `CAEVehicleAudioEntity`
    reads the gear and the ratios from the same two places.
  - Helis/planes/boats always stay automatic; bikes/quads are opt-in (on).
- **Speedometer** (`lib/autobind/speedo.lua`, 0.1.0). NFS-Underground-style
  gauge registered as a window like FastMap/MiniMap/VehicleStorage/Wanted -
  draggable, pivoted, open state in `windows.json`, look in `speedo.json`.
  One `ImDrawList` pass (220-degree rev arc + redline, numbered scale, tapered
  needle, digital readout, gear block, strobing shift lights), no textures and
  no extra baked font, so it scales to any Size and UI scale. `/speedo` and the
  **Speedometer** bind toggle it.
  - The needle is the speed's real position inside the current gear's velocity
    band, read from `cTransmission` - and the telemetry refreshes whether or not
    the manual box is engaged, so it works on the stock automatic too.
- Five new binds in the Keybinds editor: **Gear Up** (Z), **Gear Down** (X),
  **Clutch** (Left Ctrl, a hold), **Manual Box** (Alt+G), **Speedometer**
  (Alt+H).
- New commands `/manual` and `/speedo`.

### Changed
- Settings' top tab strip is now **5 columns** instead of 4. The strip
  (`child_size2`) is a fixed two-row height and the layout only ever opens
  three groups, so the 9th tab (Driving) at 4 columns would have landed on a
  clipped, unclickable third row.

### Notes
- Displayed speed is `getCarSpeed(car) * Speedo.SpeedFactor`. `getCarSpeed` is
  `m_vecMoveSpeed.Magnitude() * 50`, i.e. m/s; the default factor **4.80** is
  the scale SA speedometers conventionally use (mph = 4.80 / 1.609344 = 2.98,
  the usual pair), and 3.60 is physically exact km/h. The gear-band maths
  divides the same native value by 50 to get back to the per-frame unit the
  gear table uses, so the needle is independent of the display factor.
- `onScriptTerminate` MUST restore the handling pointer (it does, via
  `gearboxM.shutdown()`): the game holds our buffer's address in `CVehicle`,
  and that buffer dies with the Lua state. `restore()` also runs on every
  vehicle change and on disable, and pool-checks with `doesVehicleExist` first.

## [1.8.32b48] - 2026-07-30 - timezone-correct "last updated"

### Fixed
- The update window's "(x hours ago)" was computed from `update.json`'s `date` +
  `time`, which are the author's **local wall clock with no zone**, while
  `os.time(table)` on the client reads those fields as the **client's** local
  time. The result was skewed by the offset between the two - about 6h for
  Europe and 12h for Asia against an EDT push - and for any player *ahead* of
  the author the difference went negative and rendered as `-21600 secs ago`.
- `ui/menus.lua` (`_VERSION` 0.3.3) now prefers a new `timestamp` field in
  `update.json` (**UTC epoch seconds**, absolute and zone-free), falling back to
  the old naive parse only for manifests published before the field existed.
- `akacross/functions.lua` (`_VERSION` 0.0.4, **pin bumped 0.0.3 -> 0.0.4**):
  `timeAgoString` clamps a future timestamp to "just now" instead of printing a
  negative count. That also covers a player whose own clock is simply behind.

### Deploy note
`update.json` must now carry `"timestamp": <UTC epoch>` alongside `date`/`time`
(the strings stay - they are what the window displays). Generate it with
`date -u +%s` at deploy time.

## [1.8.32b47] - 2026-07-30 - refcounted cursor/input ownership

Cursor, ImGui input capture and the player lock are no longer poked per-window
on open/close edges. A new shared module, `lib/akacross/cursor.lua`, owns all
three and re-derives them every frame from the live set of windows that still
want them - so the state cannot desync, leak, or be clobbered by whichever
window closed last. autologin uses the same file.

### Added
- **Sticky camera** (`lib/autobind/camera.lua`, 0.1.0). `/camlock` holds the current
  camera view and blocks the Change Camera key; `/cam 0-5` and `/camped 1-3`
  pick the vehicle / on-foot view, and there is a **Camera** section in
  Settings > AutoBind. Settings persist in `config/autobind/camera.json`.
  While unlocked it follows whatever view you switch to, so locking freezes
  what you are looking at.
  Implementation notes: the lock patches the three "Change Camera" control
  readers (`0x5404A0/0x5404F0/0x540530`) to `xor eax,eax / ret`, and the
  per-tick `StickyCamera` loop re-asserts `m_nCarZoom`/`m_nPedZoom` because
  `CCamera::CamControl` re-derives the mode from them every frame (that is
  also what undoes a server script or cutscene changing the view). The entry's
  `onScriptTerminate` calls `cameraM.shutdown()` to restore the original bytes
  - without that the camera key would stay dead for the rest of the session.
  All memory access is gated on `MOONDEV` (the headless runtime zero-fills
  those addresses).
- `akacross/cursor.lua` (0.1.0) - reference-counted cursor / input-capture /
  player-lock manager. Windows `register()` once with a `condition`; the module
  counts granted consumers each frame and writes the result to mimgui's
  `HideCursor`/`LockPlayer` (mimgui stays the single actuator of `showCursor` /
  `lockPlayerControl`, which is what makes two scripts safe to run together).
  Three capabilities are counted independently (`cursor`, `input`, `lock`), so a
  window can request any subset.
- Game-state guards that suppress the cursor *and* input capture without hiding
  the window: `chatInput`, `dialog`, `scoreboard`, `sampCursor`, `console`,
  `pause`, `playing`, `spawned`, `focus`. Guards are relaxable per consumer
  (autologin turns off `spawned`/`playing` so its account manager works at the
  login screen).
- `cursorM.snapshot()` for debugging: refcounts, which guard is blocking what,
  and per-consumer state - surfaced in-game as **`/ab cursor`**.
- "cursor was requested but a guard blocked it" is printed to `moonloader.log`
  unconditionally (once per distinct reason, not per frame). That failure mode is
  invisible from the outside, so it must not depend on debug messages being on.

- `ImGuiConfigFlags_NoMouseCursorChange` is set while a cursor is wanted, which
  takes ImGui out of the fight over the OS cursor. Its win32 backend only got to
  set the cursor shape when mimgui consumed `WM_SETCURSOR` - which it does only
  while `io.WantCaptureMouse` is true - so over the game world GTA's WndProc won
  every other frame and the pointer was invisible or flickering even though
  clicks landed. MoonLoader's own pointer now stands alone and stays put.
  `setup({ softwareCursor = true })` makes ImGui draw one instead, for a
  MoonLoader that does not.
- Guards are scoped per capability. Anything that means "something else already
  owns a pointer" - SA-MP chat input, a SA-MP dialog, the scoreboard, the
  SAMPFUNCS console, SA-MP's own cursor - suppresses **only our cursor**. The
  windows keep rendering and keep taking clicks, so the menus stay usable
  underneath them and there are never two pointers to flicker between. Only the
  states where the game itself is not interactive (pause menu, alt-tabbed, no
  world / not spawned) take input away as well.

### Housekeeping
- Module pins added for `ui/style.lua` (0.2.1) and `commands.lua` (0.3.4).
  autobind's own modules are not version-gated by the dependency loop, so the
  pin block is the only thing that heals an install whose entry updated but
  whose modules did not. style 0.2.1 REMOVES the exported `needCursor()`, and
  commands 0.3.4 carries `/ab cursor` - both need to actually reach installs.
- Repo-wide ASCII pass: em dash, en dash, curly quotes, ellipsis, arrows, math
  symbols and box-drawing characters replaced across every doc and
  project-owned source (1194 characters, 18 files). SA-MP's font has no glyph
  for them, so anything that reaches chat or a dialog rendered as garbage.
  Diagram alignment is preserved (the box-drawing map is 1 char -> 1 char).
- `docs/API.md` documents `akacross.cursor` in full (capabilities, guard table
  and scopes, the `sampCursor` self-reference trap, who draws the pointer) and
  drops the removed `needCursor()` row. `docs/ARCHITECTURE.md` gains the shared
  `akacross/` lib table; `docs/STARTUP.md` lists the real pin set.
- `HANDOFF.md`: the `ui/scale.lua` deploy-blocker is marked resolved - it is
  registered in `autobind.modules` and has been for some time.

### Deliberately not done
- Cursor position is **not** saved or restored across hide/show. Wherever the
  game, the SAMPFUNCS console, chat input or the scoreboard leaves the pointer is
  where it belongs; an earlier revision restored a remembered position and just
  fought with them for it.

### Notes on guard defaults
- `sampCursor` attributes ownership instead of reading the flag directly. On
  MoonLoader 026 with SA-MP loaded, `showCursor()` routes through SA-MP's cursor,
  so `sampIsCursorActive()` reads true *because our own cursor is up*; used
  naively the guard suppresses the cursor it is observing, which kills the
  pointer outright. It now only counts as somebody else's cursor if it is up
  while ours is not - stable in both directions, no oscillation.
- autobind relaxes `spawned`: its menus are opened at the login/class-selection
  screen, and gating the cursor on `sampIsLocalPlayerSpawned()` there just makes
  an open window unusable. `playing` still covers game load / cutscenes.
- The `focus` latch self-heals on any key-down / button-down, so an unpaired
  `WM_KILLFOCUS` cannot suppress the cursor for the rest of the session.

### Changed
- `autobind.lua`: the `imgui.OnFrame` body no longer touches `self.HideCursor`;
  every entry in `menu` is registered as a cursor consumer instead. The
  `sampCursorActive` global and the edge-driven `Hide Cursor: ... [Open/Close/
  Escape]` logic (and its per-frame `print` spam) are gone.
- `autologin.lua` (0.2.8): wired to the shared module, with a graceful fallback
  to the old always-on cursor if `akacross.cursor` is not installed.
- `autobind/ui/style.lua` (0.2.1): `needCursor()` removed - the cursor decision
  lives in the manager now, and that predicate ignored the game-state guards.

### Fixed
- Closing one window while another was still open stole the cursor from it.
- Cursor or player control could stay stuck after a window closed, after a
  reload, or after an unhandled error.
- The cursor appeared on top of SA-MP's own while chat input, a dialog, the
  scoreboard or the SAMPFUNCS console was up. Only ours is dropped now; the
  windows stay clickable with the pointer SA-MP already provides.
- Cursor-less overlays (VehicleStorage and friends, `allowCursor = false`) stay
  interactive whenever any pointer is on screen. An interim revision suppressed
  input alongside the cursor for chat input, which silently killed VehicleStorage's
  lock/unlock, spawn/unspawn and enter/exit buttons the moment chat opened.
- Two scripts using mimgui could leave the cursor stuck visible or stuck hidden
  ("last writer wins"); releases are now only ever issued by the state that
  took it, and re-asserted by anyone who still wants it.

### Fixed - fastmap (`_VERSION` 0.3.0, pin bumped)

The blip pass is now a port of `CRadar::DrawBlips` (sprite/priority order,
`DisplayThisBlip` short-range + interior tests, coord vs entity blips) and the
MiniMap gained the game's aircraft chrome (altimeter + roll ring, from
`CHud::DrawRadar`). Layouts and traps are in
[docs/RADAR_MEMORY.md](docs/RADAR_MEMORY.md). Along the way:

- **Every blip was offset by half its own size**, down and to the right of its
  real position, so a checkpoint never lined up with its icon. Everything
  `CRadar` draws is centred on the blip position, not corner-anchored.
- **Zooming threw the map into the ocean (out) or across the state (in) for one
  frame per wheel step.** `SetScrollX` only *requests* a scroll that ImGui
  applies at the next `BeginChild`, so `GetScrollX()` still returns the outgoing
  value for the rest of the frame and the new zoom was drawn against it. The
  pass now draws from the requested scroll.
- **MiniMap icons froze at whatever was in range at login**; a new area showed
  none of its icons, and toggling FastMap off/on appeared to fix it (that let
  the real radar draw again for one position). The two radar statics are only
  refreshed by `DrawMap`, which never runs while the game radar is off - which
  is exactly what FastMap does. Both are recomputed from live state now.
- **Car / ped / object blips drew at 0,0,0.** `SetEntityBlip` never writes
  `m_vPosition` (`SetCoordBlip` is its only writer), so those rows carry
  whatever the slot last held; their live position comes from `m_nEntityHandle`.
  Traces are also gated on the `TRACKING` bit - the game's own "slot is live"
  flag - so dead slots stop contributing stale positions and colours.
- Compass box no longer scales with map zoom (it is a fixed screen label and
  used to shrink past the glyph it contains), and always-visible blips are drawn
  once per frame instead of once per priority pass.

## [1.8.32b46] - 2026-07-26 - fast-map radar-memory overhaul + fixes

The fast map now reads GTA SA's radar state directly out of process memory via
FFI (blips, colours, checkpoints) instead of the SA-MP marker-sync layer - see
the new **docs/RADAR_MEMORY.md** for the struct/address/trap notes.

> **SAMP compatibility libraries are unsupported.** RakLua / SF.lua / sampapi
> are NOT managed or supported by autobind - they have too many compatibility
> issues. Users must install them themselves, or run with `SAMPFUNCS.asi` +
> `CLEO.asi`.

### Added
- `docs/RADAR_MEMORY.md` - authoritative reference for the radar/checkpoint
  memory layout, addresses (incl. the 175-blip hard cap), how SA-MP populates
  them, and the traps. Read it before touching fastmap's `ffi.cdef` or any
  blip/checkpoint logic.
- `fastmap.lua` radar helpers: `calculateRadarFlags` (decode `m_Flags1`/
  `m_Flags2`), `blipShowsOnRadar`, `hudRGBA` (live `CHudColours`),
  `getRadarTraceColour`, `getTraceStaticColour`, `traceIsPlayerMarker`.
  Destination (sprite-0) blips now render (the red target square), gated on the
  blip's display flag.
- `printOnce` / `printOnceReset` - a de-duplicating `print` for per-frame debug.

### Changed
- `fastmap.lua` (`_VERSION` 0.2.6, **entry pin bumped 0.2.5 -> 0.2.6**): reads
  blip colours from `CHudColours` and player markers from the radar traces
  directly.
- `ui/menus.lua` (`_VERSION` 0.3.1): Vehicle Storage "enter vehicle" uses
  `setGameKeyState(ENTERVEHICLE/EXITVEHICLE)` presses instead of
  `taskEnterCarAsDriver` / `taskLeaveCar`.
- `utils.lua` (`_VERSION` 0.2.1, **pin bumped 0.2.0 -> 0.2.1**) + `keybinds.lua`
  (`_VERSION` 0.3.1): keybind cards show shortened key names (`shortenKeyName` -
  LShift, PgUp, LButton, ...) so long names fit the keycaps. `features.lua`
  (`_VERSION` 0.2.1): a stray `onSendCommand` `print` routed through
  `debugMessage`.
- Entry: removed `playerMarkers` + `sampev.onMarkersSync` - players now come
  from the radar traces (`traceIsPlayerMarker`).

### Removed
- `get3dMarker` / the `C3dMarkers` layer: markers are world geometry, not radar
  content, and were double-drawing every checkpoint.

### Fixed (bugs in the newly re-enabled sprite-0 path - never shipped)
- `renderCheckpoint` was a module-local defined below `fastmapIcons` but called
  above it with no forward declaration -> a nil-global call that unwound past
  `EndChild`/`PopClipRect`/`PopStyleVar` and corrupted the whole map (blank map,
  icons stuck in the corner). Forward-declared it.
- `calculateRadarFlags` read a global `icon` instead of its parameters (same
  nil-index crash); it now uses the passed flag bytes, and the flag decode uses
  bitwise `band`/`rshift`, not equality.

### Verified
- `luajit` parse on all touched files; fastmap GSET audit = zero global leaks.

## [1.8.32b45] - 2026-07-24 - resolution-aware UI + keybind/locker redesign + window-state persistence

First build past the b44 de-globalization baseline: a UI batch. **Beta-prep -
NOT yet deployed.** Before it ships, `ui/scale.lua` must be registered in the
entry's module/download list AND update.json's `files` manifest (fresh-install
blocker), and the responsive UI still needs its in-game resolution matrix.

### Added
- **Resolution-/DPI-aware UI** (`lib/autobind/ui/scale.lua`, `_VERSION` 0.1.0):
  one grow-only "uniform zoom" factor anchored at 1920x1080 = 1.0,
  `clamp(auto - userMult - dpi, 0.5, 5.0)`, `min` of both axes so ultrawide
  doesn't over-widen. Fonts, window/child sizes, padding/spacing, and widget
  widths scale through it; positions stay relative. **Settings -> AutoBind "UI
  Scale" slider** (persisted, Apply-committed), **Reset Windows** button, a 1 Hz
  live resolution-change poll, and a crisp render-thread font-atlas re-bake.
- **Window open-state persistence**: each `menu[name].window` bool is now a
  shared reference into a persisted `Windows.states` table - saved to
  `windows.json` on exit, restored on load, so a window left open reappears
  open. Confirm (the update dialog) is excluded.
- **Fast Map**: editable screen-edge padding, resizable Mini Map, and separate
  full-map / mini-map border colors.

### Changed
- **Keybind editor redesigned** (`keybinds.lua`): per-bind "cards" - ON/OFF
  pill, clickable keycaps (grow to fit long names), per-key Hold/Tap toggles,
  add/remove + faint "ghost" slots, in a width-filling responsive grid. The
  `keyEditor` widget is now shared vertical/horizontal via `opts = {width,
  horizontal}`.
- **Locker menu redesigned** (`lockers.lua`, `ui/menus.lua`): uses the shared
  horizontal keybind card for the kit bind; reworked weapon/reserved panels;
  all scaleM-aware.

### Pending (before deploy)
- Register `ui/scale.lua` (module list + update.json `files`) - fresh-install
  blocker.
- In-game matrix: 1024x768 -> 4K, ultrawide, true high-DPI, map overlays at
  1440p/4K.
- Bump `keybinds.lua` / `lockers.lua` `_VERSION` (+ pins if the entry relies on
  the new behavior) when the redesign is committed.

## [1.8.32b44] - 2026-07-22 - de-globalization 13 & 14: keybinds + vest (pass complete)

Final slice of the de-globalization pass (fastmap=b24, lockers=b29,
chat+hud=b35, menus=b37, features=b38, capture=b39, commands=b40,
wanted=b41, core=b42, widgets+style=b43). Every autobind submodule now
loads without writing transitional globals; only the entry script's own
shared-state tables remain global (by design).

### Changed
- `vest.lua` (`_VERSION` 0.2.0): all functions module-local, 4 exported on
  M (checkAnimationCondition/vestModeConditions/modeTypes internal-only).
  `resetAccepterAndBodyguard` still REASSIGNS the entry's `accepter`/
  `bodyguard` state tables - that is its job (the entry owns those); it is
  a write to shared entry state, not a module global.
- `keybinds.lua` (`_VERSION` 0.2.0): all functions module-local, 7 exported
  (`setLockerKeyFunctions` forward-declared for setupLockerKeyFunctions;
  it and showKeyTypeTooltip are internal-only). `changeKey`/`keyEditors`
  are locals now.
- Cross-module wiring honoring load order: **features** and **chat** load
  after vest+keybinds and top-require them; **ui/menus** top-requires vest
  for setDonorGuardTime. **commands** and keybinds' own Accept/Offer
  keyFunctions load BEFORE vest, so they resolve it lazily via a `vest()`
  helper; **lockers** binds keybinds' `keyEditor` in its existing lazy
  `bindUiLibs()` (keybinds top-requires lockers, so lockers must not
  require back - Lua 5.1 has no require-cycle detection). The entry binds
  `vestM`/`keybindsM` for its 8 call sites.

### Verified
- GSET audit: keybinds zero; vest's two writes are the intentional
  accepter/bodyguard reassigns. Codebase-wide bytecode scan = zero bare
  references to any of the 18 converted names. All 8 touched files
  compile. Plain-luajit smoke: both load with zero global leaks, full M
  surfaces, internals absent, setDonorGuardTime logic intact, and the full
  consumer chain (commands->vest, lockers<->keybinds lazy edges) loads clean.

## [1.8.32b43] - 2026-07-22 - de-globalization 11 & 12: ui/widgets + ui/style

Slices 11 and 12 of the de-globalization pass (fastmap=b24, lockers=b29,
chat+hud=b35, menus=b37, features=b38, capture=b39, commands=b40,
wanted=b41, core=b42). Widest fan-out so far: these exports are read by
five modules plus the entry.

### Changed
- `ui/widgets.lua` (`_VERSION` 0.2.0): getImGuiFontIcon/
  createFontMenuElement module-local + exported on M (with `M.fa`). The
  `fa = fa or require(...)` global write is gone - widgets requires
  fAwesome5 locally; the entry's font loader keeps reading the `_G.fa` its
  own dependency loop injects.
- `ui/style.lua` (`_VERSION` 0.2.0): imguiRGBA/pivotTypes and all 9
  helpers module-local + exported on M; style top-requires widgets for its
  load-time pivotTypes icons. Both tables are populated in place and never
  reassigned, so consumers bind them by name.
- Consumers: the **entry** and **ui/menus** bind the exports by name at
  load (call sites unchanged); **wanted** and **lockers** (which load
  BEFORE widgets/style) bind lazily via a `bindUiLibs()` upvalue fill at
  the top of their render/format entry points; **keybinds** (`_VERSION`
  0.1.2, unconverted otherwise) gets a module-local + first-render bind
  for its one getImGuiFontIcon site.

### Verified
- GSET audit = zero globals written by widgets or style; codebase-wide
  bytecode scan = zero bare references to any of the 13 converted names;
  all 7 touched files compile. Plain-luajit smoke: both load with zero
  global leaks, full M surfaces, imguiRGBA populated, all 9 pivotTypes
  icons resolved at load through the module-local require chain.

## [1.8.32b42] - 2026-07-22 - de-globalization 10: core

Slice 10 of the de-globalization pass (fastmap=b24, lockers=b29,
chat+hud=b35, menus=b37, features=b38, capture=b39, commands=b40,
wanted=b41).

### Changed
- `lib/autobind/core.lua` (`_VERSION` 0.3.0; **entry pin bumped with it** -
  core is a pinned module) defines no globals: all 11 config/update
  functions are module-local, 10 exported on M (`downloadFilesFromURL` is
  internal-only). The update-check state (`updateStatus`/`currentContent`,
  with the entry's init defaults co-moved in) is module-owned and read via
  `M.getUpdateStatus()`/`M.getCurrentContent()` - accessors, not bindings,
  because core REASSIGNS both on every check.
- **commands** and **ui/menus** keep the core table their existing
  `M.init(core)` already receives (new `coreM` upvalue - no new requires);
  menus' renderConfirm fetches the update state per frame through the
  accessors. The entry uses its existing `core` binding for the 12
  config/update call sites and drops its `updateStatus`/`currentContent`
  init block.

### Verified
- GSET audit = zero globals written by core; codebase-wide bytecode scan =
  zero bare references to any converted name including the update state;
  GGET forward audit clean. Plain-luajit smoke: core loads with zero
  global leaks, full M surface incl. accessors returning the co-moved
  defaults, internal helper absent.

## [1.8.32b41] - 2026-07-22 - de-globalization 9: wanted

Slice 9 of the de-globalization pass (fastmap=b24, lockers=b29,
chat+hud=b35, menus=b37, features=b38, capture=b39, commands=b40).

### Changed
- `lib/autobind/wanted.lua` (`_VERSION` 0.2.0) defines no globals: all 12
  functions are module-local (`getEntryRemovalTitle`/`getEntryExpiryTime`
  forward-declared - formatWantedString calls them before their
  definitions), the 7 entry-facing ones exported on M. The three `*Clrs`
  scratch writes in the reset path are plain locals now (each was
  written-then-immediately-read; the identically named entry globals at
  init are the entry's own and never cross files).
- Consumers all load after wanted and top-require it: **chat** (9
  wanted-list call sites), **commands** (formatWantedString), **features**
  (createWantedCommand loop body). The entry binds `wantedM` - comment
  preserved that the lowercase `wanted` runtime state table must not be
  shadowed.

### Verified
- GSET audit = zero globals written by wanted; codebase-wide bytecode scan
  = zero bare references to the converted names (the remaining `*Clrs`
  hits are the entry's own init-scope pairs); GGET forward audit clean.
  Plain-luajit smoke: zero global leaks, full M surface, internals absent,
  forward-declared helpers live, and updateWantedList/clearWantedList
  round-trip works against stubbed state.

## [1.8.32b40] - 2026-07-22 - de-globalization 8: commands

Slice 8 of the de-globalization pass (fastmap=b24, lockers=b29,
chat+hud=b35, menus=b37, features=b38, capture=b39).

### Changed
- `lib/autobind/commands.lua` (`_VERSION` 0.3.0, bump shared with this
  build's b38 wiring) defines no globals: `clientCommands` and both
  registrars are module-local + exported on M (`autobindCommands` was
  already module-private).
- **ui/menus** binds `local clientCommands =
  require('autobind.commands').clientCommands` once (commands loads
  earlier in the entry sequence), so its 18 "/<cmd>" label sites read
  unchanged. The entry uses `commandsM.*` for the registrars and the
  onScriptTerminate unregister loop.

### Verified
- GSET audit = zero globals written by commands; codebase-wide bytecode
  scan = zero bare references to the converted names; plain-luajit smoke:
  commands loads with zero global leaks, full M surface, and the menus
  binding shares the same clientCommands table object. (The `clr_*`
  globals seen in chain smokes are the akacross.colors LIBRARY's
  deliberate `_G` injection - its public API - not module leaks.)

## [1.8.32b39] - 2026-07-22 - de-globalization 7: capture

Slice 7 of the de-globalization pass (fastmap=b24, lockers=b29,
chat+hud=b35, menus=b37, features=b38).

### Changed
- `lib/autobind/capture.lua` (`_VERSION` 0.2.0) defines no globals: all 5
  functions are module-local + exported on M, and the gangzone pool cache
  (`gangZoneData`/`gangZonePoolPtr`) is module-owned -
  `refreshGangZonePool()` now returns `(gangZoneData, gangZonePoolPtr)` so
  readers never touch raw state. The entry's duplicate pool-fetch block in
  the startup thread and its two `gangZoneData`/`gangZonePoolPtr` nil-inits
  are replaced by one `captureM.refreshGangZonePool()` prime.
- Consumers: **features** top-requires capture for the
  functionsToRun loop bodies (previously captured the globals by value at
  load); **chat** top-requires it for `handleCapture` (both load later in
  the entry sequence). **fastmap** (`_VERSION` 0.2.5) loads BEFORE capture,
  so its gangzone overlay resolves it lazily on first use and reads the
  pool from the refresh return value. fastmap's entry pin bumped to 0.2.5
  in the same change (pinned-module rule).
- The entry binds `captureM` (updateFaction, refreshGangZonePool sites).

### Verified
- GSET audit = zero globals written by capture; codebase-wide bytecode
  scan = zero bare references to the converted names or the pool state;
  GGET forward audit clean. Plain-luajit smoke: capture loads with zero
  global leaks, full M surface; offline refreshGangZonePool returns nils.

## [1.8.32b38] - 2026-07-22 - de-globalization 6: features

Slice 6 of the de-globalization pass (fastmap=b24, lockers=b29,
chat+hud=b35, menus=b37). First slice with cross-module consumers.

### Changed
- `lib/autobind/features.lua` (`_VERSION` 0.2.0) defines no globals: the 8
  loop/dialog functions and `dialogIds` are module-local; `dialogIds` and
  the four externally-called functions are exported on M (the create* loop
  bodies are functionsToRun-only and stay private). The
  `sampHasDialogRespond` SF.lua polyfill is module-local now too (captured
  as `hasDialogRespond` at load; nothing else read the global shim).
- Cross-module wiring for `dialogIds`/`markDialogForResponse`: **chat**
  (`_VERSION` 0.4.0) top-requires features (it loads later in the entry
  sequence - same pattern as features requiring lockers);
  **commands** (`_VERSION` 0.3.0) and **lockers** (`_VERSION` 0.3.0) load
  BEFORE features, so they resolve it lazily on first use via a
  `features()` helper (a `package.loaded` cache hit - all call sites run
  long after load). The entry binds `featuresM` for its three call sites
  (listenToFunctions / DialogVehicleStorage / handleLocalDialogResponse).
- chat/commands version bumps also cover the in-flight b36+ content changes
  shipping with this build (PRP handlers, getallcolors).

### Verified
- GSET audit = zero globals written by features (the two remaining
  `sampHasDialogRespond` GGETs are the intentional load-time API probe);
  codebase-wide bytecode scan = zero bare references to the converted
  names; GGET forward audit clean. Plain-luajit smoke: features loads with
  zero global leaks, full M surface, internals absent; chat/commands/
  lockers chain loads with the new wiring and features stays cached for
  the lazy consumers.

## [1.8.32b37] - 2026-07-22 - de-globalization 5: ui/menus

Slice 5 of the de-globalization pass (fastmap=b24, lockers=b29,
chat+hud=b35).

### Changed
- `lib/autobind/ui/menus.lua` (`_VERSION` 0.2.0) defines no globals: all
  14 render*/isChargeConflicting functions are module-local
  (`renderATMTargetInput` forward-declared for the renderATM call). The
  entry binds `menusM` and wires `topMenuButtons`/`renderFunctions` to
  `menusM.render*`. `isChargeConflicting` and `renderATMTargetInput` are
  internal-only and no longer exported on M.
- `NewNames` (renderNames' pending-rename set) co-moved from the entry into
  menus as a module-local - renderNames was its only consumer.

### Verified
- GSET audit = zero globals written by menus; codebase-wide bytecode scan =
  zero bare references to the converted names (entry hits are all
  `menusM.*` table gets); GGET forward audit clean (only expected entry
  globals + stdlib). Plain-luajit load smoke with mimgui/imgui_funcs stubs:
  full M surface present, internal fns absent, zero global leaks.

## [1.8.32b36] - 2026-07-21 - fast-map player dots + DDS map icons

### Added
- **Player dots on the fast map** (`fastmap.lua` `_VERSION` 0.2.4):
  `fastmapPlayers` is re-enabled (it was commented out and left unversioned
  at 0.2.3 in b35). A remote player's alpha is gated by a `showAllPlayers`
  flag (default false), so other players only draw when the server actually
  assigns them a radar-blip alpha.

### Changed
- **Map icons now ship as DDS** (`sa_map_icons.dds`, DXT5 + 13 mips),
  completing the Phase-2 asset set alongside map/HD/skins. The loader
  already prefers `<name>Dds`; wired `Files`/`Urls.mapIconsDds`, and
  `core.lua` `imageSets` + download list (DDS-preferred, PNG fallback) to
  match the other three.
- The icon atlas is padded **4094x68 -> 4096x128** (both power-of-two);
  `ICONS_ATLAS.atlas_sizes` is `{4096,128}` to match. A mipmapped D3D9
  texture whose dimensions aren't power-of-two is decompressed and rescaled
  at load - that rescale is why an un-padded 4096x68 DDS measured a **73 ms
  create** (vs ~4 ms for the POT 4096^2 maps). The `.png` fallback is padded
  to 4096x128 too so its UV denominators (`x/W`, `y/H`) stay correct.
- `fastmap.lua` pin bumped to 0.2.4 in the entry so existing installs
  redownload the module - an old 4094x68 atlas paired with the new 4096x128
  DDS would missample every icon.

### Verified
- `luajit -b` parses clean on autobind.lua, core.lua, fastmap.lua.
- DDS validated by round-trip decode: 4096x128, both dims power-of-two,
  DXT5, header structurally byte-identical to sa_skins.dds; mean RGB error
  1.29/255 over opaque icon pixels; pad rows/cols fully transparent.
- Create-time win (expect ~4 ms, like the maps) still needs the user's
  next-session `[assets] mapIcons` timing to confirm - the 73 ms figure was
  measured on the pre-POT 4096x68 build.

### Distribution
- `sa_map_icons.dds` and the re-padded `sa_map_icons.png` must be uploaded
  to gitlab.com/akacross/assets (main), like the other DDS assets (that repo
  is not reachable from the dev environment).

## [1.8.32b35] - 2026-07-18 - de-globalization 3 & 4: chat + hud

Slices 3 and 4 of the de-globalization pass (fastmap=b24, lockers=b29).

### Changed
- `lib/autobind/chat.lua` (`_VERSION` 0.2.0) defines no globals: `clrRGBA`
  (nothing external read it), the faction APB reporter state
  (`factionChargeReporter`/`factionArrestReporter`), and `setMessageHandlers`
  are module-local. The entry binds `chatM` and calls
  `chatM.setMessageHandlers()`; its two reporter nil-inits are removed
  (chat owns that state now).
- `lib/autobind/hud.lua` (`_VERSION` 0.2.0) defines no globals: fonts/draw/
  drag functions and `myFonts`/`dragState`/`flagValues` are module-local.
  The entry uses `hudM.createFonts`/`hudM.drawElements`/`hudM.dragElements`
  and `ui/widgets.lua` uses `hudM.createFont`.

### Verified
- GSET audit on both = zero globals; codebase-wide bytecode scan = zero
  bare references to the converted names; forward audits clean; full-chain
  smoke extended with chat + hud surface and no-leak assertions.

## [1.8.32b34] - 2026-07-18 - dispatch crash: guard the name-resolution loop (leading theory)

A client on **b31** (which already has every b30/b31 guard) still hit the
HQ-dispatch client crash - which means the b30 `sampGetPlayerColor(-1)`
theory was NOT the reported crash (b31's autobind-side guards already cover
that path without a native call). The leading remaining candidate is the
one native chain b31 didn't guard: `sampGetPlayerIdByNickname` scans the
**whole player pool** calling `sampGetPlayerNickname(i)` - which runs
unguarded `__thiscall`s (`RefNetGame():UpdatePlayers`, `pool:GetName`) and a
raw `ffi.string` on the returned pointer. Autobind runs this for every
faction/HQ dispatch line, and on an unstreamed name the loop runs to
completion. See docs/CRASH_ANALYSIS.md.

### Added (defensive - SF.lua, 5th autobind patch)
- `sampGetPlayerNickname` null-guards each `__thiscall` receiver
  (`RefNetGame`, player pool) and the `GetName` pointer before `ffi.string`,
  returning `''` instead of dereferencing null.
- `sampIsPlayerConnected` (called for every id in that same scan) null-guards
  the `RefNetGame`/pool receivers in addition to the b30 id-bounds check.
- `SFlua/player.lua` is in the update `files` manifest (since b32), so these
  reach existing installs - not just fresh ones.

**NOT confirmed as the fix.** Per the b30 mis-attribution lesson, the
definitive step is the isolation test (disable autobind's
`onServerMessage`; if HQ lines still crash, it's another plugin - note the
`SCM Op: 0x685` CLEO context in the dumps). These guards are cheap
belt-and-suspenders that can't hurt and might close it.

## [1.8.32b33] - 2026-07-18 - SAMP-API layer: end-user installed + auto-skip under SAMPFUNCS

Refines b32. The SAMP-API compat trio (RakLua / SF.lua / sampapi) is a
base-install prerequisite the end user provides - not something autobind
should download. b32 had added all 209 of those files to the dependency
table; that's removed. Fewer libs to pull, less to keep in sync.

### Changed
- **RakLua / SF.lua / sampapi removed from the `dependencies` table** (the
  209-entry block from b32). They are no longer downloaded or self-healed;
  a missing one is a clear prerequisite error at load, not a silent fetch.
- **SAMP-API requires moved back to the top of the script** (out of the
  post-download `loadSampCompat`, which is deleted), now behind an
  automatic check: **if `SAMPFUNCS.asi` is loaded (`isSampfuncsLoaded()`),
  the RakLua/SF.lua trio is skipped entirely** - SAMPFUNCS (+ CLEO) already
  provide the SAMP API. Otherwise RakLua + SF.lua load (the no-SAMPFUNCS
  path). A missing/broken trio prints a clear "install these or run with
  SAMPFUNCS + CLEO" message and stops, instead of a cryptic require error.
- `moonloader.lua` and `sampfuncs.lua` remain in the dependency table
  (always needed).

### Unchanged from b32 (kept)
- The dependency/download phase is still SAMP-call-free (the top requires
  only *define* the SAMP API; nothing calls it during download), and the
  native `render*` progress window still shows while the remaining
  downloadable deps (mimgui, samp.events, akacross libs, autobind modules)
  are fetched. The SAMP gate stays in `runMain`.

### Verified
- Parse + full-chain + bootstrap + window-gating smokes. Static: no
  `loadSampCompat`, no `*_compat` dependency entries; `moonloader.lua` +
  `sampfuncs.lua` still present; bootstrap `main()` still has no `samp*`.

## [1.8.32b32] - 2026-07-18 - SAMP-free bootstrap + native progress window + SAMP-lib self-heal

The dependency/download phase now runs at game load with **zero SAMP
dependency** - no waiting on SAMPFUNCS/CLEO, no chat spam - and shows a
native-rendered progress window instead. The SAMP-API compat libs are now
part of the managed dependency set, so a missing/partial install self-heals
instead of dying at load.

### Changed
- **SAMP-API requires relocated**: `RakLua` / `SF.lua` no longer load at the
  top of the script. They load in `loadSampCompat()` **after** the
  dependency phase (past the download gate), pcall-guarded - a failure
  surfaces in the progress window instead of a hard crash. The SAMPFUNCS/
  CLEO toggle is preserved (comment the two lines in `loadSampCompat`).
- **Bootstrap `main()` is SAMP-free**: the `isSampLoaded`/`isSampfuncsLoaded`/
  `isSampAvailable` gate and the `sampAddChatMessage` announcements are gone
  from the download phase. The SAMP gate stays in `runMain` (the real init),
  so downloads/upgrades happen at game load without SAMP present.
- **Native progress window**: a bootstrap `onD3DPresent` (MoonLoader core
  `render*` API only - no chat, no mimgui) draws a small centred panel with
  the download counter and current file while dependencies are fetched;
  the real `onD3DPresent` takes over once init completes, so it disappears
  on its own. Nothing draws on a clean boot with nothing to download.

### Added
- **SAMP-lib self-heal**: RakLua (2 files), SF.lua (21), and sampapi (186)
  are now in the `dependencies` table (`required=false`), so a missing or
  zero-byte file is auto-downloaded and validated like any other dependency
  - no more instant death at `require`. Deliberately **not** in the
  updateScript `files` manifest (186 sampapi files would bloat every atomic
  update; they rarely change) - download-if-missing only.
- **#1 (deploy-time)**: the two patched SF.lua files (`SFlua/player.lua`,
  `SFlua/raknet.lua`) go into update.json's `files` manifest so the b30/b31
  crash guards reach existing installs, not just fresh ones. Standing rule:
  a vendored lib autobind patches gets a manifest entry.

### Verified
- Parse + full-chain smoke; bootstrap smoke (flush race etc.); new
  window-gating smoke (7 checks: draws only while downloading/validating/
  initializing/failed, never when checking or ready, font created once).
- Static: no `samp*`/`isSamp*` call remains in the bootstrap; `RakLua`/
  `sflua` requires live only in `loadSampCompat` past the download gate.
- All 209 generated vendored paths verified present on disk.

## [1.8.32b31] - 2026-07-18 - fix: dialog-response handler crash (nil listitem/input)

The error tracker caught a recurring crash on the VehicleStorage dialog
(`sampSendDialogResponse` at raknet.lua:603/604): autobind called it with
`nil` for `listitem` and/or `input`. SF.lua writes `listitem` as an Int16
(nil fails sol overload resolution) and takes `#input` (nil errors), so the
whole dialog handler died - the earlier 07-16 report was the same root
cause on the `#input` line, this one on the Int16 line.

### Fixed
- All four autobind `sampSendDialogResponse` call sites
  (features.lua x2, lockers.lua x2) pass the SA-MP defaults `listitem = -1`
  and `input = ""` for non-list / no-text responses instead of `nil`;
  `locker.currentKey` is guarded (`or -1`).
- **SF.lua raknet.lua** (defensive keystone) - `sampSendDialogResponse`
  now defaults `listitem or -1` / `input or ""`, making the call
  crash-proof for any caller. (4th autobind SF.lua patch - clobbered by an
  SF update, reapply; the others: player.lua RefInputBox +
  sampIsPlayerConnected bounds guard, input.lua RefInputBox.)

### Verified
- Parse + full-chain smoke; static scan shows no `sampSendDialogResponse`
  call passing `nil`.

## [1.8.32b30] - 2026-07-16 - fix: HQ/dispatch client crash (invalid player id -> SAMP pool OOB)

Root-caused and fixed the deterministic client crash on faction/HQ
dispatch broadcasts ("... requesting immediate backup at ...", "HQ: Suspect:
...") documented in docs/CRASH_ANALYSIS.md.

### Root cause
`sampGetPlayerIdByNickname` returns `-1` for a player who isn't streamed -
and dispatch/HQ lines name exactly those players. `-1` is truthy in Lua,
so `if playerId then` guards passed it through to `sampGetPlayerColor(-1)`,
which made SF.lua index the SA-MP player pool at `[-1]`, read a garbage
pointer, and `__thiscall` it -> the null-`this` access violation
(`lua51.dll+0x4C713`). Regular chat names the *streamed speaker* (valid
id), so only dispatch/HQ lines crashed - matching all three reports.

### Fixed - defense in depth
- **utils.lua** (`_VERSION` 0.2.0) - one validated chokepoint:
  `isValidPlayerId` (range check BEFORE `sampIsPlayerConnected`, so the OOB
  read can't happen), `resolvePlayerId` (normalizes `-1` -> nil so
  `if id then` works), `safeGetPlayerColor` (default for invalid ids,
  never passes a bad id to the native).
- **chat.lua** - every dispatch/radio/APB handler now resolves nicknames
  via `resolvePlayerId` and colours via `safeGetPlayerColor`; unstreamed
  subjects render without a valid id instead of crashing; APB/robbery/
  arrest store nil (not `-1`) into the wanted list.
- **wanted.lua** (`_VERSION` 0.1.1) - the report-3 path: `sampGetPlayerColor`/
  `sampIsPlayerConnected`/`sampGetPlayerPing` on `entry.id` are all guarded
  now; nil-safe wanted-list sort.
- **hud.lua / fastmap.lua** - remaining colour sites routed through
  `safeGetPlayerColor` for uniformity.
- **SF.lua** (player.lua, Layer 2 keystone) - `sampIsPlayerConnected` now
  bounds-checks the id before `playerpool():IsConnected`, structurally
  neutralizing the `[-1]` OOB read for every caller. This is a bundled-lib
  patch (clobbered by an SF.lua update, like the existing two) - the
  utils/chat/wanted guards are what ship to existing installs via update.

### Verified
- Player-id smoke (15 checks): the native is never reached with an
  out-of-range id (stub throws on `< 0` / `>= 1004` to prove it);
  `resolvePlayerId(-1) == nil`; colour native called only for valid ids.
- Static scan: no unguarded `sampGetPlayerColor`/`sampGetPlayerPing`
  remain. Entry/module parse + full-chain smoke pass.

## [1.8.32b29] - 2026-07-16 - de-globalization 2 of N: lockers

Second slice of the de-globalization pass (fastmap was b24).

### Changed
- `lib/autobind/lockers.lua` (`_VERSION` 0.2.0) no longer defines ANY
  globals: all 14 functions are module-local (one forward declaration:
  `renderLockers` -> `createLockerMenu`). Consumers go through the module
  table, bound as **`lockersM`** everywhere - never `lockers`, which is
  the entry's runtime state table (shadowing hazard):
  entry (`handleLockerDialog` x2, `renderLockers`), keybinds
  (`handleLocker`), features (`createFarmerDialog`,
  `resetLockerProcessing`), chat (`createFarmerDialog`).
- keybinds now requires lockers at load (slightly earlier than the
  entry's own require - safe: lockers has no eager global reads; the
  entry still runs `.init(core)` afterwards).

### Verified
- lockers GSET audit: zero globals. Codebase-wide bytecode scan: zero
  bare references to the 14 converted names. Forward audit clean.
  Full-chain smoke extended with lockers surface + no-leak assertions.

## [1.8.32b28] - 2026-07-16 - deterministic startup: barrier, validated bootstrap, no reload - local, not deployed

Startup reliability overhaul (approved plan, phases 0-3). Root cause of
the "deleted mimgui -> first file reported empty -> manual reload fixes it"
bug: MoonLoader fires download status 6 before the file is flushed; the
bootstrap validated (and tried to delete) the file inside that callback -
reading 0 bytes while the delete silently failed on the open handle, so
the file was actually fine on disk after the flush, which is why a manual
reload "fixed" it.

### Added
- **Initialization barrier**: the real main loop is now `startup.runMain`,
  gated on `startup.ready` (set at the end of the dependency callback).
  The bootstrap `main()` polls the barrier instead of parking in
  `wait(-1)`. When dependencies had to be downloaded, initialization runs
  IN PLACE from the main coroutine once they validate - **no script
  reload**; `thisScript():reload()` survives only as the fallback if
  in-place init fails. A 30 s heartbeat logs if downloads never finish.
- **`[startup]` phase logging** with elapsed times: dependency scan ->
  per-file downloading/validated/retried/failed -> modules required ->
  dependency loop done -> version pins checked -> initialization complete.

### Fixed
- **Bootstrap download validation race** (the mimgui bug): validation now
  runs OUTSIDE the download callbacks - after the whole batch completes,
  a settle delay plus up to 8 retry re-reads (250 ms apart) distinguish
  a still-flushing file from a genuinely empty one; definitive failures
  (error pages, parse errors) don't retry. Deletion results are checked:
  an undeletable invalid file is logged as possibly mid-write, not
  silently ignored. Batch completion counts the full file set up front so
  a synchronously-completing download can't truncate the batch.

### Changed
- Dependency scan treats **zero-byte or unreadable files as missing**
  (io.open + seek size check) - they re-enter the validated download path
  instead of poisoning a later `require()`.
- When a dependency `require` fails, the dep loop now logs a post-mortem
  per file: missing vs empty vs Lua-parse failure (`validateDownloadedFile`
  diagnosis), instead of only the require error string.

### Verified
- New bootstrap smoke (13 checks): flush race recovers via retries, 404
  pages fail fast and are deleted, persistently-empty files exhaust
  retries, mixed batches validate, zero-byte detection.
- Entry parse, no new globals leaked, full-chain module smoke passes.

### Docs (plan phase 4)
- New **docs/STARTUP.md**: startup flow diagram, dependency graph,
  barrier semantics, download-validation rules (the flush-race rule:
  never act on a file inside a download callback), `[startup]` log
  reference, failure modes & recovery, version-pin contract.
- ARCHITECTURE.md: startup pointer + barrier/pin conventions, module
  line counts refreshed. CONFIG.md: `depsync.json` documented, DDS
  texture set corrected. API.md: core.setup ctx fields (updateFiles/
  validateFile/installFile), fastmap's de-globalized surface. FEATURES.md:
  error tracking, `/ab perf`, channel-aware updates, self-healing
  bootstrap sections added. COMMANDS.md verified in sync (19/19 `/ab`
  subcommands).

### Performance (plan phase 5, fastmap `_VERSION` -> 0.2.3)
- `fastmapCompass`: the 4-point compass table is file-scope now (was
  rebuilt with 4 sub-tables every frame per map window).
- `fastmapGangzones`: zone flash color computed into a reused scratch
  table (was a fresh table per zone per frame - up to 1024/frame with a
  full pool).

## [1.8.32b27] - 2026-07-16 - ImGui 1.92 experiment concluded; back on 1.72 - local, not deployed

The working copy briefly ran mimgui/ImGui 1.92.8. The experiment surfaced
real issues (per-window stack-scope complaints, higher per-widget cost,
map jitter, carbCrosshair incompatibility) and the author rolled
`lib/mimgui/` back to stock 1.72. `lib/notifications.lua`'s 1.92-specific
font fix was reverted with it (1.72's `PushFont` takes one argument).

### Kept (correct on 1.72 as well)
- `customTitleBar` (style.lua): title font pushed BEFORE the title-bar
  `BeginChild` instead of inside it - required ordering on 1.92, harmless
  and cleaner on 1.72.
- **Map drawlist tiles** (fastmap.lua, `_VERSION` 0.2.2): the non-rotated
  map path (FastMap window, MiniMap with Fixed North) previously drew up
  to 144 per-tile `imgui.Image` widgets per frame; tiles now draw via
  `drawList:AddImage` at exact float screen coordinates (the approach the
  rotated MiniMap path already used). Fewer allocations and no per-item
  layout cost on any ImGui version; scroll extent unchanged (comes from
  the region's `Dummy`, not the tiles).
- `lib/notifications.lua`: the modal notification called `imgui.End()`
  only when `Begin()` returned true - `End()` must always be called
  (re-applied after the rollback; version-independent).

### Audit results retained for the future
- Window-scoped stack audit of the entire UI surface: `customTitleBar`
  was the only push-inside/pop-outside violation; everything else is
  balanced per window scope. All 94 imgui functions + 42 enum member
  names used by autobind exist in mimgui 1.92.8, EXCEPT the arity change
  in `PushFont` (via compat wrapper) and `SetWindowFontScale` (shimmed,
  deliberately leaky). If the 1.92 upgrade is revisited: fix
  notifications' font scaling and carbCrosshair (`GlyphExtraSpacing`
  removed) first, and ship mimgui + notifications together.

## [1.8.32b26] - 2026-07-16 - hotfix: lib install failed inside the download callback (Wine rename race)

First real-world run of the b25 pin sync (author's rig, b23->b25 upgrade)
installed core.lua but left fastmap.lua stale: the staged `.new` file was
renamed **inside the `downloadUrlToFile` status-6 callback**, where the
downloader can still hold the file handle - under Wine/Windows the rename
of the bigger file failed, and the depsync marker was then written anyway,
blocking retries.

### Fixed
- Pin-sync installs now happen OUTSIDE the download callbacks (deferred to
  a thread that waits 500 ms after the last download, mirroring
  updateScript's proven pattern).
- New `installStagedFile` (entry, also passed to core via ctx
  `installFile`): tries `os.rename`, falls back to a byte copy when the
  rename is blocked. `updateScript`'s install phase uses it too.
- depsync marker semantics corrected: the marker is written on install
  SUCCESS (guards the repo-still-serves-old loop) or validation failure
  (repo serves garbage) - an install FAILURE no longer writes a marker, so
  it retries next launch instead of getting stuck.
- Stale `.new` leftovers are cleared before each staged download.

### Changed
- core.lua and fastmap.lua `_VERSION` -> 0.2.1, entry pins -> 0.2.1: the pin
  bump deliberately steps past the bad `0.2.0` depsync markers written by
  b25, so affected installs (marker says 0.2.0) retry and self-heal.

## [1.8.32b25] - 2026-07-16 - dependency integrity: validated downloads, enforced lib pins, atomic updates

Closes the two long-standing installer holes (404-poison, stale libs on
existing installs) and adds a pacman-style "package" update so the entry
and its modules/libs always move as one set.

### Added
- **Download validation everywhere** (`validateDownloadedFile`, entry):
  every downloaded file must be non-empty, not an HTML/plain-text error
  page, and `.lua` files must parse before being trusted. The bootstrap
  deletes invalid downloads (they stay "missing") and skips the reload
  with a clear per-file report instead of poisoning the install or
  reload-looping against a 404.
- **Version-pin enforcement** (entry dep loop): the `version` fields on
  the akacross libs in `dependencies` are now enforced, not just printed.
  A lib older than its pin is staged to `.new`, validated, installed, and
  the script reloads once to apply. `config/autobind/depsync.json`
  remembers the required version last attempted per file, so a repo that
  still serves the old lib can't cause a download/reload loop; the marker
  clears once the pin is satisfied. Lib fixes now reach EXISTING installs,
  not just fresh ones.
- **update.json `files` field** (optional, lib-relative paths): the
  release manifest can now list every module/lib file the release ships.
- **Module pins** (entry): core.lua (0.2.0) and fastmap.lua (0.2.0) are
  pinned like the akacross libs, so installs upgraded by a pre-b25
  updateScript (which replaces only the entry) self-heal their stale
  modules on first launch. Bump a module's `_VERSION` + its pin whenever
  the entry starts relying on new behavior in it.

### Changed
- **`updateScript` (core) is now a staged, validated, all-or-nothing set
  update**: it downloads the new entry PLUS the manifest's `files` list
  (fallback: the entry's own autobind-modules + akacross set) to `.new`
  staging, validates everything (parse + entry version match) before
  installing anything, installs libs/modules first and swaps the entry
  LAST as the commit point. A failed or poisoned download leaves the
  current install untouched, and a new entry can never land next to stale
  modules - the script version is the master version of the whole set.
  Manifest paths are sanitized (no absolute/`..` escapes).

### Verified
- Validator smoke: 11 cases (GitLab/GitHub 404 bodies, empty, truncated
  lua, JSON error body, binary ttf/dll pass-through, missing file).
- updateScript smoke against real core.lua: 20 checks across 6 scenarios
  (happy path, poisoned lib abort, entry version mismatch, fallback file
  list, transport failure, hostile manifest paths).
- Entry/core parse, GSET audits (no new globals), full-chain require smoke.

## [1.8.32b24] - 2026-07-16 - de-globalization 1 of N: fastmap

First slice of the de-globalization pass (transitional globals ->
module-scoped functions, one module per session; keybinds->vest last).

### Changed
- `lib/autobind/fastmap.lua` no longer defines ANY globals: all 26
  functions are module-local, and the MiniMap rotation state
  (`currentMapRotationEnabled`/`CenterX`/`CenterY`) is module-owned
  (the entry's init lines for it are gone). The entry reaches the public
  surface via the existing `fastmap` require binding:
  `fastmap.renderMap` (renderFunctions table) and
  `fastmap.fastmapIconSizesUpdate` (startup sizing + FastMap open hook).
  Internal calls are now local/upvalue lookups instead of `_G` reads on
  the per-frame map render path.

### Verified
- Bytecode GSET audit of fastmap.lua: zero globals defined.
- Bytecode GGET/GSET scan of the entry + all 16 modules: zero remaining
  bare references to the 29 converted names.
- Forward audit (module reads of entry locals): clean.
- Full-chain require smoke (all modules, entry order, plain luajit):
  passes; asserts none of the old names leak back into `_G`.

## [1.8.32b23] - 2026-07-12 - UI perf batch 3 (Phase D) - **RELEASE**

**Measured results (2026-07-15):** minimap-only, unconnected: 300-400 fps
(pre-b21) -> 700-800 fps (b23) - ~1.5-2 ms/frame of CPU removed. `/ab perf`
with six windows open: UI ~0.5-1.2 ms/frame, 1-4 KB/frame allocations.

Promoted to main together with everything since b15 (crash-proofing,
CJSON fix, async DDS asset loading, UI perf batches 1-3). update.json
`lastversion` raised to 1.8.32b23: this is the new known-good baseline,
older installs are flagged as outdated.

### Changed
- `customTitleBar` (per non-overlay window per frame): child ids memoized,
  close icon resolved once at load, child size reuses one scratch ImVec2 -
  removes a concat + ImVec2 + format per window per frame (style.lua).
- `createFontMenuElement` (per HUD-element row per frame in the elements
  tab): all 10 widget ids memoized per title, option tables hoisted to
  file scope, single `_str` per row (was 2), small-int size labels
  interned, and the two ColorEdit float[3] buffers are now per-row caches
  that reconvert only when the stored color changes - removes 2 cdata
  allocations + 2 color conversions per row per frame (widgets.lua).
- style.lua localizes `imgui_funcs`.

## [1.8.32b22] - 2026-07-12 (deployed to beta only) - UI perf batch 2 (Phase C)

### Changed
- Per-frame data rebuilds replaced with short-TTL caches (staleness <=250 ms,
  invisible; unlike dirty flags this cannot miss a mutation site):
  - Skins window: family skin list (build+sort+concat+cdata copy) and
    faction skin list rebuilt at 4 Hz instead of every frame (menus.lua).
  - Guard tab faction badge line: 2 Hz.
  - Wanted overlay: suspect lines + window measurement at 4 Hz (the size
    lerp still animates per frame); parameters table reused.
  - VehicleStorage window title (vehicle-table scan): 2 Hz.
  - HUD elements: visibility + formatted text + measured width/height at
    4 Hz (position is NOT cached - dragging stays live); removes
    format+gsub+native-measure per element per frame from both
    drawElements and dragElements.
- `titleBar()` memoized - every window title ran a format per frame on
  static text.

## [1.8.32b21] - 2026-07-12 (deployed to beta only) - UI perf batch 1

### Added
- `/ab perf`: UI performance overlay - whole-frame ms, Lua allocation
  KB/frame (EMA, GC drops ignored), fps, and per-window render cost
  (measured around the dispatcher's renderMenu calls). Phase A of
  docs/UI_OPTIMIZATION_PLAN.md; inert behind one boolean when off.

### Changed
- `TextColoredRGB` (imgui_funcs 0.2.0) rewritten - it runs for every
  colored label and every tooltip: parsed segments (+ready ImVec4 colors)
  are now cached per unique string (bounded, 512 entries), the chat
  display mode is read once per frame instead of per text segment (native
  call), plain strings take a token-free fast path, and the outline pass
  (chat mode 2) reuses scratch vectors. Draw sequence verified against the
  old behavior by an 8-case parity test (smoke_text.lua).
- menus.lua / widgets.lua now resolve `imgui`/`imgui_funcs` as module
  locals (they were global lookups on every call in the two biggest render
  files); `getImGuiFontIcon` memoizes; render dispatcher labels
  precomputed (no per-frame concat).

### Fixed
- Guard/Accept checkbox labels always displayed "Enabled": the condition
  tested the cdata object (always truthy) instead of its value
  (menus.lua:145,147).

## [1.8.32b20] - 2026-07-12 (deployed to beta only) - asset loading Phase 2

### Changed
- **DDS assets**: sa_map / sa_map_hd (DXT1, 3072^2, 12 mips) and sa_skins
  (DXT5, 12 mips) now ship on the assets repo; the texture loader prefers
  `<name>Dds` files. D3DX loads DXT with ~zero decode (the PNGs measured
  1530-1808 ms each) and the textures stay compressed in VRAM (~6 MB vs
  ~36 MB per map). mapIcons stays PNG (56 ms; width not block-aligned).
  mapHD was normalized 3076->3072 for a clean mip chain (UV-mapped, no
  coordinate impact).
- `checkImageFiles` accepts DDS-or-PNG per texture; `downloadImageFiles`
  fetches the DDS variants (backfills existing installs via replace=false)
  with automatic PNG fallback per failed file.
- Fixed the reader lane failing with "package/preload/... not found in
  destination transfer database": lanes.gen now passes explicit
  package.path/cpath only (same pattern as the downloads/errors lanes)
  instead of letting lanes copy MoonLoader's C preload registry.

## [1.8.32b19] - 2026-07-12 (deployed to beta only)

### Fixed
- The texture reader lane never started: global `lanes` is only injected
  for `required = true` dependencies and lanes is `required = false`, so
  the loader's lane creation threw and every read silently used the sync
  fallback. The loader now `require`s lanes directly.

### Phase 0 results (from the b18 session log)
- `mapIcons: read 0 ms, create 56 ms, 79 KB` / `mapHD: read 8 ms, create
  1545 ms, 14512 KB` / `map: read 1 ms, create 1808 ms, 1999 KB` - the
  create call (PNG decode) is >99% of the cost; reads are negligible.
  Verdict: Phase 2 (pre-converted DDS) is decisively justified; the skins
  atlas never loaded (on-demand working).

## [1.8.32b18] - 2026-07-12 (deployed to beta only) - asset loading Phase 0+1

### Changed
- Textures (map, HD map, map icons, skins atlas) load through a new async
  pipeline: a lanes worker reads the file bytes off the game thread, the
  main loop creates AT MOST ONE texture per tick from memory
  (`CreateTextureFromFileInMemory`), so four PNG decodes can no longer
  stack into a single frame. Falls back to synchronous reads (still
  staggered) if lanes is unavailable. Replaces the four busy-wait threads.
- On-demand loading: `mapHD` is requested only while the HD toggle is on
  (fastmap render), the skins atlas only on first Skins/Names menu open.
  `waitAndLoadTexture(name)` is now an idempotent request that renderers
  may call every frame.
- Phase 0 instrumentation: every texture load prints
  `[assets] <name>: read X ms (worker|sync), create Y ms, Z KB` - the
  read-vs-decode split that decides Phase 2 (pre-converted DDS assets).

## [1.8.32b17] - 2026-07-12 (deployed to beta only)

### Fixed
- "CJSON: Expected value but found T_END at character 1" exception logged
  on first run: errors.lua handed `decodeJson` an empty string when the
  config/pending files didn't exist yet (CJSON logs a moonloader exception
  line even under pcall). Empty/blank input is filtered before decoding in
  errors.lua and the downloads fetch path (`akacross/downloads.lua` 1.1.1).

## [1.8.32b16] - 2026-07-12 (deployed to beta only; main stays b15)

### Changed (crash-proofing pass)
- **All 28 `lua_thread.create` sites converted to `safeThread`** (new in
  errors.lua): an unhandled error inside a MoonLoader thread previously
  terminated the entire script; now it's captured, logged, and reported
  while the script keeps running. Drop-in compatible (arg forwarding,
  thread handle return, `wait()` across the protection). The one
  pre-module bootstrap thread (missing-deps reload) deliberately stays
  raw - errors.lua isn't loaded yet on that path.
- `onD3DPresent` and `onWindowMessage` bodies run protected (an error in
  either killed the script per-frame / per-input-event); the `main` loop
  tick likewise (previously `displayRadar` and the reporter pump were
  outside any guard).
- `onScriptTerminate` steps are individually protected - a failure
  releasing textures or unregistering commands can no longer skip config
  saving; the error-reporter flush runs last so teardown errors persist.

### Fixed
- `getTextureRect` crashed indexing a nil atlas page when given a skin id
  beyond the last atlas page.

## [1.8.32b15] - 2026-07-12 (deployed to beta + main)

### Fixed
- Enabling Beta while the branches are level did nothing: the channel rule
  required beta to be STRICTLY newer than main, and main mirrors beta 1:1,
  so the toggle never actually moved anyone onto beta (URLs stayed on
  main). Opted-in users now take beta on a tie (`>=`); main wins only when
  it is strictly newer (stale/abandoned beta, hotfix on main).

## [1.8.32b14] - 2026-07-12 (deployed to beta + main)

### Fixed
- Update window URLs didn't follow channel switches: the Changes button
  opened `currentContent.commitURL` from update.json - a branch-agnostic
  file (main mirrors beta 1:1) that permanently pointed at
  `.../commits/beta/`. The commits URL is now computed live from
  `getBranchFile()` (injected into menus for this).

### Changed
- Update window shows a `Channel: main/beta` line (with "beta updates
  enabled" when opted in), so a switch is visible immediately.
- New `checking` update status (icon + notification style) set at the
  start of every update check - the sidebar button and update window show
  "Checking" while the manifests fetch instead of a stale previous state.

## [1.8.32b13] - 2026-07-12 (deployed to beta + main)

### Changed
- **Channel-aware update check**: `updateCheck` now fetches BOTH branch
  manifests and owns the main/beta choice - beta is used only when the
  user opted in (the Beta button / `Settings.fetchBeta`) AND beta
  advertises something newer than main. Beta users return to main
  automatically once main catches up; a stale `branch.txt` can no longer
  strand anyone on a dead channel.
- Robustness: transient manifest-fetch failures keep the current channel
  (no switching on incomplete information); malformed manifests
  (non-string version fields) are treated as failed fetches; `alpha`/`dev`
  branch users are never auto-switched (own manifest only).
- The update window's Beta button no longer hard-switches the branch - it
  toggles the opt-in and lets `updateCheck` decide (with a chat message
  whenever the channel actually changes).
- `getBranchUrl` exposed through `core.setup` for cross-branch manifest
  fetches.

## [1.8.32b12] - 2026-07-12 (deployed to beta + main)

### Changed
- `update.json` now advertises the released version (`version: 1.8.32b12`,
  `lastversion: 1.8.32b9` as the last known-good baseline) - it had been
  deliberately held at b9 during testing while the branches already served
  newer files.
- `changelog.json` is branch-agnostic: the `branch` field is gone (main
  mirrors beta 1:1, so it lied on main); `/ab changelog` titles the dialog
  with the local update branch instead.

## [1.8.32b11] - 2026-07-11 (deployed to beta + main)

### Added
- `/ab changelog` - fetches `changelog.json` from the current update branch
  and shows recent changes in an in-game dialog (newest first, truncated at
  entry boundaries to fit the SA-MP dialog limit).
- `changelog.json` reworked: `{ branch, entries = [{version, date,
  changes[]}] }`, newest first - the old file was a stale `1.8.27` stub in
  an unordered format the code never read.
- README.md, CHANGELOG.md, and `docs/` now ship on the beta branch.

## [1.8.32b10] - 2026-07-11 (deployed to beta, commit 7fab4ad)

### Added
- New module `lib/autobind/errors.lua` (16th module): centralized error
  handling and telemetry.
  - `safeCall(component, fn, ...)` / `captureError(err, ctx)` globals: every
    protected call site now logs a full traceback to
    `logs/autobind/errors-YYYY-MM-DD.log` (always, regardless of debug mode)
    and dedupes repeat errors.
  - Optional remote reporting to any Sentry-compatible API (Sentry,
    GlitchTip, self-hosted) via the current envelope ingestion endpoint:
    set `dsn` in `config/autobind/errors.json` (the standard DSN - only the
    public key is used; deprecated `public:secret` DSNs also parse).
    Events are POSTed from a background lanes worker (game thread never
    blocks), rate-limited (`maxPerSession`, one send/second), deduped, and
    persisted to `errors_pending.json` so reports survive crashes/offline
    play and send on next start. Payload: error + parsed stack frames,
    script version/branch, moonloader/SA-MP version, server name, uptime.
    Nickname only if `includeNickname` is enabled (default off).
  - All `sampev.*` handlers (entry + modules) are wrapped after load - a
    handler error is captured and reported instead of killing the script.
  - On init, `moonloader.log` is scanned for a prior hard crash of the
    script and reports it once (level `fatal`).
  - `/ab errors` shows session stats; `/ab errors toggle` switches remote
    reporting.

### Fixed
- Dialog responses (farmer/radio/weather dialogs) now WORK under SF.lua -
  `sampHasDialogRespond` is unimplemented there (upstream TODO; SF.lua
  client-side dialogs emit no response RPC), which crashed
  `createDialogResponses` every 500ms until the breaker tripped (found by
  the new error tracking on its first in-game run). Fixed with a shim:
  `markDialogForResponse()` flips our just-shown dialog serverside so the
  stock client sends the response RPC on close; the entry's
  `onSendDialogResponse` records it for a `sampHasDialogRespond` emulation
  and blocks the RPC from reaching the server. Only dialogs we explicitly
  mark are intercepted; under real SAMPFUNCS the shim stays inactive.
- `listenToFunctions` (features): the "disable after 5 repeated errors"
  breaker could never trip - `errorCount` was reset unconditionally after
  every pass. Now resets only on success.
- `getRadioStationName`/`getRadioStationDesc` (utils): crashed on unknown
  station IDs; now return "Unknown".
- VehicleStorage window title (entry): crashed when the current player had
  no entry in `VehicleStorage.Vehicles`.
- `setBranchFile` (entry): crashed if the branch file couldn't be opened for
  writing.
- `/hzradio` and `/playerradio` shared sort id 26 (`/ab cmds desc` order was
  ambiguous); hzradio is now 26.5.

### Fixed (review pass)
- `updateScript` (core): validated-update path treated `io.open` like
  `pcall` - on *success* it indexed nil and crashed the update thread, so
  update validation could never complete.
- Locker kit binds (lockers): using a FactionLocker bind outside Faction
  mode left `isBindActive` stuck true - every locker bind was silently dead
  until relog.
- Locker dialog matching (lockers/entry): `"[LSPD|FBI|ARES] [Equipment|
  Weapons]"` was being used as a Lua *pattern* - a single-character class
  that matched the real titles only by coincidence and could auto-respond
  to unrelated dialogs shown mid-processing (e.g. anything containing
  "I W"). Replaced with explicit plain-substring word groups.
- Vest accept (vest): `sampGetPlayerAnimationId(ped)` passed the char
  *handle* where a *player id* belongs - the injured-check was reading a
  random other player's animation. Both call sites now convert (and fail
  closed if the conversion fails).
- Wanted overlay (wanted): suspects with charges but a nil id (disconnected)
  crashed `formatWantedString`; now falls back like the zero-charge branch.
- FactionBadge HUD element read the local player id without checking the
  conversion result.
- FastMap keybind with no keys configured indexed `Keys[0]` every frame.
- Error reporter (errors): unsent events now persist across a lane death or
  crash mid-send (in-flight events included in `errors_pending.json`); the
  HTTP worker has a 10s request timeout and shutdown joins it with a 2s
  bound (a hung POST can no longer stall script unload); the
  moonloader.log crash scan reads only the last 256KB.

### Fixed (akacross libs review)
- `akacross/downloads.lua` rewritten as **1.1.0**:
  - a batch where every download FAILED still reported `success=true`
    (errors counted as completions) - the script updater could then delete
    the live `autobind.lua` and rename a file that never downloaded.
    Batches now succeed only when nothing failed and carry a `failures`
    list; download errors are printed (previously silently discarded).
  - `timeout`/`userAgent`/`maxRetries`/`retryDelay`/`maxRedirects` config
    was advertised but never applied - all honored per request now
    (retries skip 4xx; redirects followed manually with partial redirect
    bodies discarded, which LuaSocket/LuaSec can't do across schemes).
  - failed fetches never invoked the callback, permanently consuming a
    fetch slot (queue stall); the callback now always fires with `nil` on
    failure - core/menus fetch callbacks gained matching guards.
  - a HEAD probe failure emitted a spurious error event while the GET went
    on to succeed (double event per file); HEAD is best-effort now.
  - a worker-lane crash emitted no event, leaving the slot counted busy
    forever; every task now ends in exactly one completed/error event.
  - `lanes.configure()` was called unconditionally at require and crashed
    if another lib had configured lanes first (configure self-nils).
  - shutdown joins the dispatcher lane with a 2s bound.
- `akacross/functions.lua` -> **0.0.2**: `keycheck` no longer crashes on a
  bind with more keys than types or an unknown press type (ran every
  frame); `parseDateString` returns nil on malformed input instead of
  crashing (update-window caller guarded); `reconnectToServer`'s promised
  retry never ran (the running-thread check saw itself); sub-minute
  `formatTimeSeconds` returned an empty string; unchecked id conversion in
  `sampGetPlayerIdByNickname`. **Also added to the dependency manifest -
  it was never listed, so fresh installs had nothing to download it and
  died at require().**
- `akacross/colors.lua` -> **0.1.4**: `convertColor` with `outputHSVA` called
  a nonexistent global `RGBtoHSV` (guaranteed crash for any caller).
- `akacross/imgui_funcs.lua` -> **0.1.7**: removed Lua 5.2-only `then;`
  empty statements (parsed in-game only thanks to LuaJIT 5.2-compat; broke
  plain-5.1 tooling).

### Changed
- PedsCount HUD element: subtracts 1 from `sampGetPlayerCount` only when the
  real SAMPFUNCS.asi + CLEO.asi are loaded (they inflate the streamed count
  by one); under SF.lua + RakLua the raw count is shown. Detection uses
  `getModuleHandle` on the ASI names - `isSampfuncsLoaded()` is faked to
  true by RakLua's compatibility shim, so it can't distinguish the two.
- Error paths upgraded from bare `pcall` to `safeCall` (traceback capture +
  reporting) across: init functions, main loop, `onD3DPresent`
  draw/dragElements, `onShowDialog` vehicle-storage/locker dialogs, per-menu
  render, client command dispatch, `/ab` subcommand dispatch, keybind
  actions, and every `functionsToRun` loop item.
- Per-frame hot paths de-allocated: `createKeybinds` no longer rebuilds and
  sorts the bind list every frame (cached, refreshed <=1/s - this was the
  script's largest per-frame allocation); `safeCall` memoizes its error
  handlers per component; `listenToFunctions` labels precomputed and the
  gamestate checked once per pass (14 native calls per frame -> 1);
  `createGangZoneBounds` reads player coordinates once per pass instead of
  per zone slot.

## [1.8.32b9] - 2026-07-10 (deployed to beta)

### Changed
- First beta deployment of the module split: `autobind.lua` is now the entry
  that loads the 15 `lib/autobind/` modules (previously a monolith on beta).
- Moved off SAMPFUNCS.asi + CLEO.asi: SF.lua + RakLua (+RakLuaDll) + sampapi
  are now bundled in the repo and used by default. To use SAMPFUNCS/CLEO
  instead, comment out the three SF.lua/RakLua lines at the top of the entry.
- Refreshed changed libs on the branch: `akacross/downloads.lua`,
  `game/models.lua`, `windows/init.lua`, `windows/message.lua`.
- `update.json` -> 1.8.32b9.

## Note - connect/quit crash root cause (2026-07-09)

The `ACCESS_VIOLATION in lua51.dll` on launch/quit that prompted the b7 and
b8 investigations was ultimately traced to a **separate script**,
`autologin.lua`: its `onScriptTerminate` called SAMP functions
(`sampGetCurrentServerAddress` / `sampGetPlayerNickname` via `updateAcc`)
during shutdown, reading samp.dll while it was tearing down. Fixed there
(autologin -> 0.2.5h2: terminate now banks session time from cached state
only, never touching SAMP). b7 (camera guards) and b8 (gangzone lifecycle)
remain valid hardening for real, independent crash paths in autobind.

## [1.8.32b8] - 2026-07-09

### Fixed
- **Gangzone use-after-free on reconnect/quit.** The gangzone pool pointer
  (`gangZoneData`) was cast once after connecting and only ever refreshed
  when the FastMap window was opened - never invalidated on disconnect and
  never re-established on reconnect (the init thread is one-shot). SA-MP
  frees/reallocates that pool across (re)connects, so the cached pointer
  dangled and the next per-tick read (`createGangZoneBounds`) or map render
  (`fastmapGangzones`) dereferenced freed memory -> crash. Added
  `refreshGangZonePool()`, called before every read: it re-fetches the
  pointer under a live `sampGetGamestate() == 3` check and drops the cache
  whenever not fully connected, so the pool can never be read stale.
  (`lib/autobind/capture.lua`, `lib/autobind/fastmap.lua`, `autobind.lua`)

## [1.8.32b7] - 2026-07-09

### Fixed
- **FastMap crash on load / before spawn.** With FastMap enabled and
  `FixedNorth` off (rotation on), the map render called the GTA camera
  routine `Find3rdPersonCamTargetVector` (0x514970) every frame. Invoking it
  before the player/world existed - e.g. at the connect or spawn screen -
  dereferenced an uninitialized camera and crashed the game with an
  ACCESS_VIOLATION in `lua51.dll`. `getPointAtAndCamera`/
  `getGameRadarOrientation` now bail out (returning a neutral orientation)
  until `doesCharExist(PLAYER_PED)`, so the map simply doesn't rotate until
  you've spawned. (`lib/autobind/fastmap.lua`)

### Notes
- Companion fix (not part of the autobind package, same root cause): the
  co-installed `carbCrosshair.lua` dereferenced the raw player-ped pointer
  (0xB7CD98) in `get_crosshair_position`, `calculateBulletTrajectoryWhileAiming`,
  and `renderCrosshair` with no spawn guard - the same crash from a second
  script using the same camera function. Guarded all three on
  `doesCharExist(PLAYER_PED)`.

## [1.8.32b6] and earlier

### Changed
- Refactored the monolithic ~11,000-line `autobind.lua` into an entry script
  plus 15 modules under `lib/autobind/` (core, utils, chat, commands,
  keybinds, vest, wanted, lockers, capture, features, fastmap, hud, and the
  ui/ trio). Behavior preserved; see `docs/ARCHITECTURE.md`.

### Fixed
- `parseVersionString` prerelease parsing (a `local read able` typo left
  `prereleaseType` always nil).
- `removeScriptPath` was called in the dependency-loop error paths before it
  was defined (latent nil-call crash).
- Local SF.lua patches so slash-command `sampSendChat` works:
  `lib/SFlua/player.lua` `RefInput` -> `RefInputBox`, and
  `lib/SFlua/input.lua` `dialog.` -> `input.`. (These live in a third-party
  lib and would be overwritten by an SF.lua update.)

### Performance
- `onServerMessage` now dispatches through a color-bucketed index instead of
  scanning every handler per chat line.
