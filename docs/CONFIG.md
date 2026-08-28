# Configuration

All settings persist as JSON under `moonloader/config/autobind/`, managed by
`carbJsonConfig` (`cjc`): each config table is loaded with `cjc.load(file,
Table)`, which also makes the table callable - `Table()` saves it,
`Table("reset")` restores defaults. `Default*` snapshots are taken with
`deepCopyCdata` before the first load. `/ab saveall` and `/ab loadall` are
the manual hooks; configs also save on script terminate.

## Config files

| File | Table | Contents |
|---|---|---|
| `settings.json` | `Settings` | Master toggles: debug messages, update checks + beta channel (`fetchBeta`), auto reconnect/repair/find/picklock/farm, radio prefs (favorite, HZ radio, login music, player radio), mode (`Civilian`/`Faction`/`Family`), frisk rules (must aim / must target / injured only), blank-message removal, secondary backup |
| `family.json` | `Family` | Family name, frequency, turf/point capture toggles, disable-after-capture |
| `faction.json` | `Faction` | Faction type, frequency, turf capture, radio-chat rewriting, auto badge, charge/arrest reporter combining, cade/spike/flare/cone visibility (global + local-only) |
| `autovest.json` | `AutoVest` | Guard/accept feature toggles, Diamond Donator mode, allow-everyone, skin & name allowlists + auto-fetch URLs |
| `elements.json` | `Elements` | Per-HUD-element enable, position, alignment, font (name/size/flags), text & value colors |
| `currentplayerinfo.json` | `CurrentPlayerInfo` | Cached identity: name, ID, server name/IP/port, welcome-message state |
| `windows.json` | `Windows` | Theme colors (main palette used by `apply_custom_style`), per-window screen positions, and per-window open/closed state (a window left open reopens next launch; `Confirm` is deliberately excluded) |
| `lockers.json` | `Lockers` | Per-locker (BlackMarket / FactionLocker): `maxKits`, kit item lists (`Kit1..N`), locations |
| `timeandweather.json` | `TimeAndWeather` | Local time/weather overrides + server echoes, sun toggle |
| `wanted.json` | `Wanted` | Overlay enable, colors (background/border/refresh/AFK/most-wanted), stars vs numbers, ping display, refresh timer, expiry times per removal type, pivot/padding/rounding |
| `charges.json` | `Charges` | Charge list definitions for the charges menu |
| `keybinds.json` | `Keybinds` | Every bind: toggle, key list (up to 3 VKs), per-key type (`KeyDown` hold / `KeyPressed` tap) |
| `camera.json` | `Camera` | Sticky camera: `locked` (blocks the Change Camera key), plus the pinned vehicle (`car`) and on-foot (`ped`) views |

### No longer autobind's

`fastmap.json`, `gps.json`, `gps_poi.json` and `gps_graph.bin` moved to
`config/fastmap/`; `gearbox.json` and `speedo.json` to `config/driving/`;
`wanted.json` and `charges.json` to `config/wanted/`; and `vehiclestorage.json`
to `config/vstorage/`. Every one of those mods COPIES the old file on first run
rather than moving it, so the originals are still under `config/autobind/` -
autobind simply no longer reads or writes them, and they can be deleted by hand
once the new mods are settled.

`vehiclestorage.json` is the one that is not a byte copy, and it is worth
knowing why if you go looking for it. Four of its keys were renamed
(`enable`/`menu`/`chatInput`/`chatInputText` -> `Enabled`/`Menu`/`ChatOpen`/
`ChatText`), so `vstorage` reads the old file through cjc into a throwaway
table and maps it across rather than copying it.

Its `Vehicles` table did not move into the new settings file at all. A vehicle
list is not a setting - it changes on its own, off the chat stream - and one
file holding every character on every server is parsed on load and rewritten
whenever a colour changes. `vstorage` gives each pair a file of its own:

    config/vstorage/<server>/<character>.json   {"vehicles": [ ... ]}

Loaded lazily, on the first access after the character name is known, and
written on a ten-second dirty timer rather than per change. An empty file means
"this character owns nothing, and we have read the dialog that says so"; no
file at all means "never asked".

The `FastMap`, `GpsWaypoint`, `GpsClear`, `GearUp`, `GearDown`, `Clutch`,
`ManualGearbox` and `Speedometer` entries inside `config/autobind/keybinds.json`
are likewise unread; they disappear on the next save. Those binds are NOT
carried over per key - the new mods start from their own defaults.

## Other persisted/downloaded data

| Path | Purpose |
|---|---|
| `moonloader/config/autobind/branch.txt` | Update channel: `main`, `beta`, `alpha`, or `dev`. For main/beta this is MANAGED by the update check: beta is chosen only while `fetchBeta` is on AND beta is ahead of main, otherwise main (auto-switches back). `alpha`/`dev` are manual power-user channels and never auto-switched. |
| `moonloader/config/autobind/errors.json` | Error reporting (plain JSON, not cjc): `enabled`, `dsn` (Sentry-compatible; reporting is off until set), `includeNickname` (default false), `maxPerSession`, `lastCrashHash` (internal marker for the moonloader.log crash scan) |
| `moonloader/config/autobind/errors_pending.json` | Error reports that couldn't be sent (offline / hard crash); retried on next script start |
| `moonloader/config/autobind/depsync.json` | Version-pin sync memory: `{ "<lib file>": "<last pin attempted>" }`. Written on a pin-sync install success or a validation failure, cleared once the pin is satisfied - prevents download/reload loops when the repo still serves an older lib. Safe to delete (worst case: one extra redownload attempt). See docs/STARTUP.md. |
| `moonloader/logs/autobind/errors-YYYY-MM-DD.log` | Local error log: every captured error with full traceback, written whether or not remote reporting is on |
| `changelog.json` (on the update branch, not local) | Source for `/ab changelog`: `{ entries = [{version, date, changes[]}] }`, newest first, branch-agnostic (the dialog titles itself with the local branch) |
| `moonloader/resource/autobind/` | Downloaded map/skin textures. DDS preferred (`sa_map.dds`, `sa_map_hd.dds`, `sa_skins.dds` - near-zero decode cost), PNG fallback (`sa_map.png`, `sa_map_hd.png`, `sa_skins.png`); `sa_map_icons.png` stays PNG |
| `moonloader/resource/fonts/` | Font Awesome + Samsung Sans fonts |
| `moonloader/logs/autobind/` | Date-suffixed log files (`logToFile`) |
| GitLab `update.json` | Version manifest for the updater (`version`, `lastversion`, changelog fields) |
| GitLab `skins.json` / `names.json` / `charges.json` | Remote lists fetched by the menus / auto-fetch |

## Runtime state tables (not persisted)

`bodyguard`, `accepter`, `autofind`, `backup`, `farmer`, `wanted` (lawyer /
lastUpdate / listReceived), `lockers` (processing state), `vehicles`,
`factions`/`factionData` (populated from `Faction.activeFactions`), `timers`
(Vest/Accept/Heal/Find/Muted/Binds/AFK/Pause/Pot/Crack cooldowns), `menu`
(window state per UI window). These live in the entry script; modules read
them as globals at call time.
