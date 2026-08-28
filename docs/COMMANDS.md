# Command Reference

Two command families: **client commands** (registered directly, e.g.
`/vestnear`) and **autobind subcommands** (`/ab <sub>` or `/autobind <sub>`).
Every client command is wrapped in `pcall`; errors are written to the error
log instead of crashing the script. In-game equivalents: `/ab cmds` (list),
`/ab cmds desc` (descriptions dialog), `/ab cmds alts` (aliases).

## Client commands

| Command | Aliases | Description |
|---|---|---|
| `/vestnear` | - | Sends a vest offer to the nearest player |
| `/repairnear` | - | Sends a repair request to the nearest player in a vehicle |
| `/bikebind` | - | Automatic pedalling for bicycles; motorcycles go faster |
| `/autofind [id/name]` | `/af` | Repeatedly finds a player every 20 seconds; run again to stop |
| `/autocap` | `/tcap`, `/ac` | Automatically types `/capturf` every 1.5 seconds |
| `/capcheck` | - | Automatically types `/capturf` at signcheck time (mode-aware) |
| `/autoguard` | `/autog`, `/ag` | Toggles auto guarding (auto vest offers) |
| `/autovest` | `/avest`, `/av` | Automatically accepts vest offers |
| `/ddmode` | - | Toggles Diamond Donator vesting (changes the vest cooldown) |
| `/vestall` | - | Offer vests to everyone, bypassing skin/color restrictions |
| `/sprunkspam` | - | Opens a sprunk can and heals to full health |
| `/autofarm` | - | Auto farm job: type `/farm` in a harvest truck and drive |
| `/autopicklock [success\|fail]` | - | Auto picklock on success (re-lock loop, good for levelling) or on failure (retry) |
| `/autobadge` | - | Automatically types `/badge` on spawn (faction mode) |
| `/recon [stop\|status]` | - | Reconnects to the server; `stop` cancels a pending reconnect, `status` shows it |
| `/autorecon` | - | Auto reconnect on rejection, closure, ban, or disconnect (per-reason delays and backoff) |
| `/name [new_name]` | - | Changes your name (must contain `_`) and reconnects |
| `/camlock` | - | Holds the current camera view and blocks the Change Camera key |
| `/cam [0-5]` | - | Vehicle camera view: `0` bumper, `1` near, `2` mid, `3` far, `5` cinematic |
| `/camped [1-3]` | - | On-foot camera view: `1` near, `2` mid, `3` far |
| `/changemode [civ\|fac\|fam]` | `/cm`, `/switchmode` | Switch between Civilian / Faction / Family modes |
| `/changeweather [id\|tgl\|list]` | `/cw` | Local weather override: set ID, toggle, or pick from a list dialog |
| `/changetime [h(:m)\|tgl]` | `/ct` | Local time override: set time or toggle |
| `/radio [ch\|tgl\|fav\|list]` | - | Vehicle radio control: channel, toggle, favourite, station list |
| `/secondarybackup` | `/sb` | Calls secondary backup over department/portable radio |
| `/playerradio` | - | Allow player-set radio stations |
| `/hzradio` | `/hzr` | Disable the Horizon radio station |
| `/loginmusic` | `/lm` | Disable the Horizon login music |
| `/hidechargereporter` | `/hcr` | Combine/hide the first line of charge reports |
| `/hidearrestreporter` | `/har` | Combine/hide the first line of arrest reports |
| `/wanted` | - | Prints the locally tracked wanted list into chat |
| `/blankmessages` | - | Removes the blank chat messages after login |
| `/atm` | - | Opens the ATM menu (must be near an ATM object) |
| `/sun` | - | Toggles the sun rendering |

## Moved out of autobind

These are no longer autobind commands. They belong to the mods the features
were extracted into (see [EXTRACTION.md](EXTRACTION.md)), which register them
in their own scripts:

| Command | Mod | Notes |
|---|---|---|
| `/driving`, `/manual`, `/speedo` | `driving.lua` | Settings window, manual transmission toggle, speedometer toggle |
| `/fastmap` (`/fm`) | `fastmap.lua` | Subcommands: `settings`, `open`, `close`, `mini`, `hd`, `help` |
| `/gps` (`/route`) | `fastmap.lua` | Bare argument is a destination (place / `x y` / `#player` / `waypoint` / `last`); subcommands: `clear`, `3d`, `on`, `off`, `rebuild`, `diag`, `help`. Replaces the old flat `/gpsclear`, `/gps3d`, `/gpsdiag`, `/gpsrebuild`, `/gpsoff`. `/gpshud` is gone with the HUD |

## `/ab` subcommands

`/ab` with no argument toggles the settings window. `/autobind` is an alias
for `/ab`.

| Subcommand | Description |
|---|---|
| `/ab help [desc]` | Command help; `desc` opens a descriptions dialog |
| `/ab version` | Script version, branch, and prerelease info |
| `/ab cmds [desc\|alts]` | List all client commands / descriptions dialog / aliases |
| `/ab saveall` | Saves all config files |
| `/ab loadall` | Loads all config files |
| `/ab getskin [id/name]` | Gets a player's skin ID |
| `/ab getanim [id/name]` | Gets a player's animation ID |
| `/ab skins` | Opens the auto-vest skins menu |
| `/ab names` | Opens the auto-vest names menu |
| `/ab charges` | Opens the charges menu |
| `/ab bms` | Black Market menu (currently a no-op stub) |
| `/ab locker` | Faction Locker menu (currently a no-op stub) |
| `/ab reload` | Reloads the script after 1 second |
| `/ab debug` | Toggles debug chat/console messages |
| `/ab detectmode` | Re-detects Faction/Family mode via `/stats` |
| `/ab editcolors` | Toggles the theme color editor window |
| `/ab errors [toggle\|test]` | Shows this session's error stats and last delivery result; `toggle` switches remote reporting, `test` sends a test event |
| `/ab changelog` | Fetches `changelog.json` from your update branch and shows recent changes in a dialog |
| `/ab perf` | Toggles the UI performance overlay: frame ms, Lua allocations/frame, per-window render cost |

## Keybinds

Configured in the settings window (Keybinds tab); each bind supports up to
three keys with per-key Tap/Hold behaviour. Defaults in parentheses.

| Bind | Default | Action |
|---|---|---|
| Accept | ALT+V | Accepts a vest offer |
| Offer | ALT+O | Offers a vest |
| Request Backup | ALT+B | Mode-aware backup command |
| Use Crack | F3 | Types `/usecrack` |
| Use Pot | F2 | Types `/usepot` |
| Accept-Death | `=` | Types `/accept death` |
| Bike-Bind | SHIFT+W | Faster bikes/motorcycles while held |
| Frisk | ALT+F | Frisks target (aim/target/injured rules in settings) |
| Take-Pills | F12 | Types `/takepills` |
| Reload Weapon | R | Reloads your weapon |
| First Aid | F1 | Types `/faid` |
| Reconnect | SHIFT+0 | Reconnects to the server |
| Fast Map | M | Opens the fast map (hold-to-view) |
| GPS Waypoint | ALT+N | Routes to the current map waypoint |
| GPS Clear | ALT+J | Clears the active GPS route |
| BlackMarket kit 1-3 | ALT+1/2/3 | Buys the configured Black Market kit |
| FactionLocker kit 1-3 | ALT+X/C/V | Equips the configured Faction Locker kit |

Locker kit binds are registered dynamically up to each locker's configured
`maxKits`; kits 4+ are configurable in the locker menus.
