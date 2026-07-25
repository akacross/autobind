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
(disconnected / lawyerd / processed / cleared — expiry times configurable).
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
bind `M`, hold-to-view) and a persistent MiniMap overlay. HD map texture
optional; icon scales per element type in the FastMap tab.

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

On first run — or whenever a dependency file is missing, zero-byte, or
corrupt — the entry downloads it from the GitLab branch, validates it
(non-empty, not an error page, Lua must parse), and finishes initializing
**in the same launch** (no reload; b28 startup barrier — see
STARTUP.md). `updateCheck` picks the update channel from both branch
manifests (Beta toggle honoured via `fetchBeta`, auto-returns to main when
main catches up), and `updateScript` upgrades the WHOLE release as one
validated set — new entry plus every module/lib in the release manifest —
before prompting `/ab reload`. Bundled akacross libs and the core/fastmap
modules carry version pins and self-heal on existing installs. Skin/name
allowlists auto-fetch; map/skin textures download as DDS (near-zero decode
cost) with PNG fallback and load asynchronously off-thread.

## Error tracking (errors.lua)

Every event handler, thread, and render call runs wrapped: an error is
captured with a traceback to `logs/autobind/errors-*.log` instead of
killing the script, deduplicated per session, and (optionally, once a DSN
is set in `config/autobind/errors.json`) reported to a Sentry-compatible
endpoint. Hard crashes are detected from moonloader.log on the next start.
`/ab errors` shows stats; `/ab errors test` sends a test event.

## Performance overlay (`/ab perf`)

Live frame cost of the UI: total ms/frame, allocation KB/frame, FPS, and
per-window render cost — the measuring tool behind the b21–b23 UI
optimization pass (300–400 → 700–800 fps minimap-only).

## Reconnect tools (features.lua, commands.lua)

`/recon` reconnects immediately; `/autorecon` retries on rejection, closure,
ban, or disconnect; `/name` renames (underscore enforced) and reconnects.
