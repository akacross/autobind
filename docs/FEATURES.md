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
bind `M`, hold-to-view) and a persistent MiniMap overlay. HD map texture
optional; icon scales per element type in the FastMap tab.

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

## Vehicle storage - MOVED

Extracted to the **`vstorage`** mod (SPLIT_RP.md B5) and deleted from autobind.
`/v`, `/vstorage`, `/vst`, `/resetvst` and `/rvst` went with it, as did the
storage dialog driver, the seven chat handlers, the on-screen window and the
`vehiclestorage` config. `config/autobind/vehiclestorage.json` is left on disk
- the mod migrates it on first run and autobind simply stops reading it.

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

On first run - or whenever a dependency file is missing, zero-byte, or
corrupt - the entry downloads it from the GitLab branch, validates it
(non-empty, not an error page, Lua must parse), and finishes initializing
**in the same launch** (no reload; b28 startup barrier - see
STARTUP.md). `updateCheck` picks the update channel from both branch
manifests (Beta toggle honoured via `fetchBeta`, auto-returns to main when
main catches up), and `updateScript` upgrades the WHOLE release as one
validated set - new entry plus every module/lib in the release manifest -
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

## Manual transmission (gearbox.lua)

`/manual` (or the **Manual Box** bind) takes the gearbox off automatic. Shifting
is sequential: **Gear Up** / **Gear Down** walk `R - N - 1 - 2 - ... - top`, and
**Clutch** is a hold that disengages drive so the engine revs free. Settings live
in Settings > Driving, persisted to `gearbox.json`.

Why this needs more than writing the gear: GTA's box is fully automatic, and
`cTransmission::CalculateDriveAcceleration` (0x6D05E0) re-derives the gear from
the current velocity on **every physics step** - it loops `currentGear++` until
the speed sits inside that gear's `[ChangeDownVelocity, ChangeUpVelocity]` band,
*then* computes drive force. A gear written from Lua is undone inside the same
call. So the module changes the band instead:

- `tHandlingData` is shared by every vehicle of a model, so the driven vehicle's
  0xE0-byte handling block is cloned into a persistent ffi buffer and
  `CVehicle::m_pHandlingData` (+0x384) is repointed at the copy. Traffic of the
  same model is untouched.
- Each tick the clone's gear table is reset to pristine and the selected gear
  alone gets `ChangeUpVelocity = +INF` / `ChangeDownVelocity = -INF`. The
  auto-shift loop can no longer walk out of it.
- `gear.MaxVelocity` is deliberately left alone: the tail of
  `CalculateDriveAcceleration` already fades drive to zero past it, which **is**
  a per-gear rev limiter. Holding 1st at 120 km/h bounces off the limiter
  instead of pulling, with no extra code.
- Neutral, the clutch and the post-shift torque cut zero the clone's
  `m_EngineAcceleration`; braking (`m_fBrakeDeceleration`) is a different field
  and keeps working.
- **Realistic reverse**: at a standstill GTA turns the brake key into negative
  gas, which would reverse you while 1st is engaged. With a forward gear
  selected the brake key is suppressed below 0.01 velocity - where
  `ProcessControlInputs` returns `brakePedal = 0` anyway, so nothing is lost -
  and R has to be selected to back up.
- **Over-rev guard**: a change into any driving gear is refused when it would
  land the engine past `Gearbox.OverRevLimit` (default 1.05x redline), the way a
  real sequential box locks the gate out. Because that also blocks first gear
  when coasting in neutral at speed, shifting up **out of neutral** re-engages
  at the gear that matches the road speed instead of stepping to first -
  otherwise a one-gate-at-a-time box strands the driver in neutral.

Engine audio follows for free: `CAEVehicleAudioEntity::ProcessVehicle` reads the
gear from `m_nCurrentGear` and the ratios through `m_pHandlingData`, so it revs
with the held gear.

**The audio entity also runs a second, independent gearbox**, and that one has
to be reined in. `m_AuGear` is stepped by the entity's own acceleration *sound
loop*, not by `m_nCurrentGear`, and every time it decides it shifted it raises
`vehicleFlags.bAudioChangingGear`. That flag is not cosmetic:
`CAutomobile::ProcessControl` consumes it physically and answers with
`ApplyTurnForce(min(turnMass, 2500) * -0.008 * up, -forward)` - the body nod on
a gear change. Its gate is `gas > 0.4`, `brake < 0.1`, rolling forward, which is
exactly a car sitting on the rev limiter. So holding a gear there left the audio
box "shifting" on a loop and the nod firing over and over: the car bucked as
though it were shifting many times a second, with the shift sounds to match.

**Clearing the flag from Lua does not fix it** - that was the first attempt and
it failed in game. The audio entity re-raises the flag after our tick and before
the next physics read, and nothing in MoonLoader guarantees where a script tick
lands inside the frame. A code patch is in force for the *whole* frame, so it is
immune to ordering, and that is what is used instead. Two of them, both verified
by disassembling this build (1.0 US HOODLUM, md5 `ab3bcfde...`):

| Address | Original | Patched | Effect |
|---|---|---|---|
| `0x6B24C9` | `20` (imm8 of `test al, 0x20`) | `00` | the nod block's guard never passes |
| `0x4F5E50` | `33 C0 66` | `31 C0 C3` (`xor eax,eax; ret`) | `JustFinishedAccelerationLoop` returns false |

The nod patch is on by default and *armed off* for the length of a shift, so a
real gear change still kicks the body the way stock does (`Gearbox.ShiftKick`
disables it entirely).

The audio patch is narrower and gated on a dwell timer - it only engages once the
revs have been pinned for ~0.6 s (`Gearbox.QuietLimiter`). It has to be: `m_AuGear`
can *only* climb through the call being stubbed, and the engine note's frequency
is taken from `m_AuGear`, so stubbing it permanently would ratchet the note down
to first-gear pitch and leave it there. `JustFinishedAccelerationLoop` has exactly
one caller (`0x4FC633`) and it is inside the player-only engine path, so nothing
else in the game is affected.

Offsets used here are corroborated rather than assumed: the same disassembly
shows `m_GasPedal` at 0x49C, `m_BrakePedal` at 0x4A0, `m_pHandlingData` at 0x384
and `m_nModelFlags` at 0xCC, and `0x6B210D`'s `and byte [esi+0x42B], 0xDE` is the
`skipPhysics` path clearing `bAudioChangingGear` + `bVehicleColProcessed`
together, which pins the flag to bit 5 of the byte at `CVehicle + 0x42B`.

**Both patches are reverted by `shutdown()`**, which `onScriptTerminate` calls -
leave either in place and the game's gear feel and engine audio stay broken for
the rest of the session.

Helicopters, planes and boats always stay automatic (checked via
`m_nModelFlags`); bikes/quads are opt-in and on by default.

**SAFETY:** the game stores our buffer's address in its own struct, so
`onScriptTerminate` calls `gearboxM.shutdown()` to put the original pointer back
- otherwise the vehicle would be left dereferencing freed memory. `restore()`
also runs on every vehicle change and on disable, and pool-checks the vehicle
with `doesVehicleExist` before touching it. All memory access is gated on
`MOONDEV`.

## Speedometer (speedo.lua)

An NFS-Underground-style gauge registered as a window like FastMap/MiniMap/
VehicleStorage/Wanted - draggable, pivoted, its open state persisted in
`windows.json`, its look in `speedo.json`. `/speedo` or the **Speedometer** bind
toggles it. One `ImDrawList` pass, no textures and no extra baked font, so it
scales to any Size and any UI scale: a 220-degree rev arc with its redline
stretch and numbered scale, a tapered needle, the digital speed readout, the
gear block, and the segmented shift lights that strobe on the limiter.

Telemetry comes from `gearbox.lua`, which refreshes it every tick **whether or
not the manual box is engaged** - so the needle works on the stock automatic
too.

**The rev model is `vel / gear.MaxVelocity`.** A gear's `MaxVelocity` is its
ratio expressed as a road speed (the speed at which it is wound out), so
dividing road speed by it gives engine speed directly: continuous over the whole
gear, exactly 1.0 at the limiter, and half-speed in a gear reads half revs. The
first cut instead mapped the gear's band `[prev.max, this.max]` onto
`[idle, redline]`, and in-game frames showed why that is wrong - a driver who
short-shifts sits *below* `prev.max` for the entire lower half of the gear, so
the needle clamped flat at idle and then leapt. 148 mph in top read idle; 170
read 5500.

Two cues hang off that: the **shift lights** and the **upshift arrow** over the
gear block, both gated on actually being in a driving gear - blipping the
throttle in neutral or with the clutch in used to light the whole strip red at a
standstill. Free revving is capped by `Gearbox.FreeRevCeiling` below the redline
for the same reason.

Speed itself comes from the `GET_CAR_SPEED` native, which is
`m_vecMoveSpeed.Magnitude() * 50` - i.e. m/s. `Speedo.SpeedFactor` scales that
for display: **4.80** (the default) is the scale SA speedometers conventionally
use, 3.60 is physically exact km/h, and mph is the factor divided by 1.609344
(4.80 -> 2.98, the usual pair). The gear-band maths divides the same native
value by 50 to get back to the per-frame unit the gear table is written in, so
the needle is unaffected by the display factor.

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
