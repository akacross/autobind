# Mod changelogs

This workspace contains several MoonLoader mods. Autobind has the detailed
release history in [CHANGELOG.md](../CHANGELOG.md) and the in-game
[JSON changelog](../changelog.json). The other mods currently share the
workspace's runtime and do not have separate release-history files, so this
page records the current version inventory and shared changes without inventing
per-mod version bumps.

## Current versions

| Mod | Entry file | Current version | Changelog source |
| --- | --- | --- | --- |
| autobind | `autobind.lua` | `1.8.32b64` | [CHANGELOG.md](../CHANGELOG.md) |
| autofps | `autofps.lua` | `0.5.1` | this file |
| autologin | `autologin.lua` | `0.3.1` | this file |
| camera | `camera.lua` | `0.1.1` | this file |
| carbCrosshair | `carbCrosshair.lua` | `1.2` | this file |
| litefoot | `csgo.lua` | `3.0` | this file |
| driving | `driving.lua` | `0.1.8` | this file |
| fastmap | `fastmap.lua` | `0.1.9` | this file |
| gamesettings | `gamesettings.lua` | `0.2.0` | this file |
| hud | `hud.lua` | `1.4.48` | this file |
| scriptHelper | `scriptHelper.lua` | `1.5` | this file |
| sensitivity | `sensitivity.lua` | `0.4.1` | this file |
| sprint | `sprint.lua` | `1.2` | this file |
| snipertoys | `snipertoys.lua` | `0.1.3` | this file |
| vstorage | `vstorage.lua` | `0.1.5` | this file |
| wanted | `wanted.lua` | `0.2.6` | this file |

Versions are the values declared by each entry script on 2026-09-23. A shared
runtime change does not automatically mean a mod's own version should be
bumped; bump the entry only when that mod's published behavior or release
payload changes.

## 2026-09-24: autobind 1.8.32b64

- shared runtime: new `akacross.log` 0.1.0 - leveled output (off, error,
  warn, info, debug, trace) with per-area toggles, repeat folding and a
  startup buffer. A module takes `require('akacross.log').scope('<area>')`;
  the entry makes the shared logger. Only autobind uses it so far; fastmap's
  own `debugMessage` and the shared libraries' direct prints could move onto
  it later.
- autobind: `/ab debug`'s on/off switch became a log level, set in Settings >
  Display > Logging or with `/ab log`, and every print was audited. See
  [CHANGELOG.md](../CHANGELOG.md).

## 2026-09-24: autobind 1.8.32b63, hud 1.4.48

- shared runtime (`akacross.render` 0.4.1): a font height of 0 is no longer
  cached. Some MoonLoader builds (seen under Wine) answer
  `renderGetFontDrawHeight` with 0 outside the present path, and the cached
  0 stayed for the life of the font.
- autobind: this is what made the on-screen text elements undraggable; their
  drag boxes were zero pixels tall. `autobind.hud` 0.4.1 also re-reads a
  zero height on its 250 ms refresh until the real one arrives. See
  [CHANGELOG.md](../CHANGELOG.md).
- hud: ships the same `akacross.render`, whose native backend reads line
  heights through it.

## 2026-09-24: driving 0.1.8, wanted 0.2.6

- driving: the speedometer can only be dragged while the Driving Settings
  menu is open, so a stray click while driving no longer moves it. Closing
  the menu ends a drag in progress.
- wanted: the same gate for the wanted list, behind the Wanted Settings
  menu. The Charges and Settings windows still drag by their title bars.

## 2026-09-24 releases

driving 0.1.7, fastmap 0.1.9, hud 1.4.47, vstorage 0.1.5 and wanted 0.2.5
ship the shared runtime below; autobind shipped it in 1.8.32b61 and
1.8.32b62 (beta).

### Shared runtime

- Mods from before the shared mimgui selector load again beside these
  releases. Such a mod loads stock `mimgui` itself, and every shared UI
  module then failed with "another ImGui binding is already loaded"; the
  loader now shares that stock 1.72 binding instead (loader 0.1.3).
- Clicks no longer pass through overlapping windows from different mods. The
  mimgui loader installs a mouse gate (`akacross.mimgui.gate`, loader 0.1.2)
  that asks the overlay host (`coveredAt`, overlay_host 0.2.4) whether another
  script's window is on top at the cursor. If so, that script's ImGui sees no
  click, wheel or position there. A drag keeps its route until release.
- The host ranks windows by the layer each script was actually painted at, so
  hit-testing matches the screen (overlay_windows 0.1.1, overlay_client 0.1.2,
  window 0.5.3).
- The vendored runtimes (`lib/akacross/mimgui/v1_72`, `v1_92_8`) are
  unchanged: the gate wraps them from the loader, because the updater only
  installs those bundles when they are missing.

### Menus

Every settings menu is sized to its tallest real content with ~20px above
the footer, measured in moondev at 1.00x.

- wanted and vstorage: each live preview moved to its own Preview tab, so the
  Window tab no longer sets the menu height. wanted 650 -> 568, vstorage
  700 -> 618.
- driving: Rev Needle split out of Transmission into its own tab. 540 -> 512.
- fastmap: 580 -> 553 (Route Line is tallest; Routing scrolls a little only
  while GPS data is missing).
- autobind: 480 -> 456 (Black Market's weapon rows are tallest). Shipped in
  1.8.32b61 (beta).
- hud: unchanged at 600; its Server tab already fits with ~20px.

## 2026-09-22 workspace update

### Shared runtime

- Cross-mod window ownership and layering now use one shared overlay host, so
  HUD, FastMap, Wanted, VStorage, and other mimgui windows agree on draw order,
  focus, cursor ownership, and input suppression.
- Clicking any mod's menu raises it over other mods' menus on the same layer,
  arbitrated by the overlay host (`overlay_host` 0.2.3). Before this, a menu
  that already held focus in its own script could not be raised again until
  every script's windows lost focus by clicking empty space.
- Notifications, font selection, UI scaling, keybind polling, and window state
  use shared akacross modules rather than drifting per-mod implementations.
- The mimgui bridge supports the preserved 1.72 API while the versioned 1.92.8
  bundle remains selectable for validation. `akacross.carbJsonConfig` keeps
  persisted vector settings readable across both bindings.
- Shared download, dependency, hash, and staged-update logic validates release
  files before installation and refuses incompatible library plans.

### 2026-09-23 releases

Every mod below shipped the shared runtime above to its own GitLab repo, with
a patch bump so the in-game updater offers it: vstorage 0.1.4, driving 0.1.6,
fastmap 0.1.8, wanted 0.2.4, snipertoys 0.1.3, autofps 0.5.1, autologin 0.3.1,
sensitivity 0.4.1, camera 0.1.1, sprint 1.2, scriptHelper 1.5, hud 1.4.46 and
autobind 1.8.32b60 (beta). Release clones live in
`/mnt/data/Projects/samp/<mod>` and are filled with
`lib/akacross/test/sync_release.sh <mod> <clone>`.

### Affected mods

These changes affect the UI/runtime contract used by `autobind`, `hud`,
`fastmap`, `wanted`, `vstorage`, `driving`, `gamesettings`, `snipertoys`, and
other scripts that load the shared akacross modules. Their entry versions were
bumped for the 2026-09-23 releases listed above.

### Autobind

- `1.8.32b60` adds the latest FastMap/MiniMap behavior notes, shared overlay
  documentation, mimgui/carbJsonConfig rationale, and menu layout cleanup.
- The MiniMap remains visible above the fullscreen map but can be dragged only
  while the FastMap settings window is open.
- Autobind's release manifest and `update.json` must be regenerated from the
  final immutable GitLab ref before publishing b60.

## Release rule

When one mod is released independently, add a dated entry for that mod to its
release changelog and update its entry version. When a shared library changes,
run the affected mod checks and update every release manifest that ships the
library. Do not describe a workspace-only shared change as a published release
until the corresponding GitLab artifact and manifest exist.
