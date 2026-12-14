# Shared Runtime: dependency manager + cross-mod coordination

**Status (2026-10-06): implemented and in use by every mod in the folder that
has more than a couple of dependencies.** This page began (2026-08) as the
design for two things the autobind split made urgent:

1. **Slimming the dependency-manager footprint** so each extracted mod does not
   carry a copy of autobind's bootstrap.
2. **Letting the mods communicate** so that N independent MoonLoader scripts do
   not fight over the files, keybinds, textures and game state they share.

Section 0 is the runtime as it stands. Sections 1-7 are the original design,
kept because the reasoning is still why the code looks the way it does; each
one now carries its outcome, and where the outcome differs from the plan the
note says so.

- **Which mod has which feature, and what is missing:**
  [runtime-master.prompt.json](runtime-master.prompt.json) (the master prompt
  used to bring a mod up to date) and [MODS.md](MODS.md) (the readable
  inventory).
- **Module reference:** [RUNTIME_API.md](RUNTIME_API.md), and the header of each
  `lib/akacross/*.lua`, which is the authoritative WHY and USAGE.
- Companions: [MANIFEST.md](MANIFEST.md) (the file-ownership snapshot the
  split was planned against - dated on purpose), the release-manifest format in
  `lib/akacross/deps.lua` (TIER 2) and [RELEASE.md](../RELEASE.md),
  [STARTUP.md](STARTUP.md) (autobind's bootstrap), [EXTRACTION.md](EXTRACTION.md)
  (how a feature leaves autobind), `lib/akacross/OVERLAYS.md`,
  `lib/akacross/CHAT_GATE.md`, [LOGIN_SEQUENCING.md](LOGIN_SEQUENCING.md).

---

## 0. The runtime today

`lib/akacross/` holds the shared modules; every MoonLoader script `require`s
its own copy into its own Lua state, and three of them run as host scripts loaded
with `import()`. Versions are each file's `_VERSION` on 2026-10-10.

| Family | Modules | What it settled |
|---|---|---|
| Install and update | `deps` 0.9.7, `hash` 0.1.1, `updater` 0.3.1, `update_ui` 0.1.0, `commands` 0.2.0, `downloads` 1.1.2 | Self-heal of a partial install; release manifests resolved against every installed mod (no downgrades, no conflicting library plans); SHA-256 checked, staged installs with the entry last; one offer-only release flow for every mod (channels, Reinstall, opt-in downgrade, the plan shown first, integrity, changelog) with one update window. `downloads` (lanes) is autobind's only. |
| Config and logs | `config` 0.5.0, `carbJsonConfig` 0.1.2, `log` 0.3.0, `chat` 0.2.0, `functions` 0.2.2, `colors` 0.1.5 | One registry per mod over the cjc fork (cross-build ImVec tags, refuses to save after a failed load, staged writes), dirty autosave; one levelled logger writing `logs\akacross.log` for every script; one chat tag/helper set. |
| UI | `mimgui` selector (`loader` 0.1.3, `compat72` 0.3.0, `gate` 0.1.3, `guard` 0.1.0), `window` 0.9.1, `cursor` 0.2.12, `style` 0.10.2, `scale` 0.1.2, `interface` 0.1.2, `font_atlas` 0.2.1, `app` 0.3.2, `fonts` 0.1.3, `ui` 0.3.2, `imgui_funcs` 0.2.5, `notifications` 2.1.0, `element_editor` 0.1.1 | One family look (each mod passes only an accent pair), one window registry (placement, drag, Escape, title bar), one owner of the cursor, resolution/DPI scaling with an Interface tab, versioned mimgui (1.72 default, wrapper 1.7.7; 1.92.8 selectable, 1.92.8.5). Frames only when something changed: no frame with nothing on screen, mimgui HOLD for passive windows (`refresh`) and idle menus (`idle`, 15 Hz), the host repainting the last frame ([PERF.md](PERF.md)). |
| Input | `hotkeys` 0.2.2, `keybinds` 0.4.1, `controls` 0.1.0, `controls_ui` 0.3.1, `settings` 0.3.0, `pad` 0.4.1 | Data-only chord binds through one bind set (poll, gate, repair, capture, editor, Menu key); the game's own bindings and options; edge-correct CPad input. |
| Coordination | `claims` 0.3.0, `dialog` 0.1.1, `rp` 0.3.0, `login` 0.1.4, `source` 0.1.2, `badges` 0.2.0, `textdraw` 0.2.2, `player` 0.2.0, `profiles` 0.1.0, `gangzones` 0.1.2 | One owner per contested resource and per server dialog; server/mute/identity facts derived per state; one `/stats` sender and login sequencing; per-server acquisition sources; one badge table. |
| Drawing | `render` 0.4.1, `draw` 0.5.0, `draw_imgui` 0.3.5, `textures` 0.3.1 | Refcounted D3D fonts, a swappable native/ImGui drawing surface with a per-pass record rate (`attach{refresh}`), async texture streaming through one reader lane per loader with background WIC decoding. |
| Diagnostics | `perf` 0.2.2 (+ `perf_host` 0.3.1, a host script) | `/perf`: every instrumented script profiled at once - per-script and per-loop/handler/window time, worst call, allocation, heap ([PERF.md](PERF.md)). `perf_host` also archives every MoonLoader error, with the lines before it, to `logs\errors.log`, which survives restarts. |
| Hosts (`import()`) | `overlay_host` 0.5.1 (+ `overlay_client` 0.1.7, `overlay_queue` 0.3.1, `overlay_painter` 0.3.1, `overlay_windows` 0.1.2, `overlay_toasts` 0.1.0); `chat_gate` 0.2.1 (+ `chat_gate_client` 0.2.0, `chat_gate_core` 0.1.1, `chat_hook` 0.1.0) | Cross-mod draw order, window layering/compositing and click arbitration, one toast stack (`OVERLAYS.md`); hiding or rewriting a chat line for the client only, after every script saw it (`CHAT_GATE.md`). |

### What the section 4 conflicts became

| Conflict | Closed by |
|---|---|
| Version skew between mods sharing a library | Release manifests and `deps.plan` (tier 2, below; format in `lib/akacross/deps.lua` and [RELEASE.md](../RELEASE.md)). Never backwards since deps 0.9.0. |
| Torn/duplicated downloads, reload storms | Not with lock files or a reload token: every download is staged and validated, the entry installs last, and `config/akacross/sync.lua` records the URL last attempted per file so a repair is tried once, not in a loop. |
| Duplicate commands, keybinds, double-drawn overlays, two writers of one game pointer | `akacross.claims` (section 5): `map.render`, `gearbox.control`, `speedo.render`, `wanted.refresh`/`render`, `vstorage.commands`, `badge.render`, `game.radio`, `rp.stats`. |
| Two mods answering one server dialog | `akacross.dialog`: one owner per logical dialog, allocated local dialog ids. |
| Cursor, input and player lock | `akacross.cursor` (unchanged plan). |
| Escape opening the pause menu behind a menu | `akacross.window` (section 5a). |
| Windows from different mods overlapping, clicks passing through | The overlay host: window layers, last-clicked-on-top, `mimgui.gate` asks the host `coveredAt` before a click reaches a context. |
| Toasts from different mods drawn over each other | One toast stack kept by the host (`overlay_toasts`). |
| A mod hiding a chat line starves the mods after it | The chat gate (samp.dll `CChat::AddClientMessage` hook: 0.3.7-R1, R3-1, R5 and 0.3.DL-R1). Dispatch order is NOT load order, so nothing order-based works. |
| Several mods sending `/stats` at login | `rp.stats` claim + `akacross.login` sequencing. |
| The same atlas loaded by two mods | Gone: the maps moved from autobind to fastmap, so each atlas has one loader (fastmap the maps, autobind the skins). fastmap itself kept both overviews (2 x 11 MB) with HD on; since fastmap.textures 0.2.3 it loads the one in use and frees the other once a frame has drawn its replacement. |
| Every mod building an ImGui frame every frame, visible or not (3.4 ms of a 7.8 ms frame, 2026-10-09) | `akacross.app` (no frame without content), mimgui HOLD with `akacross.window` `refresh`/`idle`, the overlay host keeping unchanged frames and drawing every window in one call: 6.5 -> 2.25 ms ([PERF.md](PERF.md)). |
| A command a dead instance left registered blocking the next one | `akacross.commands` 0.2.0: holder recorded per command, taken over from a dead or older instance of the same mod. |

### Shared state on disk

`config/akacross/` is machine state, not user settings (open question 2):
`claims.json` (the claims registry), `sync.lua` (deps loop guards),
`hashes.lua` (deps hash cache), `log.txt` (per-script log levels, written only
once a level is changed), `overlay_layers.json` (`/overlaylayer` overrides).

### Adopting it

A mod is brought to the full runtime with the master prompt
([runtime-master.prompt.json](runtime-master.prompt.json)): its feature list,
the per-mod status table and the procedure. `keybinds.lua` (0.2.1) is the
reference implementation. The rules that came out of this page still decide
how far a mod goes: `deps` from about three dependencies up (section 6, step
2), soft requires for autologin and scriptHelper, and cjc's inability to read a
file it did not write (section 6, step 2, "config").

---

**Every script in the folder, with what it is and where its doc lives:
[MODS.md](MODS.md).**

## 1. Measured footprint before the runtime (2026-08)

*Historical - the numbers that motivated `deps`. Today autobind still carries
its own bootstrap (section 3.3a, option 1) but repairs libraries through
`deps.sync`; every other tier-2 mod carries a natives-only stage zero of
about 50 lines plus one `deps.prepare` call.*

### 1.1 autobind's dependency manager

| Region | Lines | What |
|---|---:|---|
| [autobind.lua:140-198](../autobind.lua#L140) | 59 | branch URL rewriting, `safeRequire` |
| [autobind.lua:199-326](../autobind.lua#L199) | 128 | the `dependencies` manifest (26 entries, some with `localFiles` lists) |
| [autobind.lua:327-407](../autobind.lua#L327) | 81 | `validateDownloadedFile`, `installStagedFile`, `fileMissingOrEmpty` |
| [autobind.lua:408-535](../autobind.lua#L408) | 128 | `downloadFiles`, `checkAndDownloadDependencies` |
| [autobind.lua:536-660](../autobind.lua#L536) | 125 | `main()` bootstrap gate + `drawBootstrapWindow` |
| [autobind.lua:775-900](../autobind.lua#L775) | 126 | version pin table + `depsync.json` self-heal |
| **Total** | **~647** | **15.5% of autobind.lua** |

Plus [lib/akacross/downloads.lua](../lib/akacross/downloads.lua), 606 lines -
the actual transfer engine, already a shared module.

So the bootstrap is ~1250 lines, of which roughly half sits inline in the entry
script and would be duplicated into every extracted mod.

### 1.2 The same drift as window dragging

Three independent implementations of the *same* `{name, var, required}`
manifest-plus-pcall-loop already exist:

| Script | Lines | Manifest | Downloads | Version pins | Self-heal |
|---|---:|---|---|---|---|
| [autobind.lua:199](../autobind.lua#L199) | ~647 | 26 entries | yes | yes | yes |
| ~~[reports.lua:76](../reports.lua#L76)~~ | ~~100~~ -> 30 | 15 entries | validated via `deps` tier 1 | no | no |
| [autofps.lua:25](../autofps.lua#L25) | ~35 | 9 entries | no | no | no |

`sprint`, `admintools`, `fixes`, `adminchatcolour` have none and call `require`
bare - fine while their deps are guaranteed present, fatal on a fresh install.
(`badge` was in this list until 0.4.0 put it on `deps`; see migration step 2.)

The three are recognisably the same code with different amounts of feature
sanded off, exactly like the `handleWindowDragging` forks. Extracting FastMap
without fixing this makes it four.

---

## 2. What MoonLoader actually gives us for cross-state communication

Verified against [moonloader_reference.lua:1899-1903](../moonloader_reference.lua#L1899)
and the live scripts. **Every MoonLoader script runs in its own Lua state.** A
module required by two scripts is instantiated twice. There are no shared
tables.

**Available:**

| Primitive | What it gives | Cost |
|---|---|---|
| `script.find(name)`, `script.list()`, `script.get(id)` | Presence and identity: name, version, filename, authors, id. | free, synchronous |
| `onScriptLoad`, `onScriptTerminate` | Join/leave events for every script. | free, event-driven |
| `print()` -> `onScriptMessage(msg, script)` | **A real broadcast channel.** A `print` in one state fires `onScriptMessage` in every other loaded state, tagged with the sender's script object. | writes to moonloader.log; low rate only |
| Files under `config/` | Durable, arbitrary payload, survives reload. | needs a read trigger |
| ffi + Windows named file-mapping / mutex | True shared memory, works under Proton. | heavy; only if a fast path is ever needed |

**Not available:** a value-passing API on `LuaScript`. `script.find` returns a
handle you can inspect and terminate, not one you can read Lua values out of.

**Correction (2026-09): `import()` is the value channel.** `import(path)` loads
a script once (or finds it loaded) and returns a proxy to its `EXPORTS` table;
calling an export runs the function in the *host's* Lua state. Only numbers,
strings and JSON-able data cross, which is exactly how the overlay host
(`overlay_host.lua`) and the chat gate (`chat_gate.lua`) work: producers call
`submit`/`declare`/`hide` with strings and numbers, the host owns the state.
A reload keeps the script id, so hosts publish an epoch (a SAMPFUNCS global for
the chat gate) and clients reconnect when it changes.

**Also learned (2026-10-05): event dispatch is not load order.** Incoming RPCs
reach scripts in an order MoonLoader does not tie to load order, and a script
returning `false` hides the event from every script dispatched after it. Any
"run after everyone else" design must hook below MoonLoader (the chat gate
patches samp.dll) or not depend on order at all.

**The design consequence:** discovery is synchronous and cheap; payload transfer
is not. So the protocol below puts *state in files* (claims) and, where a live
owner is needed, *one host script behind `import()`* (overlays, chat gate) -
no RPC layer of its own. `onScriptMessage` was never needed as a wakeup:
claims re-read the registry on `refresh()` (callers do it about every two
seconds and from `onScriptLoad`).

### 2.1 The pattern that already works

[lib/akacross/cursor.lua](../lib/akacross/cursor.lua) already solves a
cross-script conflict (two mimgui scripts fighting over the cursor) and it does
so **without any IPC**. Its header states the mechanism: mimgui is left as the
single actuator, and because mimgui re-asserts every frame while wanted and only
releases what its own state took, "two scripts running this module cannot strand
each other."

That is the model to generalise:

> **Per-frame re-derivation from a live consumer set, funnelled through one
> actuator, beats message-passing.** There is no counter to leak because the
> count is re-derived rather than incremented.

Conflicts that can be expressed this way need no bus at all. Only conflicts over
*durable* resources - files on disk, download slots, version numbers - need the
file-plus-wakeup protocol.

---

## 3. `akacross.deps`  [IMPLEMENTED - 0.9.1]

One shared module replacing all three loaders. Tiered, so a 88-line script like
`sprint.lua` pays almost nothing and `autobind` still gets self-heal.

Where each mod stands (2026-10-06, after the fleet change): every mod except
sprint and camera starts through ONE bootstrap block - stage zero, then
`deps.prepare` - carried byte for byte (`lib/akacross/test/boot_block.lua`,
enforced by `entry_check.lua` in every `check.sh`). Before that day the same
job was done five ways: `deps.prepare` with main-first URLs (driving, fastmap,
hud, vstorage, wanted), keybinds' tag-pinned copy, `deps.sync` behind
autobind's own downloader, `deps.load` with an inline fallback (autofps,
badge), `REQUIRED` lists (gamesettings, hitinformer, sensitivity, snipertoys)
and soft or bare requires (autologin, scriptHelper, radio). sprint and camera
keep their bare requires by the user's decision.

The next day (2026-10-07) the same went for logging and config: one
`local log = logM.setup{name = scriptName}` and two-line `log` subcommand per
mod, one `cfg = configM.open(...)` set with autosave/poll/flush, and one schema
pass - keybinds' engine, moved into `akacross.config` 0.4.0 - instead of a
sanitize function or a version gate per mod. `entry_check.lua` (was
`boot_check.lua`) holds all three. See [MOD_CHANGELOGS.md](MOD_CHANGELOGS.md).

The same day the UI half went the same way: `akacross.app` 0.1.0 owns the
font atlas, the `OnInitialize`/re-bake order, the registry with the shared
title bar, the frame and the cursor/layer wiring, and each entry passes only
its accent, windows, faces and hooks (UI-1..11, also in `entry_check.lua`).
Then the binds: every mod's go through one `akacross.hotkeys` set (KEY-1..3) -
the shipped-chord snapshot, the repair, one poll gate, capture routing ahead of
Escape, the shared row editor (autobind's own card editor included) and a
bindable Menu key in every mod with a menu. And the updates: one
`akacross.updater` release per mod (UPD-1..3) - what autobind's own update
system was, promoted so every mod gets channels, Reinstall, the opt-in
downgrade, the plan shown before anything runs, integrity and the changelog,
through one `akacross.update_ui` window. Offer only; the startup check is off
by default. Then coordination (CO-1..4): one claim set per entry
(`claimsM.join`, also giving every claimant its `onScriptLoad`), radio and
autobind arbitrating the game-radio patch they both wrote, one dialog and
chat-gate shape, and server detection that is `akacross.rp`'s alone
(`rpM.tick()`; badge's hostname table and hitinformer's own name poll gone).
Every check.sh now also compares the release manifest with the clone's newest
tag, refuses a tagged version whose shipped bytes changed (`release_check.py`,
REL-1) and, with `SMOKE=1`, runs the entry in moondev (`smoke.sh`).
Last, the edges of an entry (META-1..4, LOG-3, LIFE-1/2/4, BOOT-6): the same
six-line header with a GPL-3.0-or-later SPDX line (radio and scriptHelper
renamed to their mod ids), a changelog table for the running version behind
`/<cmd> version`, one `ready` line, one SA-MP gate, and chat commands that
go through `akacross.commands` so a script hands back exactly its own. Every
mod requires the SA-MP Lua API (SAMPFUNCS.asi + CLEO.asi, or moonsamp) and
logs it when missing.
The last rows: every mod's `ASSETS` synced by hash through `deps.syncAssets`
(BOOT-5), every badge drawer on `akacross.badges` (CO-8), badge's text through
the overlay host (CO-7), and a host suite for each mod that had none - its
pure logic moved into `lib/<mod>/` (TEST-2) - with a docs page each (REL-2).

### 3.1 Tier 0 - resolve only  [IMPLEMENTED]

[lib/akacross/deps.lua](../lib/akacross/deps.lua) - `_VERSION 0.1.0` and 666
lines when this was written; 0.9.1 and ~1,850 lines with tiers 1 and 2.

```lua
local deps = require('akacross.deps')

local M, report = deps.load({
    {name = 'moonloader', var = 'moonloader'},
    {name = 'mimgui',     var = 'imgui'},
    {name = 'fAwesome5',  var = 'fa', required = false},
}, {label = 'AFPS'})

if not report.ok then return end
```

The manifest keeps the exact `{name =, var =, required =, extras =}` shape all
three existing loaders already used, rather than the shorter positional form
first sketched here. One shape, no translation layer, and the ports are close to
a pure deletion.

`required` defaults to **true** - a dependency nobody thought about is one the
script cannot run without. `extras` publishes fields out of a constants-bag
module (`moonloader`'s `download_status`, `font_flag`) alongside it. `globals`
mirrors everything into `_G` for scripts whose bodies reference modules as bare
globals. `abortOnMissing = false` preserves a carry-on-regardless script.

**Why the caller returns.** A module cannot abort the chunk that required it.
`load` prints the reason and installs a `main()` that surfaces it in chat once
SA-MP is up, but the caller still has to `return` - and must, or it registers
hooks from a half-initialised state.

**`deps` is optional, and that is a hard requirement.** Deleting
`lib/akacross/deps.lua` must never stop a script from loading. Every consumer
therefore soft-requires it and carries a ~20-line fallback that resolves the
same manifest with a plain `pcall(require)` loop - exactly what the script did
before `deps` existed. The manifest is lifted out into a `DEPENDENCIES` local so
both paths read the same data.

The guard is `okDeps and type(deps) == 'table' and deps.load`, not just `okDeps`,
so a truncated or half-written `deps.lua` that still loads falls back rather than
crashing on a nil call.

This is the cost of optionality and it is worth naming: `autofps`'s block is 41
lines against 44 before, so tier 0 buys it almost nothing in size. What it buys
is one canonical implementation, a documented degradation path, and a manifest
that is now data rather than control flow. The size win only arrives at tier 1
scale.

This supersedes open question 1: no bootstrap stub, no hard prerequisite, and no
self-redownload either - a user who deletes `deps.lua` has decided something, and
healing it behind their back would be fighting them.

> **Superseded (deps 0.8.0, 2026-09).** In practice `deps.lua` went missing
> through partial extractions, not decisions, and the mods that adopted tier 2
> could not start without it. They now carry a natives-only **stage zero**
> (`bootstrapDeps()` in driving, fastmap, hud, keybinds, vstorage and wanted):
> when `lib/akacross/deps.lua` is missing or older than `deps.prepare`, it is
> fetched once per script version (marker `config/<mod>/.depsboot`), validated
> with `loadfile` and the script reloads. keybinds 0.2.1 pinned that fetch to
> the running version's tag; since 2026-10-06 every mod but sprint and camera
> carries the same block, and no fallback loop survives.

### 3.2 Tier 1 - fetch, validate, install, version-heal  [IMPLEMENTED]

Free functions plus an injectable installer. No mod-specific knowledge, no
module-level state, and the only globals touched are the MoonLoader natives that
cannot be avoided (`downloadUrlToFile`, `doesFileExist`, `createDirectory`,
`lua_thread`).

```lua
local inst = deps.newInstaller{
    libDir = Paths.libraries, libUrl = Urls.libraries,
    resourceDir = Paths.resource, resourceUrl = Urls.resource,
    stateFile = Paths.settings .. 'depsync.json',
    encodeJson = encodeJson, decodeJson = decodeJson,
    compareVersions = utils.compareVersions,   -- optional
    log = startupStage,                        -- optional
    onProgress = function(p) startup.progress = p end,
}

local missing = inst:scan(DEPENDENCIES)
inst:download(missing, function(ok, invalid) ... end)

local stale, satisfied = inst:versionCheck(PINS)
local fetch, changed, state = inst:versionsToFetch(stale, satisfied)
```

Also exported standalone: `deps.validate`, `deps.installFile`,
`deps.missingOrEmpty`, `deps.compareVersions`.

The logic is autobind's, carried over rather than rewritten, because it encodes
bugs that were paid for once already:

- `installFile` falls back to a byte copy because `os.rename` fails under
  Wine/Windows while any handle is still attached to either file.
- `download` counts the batch **before** starting, so a synchronous callback on
  a cached file cannot zero the counter while later files are unqueued.
- `download` validates **outside** the download callbacks, after a settle wait,
  because MoonLoader fires status 6 before flushing and closing the file - and
  the `os.remove` on that open handle fails silently, which is why a manual
  reload used to appear to fix it.
- `versionsToFetch` is the loop guard: the state record remembers the version
  last *attempted* per file, so a repo that still serves the old lib cannot spin
  download/reload forever. A file that reaches its pin clears its own record, so
  a later pin bump retries cleanly.

Everything the caller must decide stays with the caller: `versionsToFetch`
returns the state table but does not write it, because that write has to happen
once, after the caller has committed to acting.

`deps.selfHeal(cfg)` (one implementation instead of the five near-identical
copies hud, driving, wanted, vstorage and fastmap carried) restores missing
files from a list and reloads once, with a loop guard in
`config/<mod>/.selfheal`; `deps.sync` falls back to it when no manifest is
reachable.

### 3.3 Tier 2 - release manifests  [IMPLEMENTED - 0.5.0 to 0.9.1]

Not the bootstrap UI this heading first named: `drawBootstrapWindow` stays
autobind-private, because no other mod blocks on downloads at startup. Tier 2
became the release manifest and the resolver, specified in the TIER 2
comments of `lib/akacross/deps.lua`, generated by `lib/akacross/test/manifest.lua`
and published as described in [RELEASE.md](../RELEASE.md):

| deps | Added |
|---|---|
| 0.5.0 | Manifests (`lib/<mod>/manifest.lua`, `update.json` `modules`), `plan()` across every installed mod, `sync()` before the first require. |
| 0.6.0 | SHA-256 per file: a download must match; a locally edited file is reported, not overwritten. |
| 0.7.0 | Assets (`resource/` files) with hashes and `lazy`; `planAssets` / `ensureAssets`. |
| 0.8.0 | `prepare()` - the shared sync-then-load startup every tier-2 entry calls. |
| 0.9.0 | Other mods' own files are theirs (`lib/<mod>/`); never install a copy older than the one present. |

`updater` delegates to `deps.installRelease` when the release has a manifest,
so an update installs the entry and every library the new release needs as one
staged set, entry last.

### 3.3a What tier 1 can and cannot take from autobind

The "~647 lines out of autobind" figure in the original estimate does not
survive contact with the code. Breaking the region down:

| Part | Lines | Portable? |
|---|---:|---|
| `validateDownloadedFile`, `installStagedFile`, `fileMissingOrEmpty` | ~53 | **yes**, pure |
| `downloadFiles` | ~75 | **yes**, once progress is a callback |
| `checkAndDownloadDependencies` | ~44 | **yes**, once paths/URLs are injected |
| version pins + `depsync.json` | ~130 | **yes**, once the comparator is injected |
| `startup` barrier, bootstrap `main()`, `drawBootstrapWindow` | ~180 | **no** |
| the `dependencies` manifest itself | ~128 | no - it is autobind's data |

The bootstrap half is not portable and should not be. It is welded to autobind's
own shape: it asserts on `Files.trebucbd`, draws a window captioned "autobind -
preparing", and - the real obstacle - [autobind.lua:653](../autobind.lua#L653)
wraps **the entire remaining 3,500 lines of the script** in the dependency
callback. That is a control-flow inversion around the whole file, not a module
boundary.

So tier 1 absorbs roughly 300 portable lines, not 647.

**And optionality cuts into even that.** If autobind delegates its downloader to
`deps`, then deleting `deps.lua` costs autobind its ability to heal a missing
library. Restoring that under deletion would mean autobind carrying a full
fallback copy - two implementations instead of one, which is worse than not
moving it at all. The available options are therefore:

1. **Leave autobind's bootstrap alone.** Tier 1 exists for FastMap and future
   mods, which get it from day one and never grow a second copy. Autobind sheds
   nothing. Zero risk.
2. **Autobind delegates, with a degraded fallback** (~15 lines: resolve what is
   present, report what is not, no downloading). Sheds ~300 lines. Cost: with
   `deps.lua` deleted, a fresh or broken install cannot self-heal and instead
   says so.

Option 1 is the default until decided otherwise. Note that option 2's cost only
bites in the combination *deps deleted* **and** *a library missing* - a working
install that deletes `deps.lua` keeps working either way.

> **Outcome:** option 1, plus tier 2. autobind kept its SAMP-free bootstrap and
> native progress window ([STARTUP.md](STARTUP.md)) and its own `dependencies`
> table, and since b57 it calls `deps.sync` inside the init callback, before
> any module is required, so its libraries are resolved against every other
> installed mod's manifest like everyone else's. It also refreshes `deps.lua`
> once per version when the installed copy predates `deps.sync`.

### 3.3b Admin mods are out of scope, permanently

`admintools` and `adminchatcolour` do not route through `deps` and are not to be
migrated. `admintools` is additionally a protected build whose header forbids
editing the artifact at all.

### 3.4 The version-pin coupling survives

Bumping a module's `_VERSION` without bumping its pin means existing installs
never redownload it. That coupling is a property of the self-heal design, not of
where the code lives, and it moves into `deps` unchanged - now with the pin
table *adjacent* to the manifest instead of 500 lines away from it, which is the
one real improvement to make while moving it.

### 3.5 Expected footprint change

| | Then | Planned | Outcome (2026-10-06) |
|---|---:|---:|---|
| autofps.lua inline | 44 | 21 | **done**, -23 (still tier 0) |
| reports.lua inline | ~100 | 30 | **done** (0.2.0); reports has since left this folder |
| autobind.lua inline | ~647 | ~90 (manifest + pins only) | **not taken** - option 1 above; `deps.sync` added instead |
| fastmap | ~647 | ~20 | **done**: a stage zero of about 50 lines + one `deps.prepare` call (driving, hud, vstorage, wanted and keybinds the same) |
| `lib/akacross/deps.lua` | 0 | 171 (tier 0) | **~1,850 lines, tiers 0-2** |

The small scripts (`sprint`, `badge`, `dialogrestore`, `adminchatcolour`,
`admintools`) are deliberately not in this table - see migration step 2.
(`badge` has since crossed the threshold and loads through tier 0.)

Net: one implementation instead of three-going-on-four; the per-mod copy of the
self-heal is gone (`deps.selfHeal`), and what each entry keeps is its own data
(the dependency list, its file list, its URLs).

---

## 4. Coordination: the conflict classes

Enumerated from what the split actually creates. Each gets the cheapest
mechanism that closes it.

| # | Conflict | Mechanism |
|---|---|---|
| 1 | Two mods downloading the same shared lib concurrently -> torn file | **Lock file** `config/akacross/locks/<file>.lock` holding pid+script name+timestamp, stale after 60s. Loser waits for the winner's install, then re-requires. |
| 2 | Version skew: autobind pins `imgui_funcs` 0.2.0, fastmap needs 0.2.2, whoever runs last downgrades | **Shared registry** `config/akacross/registry.json`: each mod publishes `{mod, version, requires:{file: minVersion}}` on load. `deps` resolves each shared file to the **highest** requirement across live mods, never installs lower. |
| 3 | Reload storms: three mods each self-heal and each call reload at startup | **Reload token** in the registry. One mod at a time holds it; the others defer their reload until it is free. |
| 4 | Duplicate chat commands (`sampRegisterChatCommand` silently shadows) | **Claims**, section 5. |
| 5 | Duplicate keybind: autobind's `FastMap` bind on VK_M and a standalone fastmap both firing | **Claims**, section 5. |
| 6 | Both mods drawing the map in `onD3DPresent` -> double-draw | **Claims**, section 5. Must gate the *render hook*, not just the config flag. |
| 7 | Cursor / input / player-lock | **Already solved** by `akacross.cursor`. No change. |
| 7a | Escape opening the game's pause menu behind an open mod menu | **Already solved** by `akacross.window`, section 5a. Each mod used to answer this for itself, or not at all. |
| 8 | Two mods loading the same 20 MB texture atlas twice | **Owner-of-record** claim + the loser reads through `script.find`-gated lazy load, or simply accepts the cost. Measure before optimising. |
| 9 | `config/signature_cache.lua` written by whichever script inits the scanner first | Out of scope - belongs to `lib/signature_scanner`, flagged in MANIFEST section 7. |

Note that 4, 5, 6 and 8 are all the same shape: *exactly one live script should
own resource X*. That is one mechanism, not four.

**Outcome per row (2026-10-06):**

| # | Outcome |
|---|---|
| 1 | No lock files. Every fetch is staged as `.new`, validated (non-empty, not an HTML page, parses, SHA-256 when the manifest has one) and installed with a rename/byte-copy fallback; two mods repairing the same file both install a valid copy. |
| 2 | Release manifests instead of a live registry: each installed mod's `lib/<mod>/manifest.lua` states what it needs, `deps.plan` keeps the installed copy when it satisfies every mod and refuses an install that would break one (`deps.lua` TIER 2, [RELEASE.md](../RELEASE.md)). |
| 3 | No reload token. `config/akacross/sync.lua` records the URL last tried per file, so each mod repairs at most once per problem and reloads once. |
| 4-6 | `akacross.claims` (section 5) - commands (`vstorage.commands`), the map, the speedometer, the gearbox, the wanted refresh and overlay, the badge. |
| 7, 7a | As planned (`cursor`, `window`). |
| 8 | Gone with the map's move to fastmap: no atlas has two loaders. |
| 9 | Still `lib/signature_scanner`'s own file (used by fixes.lua). |

Conflicts the split surfaced later, and what closed them: two mods answering
one server dialog (`akacross.dialog`), windows from different mods drawn and
clicked in load order (overlay host window layers + the mimgui gate), toasts
from different mods on top of each other (the host's toast stack), a hidden
chat line starving the mods dispatched after it (the chat gate), several mods
sending `/stats` (`rp.stats` claim + `akacross.login`).

---

## 5a. `akacross.window` - one answer for Escape

Not a cross-script conflict like the rest of section 4 - each script gets its
own Escape - but the same *drift* problem the window registry itself was built
for. Every mod with a menu needs Escape to close it rather than open GTA's pause
screen, and before the registry owned it the tally was: autofps, autologin,
autobind, hud and reports each with their own copy, and driving, wanted,
vstorage, fastmap, scriptHelper and admintools with nothing. Five
implementations, six gaps, and the five did not agree - only autobind checked
the lParam scan code, none of them checked whether chat had the key first.

`akacross.window` 0.2.0 owns it. The API is in
[API.md](API.md#akacrosswindow-requireakacrosswindow); the design decision worth
recording here is **how a window declares that Escape applies to it**, because
it is what let six mods gain the feature without annotating a single window:

> A window takes Escape when it holds the cursor.

Every window already had to declare that for `akacross.cursor` - `allowCursor`
is what separates a menu from a click-through overlay - so the fact was already
in the registry and nobody had to restate it. Windows that need something else
say so with `escape` (opt in or out, or a predicate) and `onEscape` (do
something other than close). Exactly one window in the tree uses the latter: the
reports queue overlay, which is interactive only while armed and where Escape
should leave the mode rather than hide the queue.

Two mods kept their own implementation at first, deliberately: **autofps** and
**autologin**. Neither used the registry, both worked, and autofps's dependency
list is hard-fail - adding `akacross.window` to it would have made an
autofps-only install newly dependent on a file it never needed.

> **Outcome:** both moved onto the registry (autofps 0.5.0, autologin 0.3.0),
> and the rule is now "the focused interactive window takes Escape" (window
> 0.7.0: ImGui's focus from the last frame picks the target, `role = 'overlay'`
> never takes it, `escape`/`onEscape` override). carbCrosshair, which keeps its
> own window, joins through `windowM.addEscape` + `escapeTick`. badge's
> `/bsettings`, the last menu that ignored Escape, takes it since 2026-10-07.

---

## 5. `akacross.claims`  [IMPLEMENTED - 0.3.0]

A claim is a named, singleton, cross-script resource with a deterministic owner.

*The sketch below is the original design; the API that shipped is the block
after it.*

```lua
local claims = require('akacross.claims')

-- fastmap.lua
claims.claim('map.render',   { priority = 100 })
claims.claim('keybind.VK_M', { priority = 100 })

-- autobind.lua, with its internal fastmap flagged off
if claims.owns('map.render') then drawMap() end
```

As implemented (`lib/akacross/claims.lua`, used by autobind, badge, driving,
fastmap, hud, radio, vstorage and wanted), each entry holds one claim set
(0.3.0; before it, eight copies of the same setup/owns/refresh/shutdown code):

```lua
local claimSet = claimsM.join{script = scriptName, supersedes = {'autobind'},  -- or priority = n
    claims = {'gearbox.control', 'speedo.render'}, log = log}
if claimSet:owns('gearbox.control') then gearboxM.enforce() end
claimSet:want('badge.render', Badge.Enable[0])      -- a claim that follows a setting
-- main loop:            claimSet:tick()             (re-reads every two seconds)
function onScriptLoad() claimSet:loaded() end
-- onScriptTerminate:    claimSet:shutdown()
```

`supersedes` answered open question 4: the extracted mods name autobind rather
than out-bidding it with a magic number. Priorities remain for ordering peers
(badge.render: hud 10 > badge 0 > autobind -10).

**Resolution without a bus.** Ownership is derived, not negotiated:

1. Every participating script publishes its claims to
   `config/akacross/claims.json` (the plan said `registry.json`) and drops
   them in `shutdown()` on terminate.
2. Owner of a claim = drop any claimant a live claimant supersedes, then the
   highest priority, ties broken by script name ascending, so every state
   computes the *same* answer independently.
3. Liveness comes from `script.find(name)` - synchronous and free. A crashed
   script's stale entry is ignored after the next `refresh()`; the caller
   chooses that bound (two seconds in practice) instead of paying a disk read
   per query.
4. `onScriptLoad` triggers a `refresh()` in the mods that claim. No
   `onScriptMessage` wakeup was needed.
5. If the registry is unreadable, every local claim resolves to owned: a mod
   that cannot coordinate still works alone.

No script asks another script for permission, and there is no leader election.
Each state re-derives the same total order from data every state can see. Same
property `akacross.cursor` relies on, applied to durable resources.

**This is what makes the FastMap side-by-side verification safe.** During the
overlap window both autobind and fastmap are loaded and both want
`map.render`; the standalone one claims higher priority and autobind's copy goes
quiet, with no code deleted and no flag to forget to flip back.

---

## 6. Migration order

Each step verifiable in-game before the next, per the working rules.

1. ~~`lib/akacross/deps.lua` at tier 0. Port `autofps`.~~ **Done.**
   ~~`reports` deliberately left alone for now~~ - **`reports` is ported too,
   in 0.2.0.** It exercises `extras` (moonloader's `download_status`) and an
   optional dependency (`fAwesome5`); it does NOT need `globals`, because the
   port made every module a named local instead. Its self-updater uses tier 1's
   `deps.validate` / `deps.installFile` rather than trusting a download, which
   answers open question 5: staging and validation belong in `deps`, the
   version check and the prompt stay with the mod.
2. ~~Port `sprint`, `badge`, `admintools`, `dialogrestore`, `adminchatcolour`.~~
   **Decided against.** These were tried and reverted. A script with one
   dependency does not benefit from acquiring a second one to guard the first:
   `sprint` (1 dep) and `dialogrestore` (1 dep, on the universally-present
   `samp.events`) would each end up with a strictly larger release file set and
   a new failure mode, to report on something that essentially cannot be
   missing. `admintools` is a protected build whose header forbids editing the
   artifact, and `adminchatcolour` is excluded by the same reasoning as
   `dialogrestore`.

   **The rule this establishes:** `deps` earns its place from about three
   dependencies up, or as soon as a script has an optional dependency, an
   `extras` case, or a self-heal need. Below that, a bare `require` is the
   smaller and more honest thing.

   **`hud` is ported (1.4.37)** under exactly that rule: fourteen
   dependencies, an optional one (`fAwesome6`) and an `extras` case
   (`moonloader.download_status`). It uses `globals = true`, because a
   single-file script with hundreds of use sites consumes its modules as bare
   globals - which is what its hand-written `_G[dep.var] = module` pass did.
   The port also changed a behaviour worth naming: the old loader recorded a
   missing module and carried on into a script that could not work, so a
   missing `mimgui` surfaced as "attempt to index a nil value" near the menu
   rather than as its own name.

   Its self-updater takes tier 1's `deps.validate` / `deps.installFile`, the
   same way `reports` does. It used to download straight over the live
   `hud.lua`, so a truncated transfer or a 404 page replaced a working install
   with rubbish and the reload then failed on a file the user had no copy of.
   It stages to a `.new`, checks the bytes PARSE, and only then installs.

   It also takes `akacross.textdraw`, `akacross.scale` and `akacross.cursor`.
   The textdraw one is the largest single win in that script, and worth
   recording as that module's second real customer: `hud` swept **0..4000** to
   re-apply its HZG overrides and **0..3000** to read the turf colour, the
   second of those on every HUD tick with a `break` that never fires on a
   server with no turf textdraw. Bounding both to `MAX_ID` and remembering the
   matched slots took a settings-slider drag from ~4,001 existence checks per
   frame to 2, and the per-tick turf scan from up to 3,001 to one.

   **What `hud` deliberately does NOT take:** `downloads` (it is built on
   `lanes`, and pulling `lanes.lua` + `core.dll` into a script that uses the
   plain `downloadUrlToFile` native for a one-shot icon fetch costs more than
   the 29 lines it would replace); `style` (its theme is a different design,
   not a copy that drifted); `window` (its two windows are plain `imgui.Begin`
   with no custom chrome, so the registry would be a redesign, not a port);
   `config` (it switches between arbitrary config FILES at runtime, which the
   named-registry model does not express); and `claims` (a `badge.render`
   claim would correctly stop hud's Badge row drawing whenever `badge.lua` is
   loaded - but that silently removes a row the user configured, so it wants
   asking about rather than assuming).

   *Most of that list has since been taken:* `style`, `window`, `keybinds`,
   `interface`, `functions`, `player` and `updater` in 1.4.38, `config` in
   1.4.37 (see below), `rp` in 1.4.39, and **`claims` in 1.4.43**. Only
   `downloads` still stands, for the reason above.

   **`claims` came off the list once the question it was waiting on was
   answered.** The objection was that a `badge.render` claim "would correctly
   stop hud's Badge row drawing whenever badge.lua is loaded - but that
   silently removes a row the user configured, so it wants asking about rather
   than assuming". Asked and answered: hud claims it at priority 10, badge.lua
   at the default, so hud wins where both are loaded. The silent-removal
   objection is handled rather than accepted - hud claims it **only while the
   Badge row is enabled**, so turning the row off releases the badge to the
   dedicated mod instead of holding it down with nothing drawing.

   autobind's `FactionBadge` joined in b54 at priority **-10**, completing the
   order `hud (10) > badge (0) > autobind (-10)`. The negative is load bearing:
   resolution breaks a priority TIE on script name ASCENDING, so autobind at
   the default would beat `badge` at the default on the letter A - the copy the
   other two were extracted from silently outranking the dedicated mod. That is
   the one non-obvious thing about this module's ordering, and
   `lib/akacross/test/claims_test.lua` asserts both the trap and the fix.

   **`badges` (0.1.0) is the colour -> faction map, per server.** Three
   scripts drew this badge from the same fact and each carried its own table:
   badge.lua two (one per server), hud NINE SIGNED 32-BIT INTS (`-14269954` is
   0xFF2641FE is clr_TEAM_BLUE_COLOR is Horizon's LSPD) that were Horizon-only
   and missing PB/MW/Prisoner, and autobind a third as factionData +
   extraBadges. Nobody could check one against another by reading it. Keyed
   0xRRGGBB, looked up by rp profile id, and `lookup` on an unknown profile
   returns nil rather than falling back - the two servers disagree about what a
   colour means (Horizon's LSPD is 0x2641FE, Paraiso's 0x2B60DE), so a guess
   draws a confident wrong faction rather than failing visibly.

   **`rp` 0.2.2 fires on the defaulted->known transition.** `state.profile`
   is seeded with `profiles.hrp` so accessors have something to read before
   detection, which meant detecting Horizon handed `setProfile` the table it
   already held, `changed` was false, and `onProfile` never fired. Any mod
   driven purely by that listener was live on Paraiso and inert on Horizon;
   `wanted` and `vstorage` escaped only because they also select at load and
   treat `onProfile` as a correction. hud did not, and shipped a Horizon
   profile that never ran (1.4.39-1.4.40). Going from defaulted to KNOWN is a
   real event and is reported as one, `wasKnown` keeping it to a single fire.

   **`rp` (1.4.39) is the one taken for an answer rather than for code.** hud
   needs "which server is this" because its server-textdraw overrides are
   matched by letter-size signatures that differ per server, and the one signal
   that does not depend on the draws being identified is the server NAME. It
   takes `attach`/`onProfile`/`profileId` and nothing else - explicitly passing
   `claims = false` so it does not take the `rp.stats` claim it would never
   use. See [HUD.md](HUD.md#the-server-textdraws-1439).

   **`config` was on that list and came off it (1.4.37).** The objection was
   that `hud` picks its config FILE at runtime while a Set maps one name to one
   filename - which is true, and the answer is to re-open the Set on a switch
   rather than to keep a private JSON layer. Two things did NOT move and are
   worth naming, because they are the parts a registry cannot own:

   - **Reset.** cjc snapshots a table on first load to implement
     `cfg("reset")`, so after a file switch its idea of "the defaults" is the
     previous file's contents. The mod keeps its own defaults table and writes
     from that.
   - **Pruning.** cjc MERGES, which is right for adding a field in a later
     version and wrong for removing one. The mod's `applyDefaults` drops keys
     the defaults no longer have, which is what lets a converted v1 file's dead
     arrays disappear instead of living in the table forever.

   The clear hook earned its keep immediately: `anchors` is a LIST, and a saved
   three-entry list merged over a six-entry default leaves the last three
   defaults behind, so deleting an anchor would never stick.

   **cjc CANNOT READ A FILE IT DID NOT WRITE, and that is worth knowing before
   the next mod moves onto `config`.** cjc encodes every scalar as
   `["number", 2]` / `["boolean", true]`. Handed a plain JSON file - which is
   what a hand-written saver produces - its merge skips every bare scalar with
   `CarboneumJsonConfig(load): weird shit happens..` (144 of those in one hud
   load), and for a bare ARRAY it assigns element **[2]**, so
   `"sizex":[130,130,130,130,130,115,22]` arrives as the number `130` and
   `"pos":[{...},{...}]` arrives as a list of empty tables. It does not fail;
   it quietly produces wrong data.

   So **a move onto `config` is not a migration path for the old file** - the
   old data is destroyed on the way in. `hud` gates on a schema `version` read
   from the RAW BYTES before cjc sees them, and renames anything older to
   `.v1.bak`. A mod that wants to carry its old config forward has to read it
   with a plain JSON decoder FIRST, convert, and only then hand the result to
   the Set.

   The version has to come off the file, not the table: `hud`'s first attempt
   applied its defaults (which carry the current version) and then merged the
   file over them, so the check read its own answer and the migration never
   ran once.

   **`badge` crossed that line in 0.4.0 and is now ported.** Moving its menu to
   mimgui took it from two dependencies to twelve - `config`, `scale`, `style`,
   `window`, `cursor`, `interface`, `imgui_funcs` on top of mimgui itself - plus
   the optional-`deps` fallback every ported script carries. That is the rule
   being applied, not overturned: the port followed the dependency count, it did
   not lead it.
3. Lift autobind's download/stage/validate/self-heal into `deps` tier 1. Point
   autobind at it. Biggest single diff; behaviour must not change.
   **Done as tier 1, not pointed at:** autobind kept its bootstrap (3.3a,
   option 1) and adopted `deps.sync` (tier 2) instead.
4. `lib/akacross/claims.lua` + the registry. Port the cursor conflict? **No** -
   cursor already works, leave it. Start with chat commands and keybinds, where
   the failure today is silent shadowing. **Done** (claims 0.1.0, 0.2.0).
5. Extract FastMap (MANIFEST section 10) on top of both, with `deps` tier 1 and
   a `map.render` claim from day one. **Done** (autobind 1.8.32b53, "the split
   lands", 2026-08-28; see [EXTRACTION.md](EXTRACTION.md)). driving, wanted,
   vstorage and camera followed; their copies were later deleted from
   autobind.

Steps 1-2 are independently useful even if the FastMap split never happens.

After step 5 the runtime grew by need rather than by plan: the overlay host
(cross-mod HUD order, then window layering, click arbitration and the toast
stack), `rp`/`login`/`source` for the RP split ([SPLIT_RP.md](SPLIT_RP.md)),
`dialog`, `badges`, the versioned mimgui selector, `log`, `updater` with
release manifests, `config` dirty-save, and the chat gate. The master prompt
tracks which mod has each of them.

---

## 7. Open questions - answered

1. `deps` becomes a dependency of every mod, and it is the thing that downloads
   dependencies. Bootstrap ordering: does each mod ship a ~20-line inline stub
   that can fetch `deps` itself, or is `deps` a hard install prerequisite?
   **The stub:** the natives-only stage zero (`bootstrapDeps`), once per
   version, pinned to the running version's tag in keybinds 0.2.1.
2. Is `config/akacross/` the right home for cross-mod state, given `config/` is
   git-ignored and user-owned? A registry is machine state, not user config.
   **Yes** - `claims.json`, `sync.lua`, `hashes.lua`, `log.txt` and
   `overlay_layers.json` live there; none is something a player edits.
3. `onScriptMessage` as wakeup writes to `moonloader.log`. Acceptable noise, or
   use a `--` prefixed convention that a log filter can drop?
   **Not needed:** claims refresh on a timer and on `onScriptLoad`; live
   owners are `import()` hosts.
4. Priority numbers in claims are a magic constant. Better: explicit
   `supersedes = {'autobind'}` on the claiming mod?
   **Both:** `supersedes` for extracted mods, priorities for peers.
5. Does `reports.lua`'s self-updater (it downloads its own script and reloads)
   belong in `deps` too, or stay separate from dependency healing?
   **Separate module, shared:** `akacross.updater` owns the version check, the
   prompt hooks and replacing the running script; it delegates validation and
   (with a manifest) the whole install to `deps`. Policy since keybinds 0.2.1:
   a check only offers, the player installs.

Decided 2026-10-08: every mod requires the SA-MP Lua API (SAMPFUNCS.asi +
CLEO.asi, or moonsamp since it has every opcode), and every entry
carries `SPDX-License-Identifier: GPL-3.0-or-later`.
Decided 2026-10-06: the "must load without lib" mods (autologin,
scriptHelper) and the "deliberately plain" snipertoys carry the stage zero and
`deps.prepare` like every mod, their akacross rows `required = false` where the
core job must survive without them; sprint and camera stay plain.
