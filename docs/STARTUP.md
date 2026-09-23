# Startup & Dependency System

How autobind gets from "MoonLoader loads the script" to "fully running",
and how it heals a broken install along the way. Current entry version:
1.8.32b60.

## Design goals

- **Deterministic**: every stage waits on explicit readiness, not timing.
- **SAMP-free dependency phase (b32)**: the whole scan/download/validate
  phase runs at game load with **zero SAMP dependency** - no chat, no
  waiting on SAMP. The SAMP gate lives only in `runMain`. Progress shows in
  a native-rendered window, not chat.
- **SAMP-API layer (b33)**: RakLua + SF.lua load at the **top of the
  script**, but only when `SAMPFUNCS.asi` is NOT loaded - if SAMPFUNCS
  (+ CLEO) is present it provides the SAMP API and the trio is skipped.
  These libs (RakLua/SF.lua/sampapi) are an **end-user base-install
  prerequisite**, NOT downloaded by autobind; a missing one prints a clear
  message and stops. Loading them at the top only *defines* the SAMP API -
  it makes no SAMP call - so the download phase stays SAMP-free.
- **Self-healing without reloads**: missing/corrupt *downloadable*
  dependencies (mimgui, samp.events, akacross libs, autobind modules) are
  downloaded, validated, and initialization continues in the same launch.
  `thisScript():reload()` exists only as a last-resort fallback.
- **Validate before trust**: no downloaded file is used until it is
  non-empty, not an HTML error page, and (for `.lua`) actually parses. When
  the release supplies a manifest hash, the SHA-256 must also match.
- **Fully logged**: every phase prints a timestamped `[startup]` line, and
  a native progress window mirrors it on screen while downloading.

## Startup flow

```
MoonLoader loads autobind.lua (top level runs)
|
+- SAMP-API layer (b33): if NOT isSampfuncsLoaded() -> require RakLua +
|  SF.lua (end-user base install; only DEFINES samp*, makes no SAMP call);
|  else skip (SAMPFUNCS/CLEO provide it)
+- paths/files/urls built, branch file read
+- dependency manifest (`dependencies` table) declared (moonloader.lua +
|  sampfuncs.lua always kept; RakLua/SF.lua/sampapi are NOT here)
+- validators defined: validateDownloadedFile, installStagedFile,
|  fileMissingOrEmpty; `startup` barrier + `startup.progress` created;
|  bootstrap onD3DPresent (native window) defined
|
+- checkAndDownloadDependencies(initCallback)          [top level, pcall]
|   +- scan every dependency file: MISSING = absent OR zero-byte OR unreadable
|   |
|   +- nothing missing ----------> initCallback() runs SYNCHRONOUSLY:
|   |                              +------------------------------------+
|   |                              | require all autobind modules       |
|   |                              | core.setup(ctx); module .init(core)|
|   |                              | dependency require loop (+ logs)   |
|   |                              | version pins checked (see below)   |
|   |                              | configs, state, UI, sampev, OnFrame|
|   |                              | startup.runMain = <real main loop> |
|   |                              | errors.wrapSampEvents()            |
|   |                              | startup.ready = true               |
|   |                              +------------------------------------+
|   |
|   \- files missing ------------> startup.initCallback = initCallback
|                                  downloadFiles(missing, -> startup.downloadResult)
|                                  (async; validation happens in a thread
|                                   AFTER the whole batch completes)
|
\- MoonLoader invokes main()  ---- the BOOTSTRAP main (barrier loop; SAMP-FREE):
    (no isSampLoaded/isSampAvailable here - download phase needs no SAMP)
    while not startup.ready:
        - startup.failed?          -> progress window "failed", park (no loop)
        - startup.downloadResult?  ok -> pcall(startup.initCallback) HERE,
        |                          in the main coroutine (in-place init;
        |                          reload only if that pcall fails)
        |                          not ok -> per-file report, startup.failed
        - 30 s heartbeat if downloads are still running
    startup.runMain()  ----------> the real main loop: SAMP gate
                                    (isSampLoaded / wait isSampAvailable),
                                    game init, mainTick
```

## Native progress window (b32)

While dependencies download, a bootstrap `onD3DPresent` draws a small
centred panel using MoonLoader's core `render*` API only - no chat, no
mimgui (which may itself be downloading), no SAMP. It reads
`startup.progress` (`status`, `current` file, `done`/`total`, `message`),
lazy-creates one `DxFont`, and every draw is pcall-wrapped so a render
hiccup can never break the bootstrap. The **real** `onD3DPresent` (defined
in the init callback) overwrites the global once init completes, so the
window disappears on its own; it never draws on a clean boot (status stays
`checking`) or after `startup.ready`.

## Download validation (the flush race)

MoonLoader's `downloadUrlToFile` reports status 6 ("end of data") while
the downloader may **still hold the file handle** - the bytes may not be
flushed yet. Two historical bugs came from acting inside that callback:
renaming a staged lib failed (b26), and validating a fresh download read
0 bytes, reported "file is empty", and the deletion silently failed on
the open handle (b28; a manual reload then "fixed" it because the flush
had completed by then).

**Rule: never validate, rename, or delete a file inside a download
callback.** All paths now defer:

| Path | Mechanism |
|---|---|
| Bootstrap `downloadFiles` | callbacks only count completions; a thread validates the WHOLE batch after a 250 ms settle, retrying empty/unreadable reads up to 8x (250 ms apart) before declaring a file invalid. Definitive failures (error page, parse error) skip retries. Deletions are checked - an undeletable file is logged as possibly mid-write. |
| Version-pin sync (entry) | same deferral; staged `.new` install via `installStagedFile` (rename -> byte-copy fallback) |
| `updateScript` (core) | downloads staged, `wait(1000)`, validate ALL, install libs first, entry swap last (commit point) |

`validateDownloadedFile(path)` - the single validation authority:
non-empty -> not an HTML/`404` error body -> `.lua` must `loadfile` parse.

## Dependency graph

```
bootstrap (entry, pre-module)         needs: MoonLoader API only
  \- downloads missing files from Urls.libraries/resource (branch-aware)
initCallback
  +- core.lua          (first: everything init()s from it)
  +- utils.lua         (before dep loop: compareVersions/removeScriptPath)
  +- errors.lua        (safeCall/safeThread for everything after)
  +- fastmap, wanted, keybinds, commands, capture, vest, lockers,
  |  hud, ui.widgets -> ui.style (order constraint), ui.menus,
  |  features, chat   (self-sufficient at load; require their own libs)
  \- dependency require loop (`dependencies` table)
       +- third-party libs (mimgui, sampev, lanes, sockets, ...)
       +- akacross libs - version-PINNED (see below)
       \- autobind.modules - listed for fresh-install download only
```

## Version pins (the depends contract)

- akacross libs carry `version` fields in the `dependencies` table; the
  dep loop compares `mod._VERSION` and stages a redownload when stale.
- autobind's own modules are NOT version-gated by the dep loop (they are
  listed for fresh-install download only), so the ones the entry relies on
  are pinned separately in the module-pin block: `core.lua`, `fastmap.lua`,
  `utils.lua`, `ui/style.lua`, `commands.lua`. That is what heals installs
  upgraded by an old single-file updater.
- `config/autobind/depsync.json` records the last attempted pin per file:
  set on install success or validation failure, **never** on install
  failure (so those retry next launch); cleared once the pin is satisfied.
  This makes a repo that still serves old files loop-proof.
- **When you change an akacross lib or a pinned module: bump its
  `_VERSION` AND the pin in the entry.**

## `[startup]` log reference

Every line: `[startup] <seconds since load> <message>`.

| Stage | Meaning |
|---|---|
| `dependency scan: N file(s) missing or empty` | scan result (zero-byte counts as missing) |
| `downloading <url>` | bootstrap fetch started |
| `still waiting on <path> (attempt N: <reason>)` | flush-race retry in progress |
| `validated <path>` | download passed validation |
| `discarded invalid download <path> (<reason>)` | failed after retries, deleted |
| `... could not be deleted - possibly still mid-write` | delete failed; re-checked next launch |
| `downloads validated - initializing in place (no reload)` | deferred init starting |
| `in-place init failed ... reloading script as fallback` | the safety net fired |
| `still waiting on dependency downloads...` | 30 s heartbeat |
| `dependencies present - initializing` | init callback entered |
| `autobind modules required` | module require block done |
| `dependency loop done` | third-party/akacross requires done |
| `dependency <name>: <file> ...` | require-failure post-mortem (missing / empty / parse) |
| `version pins checked` | pin sync evaluated |
| `initialization complete - ready` | barrier open; real main starts |

## Vendored / SAMP-API libs

Tiers of lib management:
- **Managed** (versioned + pinned + in the update `files` manifest):
  autobind modules, the akacross libs. Change -> bump version -> reaches
  everyone via updateScript.
- **Download-if-missing** (in `dependencies`, no version): third-party
  vendored libs (mimgui, samp.events, lanes, moonloader.lua, sampfuncs.lua,
  ...). Auto-downloaded when missing/zero-byte; not re-fetched on update. A
  patched vendored file only reaches existing installs if it is *also*
  added to the update `files` manifest - **rule: any vendored lib autobind
  patches gets a manifest entry** (done for notifications.lua and the two
  patched SF.lua files).
- **Base-install prerequisite** (NOT in `dependencies`, not downloaded):
  the SAMP-API compat trio **RakLua / SF.lua / sampapi** (b33). The end
  user installs these; autobind requires them at the top of the script only
  when SAMPFUNCS isn't loaded, and a missing one stops the script with a
  clear message. (b32 briefly made them download-if-missing - reverted:
  fewer libs to pull, and 186 sampapi files aren't autobind's to manage.)

## Failure modes & recovery

| Failure | Behavior |
|---|---|
| File missing / zero-byte | re-downloaded, validated, init continues in place |
| Download races the flush | retried reads recover it; logged as attempts |
| Repo serves a 404 page | fails fast, deleted, startup.failed announced - no reload loop, no poisoned install |
| Network down | initial chat message + 30 s heartbeats; retried next launch |
| In-place init throws | one fallback `reload()` (the old behavior) |
| Pinned lib stale but repo behind | one attempt per pin, then skip (depsync marker) |
| `require` fails at load | per-file post-mortem in the log naming the exact reason |

## Update flow (runtime, for completeness)

`updateCheck` (channel-aware, main/beta manifests) -> `updateScript`
downloads the entry + the release manifest's `files` list (fallback: the
entry's own module+akacross set) -> staged, validated, installed
atomically, entry last -> user reloads via `/ab reload`. See
ARCHITECTURE.md and the b25/b26 CHANGELOG entries.
