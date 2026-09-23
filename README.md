# autobind

A MoonLoader script for SA-MP (Horizon Roleplay) that automates the tedious
parts of faction and family life: vest offers, wanted-list tracking, locker
kits, capture timing, and dozens of quality-of-life commands - with a full
mimgui settings UI and a draggable fast map.

**Version:** 1.8.32b60 - **Author:** akacross - **Server:** Horizon Roleplay
(HZRP); Lawless Roleplay handler slot exists but is currently empty.

## Layout

```
autobind.lua            entry script (bootstrap, config/state, wiring)
lib/autobind/           feature modules (loaded with require into one Lua state)
  core.lua              shared context, config save/load, updater
  utils.lua             pure helpers (versions, chat, log, timers, players)
  errors.lua            error capture, crash logs, optional remote reporting
  chat.lua              server-message dispatch (owns onServerMessage)
  commands.lua          /commands + /ab subcommands
  keybinds.lua          bind dispatch + keybind editor UI
  vest.lua              bodyguard vest send/accept core
  wanted.lua            wanted-list state, formatting, auto /wanted
  lockers.lua           Black Market + Faction Locker kits
  capture.lua           turf/point capture + faction metadata updates
  features.lua          autofind, sprunk, AFK, dialogs, scheduler
  fastmap.lua           FastMap/MiniMap subsystem
  hud.lua               screen text elements (fonts, draw, drag)
  ui/style.lua          imgui theme, window chrome, shared UI colors
  ui/widgets.lua        icon/font-menu widget helpers
  ui/menus.lua          settings-window tab renderers
docs/                   documentation (features, commands, architecture, API, config)
RELEASE.md              release, manifest, integrity, and GitLab checklist
sync.sh                 refresh the separate autobind release snapshot
```

## Requirements

- GTA San Andreas + SA-MP 0.3.7 with **MoonLoader**
- **RakLua** (`lib/RakLua.lua`, `RakLuaDll.dll`) and **SF.lua** (`lib/SFlua/`)
  for the SAMPFUNCS-compatible API
- Everything else (mimgui, samp.events, LuaSocket, the akacross libs, fonts,
  map images) is auto-downloaded by the built-in dependency bootstrap on
  first run.

## Install

Copy `autobind.lua` and `lib/autobind/` into your `moonloader/` folder (the
`lib/autobind/` files must land in `moonloader/lib/autobind/`). Start the
game; missing dependencies are downloaded from the GitLab branch and the
script reloads itself.

## Quick start

- `/ab` (or `/autobind`) - open the settings window
- `/ab help` then `/ab help desc` - built-in command help
- `/ab cmds desc` - dialog listing every client command with descriptions
- `/ab changelog` - recent changes for your update branch, in-game
- `/ab errors` - this session's error stats (see Error reporting below)
- See [docs/COMMANDS.md](docs/COMMANDS.md) for the full reference.

## Documentation

- [docs/FEATURES.md](docs/FEATURES.md) - every feature, how it behaves and where it's configured
- [docs/COMMANDS.md](docs/COMMANDS.md) - all chat commands, aliases, and keybinds
- [docs/CONFIG.md](docs/CONFIG.md) - config files and settings groups
- [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) - module design, load order, conventions
- [docs/API.md](docs/API.md) - per-module function reference
- [docs/IMGUI.md](docs/IMGUI.md) - versioned mimgui, compatibility bridge, and JSON config rationale
- [docs/MOD_CHANGELOGS.md](docs/MOD_CHANGELOGS.md) - current versions and shared changes across the mod workspace

## Error reporting

Every caught error is written with a full stack trace to
`moonloader/logs/autobind/errors-YYYY-MM-DD.log`. Optionally, errors can be
reported to a Sentry-compatible service: set `dsn` in
`moonloader/config/autobind/errors.json` (created on first run). Reporting
is off until a DSN is set, sends at most 20 deduplicated events per session
from a background thread, and never includes your nickname unless
`includeNickname` is enabled. `/ab errors toggle` switches it off entirely;
`/ab errors test` sends a test event.

## Development

The working copy lives in the game's `moonloader/` folder (a git repo) and
contains multiple MoonLoader mods. It is not the autobind release repository.
After testing changes in-game, refresh the separate release snapshot with its
`sync.sh`, then generate and publish the release manifest as described in
[RELEASE.md](RELEASE.md). Deployment rule: `autobind.lua` and
`lib/autobind/` must be published together; the dependency bootstrap can fail
on a fresh install if the entry references module files the release does not
serve yet.

## License

autobind is free software, licensed under the **GNU General Public License
v3.0** - see [LICENSE](LICENSE). You may use, study, share and modify it; if
you distribute a modified version, it has to stay under the GPL and ship its
source, so forks remain open and credited.

The GPL covers autobind's own code (`autobind.lua`, `lib/autobind/`,
`lib/akacross/`). Third-party components shipped or required alongside it
(mimgui, inicfg, lanes, carbJsonConfig, and the user-installed
RakLua/SF.lua/sampapi) remain under their own terms and are not relicensed
here.
