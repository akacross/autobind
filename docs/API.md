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
| `loadAllConfigs()` | `cjc.load`s all 14 config files into their tables (also installs the `__call` save metatable). |
| `saveAllConfigs()` | Saves every config table (`Settings()`, `Family()`, ...). |
| `resetAllConfigs()` | Resets every config table to defaults. |
| `downloadFilesFromURL(urls, progress, callback)` | Queues downloads through the download manager. |
| `fetchJsonDataDirectlyFromURL(url, callback)` | Fetches and decodes JSON. |
| `checkImageFiles()` → `ok, missingName` | Verifies skin/map textures exist; flags them safe to load. |
| `downloadImageFiles()` | Downloads missing skin/map textures. |
| `checkAutoFetches()` | Refreshes auto-vest skin/name allowlists from configured URLs. |
| `updateCheck(callback)` | Compares `update.json` against the running version; sets `updateStatus`/`currentContent`. |
| `updateScript()` | Downloads the new entry, swaps it in, validates, prompts reload. |

## utils (`require('autobind.utils')`)

| Function | Description |
|---|---|
| `M.init(core)` | Injects `Paths` (logging) and `scriptPath` (error cleanup). |
| `compareVersions(a, b)` → `-1/0/1` | Semantic-ish version compare incl. letter/prerelease weights. |
| `parseVersionString(v)` → table | major/minor/revision/prerelease breakdown. |
| `writeTableStructure(t)` | Debug: recursively prints a table. |
| `_str(cdata)` | `u8(ffi.string(x))` — cdata char array → UTF-8 Lua string. |
| `formattedAddChatMessage(msg, color)` | Chat message with the script prefix. |
| `debugMessage(msg, showChat, showPrint)` | Gated by `Settings.enableDebugMessages`. |
| `logToFile(msg, filename)` | Timestamped log under `logs/autobind/`, date-suffixed. |
| `getRadioStationName(id)` / `getRadioStationDesc(id)` | Radio metadata. |
| `getTimeName(hour)` / `getWeatherName(id)` | Display names. |
| `lerp(a, b, t)` | Linear interpolation. |
| `removeScriptPath(msg)` | Strips the script path from error strings. |
| `getRandomMessage(list)` | Random pick avoiding the last 3 repeats. |
| `checkTimer(timer)` / `setTimer(extra, timer)` | Shared cooldown helpers (`timers.*` tables). |
| `toggleBind(name, bool)` → `not bool` | Flips a flag and announces "Name: on/off". |
| `getSampVersion()` → id | Detects the SA-MP client version. |
| `updateCurrentPlayer(force)` → `name, id` | Caches current player name/id/server info. |
| `getVisiblePlayers(maxDist, type)` → list | Streamed players filtered by distance and `"all"/"car"/...`; sorted by distance. |

## errors (`require('autobind.errors')`)

| Function | Description |
|---|---|
| `M.init(core)` | Loads `config/autobind/errors.json`, re-queues `errors_pending.json`, scans the tail of `moonloader.log` for a prior hard crash. |
| `safeCall(component, fn, ...)` → `ok, err` (global) | pcall-compatible; on error logs the full traceback locally, dedupes, and queues a remote report. Handlers are memoized per component — safe in per-frame paths. |
| `captureError(err, ctx)` (global) | Manual capture; `ctx = {component, traceback, level}`. Never throws. |
| `M.wrap(component, fn)` → fn | Wrapped function that passes through all return values; returns nothing on error. |
| `safeThread(component, fn, ...)` → thread (global) | `lua_thread.create` with a protected body — an unhandled thread error otherwise terminates the whole script. Drop-in: forwards args, returns the handle, `wait()` works. Not available before errors.lua loads (the bootstrap reload thread stays raw). |
| `M.wrapSampEvents()` | Wraps every installed `sampev.on*` handler; call once after all handlers are assigned. |
| `M.update()` | Pump: drains worker results, sends one queued event per second. Called from the entry main loop. |
| `M.shutdown()` | Persists unsent events, joins the HTTP lane (2s bound). |
| `M.getStats()` → table | `enabled/remote/unique/total/queued/sent/lastResult` — backs `/ab errors`. |
| `M.setEnabled(bool)` | Toggles remote reporting; persisted. |
| `M.sendTest()` → `ok[, reason]` | Queues a uniquely-tagged test event, sends on next pump tick. |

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
| `getKeybindKeys(bind)` → `"ALT + V"` | Human-readable chord for a bind. |
| `decodeKeyLParam(lparam)` → 6 values | repeat, scancode, extended, alt, wasDown, released. |
| `keyEditor(title, index, desc)` | Renders one bind editor (rebind capture, key types, add/remove). |
| `renderKeybinds()` | The Keybinds settings tab. |
| `showKeyTypeTooltip(type)` | Tap/Hold tooltip. |

## vest (`require('autobind.vest')`)

| Function | Description |
|---|---|
| `checkAndSendVest(skipArmorCheck)` → `ok, msg` | Full offer pipeline: mute/heal timers, mode conditions, target search, `/guard`. |
| `checkAndAcceptVest(allowAutoAccept)` → `ok, msg` | Accept pipeline with armor/anim checks. |
| `checkAnimationCondition(playerId)` | Excludes invalid target animations/states. |
| `vestModeConditions(playerData)` | Skin/name/color eligibility per mode. |
| `resetAccepterAndBodyguard()` | Clears both state machines. |
| `setDonorGuardTime(isDD)` → `6.0/12.0` | Vest cooldown by donor status. |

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
| `handleLockerDialog(id, title, locker, cfg)` → handled | Drives the server dialog chain. |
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
| `DialogVehicleStorage(...)` → handled | Vehicle-storage dialog interception. |

## fastmap (`require('autobind.fastmap')`)

| Function | Description |
|---|---|
| `renderMap(name)` | Full map window body (`"FastMap"` or `"MiniMap"`). |
| `fastmapIconSizesUpdate(mapName)` | Recomputes icon sizes for zoom/scale. |
| `getCheckpoint(i)` | Native `CCheckpoints` pool accessor (0–31). |
| `ICONS_ATLAS` | Atlas geometry for the map-icons texture. |

The map reads GTA's radar state straight out of memory rather than through
SA-MP APIs. Layouts, addresses, colour rules and the traps in that memory are
documented in **[RADAR_MEMORY.md](RADAR_MEMORY.md)** — read it before touching
the `ffi.cdef` block or any blip/checkpoint logic. (`get3dMarker` was removed
along with the `C3dMarkers` layer; markers are world geometry, not radar
content, and were double-drawing every checkpoint.)

De-globalized since b24: the functions above are the ONLY public surface —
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
| `needCursor()` | Whether any open window wants the cursor. |
| `comparePivots(a, b)` / `findPivotIndex(pivot)` | Window pivot helpers. |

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
