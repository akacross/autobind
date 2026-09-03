# Module API Reference

Public functions per module. During the transitional phase every function is
also a global with the same name; the `M.*` mirror is the forward-facing
API. `init`/`setup` functions must be called once from the entry (already
wired).

## core (`require('autobind.core')`)

| Function | Description |
|---|---|
| `M.setup(ctx)` | Injects entry context: `Paths`, `Files`, `Urls`, `scriptPath/Name/Version/Url`, `shortName`, `workingDir`, `getBranchFile`, `setBranch`, `getBranchUrl`, plus (b25/b26) `updateFiles` (fallback file set for atomic updates), `validateFile` (download validator), `installFile` (staged installer with copy fallback). Exposes them as `M.*` fields for other modules. |
| `clearConfigs()` | Empties list-type config sections (skins, names, locker kits, wanted/charges lists, keybind keys) before a load. |
| `loadAllConfigs()` | `cjc.load`s all 15 config files into their tables (also installs the `__call` save metatable). |
| `saveAllConfigs()` | Saves every config table (`Settings()`, `Family()`, ...). |
| `resetAllConfigs()` | Resets every config table to defaults. |
| `downloadFilesFromURL(urls, progress, callback)` | Queues downloads through the download manager. |
| `fetchJsonDataDirectlyFromURL(url, callback)` | Fetches and decodes JSON. |
| `checkImageFiles()` -> `ok, missingName` | Verifies skin/map textures exist; flags them safe to load. |
| `downloadImageFiles()` | Downloads missing skin/map textures. |
| `checkAutoFetches()` | Refreshes auto-vest skin/name allowlists from configured URLs. |
| `updateCheck(callback)` | Compares `update.json` against the running version; sets `updateStatus`/`currentContent`. |
| `updateScript()` | Downloads the new entry, swaps it in, validates, prompts reload. |

## utils (`require('autobind.utils')`)

| Function | Description |
|---|---|
| `M.init(core)` | Injects `Paths` (logging) and `scriptPath` (error cleanup). |
| `compareVersions(a, b)` -> `-1/0/1` | Semantic-ish version compare incl. letter/prerelease weights. |
| `parseVersionString(v)` -> table | major/minor/revision/prerelease breakdown. |
| `writeTableStructure(t)` | Debug: recursively prints a table. |
| `_str(cdata)` | `u8(ffi.string(x))` - cdata char array -> UTF-8 Lua string. |
| `formattedAddChatMessage(msg, color)` | Chat message with the script prefix. |
| `debugMessage(msg, showChat, showPrint)` | Gated by `Settings.enableDebugMessages`. |
| `logToFile(msg, filename)` | Timestamped log under `logs/autobind/`, date-suffixed. |
| `getRadioStationName(id)` / `getRadioStationDesc(id)` | Radio metadata. |
| `getTimeName(hour)` / `getWeatherName(id)` | Display names. |
| `lerp(a, b, t)` | Linear interpolation. |
| `removeScriptPath(msg)` | Strips the script path from error strings. |
| `getRandomMessage(list)` | Random pick avoiding the last 3 repeats. |
| `checkTimer(timer)` / `setTimer(extra, timer)` | Shared cooldown helpers (`timers.*` tables). |
| `toggleBind(name, bool)` -> `not bool` | Flips a flag and announces "Name: on/off". |
| `getSampVersion()` -> id | Detects the SA-MP client version. |
| `updateCurrentPlayer(force)` -> `name, id` | Caches current player name/id/server info. |
| `getVisiblePlayers(maxDist, type)` -> list | Streamed players filtered by distance and `"all"/"car"/...`; sorted by distance. |

## errors (`require('autobind.errors')`)

| Function | Description |
|---|---|
| `M.init(core)` | Loads `config/autobind/errors.json`, re-queues `errors_pending.json`, scans the tail of `moonloader.log` for a prior hard crash. |
| `safeCall(component, fn, ...)` -> `ok, err` (global) | pcall-compatible; on error logs the full traceback locally, dedupes, and queues a remote report. Handlers are memoized per component - safe in per-frame paths. |
| `captureError(err, ctx)` (global) | Manual capture; `ctx = {component, traceback, level}`. Never throws. |
| `M.wrap(component, fn)` -> fn | Wrapped function that passes through all return values; returns nothing on error. |
| `safeThread(component, fn, ...)` -> thread (global) | `lua_thread.create` with a protected body - an unhandled thread error otherwise terminates the whole script. Drop-in: forwards args, returns the handle, `wait()` works. Not available before errors.lua loads (the bootstrap reload thread stays raw). |
| `M.wrapSampEvents()` | Wraps every installed `sampev.on*` handler; call once after all handlers are assigned. |
| `M.update()` | Pump: drains worker results, sends one queued event per second. Called from the entry main loop. |
| `M.shutdown()` | Persists unsent events, joins the HTTP lane (2s bound). |
| `M.getStats()` -> table | `enabled/remote/unique/total/queued/sent/lastResult` - backs `/ab errors`. |
| `M.setEnabled(bool)` | Toggles remote reporting; persisted. |
| `M.sendTest()` -> `ok[, reason]` | Queues a uniquely-tagged test event, sends on next pump tick. |

Remote reporting speaks the Sentry envelope protocol (`/api/<project>/envelope/`);
set `dsn` in the config file or the `DEFAULT_DSN` constant. Unsent events
persist across sessions; delivery results are logged as `[delivery]` lines.

## chat (`require('autobind.chat')`)

Owns global `clrRGBA` and `sampev.onServerMessage` (color-bucketed dispatch;
a handler returning a table rewrites the message, `false` hides it, error
logs and stops).

| Function | Description |
|---|---|
| `M.init(core)` | Injects `shortName`. |
| `setMessageHandlers()` | Picks the handler set by server name and builds the color index. |

## commands (`require('autobind.commands')`)

Owns global `clientCommands`.

| Function | Description |
|---|---|
| `M.init(core)` | Injects script identity + `getBranchFile` (used by `/ab version`). |
| `registerClientCommands()` | Registers every client command + aliases (pcall-wrapped). |
| `registerAutobindCommands()` | Registers `/autobind` and `/ab` dispatchers. |

## keybinds (`require('autobind.keybinds')`)

| Function | Description |
|---|---|
| `createKeybinds()` | Poll body: evaluates chords, debounce, suppression, runs `keyFunctions[bind]`. |
| `setupLockerKeyFunctions()` / `setLockerKeyFunctions(name)` / `resetLockerKeyFunctions()` | Dynamic locker-kit bind registration. |
| `getKeybindKeys(bind)` -> `"ALT + V"` | Human-readable chord for a bind. |
| `decodeKeyLParam(lparam)` -> 6 values | repeat, scancode, extended, alt, wasDown, released. |
| `keyEditor(title, index, desc)` | Renders one bind editor (rebind capture, key types, add/remove). |
| `renderKeybinds()` | The Keybinds settings tab. |
| `showKeyTypeTooltip(type)` | Tap/Hold tooltip. |

## vest (`require('autobind.vest')`)

| Function | Description |
|---|---|
| `checkAndSendVest(skipArmorCheck)` -> `ok, msg` | Full offer pipeline: mute/heal timers, mode conditions, target search, `/guard`. |
| `checkAndAcceptVest(allowAutoAccept)` -> `ok, msg` | Accept pipeline with armor/anim checks. |
| `checkAnimationCondition(playerId)` | Excludes invalid target animations/states. |
| `vestModeConditions(playerData)` | Skin/name/color eligibility per mode. |
| `resetAccepterAndBodyguard()` | Clears both state machines. |
| `setDonorGuardTime(isDD)` -> `6.0/12.0` | Vest cooldown by donor status. |

## wanted (`require('autobind.wanted')`)

| Function | Description |
|---|---|
| `updateWantedList(updateId, type, name, id, charges)` | Add/set charges for a player (creates entries). |
| `checkWantedList(type, name, id)` | Processes cleared/processed/update sweeps. |
| `clearWantedList()` | Empties the list. |
| `formatWantedString(entry, usePing, useStars)` | Chat/overlay line for an entry. |
| `createWantedCommand()` | Timer body: expiry housekeeping + silent `/wanted` refresh. |
| `renderWanted()` / `renderWantedMenu(lines)` | Settings tab and the overlay window. |

## lockers (`require('autobind.lockers')`)

| Function | Description |
|---|---|
| `M.init(core)` | Injects `shortName`. |
| `handleLocker(kitNumber, name, label)` | Buys/equips a kit (threaded, location-aware). |
| `handleLockerDialog(id, title, locker, cfg)` -> handled | Drives the server dialog chain. |
| `isPlayerInLocation(locations)` / `playerHasItem(item)` / `canObtainItem(item, items)` | Predicates. |
| `resetLocker(name)` / `resetLockerProcessing(name, locations)` | State resets. |
| `calculateTotalKitPrice(kit, items)` | Sum of kit item prices. |
| `updateLockersPrices(reset)` | ARES price overrides (currently uncalled). |
| `renderLockers()` / `createLockerMenu(name)` | Lockers tab and per-locker kit menus. |
| `createCheckbox(...)` / `createMenu(...)` | Item-grid widgets used by the kit menus. |
| `createFarmerDialog()` | The auto-farm prompt dialog. |

## capture (`require('autobind.capture')`)

| Function | Description |
|---|---|
| `createAutoCapture()` | Timer body for `/autocap`. |
| `createGangZoneBounds()` | Builds gang-zone rectangles from the pool. |
| `handleCapture(mode)` | Signcheck-time `/capturf` logic. |
| `updateFaction(name, clear)` | Registers/unregisters a faction's colors/skins/ranks/badges. |

## features (`require('autobind.features')`)

Owns global `dialogIds` and three sampev handlers.

| Function | Description |
|---|---|
| `createAutoFind()` / `createSprunkSpam()` / `createAFKCheck()` | Timer loop bodies. |
| `createDialogResponses()` | Answers configured server dialogs (farmer/radio/weather/time). |
| `listenToFunctions()` | Runs every entry in the `functionsToRun` schedule with error isolation. |

## fastmap (`require('autobind.fastmap')`)

| Function | Description |
|---|---|
| `renderMap(name)` | Full map window body (`"FastMap"` or `"MiniMap"`). |
| `fastmapIconSizesUpdate(mapName)` | Recomputes icon sizes for zoom/scale. |
| `getCheckpoint(i)` | Native `CCheckpoints` pool accessor (0-31). |
| `ICONS_ATLAS` | Atlas geometry for the map-icons texture. |

The map reads GTA's radar state straight out of memory rather than through
SA-MP APIs. Layouts, addresses, colour rules and the traps in that memory are
documented in **[RADAR_MEMORY.md](RADAR_MEMORY.md)** - read it before touching
the `ffi.cdef` block or any blip/checkpoint logic. (`get3dMarker` was removed
along with the `C3dMarkers` layer; markers are world geometry, not radar
content, and were double-drawing every checkpoint.)

De-globalized since b24: the functions above are the ONLY public surface -
everything else (render passes, coordinate converters, zoom/drag, waypoint
placement, MiniMap rotation state) is module-local. Access via `fastmap.*`,
never as globals. Both map tile paths draw through the window drawlist
(`AddImage`/`AddImageQuad`), not `imgui.Image` widgets.

## hud (`require('autobind.hud')`)

| Function | Description |
|---|---|
| `init{elements =, screenRes =, mousePos =, log =}` | Bind the config table and the screen/mouse vectors. Every field is optional and falls back to the entry's global, so an older entry that never calls this still works. |
| `createFonts()` / `createFont(name, element)` | (Re)build render fonts from element config. Both go through `akacross.render`, so an edit that does not change the spec allocates nothing. |
| `drawElements()` | Draws all enabled elements (called from `onD3DPresent`). |
| `dragElements()` | Edit-mode drag handling. Must run AFTER `drawElements` in the same tick - that pass is what refreshes the width/height/alignment the hit test uses. |
| `isDragging()` | Whether an element is being dragged. Replaces the `elementDragged` global, which 0.3.0 removed from the entry. |
| `releaseFonts()` | Hand every held font back. Teardown only. |
| `getAlignment(align, width)` | left/center/right offset. |
| `stats()` | `{elements =, enabled =, visible =, fonts = <render.stats()>}` for diagnostics. |

Text, visibility, measured width and the alignment factor refresh on a 250 ms
tick, and the width is re-measured only when the string actually changes;
position is never cached, so dragging stays live. A `textFunc` that raises
takes only its own element out, not the pass.

Host test: `luajit lib/autobind/test/hud_test.lua`.

## ui.style (`require('autobind.ui.style')`)

Owns globals `imguiRGBA` and `pivotTypes`.

| Function | Description |
|---|---|
| `apply_custom_style(color)` | Applies the full imgui theme. |
| `editColor(...)` / `undoColor(...)` | Theme color editor rows. |
| `customTitleBar(label, title)` | Draws the custom window title bar. |
| `setupWindowDraggingAndSize(label)` | Window drag/size persistence. |
| `updateButtonColor()` | Side-menu button palette refresh. |
| `comparePivots(a, b)` / `findPivotIndex(pivot)` | Window pivot helpers. |

`needCursor()` was removed in 0.2.1 - `akacross.cursor` owns the cursor decision
now (and factors in the game-state guards this predicate never did). Use
`cursorM.cursorWanted()` or `cursorM.count('cursor')`.

## ui.widgets (`require('autobind.ui.widgets')`)

Sets global `fa` (fAwesome5).

| Function | Description |
|---|---|
| `getImGuiFontIcon(name)` | `fa.ICON_FA_<name>` with `"?"` fallback. |
| `createFontMenuElement(name, title, element, disableColor)` | Full font-settings row (toggle, alignment, flags, font, size, colors). |

## ui.menus (`require('autobind.ui.menus')`)

Owns `SKINS_ATLAS`; `M.init(core)` injects script identity, `Urls`,
`workingDir`, `setBranch` (Settings/Confirm tabs). Public renderers:
`renderMainSettings`, `renderAutoBind`, `renderGuard`, `renderGroups(mode)`,
`renderFastMapSettings`, `renderConfirm`,
`renderChargeMenu` (+ `isChargeConflicting`), `renderSkins`, `renderNames`,
`renderATM`, `renderATMTargetInput`.

## akacross.render (`require('akacross.render')`)

MoonLoader's D3D font layer: one refcounted font cache, one measurement, one
alignment convention. Consumed by `autobind.hud` and `hud.lua`; `badge.lua` and
`admintools.lua` still carry private copies of the same three mechanics.

| Function | Description |
|---|---|
| `acquire(name, size, flags)` | A font handle for the spec, deduped and refcounted. Identical specs share one D3D font. |
| `release(font)` | Drop one reference; the font is destroyed only by the last holder. Returns whether it was. |
| `swap(old, name, size, flags)` | Acquire the new spec **before** releasing the old. An unchanged spec allocates nothing; a spec that fails to create leaves the caller holding the font that works. |
| `releaseAll()` / `stats()` | Teardown, and `{specs =, refs =, fonts =}` for diagnostics. |
| `flags(t)` | Sum `{BOLD =, ITALICS =, BORDER =, SHADOW =, UNDERLINE =, STRIKEOUT =}` into flag bits. Accepts plain booleans and imgui `new.bool` cdata (which is truthy even when it holds false). |
| `flagsFromArray(arr, names)` | The same, for config that stores flags POSITIONALLY (`{true, true, true, true}`), as `hud.lua` does. Separate rather than guessed at: an array and a name-keyed table are indistinguishable once either is empty. |
| `plain(text)` | Strip `{RRGGBB}` inline tags, with a `find` fast path so untagged text allocates nothing. |
| `measure(font, text)` / `height(font)` | Pixel width of a plain string; line height, memoized per handle. |
| `alignFactor(name)` | `'left'`/`'center'`/`'right'` -> `0`/`0.5`/`1`. Names only - the numeric conventions in this family disagree (`ALIGN_BY_INDEX0` is badge's 0/1/2, `ALIGN_BY_INDEX1` is hud's 1/2/3), so the module refuses to guess which one it was handed. |
| `draw(font, text, x, y, color)` | Draw at a final position; colour defaults to -1, the base the inline tags modify. |
| `drawAligned(font, text, x, y, color, factor, width)` | For callers with nothing cached; measures the plain text when `width` is omitted. |
| `setup{...}` / `rebind()` | Native injection seam (test) and re-read from `_G`. |

`renderCreateFont` allocates a D3D font that nothing reclaims for you, and the
font settings menu calls it from five widgets. Refcounting is what stops that
leaking one font per keystroke - see the module header.

Host test: `luajit lib/akacross/test/render_test.lua`.

## akacross.draw (`require('akacross.draw')`)

The screen-drawing surface, behind a swappable backend. Consumed by `hud.lua`,
whose entire HUD - bars, weapon icons, wanted stars, eleven lines of text -
reaches the screen through the eleven functions in `CONTRACT`. The native
MoonLoader renderer is built in and selected at load; a second backend
(ImDrawList, for antialiasing, rounding, real alpha and one batched draw list)
registers itself and becomes selectable.

**Colour crossing this interface is always ARGB** (`0xAARRGGBB`), because that
is what the natives take and what every config in this family stores. An
`ImU32` is ABGR, so a mimgui backend swizzles on its own way out.

| Function | Description |
|---|---|
| `box(x, y, w, h, argb, rounding)` | Filled rectangle. `rounding` is a CAPABILITY - see `can()`. |
| `boxBorder(x, y, w, h, argb, bsize, bargb, rounding)` | Filled rectangle with a border. Note the argument order: fill colour, then border SIZE, then border colour. |
| `texture(tex, x, y, w, h, angle, argb)` | A texture, rotated by `angle`. A **nil** `tex` draws nothing rather than raising - one icon png missing from disk used to raise inside `onD3DPresent` on every frame. |
| `loadTexture(path)` / `releaseTexture(tex)` | A texture handle, or nil. The load is pcall-guarded: some malformed files raise rather than returning nil. |
| `acquireFont(name, size, flags)` / `swapFont(old, ...)` / `releaseFont(font)` | Font handles. The native backend forwards straight to `akacross.render`, so the dedup and the refcount are the same ones. |
| `measure(font, text)` / `height(font)` | Pixel width and line height. `measure` takes the **RAW** string, tags and all, and each backend decides what its renderer actually shows - which is what stops a width from describing a different string than the one drawn. |
| `text(font, str, x, y, argb)` | Draw at a **final** position. Alignment stays with the caller, which already knows the width; see the `akacross.render` note. |
| `register(name, impl)` | Install a backend. Every name in `CONTRACT` is checked and the missing ones are named, because a nil call inside a draw pass is the worst place to find out. Returns nil plus a message on refusal. |
| `use(name)` -> `ok, changed` | Select a backend. An unknown name changes **nothing** - the caller keeps drawing with what it had. |
| `backend()` / `list()` / `available(name)` | The active name, every registered name sorted, and a membership test. |
| `can(what)` | Whether the ACTIVE backend can do something beyond the contract - today `'rounding'`. A backend declares these in a `caps` table; no table means no capabilities, and an unknown name is false. **Ask before offering a control**: extra arguments for things a backend cannot do are ignored rather than an error, which keeps one call site for both renderers, and this gate is what stops that being a setting that silently does nothing. |
| `invalidate()` | For a BACKEND to call when handles it already handed out changed meaning without the backend changing. The imgui one calls it after a font atlas rebuild: same handle tables, but a face that measured zero a moment ago now has glyphs. Bumps `generation()`, because it is the same question a switch asks. |
| `generation()` | Counts SWITCHES and invalidations. A font or texture handle belongs to the backend that made it, so a holder records this number when it acquires and reacquires when it differs. This module cannot do that for it: it does not know what anyone kept. |
| `attach(drawPass, visible)` / `detach()` | Hand the backend the draw pass and the predicate that says whether the HUD belongs on screen. The pass follows a `use()` switch - the consumer attaches once, not once per backend. `visible` is a PREDICATE because mimgui polls subscription conditions from a worker thread: derive it once per present and let this read the result. |
| `present()` | One present, offered to the backend. The consumer calls it from its own `onD3DPresent` on every present. The native backend runs the pass right there; the imgui backend ignores it and runs the pass from inside imgui's frame. |
| `report()` | An array of lines: what is drawing, what it can do, whether a pass is attached, plus whatever the active backend adds through its own `report`. Exists because both failures this layer shipped were **silent** - a switch that faulted with nothing in the log, and an empty font index that made every string draw nothing while every layer reported success. |
| `setup{...}` / `rebind()` | Native injection seam (test) and re-read from `_G`. Geometry and texture natives only - the font natives belong to `akacross.render`. |

What is deliberately **not** in the contract: alignment (the caller has the
width cached) and flag/tag parsing (that describes the CONFIG, and both
backends read the same config through `akacross.render`).

Host test: `luajit lib/akacross/test/draw_test.lua`.

## akacross.draw_imgui (`require('akacross.draw_imgui')`)

The ImDrawList backend for `akacross.draw`. Requiring it **registers** a
backend named `imgui`; it does not select one. Geometry and textures become
vertices in imgui's batched draw list - antialiased edges, real alpha blending,
rounding available for free - instead of N native calls that each set up their
own device state.

**Rounding is the only visible difference, and that is not a shortfall in the
implementation.** Every shape a HUD draws is an axis-aligned rectangle or an
unrotated texture, so antialiasing has nothing to bite on - a square-cornered
bar is the same pixels under both renderers. `renderDrawBox` cannot round a
corner and `AddRectFilled` can, so that is what this backend declares in `caps`
and what a consumer should offer while it is active. `boxBorder` gives the
inner rect `rounding - bsize` and the ring `rounding - bsize/2`: rects inset by
the border with the same radius do not have parallel curves, and the border
reads visibly thicker at every corner than on the flats.

**`boxBorder` is a ring plus a fill in the hole**, not a filled rect with
another painted over it. hud.lua's default bar settles which: `fade` is 39%
black and `outline` is 100% black, and 39% black over solid black is solid
black - if the border were a filled backdrop, `fade` could not do anything and
would not be a setting. It is one, and it works natively. The ring is `AddRect`
stroked on a path inset by half the border, so it lays from the edge to exactly
where the fill begins; the fill goes down first so the antialiased seam is
covered by the opaque side.

**Alpha travels.** A text run's border and shadow are drawn at the alpha of the
run they belong to, not at a fixed opaque black - otherwise fading an element
leaves ghostly glyphs inside an untouched black outline, which reads as broken
rather than faded.

**A rectangle with no extent draws nothing.** The natives get this free - D3D
rasterises a zero-area quad as no pixels - but an antialiased path renderer
does not: `AddConvexPolyFilled` expands the degenerate polygon by the AA fringe
and leaves a coloured sliver. hud.lua's bar fill is `width * value / max`, so
every bar at zero asks for exactly that, and got a nub in its own colour.

**Text is in the draw list too**, as of the font work. The queue, the extra
`onD3DPresent` handler and the dependency on MoonLoader's dispatch order are
all gone: one renderer, and z-order is call order.

What that cost, and what it changes:

- **The family becomes a file** through `akacross.fonts`. GDI takes a family
  name and always returns something; ImGui takes a path.
- **Bold and italics pick a different file** (`arialbd.ttf`, `ariali.ttf`).
  Border, shadow, underline and strikeout are *drawn* here - the border is the
  run stamped at four diagonals, the shadow once below it, the other two are
  rectangles. So one baked face serves every flag combination.
- **The atlas is append-only.** `Fonts:Clear()` would destroy mimgui's own font
  zero and every font any other module added, so a spec that stops being used
  stays baked. Two things bound that: dedup by file and size, and dropping an
  unreferenced spec *before* the next rebuild - which is what stops dragging a
  size slider from 8 to 30 baking twenty-three faces instead of one. `MAX_FONTS`
  is a backstop past which the closest baked face is reused.
- **The bake happens in mimgui's before-frame hook.** ImGui sets
  `Fonts->Locked` in NewFrame and clears it in EndFrame, so between the two is
  not merely a good moment to add a font, it is the only one in a present.
  Afterwards it calls `draw.invalidate()`, because every width a consumer
  cached before the bake was measured against a face with no glyphs.
- **The config size is not a pixel size, and two corrections are needed.** `renderCreateFont(family, 10, ...)`
  hands 10 to GDI, which resolves it against a font it chose at a DPI it knows
  about; ImGui's `size_pixels` is a pixel height stb_truetype scales the face
  to directly. Baking at the config number made every string **60% of its
  native width**. The ratio is not constant either (8→11, 10→16, 16→24 — 1.375,
  1.6, 1.5), because GDI quantises to whatever it substituted, so there is no
  factor to hardcode. The native font is built once per spec, its line height
  read, and **that** is what ImGui bakes at.
- **Matching cell heights still left text at ~80% of native width**, because a
  config naming a family GDI must substitute for gets two different typefaces,
  and a substituted system font is much wider than Arial at the same height.
  GDI's substitute is its private choice, so nothing can be derived about it.
  The second correction is therefore **measured**: the same string through both
  renderers, and the ratio of widths scales the size. Learned once per family
  and style from the first face baked for it. It converges in one step and
  cannot oscillate - ImGui's width is linear in `size_pixels`, so scaling by
  `native/imgui` makes the next measurement equal by construction. The cost is
  one probe face per family and style left unreferenced in an append-only
  atlas.
- **Both corrections are applied at BAKE time, not when a font is acquired.**
  Acquiring happens wherever a consumer builds its fonts - for hud.lua that is
  inside initialisation, from a download callback, before a single frame. Baking
  happens in mimgui's before-frame hook, inside a live renderer. An entry baked
  before the native layer could answer is retried for a bounded number of
  frames.

  **Known limitation:** on at least one Wine/MoonLoader build the native layer
  answers `renderGetFontDrawHeight` from an ordinary callback but returns 0
  inside that hook, so the correction never engages and text renders at the
  config size - about 60% of native width. An attempt to move the query into the
  consumer's own present made it worse (see the note in the module header) and
  was reverted; this is unresolved.
- **Metrics still differ from GDI's** after that. Different rasteriser,
  different hinting, and — when the config names a family GDI has to substitute
  for — a different typeface entirely. Matching the cell height is as close as
  is available; the residual is the face itself.

Host test: `luajit lib/akacross/test/draw_imgui_test.lua` (fakes mimgui through
`package.preload`).

## akacross.fonts (`require('akacross.fonts')`)

A Windows font **family name** to a `.ttf` **file**. `renderCreateFont` hands a
family to GDI, which owns a font database and always returns something;
`AddFontFromFileTTF` wants a path, so an ImDrawList backend needs a translation
before it can draw a word.

**The case that proves it:** hud.lua's default text config says `font =
'Aerial'`. There is no such family. GDI has been substituting for it silently
since the day it was written, and an exact-match resolver would leave the
default configuration with no text at all.

| Function | Description |
|---|---|
| `file(family, bold, italic)` -> `path, exact` | The file for a family and style. `exact` is false when the family was not found and a fallback was used, so a caller can say which font it actually got. |
| `resolve(family, flags)` -> `path, exact` | The same, taking the summed flag bits `akacross.render` produces. Only BOLD and ITALICS pick a file - border and shadow are drawn effects, not faces. |
| `list()` / `directory()` / `rescan()` | Indexed stems sorted, the directory being read, and a re-read. `rescan` says so, once, when the index comes up **empty** - that state means every family resolves to nil and every consumer silently draws nothing. |
| `resolved()` / `report()` | Every family asked for and what it actually got, and that as lines. A family that did not resolve to itself is also logged once: GDI substituting silently is why hud.lua's default has said 'Aerial' for years without anyone noticing, and doing the same here would be the same mistake with the same shelf life. |
| `setup{dir =, list =}` | Injection seam for the tests. |

**Why the directory and not the registry.** `HKLM\...\Fonts` is the
authoritative map, and reading it means `RegOpenKeyEx`/`RegEnumValue` through
ffi. Microsoft's filenames are not unconventional - they are a convention
(`arial`/`arialbd`/`ariali`/`arialbi`, `verdana`/`verdanab`/`verdanai`/`verdanaz`)
- so this reads the Fonts directory, which cannot fault, and matches stems
against it. Resolution falls through exact match, a short alias table of known
misspellings, a longest-prefix match (which is what turns `consolas` into
`consola`), then a chain of fonts every Windows install has, then the first
file in the directory. **Nothing reasonable returns nil**: a HUD in the wrong
face is a complaint, a HUD with no text is a bug report.

Host test: `luajit lib/akacross/test/fonts_test.lua`.

## akacross.player (`require('akacross.player')`)

The local player's live state, read from the game. Every one of these was
private to hud.lua, which is where they stayed because hud was a single file
with nowhere else to put them - not because they are HUD facts. "Is the player
sprinting, how much breath is left, what is in the clip, which way are they
facing, what is this place called" is what every overlay in this set asks.

| Function | Description |
|---|---|
| `sprintLevel()` / `waterLevel()` | Sprint energy and remaining breath as 0..100. The raw floats run 0..31.47 and 0..39.97; the divisors are named constants here rather than literals in a render pass. |
| `wantedLevel()` | The star count. |
| `ammoInClip(ped, weapon)` | Ammo in the CLIP, which `getAmmoInCharWeapon` does not give - that is the total. Walks `CPed -> m_aWeapons[slot].ammoInClip`. |
| `convertSpeed(speed, isMPH)` | `getCarSpeed` returns a per-frame velocity, not km/h. `KMH_FACTOR`/`MPH_FACTOR` are the server's own, so a readout agrees with the one the game shows. |
| `feedSprint(pressed, now)` / `isSprinting()` / `setSprintHold(s)` | Sprint is a key state, not a game flag, so it is sampled and held - the key is tapped in bursts and the ped keeps running between them. |
| `direction(angle)` / `setCompass(points)` | A heading to a compass point. **The default table runs counter-clockwise**, because GTA's heading does: 23-67 degrees is north-WEST. |
| `cameraHeading()` | Where the camera is looking, which is not where the ped is facing. |
| `setCustomZones(t)` / `customZoneName(x,y,z)` | Boxes the game has no name for. Registered rather than hardcoded: the set is per-server and this module is not. |
| `zoneOf(handle)` -> `zone, subZone` | The name a human would give the place. `'Interior'` wins over both - inside a building the world coordinates resolve to nonsense. |
| `ADDR` | The addresses, each with the struct field it reads written beside it. |

Every read is pcall-guarded and returns a sane zero: a null char pointer
(not streamed in) must not fault the render pass that asked.

**Not here:** `getZoneName`, `getSubZoneName`, `getVehicleName`, `findPlayer`
and `formatNumber`. Those already live in `akacross.functions`, and a second
home for a function that has one is how two different
`formattedAddChatMessage` came to exist.

## akacross.pad (`require('akacross.pad')`)

Direct `CPad` / mouse access via FFI. There is no `akacross.peds` module; the
mouse-sensitivity accessors live here.

MoonLoader's `setGameKeyState` can only write `NewState`. Half of GTA's input
API is edge-based (`BUTTON_IS_PRESSED` is `NewState && !OldState`), and
`CPad::Update` opens each frame with `OldState = NewState`, so a held write
yields one edge ever. `setKeyJustDown` writes both, which is why `sprint.lua`
can tap once per frame with no released frame in between.

Camera look is a separate path. `CCam::Process_*` multiplies
`NewMouseControllerState` x/y by `m_fMouseAccelHorzntl` / `Vertical`.
`lockPlayerControl` (what `akacross.cursor` uses) sets `DisablePlayerControls`,
which stops stick look and leaves mouse look running. That is why a menu can
still spin the camera, and why look has to be suppressed on the delta rather
than on that flag.

**Frame order is load-bearing.** `CGame::Process` runs `CPad::UpdatePads` then
scripts then `TheCamera.Process`. Every write here has to come from the script
thread (`main` / `wait(0)`). A render callback runs after the camera has
already consumed the frame.

| Function | Description |
|---|---|
| `getPad([i])` | Raw `CPad*`. Default pad 0. |
| `getPadState(player, key)` / `getPadOldState(player, key)` | `NewState` / `OldState` for an `eButtonId`. |
| `isButtonPressed(player, key)` | Down this frame and not just out of the frontend. The 00E1 opcode. |
| `isButtonJustPressed(player, key)` | The real edge: down now, up last frame. |
| `setKeyState(key, state[, pad])` | `setGameKeyState` without the opcode round trip. `NewState` only. |
| `setKeyJustDown(key[, state[, pad]])` | `NewState` set, `OldState` cleared. One call per frame is one tap. |
| `clearKey(key[, pad])` | Both states zero. |
| `getMode([pad])` / `areControlsDisabled([pad])` | Control setup and `DisablePlayerControls`. |
| `sprintButton([pad])` / `accelerateButton([pad])` | Which button those two reads consume under the current Mode. |
| `getMouse()` / `getMouseTemp()` / `getMouseOld()` | `New` / `Temp` / `Old` `CMouseControllerState`. Temp is this frame's DirectInput read *before* anything zeroed New; the pair is how you tell "the mouse is not being read" from "something ate the delta". |
| `clearMouseButtons()` | Zero the seven buttons; leaves x/y/z so look and the wheel still register. |
| `lockMovement(state[, pad])` / `isMovementLocked([pad])` | Hold movement at zero for this frame. Call every frame with `true`, once with `false` to release. Leaves the camera stick, Start (pause) and mouse look alone. |
| `lockCameraLook(state[, pad])` / `isCameraLookLocked()` | Zero the mouse delta, wheel and right stick for this frame. Prefer this over writing the accel pair to freeze look. |
| `getMouseSensitivity()` | `m_fMouseAccelHorzntl`, `m_fMouseAccelVertical`. Vanilla horizontal is 0.0025. |
| `setMouseSensitivity(h[, v])` | Write that pair. `CMenuManager` can save the horizontal to `gta_sa.set`, so this is a settings accessor, not a lock. Vertical defaults to `h * 0.6`. |
| `scaleMouseDelta(mul)` | Multiply this frame's look delta by `mul`. Identity (`1`) is a no-op; NaN is ignored. Does **not** write the accel pair, so it cannot leak into `gta_sa.set` and it does not stack with itself as mul-squared. This is what `sensitivity.lua` uses. |
| `shutdown()` | Release every lock this module took. Wired to script teardown automatically. |
| `BUTTON` / `FIELD` / `PRESSED` / `MAX_PADS` | `eButtonId` map, the four fields past it, `255`, `2`. |

`0.3.2` added `scaleMouseDelta`. Offsets are from gta-reversed (`Pad.h`,
`ControllerState.h`); struct sizes are asserted at load.

## akacross.updater (`require('akacross.updater')`)

The self-update cycle: check a version, stage the new script, prove it parses,
then replace the running one.

hud and reports had each grown their own copy, and they were not the same copy.
hud's version pattern was `version: (.+)` - greedy to end of line, so it
captured the trailing carriage return a Windows-written file carries. hud's
batch downloader called back the moment MoonLoader reported
`STATUS_ENDDOWNLOADDATA`, which fires *before* the handle is flushed and closed,
so validating in that callback could read zero bytes; reports' copy had the
settle wait. The shared implementation takes the safe half of each.

| Function | Description |
|---|---|
| `new(cfg)` -> updater | `scriptPath`, `version` and `reload` are required. `versionUrl`/`scriptUrl` may be strings or functions (a beta toggle makes them functions). |
| `updater:check(announce)` | Fetch the version file and compare. `announce` also reports the up-to-date case - what a user-typed command wants and a silent startup check does not. |
| `updater:install()` | Stage to `<script>.new`, validate, install, reload. |
| `updater:pendingVersion()` | The newest version the last check saw, or nil. |
| `M.fetch(files, onComplete)` | The batch downloader, also usable on its own for assets. A file that exists is skipped unless `replace` is set. |

Callbacks: `onAvailable(remote)` raises your prompt; `onBegin()` persists
`updateInProgress` and fires **only once the bytes have been proven to parse**,
because setting that flag for a 404 page leaves the mod claiming an update is
running that never started; `onFail(why)`; `say(msg)` for chat.

**The hazard it closes.** hud used to download straight over the live script and
reload. Anything that is not the new script replaced a working install with
rubbish, and the reload then failed on a file the user no longer had a copy of.

## akacross.style (`require('akacross.style')`)

The shared ImGui theme and the layout helpers every settings panel in this set
is built out of. Eight scripts wear it now - autobind, hud, fastmap, vstorage,
wanted, driving, snipertoys and scriptHelper - which is what makes them read as
one family rather than eight strangers by the same author.

Every metric goes through `akacross.scale`, so `apply()` is re-run on a UI-scale
change rather than merely re-read.

### The accent is two colours, not one

`apply` takes an accent pair, and the split is the difference between a theme
that reads as designed and one that shouts:

- **`accent`** is the LIVE mark - check marks, slider grabs, the active-tab
  underline, section headings, the card edge. Small things, so it is bright.
- **`accentDim`** is the RESTING FILL - tabs, headers, hover states, borders,
  separators, selection. Large areas, so it is dark and desaturated.

Feeding one colour to both paints a selected tab as a solid bar of pure accent
with the label sitting on top of it. The family pair is `#3ACFDE` / `#1C6E78`.
autobind, whose accent is a user setting, derives its dim as the picked colour
at `0.52` brightness rather than carrying a fixed one.

Both arguments are optional and both degrade: pass one colour and it fills both
roles (the pre-0.5.0 behaviour), pass none and you get the shared purple pair.
Accepts `{r, g, b}` floats or anything with `.x/.y/.z` (an `ImVec4` straight out
of a colour picker). A hex integer is **not** accepted and falls back silently.

| Function | Description |
|---|---|
| `apply(accent, accentDim)` | Install the theme, writing the live `imgui.GetStyle()` - not a push/pop, and per Lua state, so it cannot leak between scripts. Must run on the render thread. Cheap enough to re-run whenever the scale factor moves, and it **must** be re-run: every metric in it is in scaled pixels. |
| `titleBar(opts)` | A full-bleed title bar across the top of the current window, drawn on the window draw list in screen coordinates so window padding cannot inset it. The window needs `imgui.WindowFlags.NoTitleBar` or ImGui's own strip is still underneath. See below. |
| `section(title)` | A titled divider - the caption in the accent colour, then a separator. The panels used a bare `imgui.Text` for headings, which rendered identically to the controls under them. Captions are uppercased and interned; the colour is built once. |
| `labelled(text, tooltipFn)` / `endLabelled()` | Label in a fixed-width gutter, then the control, so every slider and combo in a panel starts at the same x. |
| `toggle(label, id, cdata, column)` | A checkbox whose caption carries its own state ("Enable On" / "Enable Off"), laid out on a grid so a row of them lines up. |
| `card(opts)` | The status card at the top of a settings window. See below. |
| `ACCENT` | The palette's accent, as `{r, g, b}` floats, for anything that has to match it. |

### `card(opts)` - the status card

A settings window configures something that is running **right now**, and the
facts that decide whether it is doing anything at all are otherwise scattered
across the controls that set them, or not shown anywhere. autofps grew this
first; it is here so the other six do not each grow their own.

| Field | Description |
|---|---|
| `title` | **Required.** `function -> string`. The headline, in the accent colour - usually the master on/off state. |
| `onClick` | Makes the headline clickable, which is what lets a mod drop a separate master toggle. |
| `tooltip` | Shown when the headline is hovered. |
| `right` | `function -> string`. Right-aligned and dim: a secondary fact - which config, which server, which character. |
| `status` | `function -> string`. Second line, dim. The **one** thing worth saying about why the feature is or is not working. |
| `height` | Design px; defaults to 54. |

**Two rules for callers.**

*Every callback runs once per frame*, so each must return an already-built
string. Cache on the value that decides the text and return the cached string -
formatting inside a callback allocates on every frame the window is open, which
is the class of waste the widget layers in this codebase exist to avoid. The hud
host suite holds a panel to 0.05 KB/frame and a single `..` in a status line was
all of it.

*Order the status line by how disabling the reason is*, not by the order the
conditions happen to be written in. A user whose overlay is missing needs the
one thing actually stopping it, and these gates are chains of four to six
conjuncts that all fail identically from their side. `wanted.lua` is the
reference: something else owning the feature, then permission, then the server,
then merely not having data yet.

It paints onto the window draw list rather than with `PushStyleColor`, so there
is nothing left on ImGui's global style stack if the body below it throws.

### `titleBar(opts)` - the window bar

autobind grew this; the rest of the set wore ImGui's stock grey strip, so the
same window in two of this author's mods looked like two different programs.
`akacross.window` 0.3.0 installs a default `onTitleBar` that calls it, so a
window adopts the bar by adding `NoTitleBar` to its flags and nothing else.

| Field | Description |
|---|---|
| `title` | **Required** string. May carry `{RRGGBB}` colour tokens. A title carrying a `###id` must be trimmed by the caller - the bar prints what it is given, and ImGui's own bar was what used to split it. |
| `color` | `ImVec4` bar fill. **Defaults to the active accent**, which renders as a solid strip of it; every mod here passes the dark panel colour `#1A2029` instead and keeps the accent for what is live. |
| `scaledHeight` | An ALREADY-scaled height, used as-is. Pass the same number given to `akacross.window` as `titlebarHeight`: the drag zone and the bar have to be one rectangle, and scaling one of them twice is how they drift. |
| `height` | Design px, used when `scaledHeight` is absent. Default 30. |
| `textColor` | `ImVec4` for the close glyph. Default white. |
| `onClose` | With one, a close button is drawn at the right. Without, no button. |
| `closeIcon` | The glyph for it. Defaults to a plain `X`, because a shared widget cannot see whether the CALLING mod merged an icon range into its own atlas - and a codepoint with no glyph behind it draws as `?`. hud and autobind pass the real one. |
| `closeTip` | Tooltip, default `Close (ESC)`. |
| `actions` | Extra square buttons immediately left of close. Each: `id`, `icon`, `tip`, `onClick`, `lit` (stays highlighted at rest, for a latched mode such as the cursor being released). |

Returns the height it consumed, and leaves the cursor just below the bar.

**Known deviation:** the title is inset to the left. autofps, the look this
matches, centres it. Centring needs an `align` option here.

**Must be called inside a window**, between `Begin` and `End` - it reads
`GetWindowDrawList` and the content region.

## akacross.deps - self-heal

`deps.selfHeal(cfg)` repairs a partly-missing `lib/`, and returns true when a
repair has started (the caller must then `return`, having installed a stub
`main`).

This was **five near-identical copies** - hud, driving, wanted, vstorage and
fastmap each carried 78 to 96 lines of it - and they had begun to drift: one
checked for an empty file, another did not; the loop guard was spelled two
different ways.

| `cfg` | |
|---|---|
| `label`, `files`, `baseUrl`, `markerDir`, `reload` | Required. `files` are relative paths under `libDir` with forward slashes. |
| `libDir`, `reinstallUrl`, `log` | Optional. |

It runs **before the caller's first `require()`** and uses nothing but
MoonLoader natives - the point is to repair the very files `require()` is about
to look for. It does not go through `Installer:download` either, because that
validates with `deps.validate` and `deps.lua` is itself one of the files a
broken install may be missing.

Two properties worth knowing:

- **The loop guard.** A reload after a download that fixed nothing would cycle
  forever. A marker file records what was attempted; if the same files are
  still missing next pass, the mod reports and stays down.
- **It bails when `lua_thread` is not a table.** That is a capability check, not
  a test hook: the healer needs `lua_thread.create`, and outside the game the
  backslash paths would report every file missing.

**The one thing it cannot repair is itself.** Each entry keeps a ~12-line
bootstrap that fetches `lib/akacross/deps.lua` alone and reloads. That
duplication is irreducible - it is what makes the shared thing loadable.

## akacross.window (`require('akacross.window')`)

The registry every mod's menus and overlays are drawn through: descriptors,
sizers, the on-screen clamp, drag handling, per-window style push/pop, and the
cursor registration that pairs with `akacross.cursor`. Required by autobind,
driving, fastmap, hud, reports, scriptHelper, vstorage and wanted.

`window.new(cfg)` takes `screenRes` and `mousePos` (live vectors) and returns a
registry. One registry per script - MoonLoader gives each script its own Lua
state, so two mods drawing the same overlay is a coordination problem for
`akacross.claims`, not something this module can see.

| Function | Description |
|---|---|
| `new(cfg)` -> registry | `screenRes`, `mousePos` (required), `log`, `onError`, `onTitleBar`. |
| `reg:add(name, spec)` | Register a window. Required: `open` (bool cdata), `pos`, `pivot`. |
| `reg:get(name)` / `reg:names()` | Registry access. |
| `reg:visible(name)` | The single predicate behind both render and cursor ownership. |
| `reg:buildSizes()` | Run every sizer, then reclamp. Call on load and from `scaleM.onRebuild`. |
| `reg:clamp()` | Keep every window on screen. |
| `reg:render()` -> drawn | Style, place, draw and unwind every visible window. Also applies a pending Escape. |
| `reg:attachCursor(cursorM, prefix)` | Register every window as a cursor/input consumer. |
| `reg:escapeTarget()` | Which window Escape would close, or nil. |
| `reg:closeEscapeTarget()` | Close it. Called for you by `render()`. |

A window `spec` takes `conditions`, `size`, `sizer`, `draw`, `style`, `title`,
`flags`, `dragging`, `titlebarHeight`, `borderSize`, `overlay`, `allowCursor`,
`allowInput`, `lockPlayer`, `onOpen`, `onClose`, `escape` and `onEscape`. `open`
is the persisted user toggle and `conditions` is everything else; both must
pass, and they are kept separate because the cursor predicate has to give
exactly the same answer as the render predicate.

`allowInput` is optional. Without it, ImGui keeps receiving mouse and keyboard
even on a click-through overlay (that is what dragging reads). Set it to the
same bool as `allowCursor` to give look back to the game while the window stays
open: releasing the pointer then also stops ImGui eating the mouse delta.

The `style` hook receives a pusher (`color`, `varFloat`, `varVec2`, `font`) that
counts what it pushed so the module can pop exactly that. The counts cannot
drift because nobody writes them - which is the bug class this replaced.

### Escape closes the menu

GTA reads Escape as "open the pause menu", and it does that happily while one of
our windows has the cursor, so the menu you were trying to leave ends up behind
the game's. Every mod used to solve this for itself, or not at all: autofps,
autologin, autobind, hud and reports each had their own copy and driving,
wanted, vstorage, fastmap, scriptHelper and admintools had nothing.

| Function | Description |
|---|---|
| `escapeKey(msg, wparam[, lparam])` -> handled | Call first thing in the script's `onWindowMessage`. Returns true when it took the key. Passing lParam is optional and only tightens which key counts (scan code 1). |
| `escapeTick()` -> closed something | Once per frame. `reg:render()` calls it; call it yourself if you want the return value, which is the cue to recompute anything tracking what is open. |
| `addEscape(armed, close)` | For a script with a menu that is not on a registry (`admintools`). `armed()` says whether there is something to close, `close()` closes it. |

It has to be two halves. The message hook swallows the key so the game never
sees it; the close runs on the next frame, because `onWindowMessage` fires
outside the ImGui frame and dropping a window mid-build leaves both ImGui and
the cursor manager a frame behind. A press expires after 0.5 s, so a script
whose OnFrame only runs while its menu is open cannot bank one and use it to
shut the next menu that opens.

**Which window it acts on** is the last-registered visible one that takes the
key, because `render()` draws in order and the last drawn is on top. Press it
again and it takes the next. A window takes Escape when `escape` says so, and
otherwise **when it holds the cursor** - a window with the mouse is a menu, a
click-through overlay is not, and every window already had to declare which it
was for the cursor manager. That default is what let six mods gain the feature
without annotating a single window.

`escape` overrides it: `false` to opt out, `true` to opt in, or a function asked
each time. `onEscape` runs instead of clearing `open` - return true to say the
key was spent. The one caller is the reports overlay, which is only interactive
while armed, and where leaving the mode should disarm rather than hide the
queue.

Escape belongs to chat, a dialog, the SAMPFUNCS console and the pause menu
before it belongs to us, so it is not taken while any of those is up.

## akacross.cursor (`require('akacross.cursor')`)

Shared, script-agnostic owner of the mouse cursor, ImGui input capture and the
player/camera lock. Also used by `autologin`. Nothing else in a script may call
`showCursor` / `lockPlayerControl` or write `HideCursor` / `LockPlayer` /
`mimgui.DisableInput`.

State is a per-frame *derived* reference count over registered consumers, not an
incrementing counter, so an unbalanced acquire is impossible and a missed
open/close edge cannot desync it. mimgui stays the single actuator: the manager
only writes `HideCursor` / `LockPlayer` on the subscriptions given to `attach()`,
which is what makes two scripts safe to run side by side.

| Function | Description |
|---|---|
| `setup(opts)` | Merge config: `guards` (name -> false to disable), `manageInput`, `softwareCursor`, `debug`, `log`. May be called repeatedly. |
| `attach(sub)` | Hand an `imgui.OnFrame` subscription to the manager. **Attach every subscription in the script** - mimgui ANDs `HideCursor` across rendering subs, so an unattached one forces the cursor on. |
| `detach(sub)` | Stop driving a subscription. |
| `register(name, opts)` -> consumer | `condition` (polled every frame; preferred), `cursor` / `input` / `lock` (bool or function), `guards` (per-consumer relaxations). |
| `unregister(name)` / `get(name)` | Registry access. |
| `request(tag, caps)` / `releaseTag(tag)` | Imperative consumer for code with no window bool. Idempotent per tag. |
| `update()` | Recompute + apply. Called each frame by the module's own thread; call it by hand for a zero-latency update after closing a batch of windows. |
| `count([cap])` | Live refcounts; no arg returns `cursor, input, lock`. |
| `cursorWanted()` / `inputWanted()` / `lockWanted()` / `isFocused()` | Predicates. |
| `snapshot()` | Full state for diagnostics - backs `/ab cursor`. |
| `shutdown()` | Release everything. Wired to `onScriptTerminate` / `onExitScript` automatically. |

### Capabilities

A consumer requests any subset, counted independently:

| Capability | Actuated by | Meaning |
|---|---|---|
| `cursor` | mimgui -> `showCursor` | visible mouse pointer |
| `input` | `mimgui.DisableInput` | ImGui receives mouse + keyboard |
| `lock` | mimgui -> `lockPlayerControl` | player movement locked |

An always-on overlay can hold `input` (it drags via `imgui.IsMouseClicked`)
without ever asking for a cursor - that is exactly how `VehicleStorage` works,
and why input must not be taken away when something else owns the pointer.

### Guards

A guard suppresses when the game state conflicts. `scope` decides what it takes:

| Guard | Scope | Fires when |
|---|---|---|
| `focus` | all | game is alt-tabbed (latch self-heals on any key/button down) |
| `pause` | all | pause menu is open |
| `playing` | all | not in play: loading, cutscene, no ped |
| `spawned` | all | not spawned yet. Relaxed by autobind and autologin. |
| `chatInput` | cursor | SA-MP chat input is open |
| `dialog` | cursor | a SA-MP dialog is up |
| `scoreboard` | cursor | scoreboard is open |
| `console` | cursor | SAMPFUNCS console has focus |
| `sampCursor` | cursor | SA-MP owns a cursor *and* ours is not up (see below) |

`cursor` scope means only our pointer is dropped: the windows keep rendering and
keep taking clicks, so the menus stay usable and there are never two pointers on
screen. `all` is reserved for states where the game itself is not interactive, so
taking input costs nothing.

Guards whose MoonLoader/SAMPFUNCS function is missing are dropped at load, so the
module works on a RakLua-only install. A script disables one globally via
`setup({ guards = { spawned = false } })`; a single consumer may only *relax* one
via `register(..., { guards = { dialog = false } })`.

**`sampCursor` is self-referential and must stay written the way it is.** On
MoonLoader 026 with SA-MP loaded, `showCursor()` routes through SA-MP's cursor,
so `sampIsCursorActive()` reads true *because our own cursor is up*. Read
directly it suppresses the very cursor it observes - the pointer either never
appears or flickers at frame rate. It therefore attributes ownership instead: a
SA-MP cursor only counts as somebody else's if it is up while ours is not.

### Who draws the pointer

ImGui's win32 backend sets the OS cursor shape on `WM_SETCURSOR`, and mimgui only
consumes that message while `io.WantCaptureMouse` is true - over the game world
GTA's WndProc wins and the pointer flickers. The manager sets
`ImGuiConfigFlags_NoMouseCursorChange` whenever a cursor is wanted, which takes
ImGui out of that fight and leaves MoonLoader's own pointer stable.

`softwareCursor` (default **off**) makes ImGui draw its own pointer via
`io.MouseDrawCursor`. Only enable it on a MoonLoader that does not draw one -
with ML 026 you get two cursors, a white one trailing the ImGui one.

Cursor screen position is deliberately never saved or restored: wherever the
game, the console, chat input or the scoreboard leaves it is where it belongs.

Host tests: `luajit lib/akacross/test/cursor_test.lua`.

## akacross.functions - reconnect (globals)

Loaded by the dependency bootstrap as `extra_funcs`; like the other akacross
libs it injects its API into `_G`, so these are called bare (no `M.` prefix).
Owns the whole reconnect lifecycle - a single gamestate-driven worker thread.
See [FEATURES.md](FEATURES.md#reconnect-tools-akacrossfunctionslua-autobindlua-commandslua)
for the reason profiles and takeover rules.

| Function | Description |
|---|---|
| `reconnectToServer(reason, opts)` -> `bool` | Starts (or replaces) a reconnect run. `reason` keys into `reconnect.reasons` and picks the delay profile, defaulting to `manual`. `opts` overrides profile fields for this run only (`label`, `delay`, `maxAttempts`, ...). Returns `false` when the call was ignored (a run already in flight that this reason may not take over, or our own teardown echoing back). |
| `cancelReconnect(silent)` -> `bool` | Stops a pending run and returns whether one was actually cancelled. Bumps the generation so the worker exits at its next checkpoint - it never calls `terminate()` on the running thread. Pass `silent` to skip the chat announcement. |
| `reconnectSucceeded()` -> `bool` | Settles a run immediately instead of waiting for the gamestate poll. Wired to `sampev.onConnectionRequestAccepted`. |
| `isReconnecting()` -> `bool` | Whether a run is currently active. |
| `reconnectStatus()` -> `table` | Snapshot for diagnostics: `active`, `reason`, `label`, `attempt`, `burst`, `address`, `gamestate`. Surfaced in-game as `/recon status`. |
| `configureReconnect(tbl)` | Merges tunables at runtime, including per-reason overrides: `configureReconnect{delay = 3000, reasons = {banned = {delay = 90000}}}`. |
| `gamestateName(gs)` -> `string` | Human-readable SA-MP gamestate (`connected`, `restarting`, ...); used in the status line and logs. |

State and tunables live in the `reconnect` table (`reconnect.config`,
`reconnect.reasons`, `reconnect.state`). Resolution order for any tunable is
**per-call `opts` -> reason profile -> `reconnect.config`**.

The entry (`autobind.lua`) owns the wiring: a `connectionEvents` table maps each
`sampev.onConnection*` listener to a reason key, and `reconnectMessage(key,
title)` gates them on `Settings.autoReconnect` - when the setting is off the
event is still reported in chat, it just does not dial back.

Host tests: `luajit lib/akacross/test/reconnect_test.lua` (63 checks).
