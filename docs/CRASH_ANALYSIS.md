# Crash Analysis - HQ Dispatch Broadcast Null-Pointer

Analysis of three SA-MP 0.3.7 client crash reports (`crash.txt`, `crash 2.txt`,
`crash 3.txt`, from `/mnt/data/Downloads/`). All three are **the same crash**.

> **Two further, unrelated crash families are tracked at the bottom of this
> file** - "## Crash #6" (render-time fault, module `0x03F20000`) and
> "## Crash #7 + #8" (render/D3D fault in a large `0x78xxxxxx` module,
> first seen via `/ab testchat debug bodyguard`, and now on a plain **`/q`
> quit** - dump #9, which a real module list (2026-07-31) pins to
> **`d3dx9_43.dll` = MoonLoader's D3DX renderer**, faulting as the DXVK device
> tears down under Wine/Linux - not DXVK d3d9.dll, not a vendor driver, not a
> testchat artifact). Neither is part of the HQ-dispatch family
> below; each is a distinct signature and failure mode. See each section for
> status: **#6 is now LIKELY RESOLVED** (2026-07-24, HUD/font rendering
> reworked); **#7 + #8 + #9 remain OPEN** (fault in MoonLoader's D3DX layer during
> `/q` device teardown - see the dump #9 update). A **fourth family** - open.mp
> `omp-client.dll` `__fastfail` at spawn - is tracked as "## Crash #10".

## b30 hardening - a real latent bug, but attribution now IN DOUBT

> **UPDATE (b31 client still crashed - see the "Post-fix report" section):** the
> `-1 -> sampGetPlayerColor` bug described here was real and worth fixing, but a
> client on b31 (which carries these guards) still hit the identical crash, so
> this was **probably not the crash that was actually reported**. Treat the
> section below as "a latent bug b30 fixed," not "the resolved root cause."

**The latent bug b30 fixed:** autobind's `chat.lua` fed an **invalid player id
(`-1`)** into `sampGetPlayerColor`. `sampGetPlayerIdByNickname`
(lib/akacross/functions.lua:212) returns `-1` when the named player isn't
streamed - and faction/HQ dispatch lines name exactly those players. `-1` is
**truthy in Lua**, so guards like `if playerId then` let it through; SF.lua's
`sampGetPlayerColor(-1)` -> `sampIsPlayerConnected(-1)` ->
`playerpool():IsConnected(-1)` indexes the player pool at `[-1]`, reads a
garbage "connected" byte, `GetPlayer(-1)` returns a wild pointer, and its
method call faults - the null-`this` (`ECX=0`) `__thiscall` seen in all three
dumps. The `0x...C713` module is **lua51.dll** (offset `0x4C713`, the generic
"native called from Lua faulted" return site - same offset as the b7 camera
and autologin-terminate crashes). Regular chat names the streamed *speaker*
(valid id), which is why only dispatch/HQ lines were fatal.

**Fix (b30):** a validated chokepoint in `utils.lua`
(`isValidPlayerId`/`resolvePlayerId`/`safeGetPlayerColor`) routes every
nickname->id->native chain; `chat.lua`/`wanted.lua` normalize `-1`->nil and
guard the pool natives; SF.lua `sampIsPlayerConnected` bounds-checks the id at
the source. See the b30 CHANGELOG entry.

## Post-fix report - `crash 5.txt` (stale client, not a regression)

A 4th dump (`crash 5.txt`) arrived **after** the fix and is the **identical
crash**: exception `0x71C4C713` (same `...C713` = lua51.dll `0x4C713`, shifted
`+0x7A0000` from report 1 with every sibling stack address shifting by the same
delta), `EAX/ECX/ESI` all zero (null `this`), blue `0x2641FE00` at `+010C`, and
the trigger string:

> "HQ: Suspect: {D8D8D8}Nik Kinseb{2641FE} - Crime: {D8D8D8}Attempted Murder [H..."

**The producing client was on b31** (confirmed by the author - b31 was the
build handed to that user). b31 already carries every b30/b31 guard, so the
earlier "stale pre-b30 client" reading is **WRONG**, and - more importantly -
so is b30's root-cause attribution. See below.

**Why the b30 color-path theory does NOT explain this crash:** the b31
autobind-side guards already neutralise the `sampGetPlayerColor` path *without
needing the SF.lua patch*:

1. `chat.lua` - the `^HQ:%s*Suspect:` handler resolves the suspect via
   `resolvePlayerId`, which returns **nil** (never `-1`) for a not-found name.
2. `wanted.lua` - `safeGetPlayerColor(entry.id)` / `isValidPlayerId(entry.id)`
   short-circuit on `nil` *before* any native (`nil` fails the
   `type(id)=='number'` test - `sampIsPlayerConnected` is never reached).

So if the reported crash were the id->`sampGetPlayerColor` path, **a b31 client
could not hit it.** It did. Therefore b30 fixed a real latent bug (a bad `-1`
into the pool) but that was **most likely never the crash actually reported**.

**Leading refined theory - the name-resolution loop (unguarded in b31):** every
crashing category (backup + HQ-Suspect) calls `resolvePlayerId(name)` ->
`sampGetPlayerIdByNickname` (`akacross/functions.lua:212`), which loops the
**whole player pool** calling `sampGetPlayerNickname(i)` for each connected id.
`sampGetPlayerNickname` (`SFlua/player.lua`) runs
`netgame.RefNetGame():UpdatePlayers()` and `ffi.string(playerpool():GetName(i))`
- a chain of `__thiscall`s plus a raw `ffi.string` on a returned pointer, with
**no null guard**. A dispatch name is usually not matched, so the loop runs to
**completion** (max exposure); a normal chat speaker is found early (min
exposure). That fits "only dispatch/HQ lines, deterministic" and the null-`this`
(`ECX=0`) `__thiscall` signature better than the color path did. This is a
*theory*, not a confirmed cause.

## ISOLATION TEST DONE (2026-07-18) - CONFIRMED autobind's HRP message table

The author ran the definitive test: **commented out the HRP `onServerMessage`
handler table in `chat.lua`**, gave that build to the crashing user, and they
played for an extended session **with no crash**. So the crash is in autobind's
HRP chat-message handling - not another plugin, not the SF.lua layer in the
abstract, but the code that runs when those handlers process a server line.

**What this confirms and what it doesn't:**
- Confirmed: the fault is reached *through* an HRP handler's work. The handlers
  overwhelmingly funnel into `resolvePlayerId` -> `sampGetPlayerIdByNickname`'s
  full-pool scan (the native chain b34 guards) and, before b30, the
  `sampGetPlayerColor` path (already guarded). b34's null-guards on
  `sampGetPlayerNickname`/`sampIsPlayerConnected` are therefore a **targeted**
  fix, not a guess.
- NOT yet confirmed: that b34/b35 (guards ON, handlers RE-ENABLED) stops it for
  that user. The isolation test ran with the handlers OFF entirely.

**Validation still owed:** give that user a **b34+ build with the handlers
enabled** and confirm no crash. If it still crashes with the guards on, narrow
within the table - bisect the handler group (backup vs APB vs radio), then stop
calling the full-pool `resolvePlayerId` on unstreamed dispatch names at all
(the handlers only need the id for display; they can show the name without it).

## Original verdict (superseded - kept for the diagnostic trail)

A third-party DLL dereferences a null object pointer every time a faction/HQ
dispatch broadcast arrives. Deterministic and reproducible (3-for-3 on
HQ radio lines), not random memory corruption. Not a crash in `samp.dll` or
`gta_sa.exe`. (This framing was correct that the fault is in native code - the
native being autobind-invoked `sampGetPlayerColor` with a bad argument.)

## Why all three are the same crash

The exception address changes between runs only because Windows loads the DLL at
a different base each session (ASLR). The *offset within the module* is identical,
and every other address from that module on the stack shifts by the same delta.

| Report | Exception addr | delta vs report 1 | Trigger string |
|---|---|---|---|
| `crash.txt`   | `0x714AC713` | - (base) | "Basit Uchiha is requesting immediate backup at Little Mexico" |
| `crash 2.txt` | `0x71D8C713` | `+0x8E0000` | "Raymond Rockwell is requesting immediate backup at Verdant Bluffs." |
| `crash 3.txt` | `0x729AC713` | `+0x500000` | "HQ: Suspect: {D8D8D8}Leon J Bronx{2641FE} - Crime: {D8D8D8}Possession of controlled substances" |

Corroborating constants across all three dumps:

- Crash instruction is always at module offset `...C713`; sibling return
  addresses (`...4280D`, `...643 60`, `...673EB`, etc.) shift by the same delta.
- A second module appears all over the stack (`0x6CB0xxxx` / `0x6CB7xxxx` /
  `0x6D5Fxxxx`) and shifts consistently too - likely the plugin loader/runtime
  the crashing DLL sits under.
- Same `gta_sa.exe` return address `0x006C62AD` in every dump.
- `SCM Op: 0x685` and `Game Version: US 1.0` identical throughout (game version
  is correct - not the problem).

## Failure mode

`EAX`, `ECX`, `ESI` are all `0x00000000` at the crash site in all three dumps.
A null `ECX` at the faulting instruction is the classic `__thiscall` signature of
**calling a method on a null `this` pointer** - i.e. the code tried to use an
object that didn't exist.

## Trigger

The faulting code runs while a **police/faction HQ dispatch broadcast** is being
processed. On the stack, just past a color + length prefix, sits the message text:

- Reports 1 & 2: `"<name> is requesting immediate backup at <location>"`
- Report 3: `"HQ: Suspect: {color}<name>{color} - Crime: {color}<offense>"`

Notes that narrow the trigger:

- The constant `0x2641FE00` occupies the same stack slot (`+010C`, immediately
  before the length-prefixed string) in **all three** dumps. `2641FE` is a blue
  color - almost certainly the message color of these HQ lines. Consistent with a
  chat-entry struct being processed: `{color}{length}{text}`.
- Embedded `{RRGGBB}` codes are **not** the trigger - reports 1 & 2 have none and
  still crash; report 3 has several. The common factor is the **message category**
  (blue HQ/faction dispatch lines), not the formatting.
- Regular chat evidently flows through fine, or this client would crash
  constantly. Only the dispatch/HQ category is fatal.

## Limitation of these reports

This crash-report format has **no loaded-module list**, so the DLL owning
`0x71xxxxxx` / `0x72xxxxxx` cannot be named from these files alone. To pin it
down, get a report variant that dumps modules, or map the crash address to a base
in a live session.

## Relevance to autobind

Autobind hooks **`sampev.onServerMessage`** in `lib/autobind/chat.lua`, and its
HRP/LRP handler tables are built specifically to match faction/dispatch chat -
the same message class that triggers this crash. That makes autobind a plausible
suspect *by category*, even though:

- These are **native-DLL** crashes. A pure-Lua MoonLoader script does not fault
  at these addresses directly - but a bad return/argument from Lua back into
  samp/moonloader, or an interaction with another plugin, can surface as one.
- The crashing module has not been identified, so this is **not** a confirmed
  autobind bug.

Concrete things to check in autobind's dispatch handling before blaming another
mod:

- Any handler in `chat.lua` that fires on backup/HQ lines and then touches a
  game/samp object that may be null (blip/marker/3D-text/textdraw/sound for the
  dispatch location, or a player/ped that isn't streamed in).
- Pattern matches on these blue HQ lines that assume a capture group exists and
  then index it without a nil guard.

## How to fix / bisect

1. **Reproduce cheaply:** stand anywhere on the server and wait for any HQ line
   ("requesting immediate backup" / "HQ: Suspect:"). It crashes 3-for-3, so a
   fix is fast to test.
2. **Isolate autobind:** disable autobind (or just its `onServerMessage`
   handling) and see whether HQ lines still crash the client. If they stop, the
   bug is in autobind's dispatch path; if they still crash, autobind is cleared
   and it's another plugin.
3. **If not autobind:** strip the client's other chat/dispatch-related mods
   (CLEO, `.asi`, SAMPFUNCS addons - anything that reacts to backup/dispatch
   broadcasts) until the HQ lines stop crashing, or get a module-list crash dump
   to name the DLL at the faulting address directly.

---

## Crash #6 (`crash 6.txt`) - SEPARATE crash family, render-time fault (LIKELY RESOLVED)

> **UPDATE (2026-07-24): likely resolved.** The author reworked the HUD/font
> rendering code and reports the fault "seems okay" - no recurrence since.
> Treat as resolved-pending-confirmation; reopen if it returns. The original
> analysis below is retained for the diagnostic trail.

A single dump (`crash 6.txt`, committed 2026-07-19 in `132e216` alongside the
hud `0.2.1` change). It is **not** the HQ-dispatch null-pointer above - different
faulting module, non-null registers, and a rendering-path signature. Undiagnosed
and lower-confidence than the family above (one dump, no repro steps, no
confirmed trigger string).

**Raw signature**

| Field | Value |
|---|---|
| Exception addr | `0x03F2F6E3` |
| Module base | `0x03F20000` -> **offset `0x0000F6E3`** |
| SCM Op | `0x160` |
| LastRendObj | `19095` (populated) |
| Registers | `EAX 0x12`, `EBX/ECX 0x4CA`, `EDX 0x383BB228`, `ESI 0x730EFE60`, `EDI 0x01D49B58` - **none null** |

**Why this is NOT the HQ-dispatch family (crashes 1-5):**

1. Every dump in that family faulted at **lua51.dll offset `0x4C713`** (the
   generic "native called from Lua faulted" return site). Crash #6 faults at
   **offset `0x0000F6E3` in a different module** (`0x03F20000`).
2. That family's defining register state was `EAX/ECX/ESI = 0` - the null-`this`
   `__thiscall` signature. Crash #6 has **all registers non-null**, so it is not
   a method call on a null object at all.
3. Different `SCM Op` (`0x160` vs `0x685`) and `LastRendObj` is set - the game was
   mid-render when it faulted, not mid chat-message handling.

**What it looks like instead - a render-time fault:**

- `LastRendObj = 19095` plus **gta_sa.exe font/print return addresses** on the
  stack (`0x0053DFE2`, `0x0053EAA6`, `0x0053EAC4`, `0x0053ECC2` - the CFont/print
  region), two **screen-coordinate floats** (`0x442AC000` = 682.0,
  `0x43C00000` = 384.0), Windows **GDI/user32** frames (`0x768xxxxx`,
  `0x76F0xxxx`, `0x751E101C`), and a consistent **`0x730xxxxx` runtime module**
  (`ESI` + a long run of `0x7306xxxx`/`0x730Bxxxx`/`0x730Cxxxx` return addresses).
- Taken together the fault is on the **text/HUD rendering path** - drawing font
  text at ~`(682, 384)` - not on a Lua->native player-lookup chain.

**Relation to the FactionBadge `0.2.1` change (the reason it was committed here):**

The hud change (`lib/autobind/hud.lua:92`) swapped the local-ped badge color from
the validated chokepoint back to the raw native:

```lua
-- before: colors.changeAlpha(safeGetPlayerColor(playerId), 0)
-- after:  colors.changeAlpha(sampGetPlayerColor(playerId), 0)   -- "local ped, should be safe"
```

The "should be safe" comment is **mechanically correct**, and the swap is an
**unlikely cause** of crash #6:

- For the local ped, `sampGetPlayerIdByCharHandle(ped)` returns the local
  player's **own id**, which is valid and connected. `safeGetPlayerColor`
  (`utils.lua:40`) would pass `isValidPlayerId` and call `sampGetPlayerColor(id)`
  with **the same id**. The two paths are behaviorally identical here - the swap
  does **not** reintroduce the out-of-range `[-1]` pool read the chokepoint
  exists to prevent (that bug needs a *nickname->-1* input, which this path never
  produces).
- Even a garbage color value cannot crash the renderer on this line:
  `string.format("{%06x}%s", playerColor, badges)` masks the color to 6 hex
  digits and `factions.badges[playerColor]` is a plain table lookup.

So the link to crash #6 is **temporal** (the crash file was committed in the same
commit as the hud change), **not established as causal**. Reverting the swap is
low-value for this crash; it neither reintroduces a known bug nor is likely to
fix crash #6.

**What's actually unresolved / next steps:**

- **Name the `0x03F20000` module.** Like the family above, this dump format has
  **no loaded-module list**, so the faulting DLL can't be named from the file
  alone. Map the address to a base in a live session, or get a module-list dump.
  Candidates given the render context: `moonloader.asi` or a d3d/font layer.
- Treat it as a **HUD text-draw crash in general**, not FactionBadge-specific -
  any element `textFunc` feeding the font renderer is in scope.
- If it recurs / becomes reproducible: bisect by toggling HUD elements, and check
  whether it only happens in **Faction mode** (FactionBadge visible) or
  independently of it.

---

## Crash #7 + #8 (same crash) - THIRD family, render/D3D fault, NOW REPRODUCIBLE

Two pasted dumps (2026-07-22). They are **the same crash**, and the second one
came with a **reproduction trigger**, which promotes this from "one-off" to a
tracked, reproducible bug. Still not the HQ-dispatch family and not Crash #6's
module - a distinct third signature, faulting in a large `0x78xxxxxx` module on
the render/Direct3D side.

**Reproduction (from the author):** typing **`/ab testchat debug bodyguard`**.

**The two dumps are the same crash**

| Field | Dump #7 | Dump #8 |
|---|---|---|
| Exception addr | `0x78A277F1` | `0x78A277D6` (27 bytes earlier, **same function**) |
| Reported base | `0x02B20000` | `0x02B20000` |
| SCM Op / LastRendObj | `0x160` / `0` | `0x160` / `0` |
| `EBP` (context ptr) | `0x051B01C0` | `0x051B01C0` (identical) |
| `ESI = EDI` | `0x16F2BC08` | `0x16ED9D00` (both a `0x16Exxxxx` heap block) |
| `+0000` stack | `0xFFFFD8F0` (-10000) | `0xFFFFD8F0` (-10000) |
| `EAX` / `EDX` | `0x44848BC2` / `0x3F2AAAAB` | `0x00000078` / `0x00000000` |

The `0x78xxxxxx` return-address chain is **byte-for-byte the same** across both
dumps (`0x78A69325`, `0x78A2280D`, `0x78A35A1A`, `0x78A44360`, `0x78A47AFB`,
`0x78A6B96F`, `0x78CE9472`, `0x78E59E19`, `0x78EBC510`, ...), the module base did
**not** shift between them (fixed / non-ASLR load), and `EBP` is the *same*
`0x051B01C0` - a stable render object. This is one deterministic fault.

> **Correction to the earlier single-dump read:** dump #7's `EDX = 2/3` and
> `EAX ~ 1060.4` floats were **over-fitted** - dump #8 has `EDX = 0` and
> `EAX = 0x78` in the same registers, so those were per-call values, not a
> signature. The stable signature is the **module + call chain + `EBP 0x051B01C0`
> + the `0xFFFFD8F0` (-10000) parameter**, not specific float constants.

**Why it's still its own family (not #1-5, not #6):**

1. The exception (`0x78A2xxxx`) sits ~`0x76000000` **above** the reported base
   `0x02B20000`; SA-MP couldn't attribute it, so the fault is in a module the game
   doesn't track. (#6 faulted *inside* its reported module.)
2. One large `0x78xxxxxx` module (~5 MB span, `0x78A22xxx`->`0x78EBC510`) owns the
   whole chain - driver-sized, not gta_sa / samp / lua51 / moonloader. Consistent
   with a **D3D user-mode display driver** (`nvd3dum`/`nvwgf2um`/`atiumd*`) or
   `d3d9.dll`.
3. All registers non-null -> **not** the null-`this` `__thiscall` signature of
   crashes 1-5. No null-id / pool path is involved, so the `safeGetPlayerColor`
   chokepoint is irrelevant here.

**The trigger path (what `/ab testchat debug bodyguard` actually does):**

`commands.lua:1063` (`testchat`) -> `chat.lua` `runChatTest({filter="bodyguard",
debug=true})` (`chat.lua:2421`). It:

1. Picks the two nearest streamed players (`getReplayPlayers`) and substitutes
   their real names into the test lines.
2. Filters the test set to the **"Bodyguard / vest" group** (`chat.lua:1840`,
   ~11 lines + edge variants).
3. On a **background coroutine** (`safeThread` + `wait(50ms)` per line), for each
   line: dispatches it through the real HRP handlers (`testDispatch` - **their
   side-effects run**) and echoes the result to SA-MP chat via
   `sampAddChatMessage`. In **`debug` mode it also emits a second diagnostic line
   per test line** (`formattedAddChatMessage` -> `chatMessageTemp` ->
   `sampAddChatMessage`, autobind.lua:1211). So debug mode roughly **doubles** the
   chat-insertion rate.

Net effect: a burst of ~20+ `sampAddChatMessage` calls at 50 ms spacing from a
coroutine, each rendered by the game's chat/font path into Direct3D. The fault
lands in that render/driver module - i.e. **flooding the chat renderer**, not a
logic bug in a specific bodyguard handler. Dump #7 (no command given) hitting the
identical fault during normal play fits the same "render-side, reachable under
load" reading - the testchat replay is just a fast, reliable way to reach it.

**Bisection plan (now that it reproduces - do these in order):**

1. **`/ab testchat replay bodyguard`** (no `debug`). If it does **not** crash, the
   debug-only extra diagnostic line (~2x chat volume) is implicated -> a
   chat-flood / render-throughput problem, not any handler. If it still crashes,
   volume alone is enough.
2. **Narrow the filter to one line** (e.g. `/ab testchat debug offered`, or use
   `/ab testchat list` for group/handler names). If every single line is safe but
   the full group crashes, it's **volume/timing** (render), not a specific line.
3. **Slow the replay down** (raise `delayMs` from 50 in `runChatTest`, or test
   with a larger delay). If a slower replay doesn't crash, it's a
   throughput/re-entrancy issue rendering chat from the coroutine -> the fix is to
   throttle / batch the test output (and possibly gameplay chat bursts too).
4. **Name the `0x78xxxxxx` module** - module-list crash dump or live address->base
   map. If it's a GPU driver DLL, also **update the client's graphics driver** and
   retest; faults in this range often move/resolve on a driver update.

**Severity / exposure:** the reproduction is a **debug/testing command**
(`testchat`), so normal players don't hit *that* path - but dump #7 shows the
same fault also occurs in ordinary play under chat load, so this is a real
render-side fragility, not purely a test-harness artifact. The `testchat` code
lives in the **uncommitted** `chat.lua` / `commands.lua` changes (large WIP
diff), so this is new code still under development.

### Dump #9 (2026-07-29) - same fault on a plain `/q` quit; now looks GPU-driver-side, not testchat-specific

A third dump in this family, pasted 2026-07-29. Trigger this time was **typing
`/q` to quit** - *not* `testchat`, *not* any chat replay. It is the **same fault
as dumps #7/#8**, and the caller chain (which the earlier dumps didn't capture)
reframes the whole theory.

**Byte-for-byte the same fault as #7:**

| Marker | Dump #9 | Dump #7 |
|---|---|---|
| Exception addr | `0x78A277F1` | `0x78A277F1` (identical, no ASLR shift) |
| `EBP` (render ctx) | `0x051B01C0` | `0x051B01C0` (identical) |
| `+0000` param | `0xFFFFD8F0` (-10000) | `0xFFFFD8F0` (-10000) |
| Call chain | `0x78A69325 / 0x78A2280D / 0x78A44360 / 0x78A47AFB / 0x78A61952 / 0x78A692F0 ...` | same |
| `ESI = EDI` | `0x0B796178` (a `0x0B79xxxx` heap block) | `0x16F2BC08` (per-moment) |
| SCM Op / LastRendObj | `0x215` / `984` | `0x160` / `0` (per-moment) |

Same instruction, same fixed non-ASLR base, same render context, same `-10000`
parameter - three separate crashes now land on the identical address, so this is
one machine hitting one deterministic driver fault.

**NEW - the caller chain (dumps #7/#8 didn't show it):**

- `+0224 -> 0x0053EB17` - **gta_sa.exe CFont / 2D-text** region.
- `+0228 / +022C -> 0x44700000, 0x44070000` - floats **960.0, 540.0** = **dead
  center of a 1920x1080 screen**.
- `+01F0 -> 0x02BD3A4D` - **samp.dll + 0xB3A4D** (SA-MP's own textdraw/chat
  rendering; `Base 0x02B20000` is samp.dll).

Higher on the stack sit **gta_sa.exe CFont** (`0x0053EB17`), **samp.dll**
(`0x02BD3A4D`), and the floats **960.0, 540.0** (screen center) - a
2D-text-at-center signature like **Crash #6**. The first read took this as
"samp textdraw -> driver." **The module list below corrects it:** those are
higher/residual frames; the *faulting PC* is in MoonLoader's D3DX renderer, not
samp and not the driver.

**CORRECTED (2026-07-31) - a real module list arrived and overturns BOTH earlier
reads.** `sampcmd.log` (2026-07-31 session) finally lists every loaded module with
its base - the thing every crash dump above lacked. It kills both prior
attributions of the fault at `0x78A277F1`:

- **DXVK `d3d9.dll` loads at `0x79c20000`** (7.79 MB, up to `0x7A38E000`) - a clean
  fit for its file size, and **~11 MB away from the fault**. So the fault is *not*
  in DXVK d3d9.dll (the earlier "confirmed DXVK, matched by size" was a
  coincidence), and not a Windows vendor driver (there is none here - it's
  Wine/Vulkan).
- **The "~10.8 MB single module" premise was the whole error.** On this Wine setup
  `0x78xxxxxx`-`0x79xxxxxx` is a **dense stack of ~30 small modules** packed
  `0x20000`-`0x60000` apart (ASIs, `.cleo` plugins, `d3dx9_43`, `lua51`,
  `MoonLoader.asi`). A normal call chain threads through a dozen of them and
  *looks* like one big module. It isn't.
- **On the real layout, the fault + its entire immediate caller cluster land in
  `d3dx9_43.dll` @ `0x78860000`** (`0x78A277F1`..`0x78A692F0` = offsets
  `0x1C77F1`-`0x2092F0`) = **MoonLoader's Direct3D 9 / D3DX font+sprite renderer**
  (every `render*` API routes through it). Frames just above map into
  **`crashes.asi`** (the crash-handler ASI, expected on a crashing stack) and
  `CLEO.asi`.

So the `/q` fault is a **MoonLoader D3DX-render fault**: a `render*` call
rasterizing into `d3dx9_43.dll`, which sits on top of DXVK `d3d9.dll` ->
winevulkan -> the NVIDIA Vulkan driver. DXVK / device teardown is still a plausible
**trigger** (D3DX draws while the device is released on `/q`), but the faulting PC
is the **D3DX layer**, not DXVK, not a GPU driver. (`ECX = 0xF5F5F5F6` /
`EAX = 0xC7FFFFFE` still read like a dereference through freed/relocated memory -
consistent with drawing against a resource freed during teardown.)

**Who draws through D3DX at quit?** Any MoonLoader `render*` call. autobind's HUD
uses `renderFontDrawText` (hud.lua:182) - but the clean-unload log (below) shows
autobind terminated *before* this dump, so it was not autobind's live render; that
points at another loaded script's D3DX draw (or MoonLoader.asi's own) firing during
the teardown frame. **carbCrosshair renders via mimgui / `cimguidx9.dll`** (a
different backend), so it is *not* on this path - though its per-frame ffi ped reads
were separately gated on terminate/no-ped (2026-07-31, carbCrosshair.lua:766-819).

**DXVK-config angle (now a *trigger* theory, not the fault site).** `dxvk.conf`
enables `dxvk.enableMemoryDefrag`, `dxvk.enableAsync` (gplasync,
`numCompilerThreads = 0`), and `dxvk.allowFse` - background work that can perturb
the device mid-draw or during the `/q` fullscreen/device teardown. Cheap to rule
out, and GTA SA gains ~nothing from async/defrag, but they no longer explain the
fault *location* (that's D3DX). GPU/driver context: **NVIDIA RTX 3070**, driver
**610.43.03** (a beta branch), DXVK **`v3.0-gplasync`** on Wine 11.0 (CachyOS).

**autobind is exonerated by the log.** `moonloader.log` for this quit shows a
**clean unload** immediately before the dump: `Textures released` ->
`Downloads uninitialized` -> `Commands Unregistered` -> `Configs saved` ->
`Script terminated. (02358DEC)`. That logged script pointer `02358DEC` is the
same value sitting at `+0140`/`+0164` on the crash stack, tying the log to this
dump. `onScriptTerminate` (autobind.lua:2228) ran to completion - autobind's Lua
did not fault, and it terminated *before* the crash. (With the corrected fault site
- d3dx9_43, MoonLoader's own renderer - "moonloader frames on the stack" no longer
rules autobind in or out; the exoneration now rests purely on the clean,
fully-logged unload. The `02358DEC` on the stack is residual teardown data, not a
live autobind call frame.)

**What this changes:**

- The earlier **"chat-flood from the `testchat` coroutine"** reading is
  **over-fit**. A `/q` quit involves no replay and no burst, yet hits the exact
  same fault. The stable common factor is **SA-MP/game text rasterized into a
  flaky GPU driver**, reachable on an ordinary quit - not the testchat harness.
- Severity is higher than "debug command only": a normal player quitting can hit
  this.

**Next steps (revised for the DXVK/Linux reality, in order):**

0. **Gate MoonLoader render callbacks on terminate / no-ped** (highest leverage now
   the fault is D3DX, not DXVK). Every `render*` / `imgui.OnFrame` user should bail
   once its `onScriptTerminate` fires and when there is no valid ped, so nothing
   draws while the device is released on `/q`. Done for carbCrosshair (2026-07-31).

   **The terminate half is now done everywhere it is ours to do (2026-08-20).**
   The audit this step asked for was run as a one-command survey over every
   script in the root that draws, and the answer was that carbCrosshair was the
   *only* one gated - autobind included, with 12 draw sites. Eight scripts got
   the gate:

   | Script | Entry points gated |
   |---|---|
   | `autobind` | OnFrame + the real `onD3DPresent` + the bootstrap `onD3DPresent` |
   | `fastmap` | OnFrame + `onD3DPresent` |
   | `autofps` | `frameActive()` (covers both frames) + `onD3DPresent` |
   | `autologin` | OnFrame (folded into the existing `window[0]` condition) |
   | `wanted`, `badge`, `driving`, `reports` | OnFrame |

   The pattern is carbCrosshair's, three parts: a file-local `terminating`
   flag beside the script refs, `not terminating` in the OnFrame condition (or
   an early `if terminating then return end` in `onD3DPresent`), and the flag
   set as the **first** statement in `onScriptTerminate` - before any teardown
   step, because every one of them can yield or fault and the renderer must not
   still be drawing while it does.

   **The flag must be a true upvalue.** Check it: `luajit -bl <script> | grep
   'G\(GET\|SET\).*"terminating"'` must print nothing. A `terminating` that
   resolved as a global would read nil in the condition, gate nothing, and look
   exactly like a working fix.

   Autobind's HUD is covered transitively rather than per-call: `drawElements`
   and `dragElements` run inside `d3dPresentTick`, reached only through the
   gated `onD3DPresent`, and the bootstrap `renderFontDrawText` calls sit inside
   `drawBootstrapWindow`, reached only through the gated bootstrap handler.

   **Two scripts deliberately not gated.** `admintools` is a protected build
   (SHARED_RUNTIME.md section 3.3) - not ours to edit. `VehicleExplosionTimer`
   is in no MANIFEST table, has no author header, and draws with
   `renderFontDrawText` inside a `main()` loop with no `onScriptTerminate` at
   all; it is exposed on `/q`, but gating it means adding a terminate handler to
   an unowned 28-line script. Both are open.

   **The no-ped half was NOT applied, and that is a judgement call, not an
   oversight.** carbCrosshair bails on `not doesCharExist(PLAYER_PED)` because a
   crosshair without a ped is meaningless. That does not generalise: `wanted`'s
   overlay draws a suspect list that needs no ped and already runs
   `guards = {spawned = false}`, so a blanket no-ped bail would suppress
   overlays in states they are wanted in. Apply it per script, where the
   renderer actually reads ped data.

   **Still unverified against the crash itself.** This is the documented step 0
   applied as specified, not a confirmed fix - the fault has never been
   reproduced on demand, so nothing here proves it stops. Steps 1-2 and a real
   `/q` are what would.
1. **Edit `dxvk.conf`:** set `dxvk.enableMemoryDefrag = false` and
   `dxvk.enableAsync = false`, then hammer `/q` quit **and** normal play (dump #7
   hit mid-game, not just on quit). Both are all-downside for GTA SA; if the crash
   stops, re-enable them one at a time to identify which one it was.
2. **If it persists:** `dxvk.allowFse = false` (borderless/windowed) to remove the
   fullscreen-exclusive teardown race on `/q`.
3. **Get DXVK's own log** - there is currently no `d3d9.log` (DXVK file logging is
   off). Run with `DXVK_LOG_LEVEL=info` (or `debug`) / set `DXVK_LOG_PATH`; the log
   names the last Vulkan operations and usually the failing call - the
   highest-signal lead, and what a DXVK/gplasync bug report needs.
4. **Swap the build:** test **stock upstream DXVK** (not gplasync). If the crash
   vanishes, it's the fork's async/GPL code; if it persists, it's core DXVK or the
   driver/Wine layer.
5. **Driver/Wine:** `610.43.03` is a beta branch - a stable NVIDIA driver (and/or
   a different Proton/Wine build) is worth a try, but lower priority since the
   fault PC is in the D3DX / MoonLoader layer, not the driver.

---

## Crash #10 (`sampcmd.log`, 2026-07-31) - FOURTH family, open.mp client `__fastfail` at spawn

A launcher/monitor dump (`sampcmd 2.1.0`, which injects `samp.dll` + `omp-client.dll`
into `gta_sa.exe` and watches it with a gdb-lite debugger). Distinct from every
family above: different module, different fault class, different timing. This dump
also carried the **full loaded-module list** that corrected Crash #9.

**Raw signature**

| Field | Value |
|---|---|
| Fault | `0xC0000409` **STACK_BUFFER_OVERRUN / `__fastfail`** |
| Faulting PC | **`omp-client.dll+0xC463E`** (= `0x793A463E`, inside `omp-client.dll` @ `0x792e0000`, 1.88 MB) |
| When | **19.6 s after launch**, at spawn-in |
| Server | `127.0.0.1:7777` (localhost), Horizon Roleplay |
| Env | Wine 11.0 (CachyOS), Proton-cachyos-slr; SA-MP 0.3.7 **+ open.mp client** |

**What `0xC0000409` means:** not a null-deref (`0xC0000005`). It is a deliberate
`__fastfail` - omp-client's *own* code detected a smashed stack cookie / failed a
bounds or CFG check and killed the process. The fault is in the **open.mp client**,
not `samp.dll`, not `lua51.dll`, not autobind.

**Timeline (cross-referenced with `moonloader.log`, same session):**

- `18:23:03.777` autobind fully initialized (b52)
- `18:23:18.83` autobind feature threads start (reacting to spawn)
- `18:23:19.276-.277` gamestate 3, gangzone pool ptr read, fastmap init, "Set message
  handlers for Horizon Roleplay"
- **`18:23:20.000` crash** - ~0.7 s later

So it fires right at **spawn-in**, while the server sends its RPC burst. autobind was
active at the same moment (it also reacts to spawn), which makes it a **suspect by
timing only** - the fault is in omp-client's compiled code, so autobind is not
directly executing at the fault.

**Leading theory:** omp-client mishandling a **spawn packet/RPC** from the server
(server data -> fixed stack buffer -> overflow -> cookie smash -> `__fastfail`),
independent of autobind. The heavy hook stack (open.mp client + **SAMPFUNCS** +
MoonLoader + CLEO + ModLoader + ~13 ASIs) under Wine widens the surface; **SAMPFUNCS**
deep-hooks samp's RPC path and is a known open.mp conflict.

**Tests (in order):**

1. **Drop `-omp` / `omp-client.dll`.** HRP is a SA-MP 0.3.7 server; plain `samp.dll`
   should connect. If the crash stops, the faulting component is gone. Does not touch
   autobind.
2. **If open.mp is wanted:** remove **SAMPFUNCS.asi** (verify autobind's SF
   integration still works) and update omp-client to the latest build.
3. **Clear autobind:** one connect with autobind disabled confirms the timing
   correlation is incidental (expected - the fault is in omp-client, not Lua).
4. **Different server:** if only HRP triggers it, it is a specific packet omp-client
   chokes on - worth an open.mp bug report with the module list + offset `+0xC463E`.
