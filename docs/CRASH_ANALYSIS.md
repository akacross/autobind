# Crash Analysis — HQ Dispatch Broadcast Null-Pointer

Analysis of three SA-MP 0.3.7 client crash reports (`crash.txt`, `crash 2.txt`,
`crash 3.txt`, from `/mnt/data/Downloads/`). All three are **the same crash**.

## RESOLVED (1.8.32b30) — it WAS autobind

**Confirmed root cause:** autobind's `chat.lua` fed an **invalid player id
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
