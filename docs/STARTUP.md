# Startup & Dependency System

How autobind gets from "MoonLoader loads the script" to "fully running",
and how it heals a broken install along the way. Current entry version:
1.8.32b68.

Since b68 autobind starts the way every other akacross mod does: through the
shared bootstrap block (`lib/akacross/test/boot_block.lua`), carried byte for
byte in each entry and checked by `lib/akacross/test/entry_check.lua`. The
bespoke downloader it had until b67 (dependency scan, native progress window,
in-place init, its own require loop) is gone; its history is in
[SHARED_RUNTIME.md](SHARED_RUNTIME.md) and the b32-b67 entries of
[CHANGELOG.md](../CHANGELOG.md).

## Design goals

- **One bootstrap for every mod**: the same bytes in autobind, hud, keybinds,
  radio ... only `MOD_ID`, `REPO_URL`, `RELEASE_REF` and `DEPENDENCIES`
  differ, and they sit above the block. No entry lists files: a new shared
  file is shipped by the module that loads it, so it touches no entry.
- **Repairs are pinned to the running version**: files come from this
  release's tag (`RELEASE_REF = scriptVersion` - autobind's tags carry no
  `v`), never from the beta or main branch. A repair can never install newer
  code than the version that is running; that would be an update.
- **SAMP-API layer (b33)**: RakLua + SF.lua load at the **top of the
  script**, but only when `SAMPFUNCS.asi` is NOT loaded - if SAMPFUNCS
  (+ CLEO) is present it provides the SAMP API and the trio is skipped.
  These libs (RakLua/SF.lua/sampapi) are an **end-user base-install
  prerequisite**, NOT downloaded by autobind; a missing one prints a clear
  message and stops. Loading them at the top only *defines* the SAMP API -
  it makes no SAMP call - so the bootstrap stays SAMP-free. The block is
  `lib/akacross/test/samp_layer.lua`, carried verbatim by autobind,
  autologin and scriptHelper (entry_check BOOT-6). It is a fallback only:
  SAMPFUNCS.asi + CLEO.asi are required, and main() stops without them
  (decided 2026-10-08 - RakLua/SF.lua/sampapi is buggy and unmaintained).
- **Validate before trust**: no downloaded file is used until it is
  non-empty, not an HTML error page, and (for `.lua`) actually parses
  (`deps.validate`). When the release manifest supplies a hash, the SHA-256
  must also match.

## Startup flow

```
MoonLoader loads autobind.lua (top level runs)
|
+- SAMP-API layer (b33): if NOT isSampfuncsLoaded() -> require RakLua +
|  SF.lua; else skip (SAMPFUNCS/CLEO provide it)
+- identity (MOD_ID, REPO_URL, RELEASE_REF), paths/files/urls, branch file
+- ASSETS (skin atlas, lazy; the two fonts) - read by the manifest generator
+- DEPENDENCIES (what the entry requires, in order)
|
+- BOOTSTRAP BLOCK (shared, natives only until deps.lua loads)
|   +- stage zero: lib/akacross/deps.lua missing or without deps.boot?
|   |     its URL from this release's manifest (the shared runtime's tag
|   |     the mod was built with; the manifest first, from the mod's tag,
|   |     when absent), loadfile-validate, install, reload        -> park
|   +- deps.boot{identity, DEPENDENCIES} -> deps.prepare:
|   |   +- deps.sync: lib/autobind/manifest.lua for THIS version?
|   |   |     no  -> fetch it once from the tag, reload               -> park
|   |   |            (unreachable: selfHeal over deps.fallbackFiles - a
|   |   |             stale manifest's files, else DEPENDENCIES' own modules)
|   |   |     yes -> plan against every installed mod's manifest; fetch
|   |   |            what is missing/stale/incompatible, reload        -> park
|   |   \- deps.load(DEPENDENCIES): require each, report missing/failed
|   \- depReport.ok false -> deps.load already printed why and installed a
|                            main() that repeats it in chat; return
|
+- every DEPENDENCIES var published as a global (the body reads them so)
|
+- pcall(init)                                        [top level, synchronous]
|   +- logger, autobind modules (core.setup(ctx); module .init(core))
|   +- script_dependencies(depReport.loaded)
|   +- configs, state, UI, sampev, OnFrame, startup.runMain = <real main>
|   +- errors.wrapSampEvents(); startup.ready = true
|   \- on throw: handlers stripped, message printed (and in chat), unload
|
\- MoonLoader invokes main(): asserts the Trebuchet font, then
   startup.runMain() - the SAMP gate (isSampLoaded / wait isSampAvailable),
   game init, mainTick
```

"Park" means `function main() wait(-1) end return`: the download is under way
and the script reloads itself when it lands. Each fetch is attempted once per
version (`config/autobind/.depsboot`, `config/akacross/sync.lua`,
`config/autobind/.selfheal`), so a tag that cannot serve a file never loops.

## Assets

The release manifest's `assets` section (generated from `ASSETS`) carries a
hash per file, so a republished asset reaches installs that already hold the
old one. `core.downloadImageFiles`, run from the init functions at startup,
syncs every non-lazy asset (the fa-solid-900 and SamsungSans fonts since b68);
the 19 MB skin atlas is lazy and fetched when the Skins window first needs it.
A working copy has no manifest, so nothing is synced there.

## Download validation (the flush race)

MoonLoader's `downloadUrlToFile` reports status 6 ("end of data") while
the downloader may **still hold the file handle** - the bytes may not be
flushed yet. Two historical bugs came from acting inside that callback:
renaming a staged lib failed (b26), and validating a fresh download read
0 bytes, reported "file is empty", and the deletion silently failed on
the open handle (b28).

**Rule: never validate, rename, or delete a file inside a download
callback.** The bootstrap block waits 750 ms in a thread before it validates
the staged `deps.lua`; `deps.applyPlan` and the updater settle the same way,
and `deps.installFile` falls back to a byte copy when the rename fails.

## Libraries by tier

- **Managed** (in the release manifest, version-pinned and hashed): autobind
  modules, the akacross libs and every third-party file the release ships.
  The manifest is generated per release by `lib/akacross/test/manifest.lua`.
- **What a release ships**: the entry's require closure, every path a shipped
  module lists in `local SHIPS = {...}` (the host scripts the runtime
  `import()`s, notifications.dds, and - in `lib/autobind/core.lua` - the
  third-party libraries autobind has always served: lanes, socket, ssl,
  samp.events, ...) and `lib/<mod>/changelog.json`. The entries carried this
  as a hand-kept `OWN_FILES` list until 2026-10-16; `entry_check.lua` now
  fails an entry that still has one.
- **Self-heal without a manifest**: `deps.fallbackFiles` - the files of a
  manifest still installed from another version, else the akacross/<mod>
  modules `DEPENDENCIES` names.
- **Base-install prerequisite** (never downloaded): the SAMP-API compat trio
  **RakLua / SF.lua / sampapi** (b33), and MoonLoader 27's external
  `memory.lua`.

## Failure modes & recovery

| Failure | Behavior |
|---|---|
| `deps.lua` missing or too old | stage zero fetches it from the runtime tag this release's manifest names, and reloads |
| A lib file missing / stale | sync (manifest) or selfHeal (deps.fallbackFiles) fetches it, reloads |
| Tag cannot serve a file | one attempt per version, then logged and left alone |
| Required module still fails to load | `cannot start - missing required module(s)` in the log and in chat |
| Init throws | handlers stripped, message printed and shown in chat, script unloads |
| A lib modified locally | reported (`modified locally`), left alone; Reinstall replaces it |

## Update flow (runtime, for completeness)

`updateCheck` (channel-aware, main/beta manifests) -> `updateScript`
downloads the entry + the release manifest's `files` list (fallback: the
entry's own module+akacross set) -> staged,
validated (`deps.validate`), installed (`deps.installFile`), entry last ->
user reloads via `/ab reload`. See ARCHITECTURE.md and the b25/b26
CHANGELOG entries.
