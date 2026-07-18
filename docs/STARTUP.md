# Startup & Dependency System

How autobind gets from "MoonLoader loads the script" to "fully running",
and how it heals a broken install along the way. State as of 1.8.32b28.

## Design goals

- **Deterministic**: every stage waits on explicit readiness, not timing.
- **Self-healing without reloads**: missing/corrupt dependencies are
  downloaded, validated, and initialization continues in the same launch.
  `thisScript():reload()` exists only as a last-resort fallback.
- **Validate before trust**: no downloaded file is used until it is
  non-empty, not an HTML error page, and (for `.lua`) actually parses.
- **Fully logged**: every phase prints a timestamped `[startup]` line.

## Startup flow

```
MoonLoader loads autobind.lua (top level runs)
│
├─ paths/files/urls built, branch file read
├─ dependency manifest (`dependencies` table) declared
├─ validators defined: validateDownloadedFile, installStagedFile,
│  fileMissingOrEmpty; `startup` barrier table created
│
├─ checkAndDownloadDependencies(initCallback)          [top level, pcall]
│   ├─ scan every dependency file: MISSING = absent OR zero-byte OR unreadable
│   │
│   ├─ nothing missing ──────────► initCallback() runs SYNCHRONOUSLY:
│   │                              ┌────────────────────────────────────┐
│   │                              │ require all autobind modules       │
│   │                              │ core.setup(ctx); module .init(core)│
│   │                              │ dependency require loop (+ logs)   │
│   │                              │ version pins checked (see below)   │
│   │                              │ configs, state, UI, sampev, OnFrame│
│   │                              │ startup.runMain = <real main loop> │
│   │                              │ errors.wrapSampEvents()            │
│   │                              │ startup.ready = true               │
│   │                              └────────────────────────────────────┘
│   │
│   └─ files missing ────────────► startup.initCallback = initCallback
│                                  downloadFiles(missing, → startup.downloadResult)
│                                  (async; validation happens in a thread
│                                   AFTER the whole batch completes)
│
└─ MoonLoader invokes main()  ──── the BOOTSTRAP main (barrier loop):
    while not startup.ready:
        • startup.failed?          announce, park (no reload loop)
        • startup.downloadResult?  ok → pcall(startup.initCallback) HERE,
        │                          in the main coroutine (in-place init;
        │                          reload only if that pcall fails)
        │                          not ok → per-file report, startup.failed
        • 30 s heartbeat if downloads are still running
    startup.runMain()  ──────────► the real main loop (game init, mainTick)
```

## Download validation (the flush race)

MoonLoader's `downloadUrlToFile` reports status 6 ("end of data") while
the downloader may **still hold the file handle** — the bytes may not be
flushed yet. Two historical bugs came from acting inside that callback:
renaming a staged lib failed (b26), and validating a fresh download read
0 bytes, reported "file is empty", and the deletion silently failed on
the open handle (b28; a manual reload then "fixed" it because the flush
had completed by then).

**Rule: never validate, rename, or delete a file inside a download
callback.** All paths now defer:

| Path | Mechanism |
|---|---|
| Bootstrap `downloadFiles` | callbacks only count completions; a thread validates the WHOLE batch after a 250 ms settle, retrying empty/unreadable reads up to 8× (250 ms apart) before declaring a file invalid. Definitive failures (error page, parse error) skip retries. Deletions are checked — an undeletable file is logged as possibly mid-write. |
| Version-pin sync (entry) | same deferral; staged `.new` install via `installStagedFile` (rename → byte-copy fallback) |
| `updateScript` (core) | downloads staged, `wait(1000)`, validate ALL, install libs first, entry swap last (commit point) |

`validateDownloadedFile(path)` — the single validation authority:
non-empty → not an HTML/`404` error body → `.lua` must `loadfile` parse.

## Dependency graph

```
bootstrap (entry, pre-module)         needs: MoonLoader API only
  └─ downloads missing files from Urls.libraries/resource (branch-aware)
initCallback
  ├─ core.lua          (first: everything init()s from it)
  ├─ utils.lua         (before dep loop: compareVersions/removeScriptPath)
  ├─ errors.lua        (safeCall/safeThread for everything after)
  ├─ fastmap, wanted, keybinds, commands, capture, vest, lockers,
  │  hud, ui.widgets → ui.style (order constraint), ui.menus,
  │  features, chat   (self-sufficient at load; require their own libs)
  └─ dependency require loop (`dependencies` table)
       ├─ third-party libs (mimgui, sampev, lanes, sockets, ...)
       ├─ akacross libs — version-PINNED (see below)
       └─ autobind.modules — listed for fresh-install download only
```

## Version pins (the depends contract)

- akacross libs carry `version` fields in the `dependencies` table; the
  dep loop compares `mod._VERSION` and stages a redownload when stale.
- core.lua and fastmap.lua are pinned the same way (module pins) so
  installs upgraded by an old single-file updater self-heal.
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
| `... could not be deleted — possibly still mid-write` | delete failed; re-checked next launch |
| `downloads validated — initializing in place (no reload)` | deferred init starting |
| `in-place init failed ... reloading script as fallback` | the safety net fired |
| `still waiting on dependency downloads...` | 30 s heartbeat |
| `dependencies present — initializing` | init callback entered |
| `autobind modules required` | module require block done |
| `dependency loop done` | third-party/akacross requires done |
| `dependency <name>: <file> ...` | require-failure post-mortem (missing / empty / parse) |
| `version pins checked` | pin sync evaluated |
| `initialization complete — ready` | barrier open; real main starts |

## Failure modes & recovery

| Failure | Behavior |
|---|---|
| File missing / zero-byte | re-downloaded, validated, init continues in place |
| Download races the flush | retried reads recover it; logged as attempts |
| Repo serves a 404 page | fails fast, deleted, startup.failed announced — no reload loop, no poisoned install |
| Network down | initial chat message + 30 s heartbeats; retried next launch |
| In-place init throws | one fallback `reload()` (the old behavior) |
| Pinned lib stale but repo behind | one attempt per pin, then skip (depsync marker) |
| `require` fails at load | per-file post-mortem in the log naming the exact reason |

## Update flow (runtime, for completeness)

`updateCheck` (channel-aware, main/beta manifests) → `updateScript`
downloads the entry + the release manifest's `files` list (fallback: the
entry's own module+akacross set) → staged, validated, installed
atomically, entry last → user reloads via `/ab reload`. See
ARCHITECTURE.md and the b25/b26 CHANGELOG entries.
