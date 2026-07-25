# Crash Analysis — HQ Dispatch Broadcast Null-Pointer

Analysis of three SA-MP 0.3.7 client crash reports (`crash.txt`, `crash 2.txt`,
`crash 3.txt`, from `/mnt/data/Downloads/`). All three are **the same crash**.

## b30 hardening — a real latent bug, but attribution now IN DOUBT

> **UPDATE (b31 client still crashed — see the "Post-fix report" section):** the
> `-1 → sampGetPlayerColor` bug described here was real and worth fixing, but a
> client on b31 (which carries these guards) still hit the identical crash, so
> this was **probably not the crash that was actually reported**. Treat the
> section below as "a latent bug b30 fixed," not "the resolved root cause."

**The latent bug b30 fixed:** autobind's `chat.lua` fed an **invalid player id
(`-1`)** into `sampGetPlayerColor`. `sampGetPlayerIdByNickname`
(lib/akacross/functions.lua:212) returns `-1` when the named player isn't
streamed — and faction/HQ dispatch lines name exactly those players. `-1` is
**truthy in Lua**, so guards like `if playerId then` let it through; SF.lua's
`sampGetPlayerColor(-1)` → `sampIsPlayerConnected(-1)` →
`playerpool():IsConnected(-1)` indexes the player pool at `[-1]`, reads a
garbage "connected" byte, `GetPlayer(-1)` returns a wild pointer, and its
method call faults — the null-`this` (`ECX=0`) `__thiscall` seen in all three
dumps. The `0x...C713` module is **lua51.dll** (offset `0x4C713`, the generic
"native called from Lua faulted" return site — same offset as the b7 camera
and autologin-terminate crashes). Regular chat names the streamed *speaker*
(valid id), which is why only dispatch/HQ lines were fatal.

**Fix (b30):** a validated chokepoint in `utils.lua`
(`isValidPlayerId`/`resolvePlayerId`/`safeGetPlayerColor`) routes every
nickname→id→native chain; `chat.lua`/`wanted.lua` normalize `-1`→nil and
guard the pool natives; SF.lua `sampIsPlayerConnected` bounds-checks the id at
the source. See the b30 CHANGELOG entry.

## Post-fix report — `crash 5.txt` (stale client, not a regression)

A 4th dump (`crash 5.txt`) arrived **after** the fix and is the **identical
crash**: exception `0x71C4C713` (same `...C713` = lua51.dll `0x4C713`, shifted
`+0x7A0000` from report 1 with every sibling stack address shifting by the same
delta), `EAX/ECX/ESI` all zero (null `this`), blue `0x2641FE00` at `+010C`, and
the trigger string:

> "HQ: Suspect: {D8D8D8}Nik Kinseb{2641FE} - Crime: {D8D8D8}Attempted Murder [H…"

**The producing client was on b31** (confirmed by the author — b31 was the
build handed to that user). b31 already carries every b30/b31 guard, so the
earlier "stale pre-b30 client" reading is **WRONG**, and — more importantly —
so is b30's root-cause attribution. See below.

**Why the b30 color-path theory does NOT explain this crash:** the b31
autobind-side guards already neutralise the `sampGetPlayerColor` path *without
needing the SF.lua patch*:

1. `chat.lua` — the `^HQ:%s*Suspect:` handler resolves the suspect via
   `resolvePlayerId`, which returns **nil** (never `-1`) for a not-found name.
2. `wanted.lua` — `safeGetPlayerColor(entry.id)` / `isValidPlayerId(entry.id)`
   short-circuit on `nil` *before* any native (`nil` fails the
   `type(id)=='number'` test — `sampIsPlayerConnected` is never reached).

So if the reported crash were the id→`sampGetPlayerColor` path, **a b31 client
could not hit it.** It did. Therefore b30 fixed a real latent bug (a bad `-1`
into the pool) but that was **most likely never the crash actually reported**.

**Leading refined theory — the name-resolution loop (unguarded in b31):** every
crashing category (backup + HQ-Suspect) calls `resolvePlayerId(name)` →
`sampGetPlayerIdByNickname` (`akacross/functions.lua:212`), which loops the
**whole player pool** calling `sampGetPlayerNickname(i)` for each connected id.
`sampGetPlayerNickname` (`SFlua/player.lua`) runs
`netgame.RefNetGame():UpdatePlayers()` and `ffi.string(playerpool():GetName(i))`
— a chain of `__thiscall`s plus a raw `ffi.string` on a returned pointer, with
**no null guard**. A dispatch name is usually not matched, so the loop runs to
**completion** (max exposure); a normal chat speaker is found early (min
exposure). That fits "only dispatch/HQ lines, deterministic" and the null-`this`
(`ECX=0`) `__thiscall` signature better than the color path did. This is a
*theory*, not a confirmed cause.

## ISOLATION TEST DONE (2026-07-18) — CONFIRMED autobind's HRP message table

The author ran the definitive test: **commented out the HRP `onServerMessage`
handler table in `chat.lua`**, gave that build to the crashing user, and they
played for an extended session **with no crash**. So the crash is in autobind's
HRP chat-message handling — not another plugin, not the SF.lua layer in the
abstract, but the code that runs when those handlers process a server line.

**What this confirms and what it doesn't:**
- Confirmed: the fault is reached *through* an HRP handler's work. The handlers
  overwhelmingly funnel into `resolvePlayerId` → `sampGetPlayerIdByNickname`'s
  full-pool scan (the native chain b34 guards) and, before b30, the
  `sampGetPlayerColor` path (already guarded). b34's null-guards on
  `sampGetPlayerNickname`/`sampIsPlayerConnected` are therefore a **targeted**
  fix, not a guess.
- NOT yet confirmed: that b34/b35 (guards ON, handlers RE-ENABLED) stops it for
  that user. The isolation test ran with the handlers OFF entirely.

**Validation still owed:** give that user a **b34+ build with the handlers
enabled** and confirm no crash. If it still crashes with the guards on, narrow
within the table — bisect the handler group (backup vs APB vs radio), then stop
calling the full-pool `resolvePlayerId` on unstreamed dispatch names at all
(the handlers only need the id for display; they can show the name without it).

## Original verdict (superseded — kept for the diagnostic trail)

A third-party DLL dereferences a null object pointer every time a faction/HQ
dispatch broadcast arrives. Deterministic and reproducible (3-for-3 on
HQ radio lines), not random memory corruption. Not a crash in `samp.dll` or
`gta_sa.exe`. (This framing was correct that the fault is in native code — the
native being autobind-invoked `sampGetPlayerColor` with a bad argument.)

## Why all three are the same crash

The exception address changes between runs only because Windows loads the DLL at
a different base each session (ASLR). The *offset within the module* is identical,
and every other address from that module on the stack shifts by the same delta.

| Report | Exception addr | Δ vs report 1 | Trigger string |
|---|---|---|---|
| `crash.txt`   | `0x714AC713` | — (base) | "Basit Uchiha is requesting immediate backup at Little Mexico" |
| `crash 2.txt` | `0x71D8C713` | `+0x8E0000` | "Raymond Rockwell is requesting immediate backup at Verdant Bluffs." |
| `crash 3.txt` | `0x729AC713` | `+0x500000` | "HQ: Suspect: {D8D8D8}Leon J Bronx{2641FE} - Crime: {D8D8D8}Possession of controlled substances" |

Corroborating constants across all three dumps:

- Crash instruction is always at module offset `...C713`; sibling return
  addresses (`...4280D`, `...643 60`, `...673EB`, etc.) shift by the same delta.
- A second module appears all over the stack (`0x6CB0xxxx` / `0x6CB7xxxx` /
  `0x6D5Fxxxx`) and shifts consistently too — likely the plugin loader/runtime
  the crashing DLL sits under.
- Same `gta_sa.exe` return address `0x006C62AD` in every dump.
- `SCM Op: 0x685` and `Game Version: US 1.0` identical throughout (game version
  is correct — not the problem).

## Failure mode

`EAX`, `ECX`, `ESI` are all `0x00000000` at the crash site in all three dumps.
A null `ECX` at the faulting instruction is the classic `__thiscall` signature of
**calling a method on a null `this` pointer** — i.e. the code tried to use an
object that didn't exist.

## Trigger

The faulting code runs while a **police/faction HQ dispatch broadcast** is being
processed. On the stack, just past a color + length prefix, sits the message text:

- Reports 1 & 2: `"<name> is requesting immediate backup at <location>"`
- Report 3: `"HQ: Suspect: {color}<name>{color} - Crime: {color}<offense>"`

Notes that narrow the trigger:

- The constant `0x2641FE00` occupies the same stack slot (`+010C`, immediately
  before the length-prefixed string) in **all three** dumps. `2641FE` is a blue
  color — almost certainly the message color of these HQ lines. Consistent with a
  chat-entry struct being processed: `{color}{length}{text}`.
- Embedded `{RRGGBB}` codes are **not** the trigger — reports 1 & 2 have none and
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
HRP/LRP handler tables are built specifically to match faction/dispatch chat —
the same message class that triggers this crash. That makes autobind a plausible
suspect *by category*, even though:

- These are **native-DLL** crashes. A pure-Lua MoonLoader script does not fault
  at these addresses directly — but a bad return/argument from Lua back into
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
   (CLEO, `.asi`, SAMPFUNCS addons — anything that reacts to backup/dispatch
   broadcasts) until the HQ lines stop crashing, or get a module-list crash dump
   to name the DLL at the faulting address directly.
