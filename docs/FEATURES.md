# Features

Each section names the owning module and where the feature is configured in
the settings window (`/ab`).

## Auto-vest / Bodyguard (vest.lua, chat.lua)

The original core feature. In bodyguard mode it offers vests to eligible
players (`checkAndSendVest`); in accepter mode it auto-accepts incoming
offers (`checkAndAcceptVest`). Eligibility rules: armor threshold, animation
checks, aim state, skin/name allowlists (auto-fetchable from URLs), Diamond
Donator pricing/cooldown (`/ddmode`, 6s vs 12s via `setDonorGuardTime`), and
"allow everyone" bypass (`/vestall`). Chat handlers keep the bodyguard/
accepter state machines in sync with server messages (offer sent/received,
accepted, "not near", cooldown warnings) and rewrite them with player IDs.
Configured in the Autobind and Guard tabs; skins/names lists have their own
menus (`/ab skins`, `/ab names`).

## Wanted-list tracker (wanted.lua, chat.lua)

Parses faction APB traffic (charges, arrests, clears, robberies, returns)
into a live wanted list with per-entry timestamps and expiry categories
(disconnected / lawyerd / processed / cleared - expiry times configurable).
`createWantedCommand` silently refreshes via `/wanted` on a timer when you
are a lawyer/LEO, pausing while muted, AFK, capturing, or using lockers. The
list renders in a dedicated overlay window (colors, border, padding, star
icons vs. charge counts, ping display all configurable) and `/wanted` prints
the tracked list to chat.

## Lockers: Black Market & Faction Locker (lockers.lua)

Configurable equipment kits (up to `maxKits` per locker, default keybinds for
the first three). `handleLocker` walks to/uses the locker dialog chain,
buying only items you don't already have (`playerHasItem`/`canObtainItem`),
skipping already-owned gear, and reports the total kit price
(`calculateTotalKitPrice`). Location-aware (`isPlayerInLocation`) with
processing state that pauses the wanted refresher; dialog responses are
driven by `handleLockerDialog` from the entry's `onShowDialog`. Kits and
locations are configured in the Lockers tab / locker menus.

## Keybinds (keybinds.lua)

Central dispatch table (`keyFunctions`) polled by `createKeybinds`: multi-key
chords (up to 3 keys), per-key Tap/Hold types, per-bind toggles, a shared
debounce timer, and chat/dialog/scoreboard/console/pause suppression. Locker
kit actions are registered dynamically. The Keybinds tab hosts a full editor
(`keyEditor`) with press-to-rebind capture.

## FastMap / MiniMap (fastmap.lua)

A rendered world map with zoom/drag, click-to-waypoint, gang zones, radar
blips (atlas sprites), checkpoints, vehicles, nearby players, a compass, and
a rotating-map mode that follows the camera (matrix math via a native
`Find3rdPersonCamTargetVector` call). Runs as a fullscreen FastMap (default
bind `M`, hold-to-view) and a persistent MiniMap overlay. Two map images:
the drawn map, or the satellite one with the HD toggle. Each is a 4096 px
overview plus detail tiles streamed per cell as you zoom in (fastmap.tiles:
512 px tiles for the drawn map, 512 and 1024 px for the satellite). The full
map zooms to 4x; the satellite map stays sharp all the way, and the drawn map,
whose source holds 512 px a cell, is magnified about 2x at the very top. Icon
scales per element type in the FastMap tab. The Compass and Style tabs set each
map's look separately: the compass (show, north only, colours, border,
rounding, letter size and font, distance from the edge, opacity), marker
outlines and colours, gang zone opacity, and the map image's brightness and
opacity.

FastMap and MiniMap visibility are independent. The MiniMap stays available
while the fullscreen map is open and is layered above it; it can be moved only
while the FastMap settings window is open. Closing that settings window ends
any active drag, preventing clicks on the fullscreen map from moving the
MiniMap accidentally.

The blip pass is a port of `CRadar::DrawBlips`, so the map shows what the game
radar would: sprite blips centred and untinted, height markers as squares or
up/down triangles, the game's own priority order (destination marker last, so it
is never buried), and `DisplayThisBlip`'s short-range and interior tests. Coord
blips read `m_vPosition`; entity blips (car / ped / object) resolve their live
position through `m_nEntityHandle` instead. While flying, the MiniMap also draws
the game's aircraft chrome - an altimeter (plane, non-Vortex heli, or parachute)
and a roll ring (plane only), ported from `CHud::DrawRadar`.

Layouts, addresses and the traps behind all of this are in
**[RADAR_MEMORY.md](RADAR_MEMORY.md)** - read it before touching the `ffi.cdef`
block or any blip/checkpoint logic.

Fixed in the 0.3.0 pass, all with visible symptoms:

- **Every blip sat half its own size down and to the right** of its true
  position, so a checkpoint and its icon never lined up. Everything `CRadar`
  draws is centred on the blip position, not anchored at a corner.
- **One frame of the map jumping into the ocean (zoom out) or over San Fierro
  (zoom in) per wheel step.** `SetScrollX` only requests a scroll that ImGui
  applies at the next `BeginChild`, so `GetScrollX()` still returns the outgoing
  value for the rest of the frame; the new zoom was being drawn against it. The
  pass now draws from the requested scroll.
- **MiniMap icons froze at whatever was in range at login**, a new area showed
  none of its icons, and toggling FastMap off and on appeared to fix it. The two
  radar statics are only refreshed by `DrawMap`, which never runs while the game
  radar is switched off (which is exactly what FastMap does). Both are recomputed
  from live state now.
- **Car / ped / object blips drew at 0,0,0**: `SetEntityBlip` never writes
  `m_vPosition`, so those rows hold whatever the slot had last. Traces are also
  gated on the `TRACKING` bit, the game's own "this slot is live" flag, so dead
  slots stop contributing stale positions and colours.
- Smaller: the compass box no longer scales with map zoom (it is a fixed screen
  label, and it used to shrink past the glyph it contains), and always-visible
  blips are drawn once per frame instead of once per priority pass.

## Capture (capture.lua, features.lua)

`/autocap` retypes `/capturf` on a timer; `/capcheck` captures exactly at
signcheck time (mode-aware: Family turf/point vs Faction turf). Chat handlers
detect "already capturing", "not high rank enough", and capture end events,
auto-disabling per your Family settings. `updateFaction` maintains the
faction metadata (colors, skins, ranks, badges) used by chat rewriting and
the HUD badge.

## Autofind (features.lua, chat.lua)

`/af <player>` re-issues `/find` every timer tick, parses "last seen"
locations into the HUD element, survives "already searched" cooldowns,
detective role loss/gain, and hidden-in-turf responses, and gives up after
five consecutive failures.

## Auto-farm (chat.lua)

With `/autofarm` on, farm-job server messages drive the loop: auto `/farm`,
auto `/harvest`, hop in/out of the truck with game-key presses, and a farmer
dialog for enabling on the spot.

## AFK & pause handling (features.lua, entry)

`createAFKCheck` watches movement keys to flag AFK state; window focus
messages track pause length. The wanted refresher and other loops respect
AFK/unfocused states; long pauses clear the wanted list to avoid stale data.

## Vehicle storage (features.lua, ui/menus.lua, chat.lua)

Parses `/vst` storage/spawn/impound/damage messages into a per-character
vehicle table with status and location; `/v <slot|name>` spawns directly
(partial-name matching with multi-match disambiguation), and a dedicated
window lists everything. `DialogVehicleStorage` intercepts the server dialog
when spawning by index.

## HUD elements (hud.lua)

Draggable screen text (edit mode from the settings window): Offered To,
Offered From, Peds count, Auto Find target, Last Backup, and a faction badge
colored by player color. Per-element fonts, sizes, flags (bold/border/
shadow...), colors, and alignment via the font menu widgets.

## HUD: Edit Text On Screen

In HUD Settings > Elements, **Edit Text On Screen** opens the shared text
editor and temporarily hides Settings. Select or drag any of HUD's 19 text
parts, then edit visibility, alignment, font family, size, supported style
flags, color or screen X/Y. Hidden and empty text has a labeled ghost box.
Dragging preserves the selected anchor and changes its relative offsets.
Reset restores only the selected text part, leaving sibling parts and anchors
alone. Bars, icons and stars are not included in this text editor.

**Done** restores Settings. Escape first deselects/releases the item; a second
Escape closes editing and restores Settings. Opening Settings alone does not
start this mode. Its existing mouse/anchor editor and the Elements menu font
editor remain available, including alignment, style flags, installed-font
picker, size buttons (4–72), anchor selection, offsets and text color.

AutoBind uses the same shared editor while Settings is open and through its
standalone **Edit screen text** action. Both workflows retain its six text
items and their existing drag geometry. Editor sessions are never saved in
either mod's configuration.

## Chat dispatch & rewriting (chat.lua)

~130 pattern handlers for Horizon Roleplay bucketed by message color for
O(bucket) dispatch. Handlers rewrite messages (adding IDs, colors,
combining reporter lines), silence spam (stats blocks, wanted list refresh,
blank connection messages), and feed every feature's state machine. A
failing handler logs and stops processing that message, never crashing chat.

## ATM, time, weather, radio (commands.lua, features.lua)

`/atm` opens a deposit/withdraw/transfer window when near an ATM (balance
parsed from chat). `/ct` and `/cw` override time/weather locally (with list
dialogs); `/sun` toggles sun rendering; `/radio` controls the vehicle radio
with a favourite-station shortcut; Horizon radio/login music can be muted.

## Updater & dependency bootstrap (core.lua, entry)

On first run - or whenever a dependency file is missing, zero-byte, or
corrupt - the entry downloads it from the GitLab branch, validates it
(non-empty, not an error page, Lua must parse, and when a release manifest
provides one, SHA-256 must match), and finishes initializing
**in the same launch** (no reload; b28 startup barrier - see
STARTUP.md). `updateCheck` picks the update channel from both branch
manifests (Beta toggle honoured via `fetchBeta`, auto-returns to main when
main catches up), and `updateScript` upgrades the WHOLE release as one
validated set - new entry plus every module/lib in the release manifest -
before prompting `/ab reload`. Bundled akacross libs and the core/fastmap
modules carry version pins and self-heal on existing installs. Skin/name
allowlists auto-fetch; map/skin textures download as DDS (near-zero decode
cost) with PNG fallback and load asynchronously off-thread. A matching local
release manifest also lets the integrity view distinguish a clean release,
locally modified files, and an unverified development checkout.

## Error tracking (errors.lua)

Every event handler, thread, and render call runs wrapped: an error is
captured with a traceback to `logs/autobind/errors-*.log` instead of
killing the script, deduplicated per session, and (optionally, once a DSN
is set in `config/autobind/errors.json`) reported to a Sentry-compatible
endpoint. Hard crashes are detected from moonloader.log on the next start.
`/ab errors` shows stats; `/ab errors test` sends a test event.

## Performance overlay (`/ab perf`)

Live frame cost of the UI: total ms/frame, allocation KB/frame, FPS, and
per-window render cost - the measuring tool behind the b21-b23 UI
optimization pass (300-400 -> 700-800 fps minimap-only).

## Sticky camera (camera.lua)

`/camlock` holds the current camera view and blocks the Change Camera key;
`/cam 0-5` and `/camped 1-3` pick the vehicle and on-foot views. Also in
Settings > AutoBind ("Camera"), persisted to `camera.json`. While unlocked it
follows whatever view you switch to, so locking freezes what you are looking at.

`CCamera::CamControl` re-derives the camera mode from `m_nCarZoom`/`m_nPedZoom`
every frame, so the per-tick `StickyCamera` loop re-asserts them - that is also
what undoes a server script or cutscene changing your view. Locking additionally
patches the three "Change Camera" control readers to `xor eax,eax / ret`.

Those are **code** patches, so `onScriptTerminate` reverts them - without that
the camera key would stay dead for the rest of the game session. All memory
access is gated on `MOONDEV` (the headless runtime zero-fills those addresses).

## Reconnect tools (akacross/functions.lua, autobind.lua, commands.lua)

`/recon` reconnects (`/recon stop` cancels, `/recon status` reports);
`/autorecon` toggles automatic reconnecting; `/name` renames (underscore
enforced) and reconnects.

The reconnect system is a single gamestate-driven worker thread. Each attempt
waits out a per-reason delay, lets the client settle, dials, then waits for
`GAMESTATE_CONNECTED` before deciding whether it worked. Attempts back off
(x1.5) inside a burst; an exhausted burst waits out a cooldown and starts
over. It never calls `sampDisconnectWithReason` first, even when still
connected: `sampConnectToServer` already shuts the netgame down, and doing
both restarts the client twice for one reconnect.

| Reason | Event | First delay |
| --- | --- | --- |
| `manual` | `/recon`, keybind, `/name` | 0.5s |
| `lost` | `onConnectionLost` | 4s |
| `closed` | `onConnectionClosed` (also how a kick arrives) | 8s |
| `kicked` | not auto-wired, available to callers | 12s |
| `banned` | `onConnectionBanned` | 60s, 2 attempts, 2 min cooldown |
| `password` | `onConnectionPasswordInvalid` | 15s, 2 attempts |
| `rejected` | `onConnectionRejected` | 15s, 3 attempts |
| `failed` | `onConnectionAttemptFailed` | 8s |
| `noslot` | `onConnectionNoFreeSlot` | 20s, unlimited |
| `restart` | not auto-wired, available to callers | 10s |

Duplicate events never stack workers: the same or a shorter-delay reason is
ignored, only a longer one (a ban landing mid-retry) takes over, and a manual
reconnect wins over any event-driven run. Disconnects the run causes itself
(dropping a live session for `/recon`, or dialing over a half-open one) are
not mistaken for the server dropping us, and a repeated `/recon` or keybind
press is ignored until the pending attempt has actually dialed. `onConnectionRequestAccepted` settles the run, and a
run stands down if something else gets the player back on a server.

Tunables live in `extra_funcs.reconnect.config` / `.reasons` and can be
changed at runtime with `configureReconnect{...}`. Host test:
`luajit lib/akacross/test/reconnect_test.lua`.
