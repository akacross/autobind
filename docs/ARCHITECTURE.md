# Architecture

The script was refactored (2026-07) from a single 11,072-line file into an
entry script plus modules under `lib/autobind/`. The entry is now ~3,504 lines
and there are 17 modules left: four of the original set have since been
extracted into standalone mods of their own (see the table below and
[EXTRACTION.md](EXTRACTION.md) / [SPLIT_RP.md](SPLIT_RP.md)). This document
records the design so future changes keep it working.

**Every script in the folder, with what it is and where its doc lives:
[MODS.md](MODS.md).**

**Startup, dependency validation, and the initialization barrier have
their own document: [STARTUP.md](STARTUP.md)** - read it before touching
the bootstrap, the `dependencies` table, downloads, or version pins.

## The one fact everything relies on

`require()` runs a module **in the same Lua state** as the entry script.
Modules share `_G`, can call `wait()`, register sampev handlers, and create
mimgui frames. A file in `lib/` is *code*, not a script - MoonLoader only
auto-loads `.lua` files sitting directly in `moonloader/`.

## Module map

| Module | Lines1 | Owns |
|---|---|---|
| `core.lua` | ~591 | shared context (`M.setup`), config load/save/reset, updater + download helpers |
| `utils.lua` | ~469 | pure helpers: version compare/parse, `_str`, chat/log/debug, radio/time/weather names, timers, `toggleBind`, player queries |
| `errors.lua` | ~566 | `safeCall`/`captureError` globals, `errors-*.log` crash logs, sampev handler wrapping, optional Sentry-compatible remote reporting (lanes POST worker, pending-queue persistence, moonloader.log crash scan) |
| `chat.lua` | ~1,667 | `clrRGBA`, the HRP/LRP handler tables, `setMessageHandlers`, **sampev.onServerMessage** |
| `commands.lua` | ~1,066 | `clientCommands` (global), `/ab` subcommands, both registrars |
| `keybinds.lua` | ~626 | `keyFunctions` dispatch, `createKeybinds`, key helpers, keybind editor UI |
| `vest.lua` | ~173 | vest send/accept core, `setDonorGuardTime` |
| `wanted.lua` | - | **Extracted.** Now the `wanted` mod - [WANTED_SOURCES.md](WANTED_SOURCES.md). |
| `lockers.lua` | ~802 | locker kits, dialogs, locker menus, `createCheckbox`/`createMenu` |
| `capture.lua` | ~196 | auto-capture, gang zone bounds, `handleCapture`, `updateFaction` |
| `features.lua` | ~650 | `dialogIds`, autofind/sprunk/AFK/dialog loops, `functionsToRun` + `listenToFunctions`, vehicle-storage dialog, **sampev.onSendCommand/onTogglePlayerSpectating/onCreate3DText** |
| `fastmap.lua` | - | **Extracted.** Now the `fastmap` mod - [FASTMAP.md](FASTMAP.md). autobind claims nothing here any more; `akacross.claims` resolves the overlap. |
| `hud.lua` | ~618 | screen-text elements, draw/drag. Fonts go through `akacross.render` (refcounted); text/width/visibility refresh at 4 Hz and the width only when the string changes; one drag slot, hit-tested in reverse draw order. Owns the drag state the entry's `elementDragged` global used to hold |
| `camera.lua` | ~165 | sticky camera: `TheCamera` zoom pinning + the Change Camera key patch, per-tick enforcement, `shutdown()` byte restore (leaf module - only requires `memory`) |
| `gearbox.lua` | - | **Extracted.** Now `lib/driving/gearbox.lua` - [DRIVING.md](DRIVING.md). |
| `speedo.lua` | - | **Extracted.** Now `lib/driving/speedo.lua` - [DRIVING.md](DRIVING.md). |
| `ui/style.lua` | ~360 | `imguiRGBA`, `pivotTypes`, theme (`apply_custom_style`), window chrome |
| `ui/widgets.lua` | ~206 | `fa` icons, `getImGuiFontIcon`, font-menu widget |
| `ui/scale.lua` | ~15 | compatibility re-export of `akacross.scale`, kept so autobind's ~290 `scaleM.*` call sites resolve unchanged. Not a wrapper - it returns the same table, and must not grow logic, because anything added here would be invisible to every other mod |
| `ui/menus.lua` | ~1,247 | every settings tab / menu renderer, `SKINS_ATLAS` |

Shared `akacross/` libs (used by autobind *and* autologin):

| Module | Lines1 | Owns |
|---|---|---|
| `akacross/cursor.lua` | ~758 | the only owner of the mouse cursor, ImGui input capture and the player lock: refcounted consumers, game-state guards, mimgui `HideCursor`/`LockPlayer` actuation, teardown release. See [API.md](API.md#akacrosscursor-requireakacrosscursor). |
| `akacross/render.lua` | ~409 | MoonLoader's D3D font layer: the refcounted, deduped font cache (`acquire`/`release`/`swap`), `plain`/`measure`/`height`, and the by-name alignment convention. Consumed by `autobind.hud` and `hud.lua`; `badge.lua` and `admintools.lua` still carry private copies of the same mechanics. See [API.md](API.md#akacrossrender-requireakacrossrender). |
| `akacross/draw.lua` | ~527 | the screen-drawing surface behind a **swappable backend**: `box`/`boxBorder`/`texture`, texture load/release, font acquire/swap/release, `measure`/`height`/`text`. The native MoonLoader renderer is built in and active by default; `register(name, impl)` takes a second one (an ImDrawList backend is the reason it exists) and `use(name)`/`generation()` are how a holder of font and texture handles learns to reacquire them. Consumed by `hud.lua`. See [API.md](API.md#akacrossdraw-requireakacrossdraw). |
| `akacross/draw_imgui.lua` | ~1,057 | the ImDrawList backend for `akacross.draw`, registered by being required. Geometry, textures and text into imgui's one batched draw list. Owns the font atlas: family-to-file through `akacross.fonts`, bold/italics as a different file, border and shadow as extra stamps, and an append-only atlas baked in mimgui's before-frame hook (the only moment in a present when `Fonts->Locked` is clear). See [API.md](API.md#akacrossdraw_imgui-requireakacrossdraw_imgui). |
| `akacross/fonts.lua` | ~426 | a Windows font FAMILY NAME to a `.ttf` file, by reading the Fonts directory rather than the registry. Exact match, then a short alias table (hud.lua's own default asks for 'Aerial'), then longest-prefix, then a fallback chain. Never returns nil for a reasonable ask. See [API.md](API.md#akacrossfonts-requireakacrossfonts). |
| `akacross/functions.lua` | - | shared helpers, and the whole **reconnect** lifecycle: the `reconnect` table (config / per-reason profiles / state) plus `reconnectToServer`, `cancelReconnect`, `reconnectSucceeded`, `reconnectStatus`, `configureReconnect`. One gamestate-driven worker thread, cancelled by generation counter rather than `terminate()`. The entry only maps `sampev.onConnection*` events to reason keys. See [API.md](API.md#akacrossfunctions---reconnect-globals) and [FEATURES.md](FEATURES.md). |

1 approximate, including headers/mirrors.

## Load order (single require block)

All requires live in one block near the top of the dependency callback in
`autobind.lua`. Order matters in exactly three places:

1. **`core` first** - everything else takes `core` in `init()`.
2. **`utils` before the dependency loop** - the loop's version checks and
   error paths call `compareVersions`/`removeScriptPath`.
3. **`ui.widgets` before `ui.style`** - `pivotTypes` calls
   `getImGuiFontIcon` while being constructed.

Everything else is order-free because modules are **self-sufficient at load
time** (one nuance: `errors.lua` requires `lanes` *lazily* at first remote
send, both so the plain-luajit smoke works without `lanes/core.dll` and so
`akacross/downloads.lua` keeps the first - and only permitted -
`lanes.configure()` call): they `require` the libs they need (`ffi`, `samp.events`,
`akacross.colors`, `game.keys`, `mimgui`, `fAwesome5`) and own the data they
construct eagerly (`clrRGBA` in chat, `dialogIds` in features, `imguiRGBA`/
`pivotTypes` in ui/style). This is safe because (a) the require block only
runs after the dependency download check passes, so the lib files exist, and
(b) `require` returns the same cached instance the dependency loop later
injects into `_G`.

**The load-order trap to avoid:** verbatim-moved *table constructors* can
contain eager expressions (`clrRGBA[...]`, `gkeys.player.X`) that a
reference audit won't flag - they're global reads that simply don't exist
yet at require time. If a new module needs entry state at construction,
either move that state into the module or make the module build it lazily.
State that must stay in the entry: anything reading config cdata at
construction (`factionData` reads `Faction.activeFactions`) or using
`imgui.new` outside a module that requires mimgui itself.

## Conventions

- **Transitional globals**: moved functions are still defined as globals so
  historical call sites keep working; each module mirrors its public surface
  onto the returned `M` table. These are being de-globalized module by
  module. Done so far: **fastmap** (b24), **lockers** (b29), **chat** &
  **hud** (b35) - all module-local; consumers use `fastmap.*` / `lockersM.*`
  / `chatM.*` / `hudM.*` (the lockers binding is `lockersM` because
  `lockers` is the entry's runtime state table - shadowing hazard).
- **Injection**: entry-file locals a module needs (`Paths`, `Files`, `Urls`,
  script identity, `getBranchFile`, `setBranch`) flow through
  `core.setup(ctx)` once, then `module.init(core)`.
- **De-localization**: when a moved scope-local still has readers in the
  entry (`clientCommands`, `minimapSize`), drop the `local` so it becomes a
  global - zero call-site churn; note it in the module header.
- **Single-slot callbacks**: `main`, `onWindowMessage`, `onD3DPresent`,
  `onScriptTerminate`, and each `sampev.*` event allow ONE handler per Lua
  state. Owners: entry (`main`, window/D3D/terminate, `onShowDialog`, the
  `onConnection*` family + `onConnectionRequestAccepted` that drive reconnect,
  etc.), chat (`onServerMessage`), features (`onSendCommand`,
  `onTogglePlayerSpectating`, `onCreate3DText`). Never define a second one.
  `imgui.OnFrame`/`OnInitialize` append to lists and are safe anywhere.
- **Shadowing**: never bind a require to a local whose name matches an entry
  global (`wanted` is the canonical example - `require('autobind.wanted')`
  is deliberately unbound).
- **Dependency manifest**: `lib/autobind/*` files are listed in the entry's
  `dependencies` table (`autobind.modules` entry) so fresh installs download
  them. Any new module must be added there **and pushed to the GitLab branch
  together with the entry**.
- **Download integrity (b25)**: every downloaded file passes
  `validateDownloadedFile` (non-empty, not an HTML/404 error page, `.lua`
  must parse) before it is trusted; invalid downloads are deleted, never
  installed. The bootstrap will not reload-loop against a broken repo.
- **Version pins (b25/b26)**: the `version` fields on akacross libs in
  `dependencies` - and the module pins on core.lua/fastmap.lua - are
  enforced at load: a stale file is redownloaded (staged + validated +
  installed with a rename->copy fallback) and the script reloads once.
  `config/autobind/depsync.json` records the last attempted pin per file
  to prevent loops when the repo is behind. **When you change an akacross
  lib or a pinned module, bump its `_VERSION` AND the pin in the entry -
  that pair is the depends contract that pushes the fix to existing
  installs.**
- **Startup barrier (b28)**: the real main loop is `startup.runMain`,
  gated on `startup.ready`; missing dependencies download + validate and
  initialization continues in place - no reload. Details: STARTUP.md.
- **SAMP-free bootstrap (b32/b33)**: the dependency phase runs at game load
  with no SAMP *call*; the SAMP gate is only in `runMain`; download progress
  shows in a native `render*` window, not chat. **Do not add a
  `samp*`/`isSamp*`-that-connects call in the download phase** - it would
  re-couple downloading to SAMP.
- **SAMP-API layer (b33)**: `RakLua`/`SF.lua` load at the top of the script,
  skipped when `isSampfuncsLoaded()` (SAMPFUNCS/CLEO provide the API). They
  and `sampapi` are an **end-user base-install prerequisite** - NOT in the
  `dependencies` table, not downloaded. Loading them only *defines* the SAMP
  API (no call), so the download phase stays SAMP-free. `moonloader.lua` and
  `sampfuncs.lua` stay in `dependencies` (always needed).
- **Atomic updates (b25)**: `core.updateScript` upgrades the release as one
  set - new entry + the release manifest's `files` list (update.json,
  lib-relative paths; falls back to the entry's own module+akacross set).
  Everything stages to `.new`, everything validates before anything
  installs, entry swap last = commit point. The script version is the
  master version of the whole file set.

## Verification workflow

Used throughout the refactor; recommended for any future move:

```sh
# parse everything
luajit -e "assert(loadfile('autobind.lua'))"

# forward audit: does a module read entry locals? (should print nothing)
grep -E '^local ' autobind.lua | grep -oE '^local (function )?\w+' \
  | awk '{print $NF}' | sort -u > /tmp/entry_locals.txt
luajit -bl lib/autobind/MOD.lua | grep -oE 'GGET.*"\w+"' \
  | grep -oE '"[^"]+"$' | tr -d '"' | sort -u \
  | comm -12 - /tmp/entry_locals.txt
```

Plus a plain-luajit smoke that requires the full chain in entry order with
`package.loaded['samp.events']`/`['mimgui']` stubs (add
`table.unpack = table.unpack or unpack`; MoonLoader ships 5.2-compat).
Table constructors run at require time, so the smoke catches load-order
regressions that static audits cannot.

## Local third-party patches

`lib/SFlua/player.lua:47` (`RefInput` -> `RefInputBox`) and
`lib/SFlua/input.lua:17` (`dialog.` -> `input.`) fix upstream SF.lua typos
that crashed every slash-command `sampSendChat`. An SFlua update will clobber
these - re-apply if slash commands start crashing again.
