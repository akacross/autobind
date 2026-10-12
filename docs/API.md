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
| `updateScript()` | Plans the release against installed module requirements, stages the entry and required libraries, validates files and SHA-256 values from the release manifest, then installs the entry last and prompts reload. Older update documents without `modules` use the legacy staged file-list path. |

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
logs and stops). Hides and rewrites go through the chat gate, so scripts
loaded after autobind still read the line as the server sent it; without the
gate the handler's result is returned as before.

| Function | Description |
|---|---|
| `M.init(core)` | Injects `shortName`. |
| `setMessageHandlers()` | Picks the handler set by server name and builds the color index. |
| `M.onLoginStats(event)` | `akacross.login` hook: hides only replies to autobind's own `/stats`, reads mode from any reply after the welcome. |
| `M.pumpGate()` | Connects the chat gate; called from the entry's main tick. |

## akacross.chat_gate_client (`require('akacross.chat_gate_client')`)

Hides or rewrites an incoming chat line for the client only; every other
script still sees the original. Full guide, rules and behaviour:
[lib/akacross/CHAT_GATE.md](../lib/akacross/CHAT_GATE.md).

| Method | Behavior |
|---|---|
| `M.new()` | A client for this script. |
| `gate:pump()` | Connect or reconnect. Main loop only. |
| `gate:hide(color, text)` | Hide for the client. False: hide it yourself (`return false`). |
| `gate:replace(color, text, newColor, newText)` | Rewrite for the client. False: return `{newColor, newText}` yourself. |
| `gate:route(color, text, result)` | Turns a handler result (`nil`, `false`, `{color, text}`) into what to return. |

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
| `DialogVehicleStorage(...)` -> handled | Vehicle-storage dialog interception. |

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
| `createFonts()` / `createFont(name, element)` | (Re)build render fonts from element config. |
| `drawElements()` | Draws all enabled elements (called from `onD3DPresent`). |
| `dragElements()` | Edit-mode drag handling. |
| `getAlignment(type, width)` | left/center/right offset. |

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
`renderFastMapSettings`, `renderVehicleStorage`, `renderConfirm`,
`renderChargeMenu` (+ `isChargeConflicting`), `renderSkins`, `renderNames`,
`renderVStorageMenu`, `renderATM`, `renderATMTargetInput`.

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

## On-screen text editor (`require('akacross.element_editor')`, API v1)

`new(options)` returns an independent editor. All selection, hover, drag,
standalone-session, Settings-restore and panel state is transient. The module
has `_VERSION`; it creates no frame subscription, cursor consumer, thread or
saved configuration. AutoBind and HUD provide their own thin data adapters.

Required callbacks:

| Option | Contract |
|---|---|
| `items()` | Return a dense array of descriptors in renderer draw order each frame. Hit testing walks it backwards. Include disabled and empty text parts. |
| `setField(key, fieldPath, value)` | Change exactly one supported field. Paths are `enabled`, `align`, `font`, `size`, `flags.<key>` and `colors.<key>`. Rebuild a font only when its family, size or supported flags actually change. |
| `setPosition(key, screenX, screenY)` | Write the screen-space alignment point through the consumer's coordinate model (HUD subtracts the existing anchor, without changing it). |
| `reset(key)` | Restore only this text item from shipped defaults; rebuild its font only if its font specification changed. |

Each descriptor contains:

```lua
{
    key = 'weapon.ammo', label = 'Weapon / Ammo', text = '12 / 48',
    enabled = true,
    bounds = {left = 800, top = 100, width = 70, height = 16}, -- or nil
    position = {x = 870, y = 100}, -- alignment point, not glyph left edge
    align = 'right', -- left, center, right
    font = 'Arial', size = 10,
    flags = {{key = 'bold', label = 'Bold', value = true}},
    colors = {{key = 'text', label = 'Text', value = 0xFFFFFFFF}},
}
```

Bounds must come from the active renderer's actual text measurements. The
shared editor supplies discoverable ghost boxes for disabled/empty text;
creating a ghost never changes configuration. `flags` and `colors` are dense
arrays containing only fields that the item supports; either may be empty.
Colors use the consumer's existing ARGB values and RGB edits preserve alpha.
The panel uses `akacross.ui.fontCombo` and clamps font size to 4–72.

Optional callbacks/options: `settingsOpen()`, `setSettingsOpen(bool)`,
`editWhenSettingsOpen` (default false), `beforeOpen()`, `accent()` (ImVec4),
`font()` (ImFont pointer), `scale(designPixels)`, `icon(portableName)` and
`log(error)`. Missing icons fall back to text. `beforeOpen` runs before
Settings is hidden; HUD uses it to cancel native part/anchor dragging.
For compatibility with an existing geometry owner, an adapter can supply
`beginDrag(key, mx, my)` (returns true if accepted), `moveDrag(mx, my)` and
`endDrag()`. AutoBind uses these to retain its HUD module's drag clamping;
input decisions and the drag session still belong to the shared editor.

| Instance method | Behavior |
|---|---|
| `editor:open(optionalKey)` | Start standalone editing, optionally select an item, hide open Settings and remember to restore it. |
| `editor:close()` | Release drag/selection, end the session and restore Settings if it was open at launch. |
| `editor:editing()` | Standalone, or Settings open with `editWhenSettingsOpen=true`. |
| `editor:standalone()` | Whether the explicit standalone session is active. |
| `editor:selected()` | Selected stable key, or nil. |
| `editor:escapeArmed()` | Whether the editor should take Escape. |
| `editor:escape()` | First release/deselect; with no selection, close standalone editing. |
| `editor:render()` | Draw outlines, ghosts, panel and Done bar; process ImGui mouse input. Render/adapter errors are contained and passed to `log`. |

Consumers call `render()` after `windows:render()` and before modal
notifications. They register standalone compositor content at
`windowM.LAYER_WINDOW`, a cursor/input consumer (`lock=false`) after cursor
setup, and an Escape closer after the Settings closer. The shared editor uses
ImGui mouse state and `WantCaptureMouse`; the shared cross-mod gate remains
responsible for excluding clicks owned by other scripts. HUD skips `hudMove`
throughout standalone editing; normal Settings use retains its native editor.
