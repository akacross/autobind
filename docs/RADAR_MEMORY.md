# Radar memory — the raw structs behind the map

`fastmap.lua` draws its map by reading GTA SA's own radar state out of
process memory through LuaJIT FFI, not through SA-MP APIs. This document
records the layouts, the addresses, how SA-MP populates them, and the
traps — several of which cost a full debugging session each and are not
discoverable from the struct definitions alone.

Everything here was checked against the
[gta-reversed](https://github.com/gta-reversed/gta-reversed) decompilation
(`source/game_sa/Radar.h`, `Radar.cpp`, `Checkpoint.h`, `3dMarker.cpp`,
`3dMarkers.cpp`, `RGBA.h`, `HudColours.cpp`) and confirmed against live
in-game dumps on Horizon Roleplay.

## Arrays and addresses

| What | Address | Extent | Notes |
|---|---|---|---|
| `CRadar::ms_RadarTrace` | `0xBA86F0` | 175 × `0x28` | The radar blips. **Hard cap of 175** |
| `CCheckpoints::m_aCheckPtArray` | `0xC7F158` | 32 × `0x38` | Race/tube/torus checkpoints |
| `C3dMarkers::m_aMarkerArray` | `0xC7DD58` | 32 × `0xA0` | World cylinders — **not read**, see below |
| `CHudColours::m_aColours` | `0xBAB22C` | 15 × `CRGBA` | Read live, never hardcoded |

The 175 is not a guess and cannot be raised: `0xBA86F0 + 175 × 0x28 ==
0xBAA248`, which is exactly where `vec2DRadarOrigin` begins. The array is
static data with the next symbol butted against it. The marker array
likewise ends exactly where the checkpoint array starts
(`0xC7DD58 + 32 × 0xA0 == 0xC7F158`).

**A 1000-player server therefore never shows 1000 blips**, on our map or on
the real radar. Game map icons, vehicle blips and player blips all share the
175 slots; the server prunes by marker distance long before it fills.
Observed load on a busy server: 53 of 175.

## `tRadarTrace` — 0x28 bytes

| Offset | Field | Type |
|---|---|---|
| `0x00` | `m_nColour` | `eBlipColour` (uint32) |
| `0x04` | `m_nEntityHandle` | uint32 |
| `0x08` | `m_vPosition` | `CVector` |
| `0x14` | `m_nCounter` | uint16 |
| `0x18` | `m_fSphereRadius` | float |
| `0x1C` | `m_nBlipSize` | uint16 |
| `0x20` | `m_pEntryExit` / `m_EntryExitPoolInd` | union, 4 bytes (win32) |
| `0x24` | `m_nBlipSprite` | `eRadarSprite` (int8) |
| `0x25` | `m_Flags1` | packed bitfield |
| `0x26` | `m_Flags2` | packed bitfield |
| `0x27` | — | padding |

### The two flag bytes

The C++ side is two mixed-type bitfield groups. They pack into one byte each
because MSVC merges adjacent bitfields of the **same-size** integral type, and
`bool` and `uint8` are both 1 byte — verified by compiling the struct with
`-mms-bitfields` and checking that a trailing sentinel lands at `0x27`.

`m_Flags1`

| Mask | Meaning |
|---|---|
| `0x01` | `BRIGHT` — selects the bright/dark variant of an enum colour |
| `0x02` | `TRACKING` — **the slot-is-live bit** |
| `0x04` | `SHORT_RANGE` |
| `0x08` | `FRIENDLY` |
| `0x10` | `BLIP_REMAIN` |
| `0x20` | `BLIP_FADE` — see the alpha rule below |
| `0xC0` | coord-blip appearance (`>> 6`) |

`m_Flags2`

| Mask | Shift | Meaning |
|---|---|---|
| `0x03` | 0 | `eBlipDisplay`: 0 neither, 1 marker-only, 2 blip-only, 3 both |
| `0x3C` | 2 | `eBlipType`: 1 car, 2 char, 3 object, 4 coord, 5 contact-point, 7 pickup, 8 airstrip |
| `0xC0` | 6 | appearance: 0 friend, 1 threat, 2 unk |

**Always gate on `TRACKING` first.** `ClearActualBlip` clears that bit but
leaves position, colour and size stale, so an untracked slot is full of a
previous blip's data. `CRadar::DrawBlips` skips them for the same reason.

**Display must be 2 or 3 to appear on the radar.** `DrawCoordBlip` returns
early otherwise — display 1 means "world marker only, no blip", and drawing
those puts squares on the map the real radar doesn't show.

## Colour resolution

Two stages, ported as `getRadarTraceColour` / `getTraceStaticColour`.

**Appearance wins first.** Appearance 1 forces blue, appearance 2 forces red,
and `m_nColour` is not consulted at all. Only appearance 0 reads the colour
field. Note the game hardcodes `friendly = false` on this path, so
`BLIP_COLOUR_THREAT` resolves to red here regardless of the trace's own
`FRIENDLY` bit.

**`m_nColour` 0–8 is an enum**, resolved through the HUD palette:

| Value | Bright | Dark |
|---|---|---|
| 0 `RED`, 5 `REDCOPY` | `HUD_RED` | `HUD_DARK_RED` |
| 1 `GREEN` | `HUD_GREEN` | `HUD_DARK_GREEN` |
| 2 `BLUE`, 6 `BLUECOPY` | `HUD_LIGHT_BLUE` | `HUD_BLUE` |
| 3 `WHITE` | `HUD_LIGHT_GRAY` | `HUD_DARK_GRAY` |
| 4 `YELLOW` | `HUD_CREAM` | `HUD_GOLD` |
| 7 `THREAT` | `HUD_RED` (friendly ⇒ `HUD_BLUE`) | — |
| 8 `DESTINATION` | `HUD_CREAM` — always | — |

`GetRadarTraceColour` ends in `default: return color;`, so **anything above 8
is a literal colour**, and the palette is read live from `0xBAB22C` rather
than hardcoded so a repainted HUD is picked up.

> **Literals are ABGR (`0xAABBGGRR`), not RGBA.** gta-reversed's
> `CRGBA(uint32)` ctor reads RGBA and pairs with `CRGBA::ToInt` — that is the
> game's convention for its *own* colours. SA-MP writes these values and uses
> the byte order you get from reinterpreting `{r,g,b,a}` on a little-endian
> machine, i.e. `CRGBA::ToIntABGR`, the one the header marks `[For ImGui]`.
> A red checkpoint stores `0x000003ED`, which is only red read this way:
> `(0xED, 0x03, 0x00)`. Read as RGBA it decodes to near-black and vanishes.

> **The stored alpha is usually a lie.** `DrawCoordBlip` passes
> `m_bBlipFade ? color.a : CalculateBlipAlpha(realDist)` — with `BLIP_FADE`
> clear the game *discards* the colour's alpha and fades by distance instead.
> SA-MP ships these with alpha `0`, so honouring it draws nothing. Distance
> fade is meaningless on a zoomed-out map, so `getTraceStaticColour`
> substitutes opaque whenever `BLIP_FADE` is clear.

## How SA-MP uses the array

SA-MP does **not** modify the struct — it cannot; the array is fixed-size
static data inside `gta_sa.exe`. It populates it through the game's own
`CRadar` functions and adds two conventions of its own.

**`m_nColour` holds the SA-MP player id on player blips.** Verified 10/10
across many frames against `sampGetPlayerIdByCharHandle`, including id 0. On
those blips the field is an identifier, not a colour — player 27 stores
literally `27`, which as a colour would be a near-invisible black.

| Blip | Type | Size | `m_vPosition` | Entity handle |
|---|---|---|---|---|
| Streamed player | 2 `BLIP_CHAR` | 3 | **garbage** | ped ref |
| Off-stream player | 4 `BLIP_COORD` | 2 | valid | 0 |
| Vehicle | 1 `BLIP_CAR` | 1 | **`0,0,0`** | vehicle ref |
| Game map icon | 4 / 5 | 1 | valid | 0 |

**Entity blips have no usable position.** `SetEntityBlip` never writes
`m_vPosition` — `SetCoordBlip` is the only writer in all of `Radar.cpp` — so
`BLIP_CAR` / `BLIP_CHAR` rows carry whatever the slot held before, observed as
`0,0,0`. They must be resolved through `m_nEntityHandle`, which is a CPools
**ref** (`(poolIndex << 8) | ref`, the same format MoonLoader uses), *not* a
raw index. We resolve these through the SA-MP APIs instead, which also give us
ids and names.

### Telling a checkpoint from a player marker

`m_nBlipSize` alone is **not** sufficient, and assuming it was caused a real
bug. `CRadar::SetCoordBlip` hardcodes size 1, so size 1 rules a trace *in* as a
game blip — but SA-MP uses several sizes and a checkpoint has been observed at
size 3, so size can never rule one *out*. The deciding test is whether
`m_nColour` resolves to a connected player:

```lua
local function traceIsPlayerMarker(icon)
    return icon.m_nBlipSize ~= GAME_BLIP_SIZE and isValidPlayerId(icon.m_nColour)
end
```

Both `fastmapIcons` and `fastmapPlayers` share this one predicate so they
cannot disagree about a trace. The failure it fixed: a size-3 checkpoint whose
`m_nColour` was 1005 got misfiled as a player, and `safeGetPlayerColor` — which
falls back to `0xFFFFFFFF` for an id it cannot resolve — drew it **white**.
White is the "unknown player" colour, not a colour-resolution failure.

Residual risk: a checkpoint whose packed colour happens to equal a connected
player id still collides. That needs `r ≤ 255, g = b = a = 0`, i.e. a dark
near-black red, so it is unlikely but not impossible.

### Sprite range

Icons are drawn for sprites **2–63** (`RADAR_SPRITE_MAP_HERE`, 3, excluded).
That is not arbitrary: `computeAtlasRect` on the 4096×128 / 64px / pad-2 atlas
yields exactly 62 cells with `first_id = 2`. `RADAR_SPRITE_TORENO` (64) has no
cell and is correctly skipped.

## `CCheckpoint` — 0x38 bytes

| Offset | Field | | Offset | Field |
|---|---|---|---|---|
| `0x00` | `m_Type` (uint16) | | `0x10` | `m_Pos` |
| `0x02` | `m_IsUsed` | | `0x1C` | `m_Fwd` |
| `0x03` | `m_RotFlag` | | `0x28` | `m_PulseFraction` |
| `0x04` | `m_ID` (int32) | | `0x2C` | `m_Size` |
| `0x08` | `m_Colour` (`CRGBA`) | | `0x30` | `m_DistToCam2D` |
| `0x0C` | `m_PulsePeriod` | | `0x34` | `m_MultiSize` |
| `0x0E` | `m_RotateRate` | | | |

`m_IsUsed` **is** a proper persistent liveness flag — set by
`CCheckpoints::PlaceMarker`, cleared by `MarkAsDeleted`, and the same test
`CCheckpoints::Render` uses. `m_Colour` is refreshed on every `PlaceMarker`
call, so it is always current.

## `C3dMarkers` — deliberately not read

The marker array holds the physical cylinders and tubes you walk into in the
world. It is **not radar content**, and the game's radar draws blips and
nothing else. Everything that owns a marker also owns a `BLIP_COORD` trace —
SA-MP creates both for a single checkpoint, at the same position — so drawing
markers as well stacked a second square on every checkpoint in a slightly
different red. The cdef, the `0xC7DD58` base and the `CMatrix` typedef have all
been removed.

Consequence: a 3d marker placed **without** an accompanying blip does not
appear on the map. If that ever needs to change, these are the traps:

- **`m_IsInUse` cannot detect a live marker.** It is a one-frame token:
  `PlaceMarker` sets it, `Update()` promotes it to `m_IsActive`, and
  `Render3dMarkers()` draws then clears *both* back to false. A mimgui
  EndScene hook runs after all of that, so **every live marker reads
  `m_IsInUse == false`** by the time a script looks. The durable test is
  `m_Atomic ~= nil and m_Type ~= 257` — `Render3dMarkers` calls
  `DeleteIfHasAtomic()` on anything not placed this frame, which nulls the
  atomic, zeroes `m_ID` and resets the type to `MARKER3D_NA`.
- **`m_Color.rgb` is written only by `AddMarker`**, on the creation path. The
  reuse path rewrites `m_Color.a` alone, as a distance fade, and
  `CCheckpoint::Render` hardcodes alpha 128 for tubes. That alpha is a 3D
  rendering artifact, meaningless for a flat map icon.
- **One id can occupy several slots at once.** `FindById` only matches slots
  with `m_IsInUse` clear, so a second `PlaceMarker` call for the same id inside
  one frame cannot find the slot it just filled and takes a fresh one. SA-MP's
  checkpoint was observed in three slots simultaneously.
- **`CMatrix` is RwMatrix-shaped.** Each 3-float vector is followed by a 4-byte
  filler word, so the vectors sit at `0x00/0x10/0x20/0x30`, *not* packed
  back-to-back. Total size is `0x48` either way, which is why a wrong layout
  did not break `st3dMarker`'s later fields — only the position read.

## Player visibility and alpha

`sampGetPlayerColor` returns `0xAARRGGBB` — alpha in the **top** byte, and it
is the server's visibility control. On a roleplay server it sits at `00` for
ordinary players and is only raised for ones the server wants on the map (most
wanted, hunted, turf participants). `renderPlayer`'s `a > 0` test is what keeps
everyone else off it.

**Never force that alpha opaque** — doing so takes visibility away from the
server and hands it to us. A whole-table dump reading `hi=00` for every player
is the *expected* state, not evidence the field is broken.

Off-stream players are read from the trace array rather than
`sampev.onMarkersSync`, so the map needs no SA-MP event handler to have fired.

## Verifying layout changes

Two harnesses were used and are worth recreating if these cdefs are touched.
Host LuaJIT is 64-bit while the game is win32, so pointers must be rewritten to
`uint32_t` to reproduce ILP32 offsets.

1. **Struct probe** — slice the live `ffi.cdef` block out of `fastmap.lua`,
   `ffi.cdef` it, then assert every `ffi.offsetof` / `ffi.sizeof` against the
   `VALIDATE_SIZE` values in the reversed headers. Also assert the array
   extents above; they cross-check each other.
2. **Colour probe** — extract the colour helpers with `loadstring` +
   `setfenv`, stub `hudColours` with the palette from `HudColours.cpp`, and
   assert every `eBlipColour` branch plus the ABGR passthrough. Testing the
   *real* functions rather than a reimplementation is the point — a
   reimplementation only tells you what should happen.

Both passed clean (25 layout assertions, 28 colour assertions) as of this
document.
