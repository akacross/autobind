script_name("autobind")
script_version("1.8.32b67")
script_authors("akacross")
script_url("https://gitlab.com/akacross/autobind/")

-- autobind - a MoonLoader/SA-MP script for Horizon Roleplay.
-- Copyright (C) 2026 akacross
--
-- This program is free software: you can redistribute it and/or modify it
-- under the terms of the GNU General Public License as published by the Free
-- Software Foundation, either version 3 of the License, or (at your option)
-- any later version.
--
-- This program is distributed in the hope that it will be useful, but WITHOUT
-- ANY WARRANTY; without even the implied warranty of MERCHANTABILITY or
-- FITNESS FOR A PARTICULAR PURPOSE. See the GNU General Public License for
-- more details. You should have received a copy of the GNU General Public
-- License along with this program. If not, see <https://www.gnu.org/licenses/>.
--
-- The GPL covers autobind's own code (autobind.lua, lib/autobind/*,
-- lib/akacross/*). Third-party components shipped or required alongside it
-- (mimgui, inicfg, lanes, carbJsonConfig, RakLua/SF.lua/sampapi, ...) remain
-- under their own terms and are not relicensed here.
--
-- RakLua/SF.lua/sampapi are not managed by this script and are not supported
-- by me. They have too many compatibility issues, so users must install
-- them themselves or run with SAMPFUNCS.asi + CLEO.asi.
if not isSampfuncsLoaded() then
    local ok, err = pcall(function()
        local RakLua = require('RakLua')
        RakLua.defineSampLuaCompatibility()
        pcall(require, 'sflua')
    end)
    if not ok then
        print(("[%s] SAMP compatibility libraries are missing or broken: %s"):format(thisScript().name, tostring(err)))
        print(("[%s] Run with SAMPFUNCS.asi + CLEO.asi. Script cannot continue."):format(thisScript().name))
        return
    end
end

local scriptPath = thisScript().path
local scriptName = thisScript().name
local scriptVersion = thisScript().version
local scriptDesc = thisScript().description
local scriptUrl = thisScript().url
local defaultBranch = "beta"
local shortName = "ab"

-- Exit gate. Set true in onScriptTerminate so the OnFrame draw callback stops
-- before the D3D teardown. docs/CRASH_ANALYSIS.md step 0 (the #7/#8/#9 family):
-- the fault fires on a plain /q quit, drawing into a device that is being
-- released, so a renderer that keeps running through teardown is the exposure.
-- carbCrosshair.lua:824 is the reference implementation.
local terminating = false
local workingDir = getWorkingDirectory()

local Paths = {
    libraries = workingDir .. '\\lib\\',
    config = workingDir .. '\\config\\',
    resource = workingDir .. '\\resource\\',
    logs = workingDir .. '\\logs\\',
    windowsFonts = getFolderPath(0x14) .. '\\'
}

Paths.logsDir = Paths.logs .. scriptName .. '\\'
Paths.settings = Paths.config .. scriptName .. '\\'
Paths.assets = Paths.resource .. scriptName .. '\\'
Paths.fonts = Paths.resource .. 'fonts\\'

for _, path in pairs({Paths.libraries, Paths.config, Paths.resource, Paths.logs, Paths.logsDir, Paths.settings, Paths.assets, Paths.fonts}) do
    createDirectory(path)
end

local Files = {
    script = Paths.settings .. scriptName .. '.lua',
    branch = Paths.settings .. "branch.txt",
    fawesome5 = Paths.fonts .. 'fa-solid-900.ttf',
    trebucbd = Paths.windowsFonts .. 'trebucbd.ttf',
    samsungSans = Paths.fonts .. 'SamsungSans-Medium.ttf',
    skins = Paths.assets .. 'sa_skins.png',
    -- DXT-compressed variant: ~zero decode cost against the 1.5-1.8s a PNG
    -- this size takes; the texture loader prefers <name>Dds when it exists.
    skinsDds = Paths.assets .. 'sa_skins.dds'
    -- The map atlases moved to the `fastmap` mod (resource/fastmap/). Only the
    -- skins atlas is still autobind's, for the skins/names menus.
}

local configFilesNames = {
    "settings", "radio", "automation", "family", "faction", "autovest", "elements", "currentplayerinfo", "windows",
    "lockers", "timeandweather", "keybinds"
}
-- gearbox/speedo moved to the `driving` mod (config/driving/), wanted/charges
-- to `wanted`, camera to `camera`, and vehiclestorage to `vstorage`. Their old
-- files under config/autobind/ are deliberately left on disk, not deleted: each
-- mod COPIED them on first run, and a user who removes that mod should still find
-- their settings here. autobind simply stops reading and writing them.
for _, configName in ipairs(configFilesNames) do
    Files[configName] = Paths.settings .. configName .. ".json"
end

local currentBranches = {
    main = "main",
    beta = "beta"
}

--[[
    The channel, cached in memory between writes.

    getBranchFile IS ON THE RENDER PATH. It reads branch.txt off disk - open,
    read, close - and the update window calls it from inside draw, every frame:
    the Confirm header's cache key (ui/menus.lua confirmHeader), the Changes
    tooltip and the Check-again tooltip, both of which build their string with
    :format() whether or not the tooltip is showing, plus a fourth on the
    `ahead` path and three more on the changelog page. That is three to four
    file opens PER FRAME for a value that changes when the user switches
    channel and at no other time.

    Cached rather than read-once, and INVALIDATED on write rather than
    assigned: setBranchFile can fail (read-only config dir, disk full), and on
    that path the file still holds the old channel. Clearing the cache makes
    the next read go and find out, which is exactly what the uncached version
    did. Observable behaviour is unchanged.

    The one thing this gives up is noticing branch.txt EDITED BY HAND while the
    game runs; that now lands on the next channel switch or reload. Nothing
    else writes the file - setBranchFile is the only writer, from the
    first-run seed below and from setBranch.
]]
local branchCache

local function setBranchFile(branch)
    if not currentBranches[branch] then
        return
    end
    local file = io.open(Files.branch, "w")
    if not file then
        print("Unable to write branch file: " .. Files.branch)
        return
    end
    file:write(branch)
    file:close()
    branchCache = nil
end

local function getBranchFile()
    if branchCache then return branchCache end
    local resolved = currentBranches.main
    local file = io.open(Files.branch, "r")
    if file then
        local content = file:read("*a")
        file:close()
        if content then
            content = content:match("%w+")
            if content and currentBranches[content] then
                resolved = currentBranches[content]
            end
        end
    end
    branchCache = resolved
    return resolved
end

if not doesFileExist(Files.branch) then
    setBranchFile(defaultBranch)
end

local function getBranchUrl(url, branch)
    if currentBranches[branch] then
        return string.format("%s-/raw/%s/", url, branch)
    end
    return nil
end

local branchPrefix = getBranchUrl(scriptUrl, getBranchFile())

-- AutoVest uses the account-scoped API response rather than the old static
-- skins.json array. The response envelope also carries version/timestamp
-- metadata for future cache validation.
local autoVestSkinsUrl = "https://akacross.com/api/skins?user_id=3e8289af-7728-465f-aad6-0e1a4d2ee9f7&entry_number=1&format=json"

local function setBranch(branch)
    branchPrefix = getBranchUrl(scriptUrl, branch)
    setBranchFile(branch)
    updateBranchUrls()
end

local assetsUrl = getBranchUrl("https://gitlab.com/akacross/assets/", "main")

--[[
    THE ASSETS THIS RELEASE DRAWS WITH, for the release manifest.

    Paths are relative to resource/. The generator (lib/akacross/test/
    manifest.lua --assets-root) hashes each one into the manifest, so a
    REPUBLISHED atlas reaches installs that already have the old one - they
    used to be fetched only when missing, which is how a new DDS layout and an
    old DDS end up in the same install.

    `lazy`: the skin atlas is ~19 MB and is only needed when the Skins window
    is first opened, so startup plans it and waitAndLoadTexture fetches it.
    `fallback`: the PNG variant, tried once if the DDS download fails.
]]
local ASSETS = {
    {
        -- literal paths and URLs: the generator reads this table out of the
        -- FILE, so a concatenation here would be invisible to it
        path = 'autobind/sa_skins.dds',
        url = 'https://gitlab.com/akacross/assets/-/raw/main/sa_skins.dds',
        lazy = true,
        fallback = {
            path = 'autobind/sa_skins.png',
            url = 'https://gitlab.com/akacross/assets/-/raw/main/sa_skins.png',
        },
    },
}
local Urls = {
    libraries = branchPrefix .. "lib/",
    resource = branchPrefix .. "resource/",
    script = branchPrefix .. scriptName .. ".lua",
    update = branchPrefix .. "update.json",
    changelog = branchPrefix .. "changelog.json",
    skins = autoVestSkinsUrl,
    names = branchPrefix .. "names.json",
    skinImage = assetsUrl .. "sa_skins.png",
    skinImageDds = assetsUrl .. "sa_skins.dds"
}

function updateBranchUrls()
    Urls.libraries = branchPrefix .. "lib/"
    Urls.resource = branchPrefix .. "resource/"
    Urls.script = branchPrefix .. scriptName .. ".lua"
    Urls.update = branchPrefix .. "update.json"
    Urls.changelog = branchPrefix .. "changelog.json"
    Urls.skins = autoVestSkinsUrl
    Urls.names = branchPrefix .. "names.json"
    Urls.skinImage = assetsUrl .. "sa_skins.png"
    Urls.skinImageDds = assetsUrl .. "sa_skins.dds"
end

local function safeRequire(moduleName)
    local ok, result = pcall(require, moduleName)
    return ok, result
end

--[[
    WHERE THE VERSION MINIMUMS WENT (b57)

    This table used to carry `version =` pins, and a second list further down
    pinned autobind's own modules. Both only covered what the ENTRY uses: when
    one library started needing a newer copy of another, nothing asked for it,
    and a hand-kept pin could (and twice did) fall behind its file. The
    minimums now come from the release manifest, lib/autobind/manifest.lua,
    generated per release by lib/akacross/test/manifest.lua with every file of
    the require closure at the version it was built against. The version notes
    left in the comments below are history.
]]
local dependencies = {
    {required = false, name = 'ltn12', var = 'ltn12', localFile = "ltn12.lua"},
    {required = false, name = 'mime', var = 'mime', 
        localFiles = {
            "mime.lua",
            "mime/core.dll"
        }
    },
    {required = false, name = 'ssl.https', var = 'https', 
        localFiles = {
            "ssl.dll",
            "ssl.lua", 
            "ssl/https.lua"
        }
    },
    {required = false, name = 'socket.http', var = 'http', 
        localFiles = {
            "socket.lua",
            "socket/core.dll",
            "socket/ftp.lua",
            "socket/headers.lua",
            "socket/http.lua",
            "socket/smtp.lua",
            "socket/tp.lua"
        }
    },
    {required = false, name = 'socket.url', var = 'url', localFile = "socket/url.lua"},
    {required = false, name = 'lfs', var = 'lfs', localFile = "lfs.dll"},
    {required = false, name = 'lanes', var = 'lanes', 
        localFiles = {
            "lanes.lua",
            "lanes/core.dll"
        }, 
        callback = function(module) return module.configure() end
    },
    {required = false, name = 'vector3d', var = 'vector3d', localFile = "vector3d.lua"},
    {required = false, name = 'inicfg', var = 'inicfg', localFile = "inicfg.lua"},
    {required = false, name = 'sampfuncs', var = 'sampfuncs', localFile = "sampfuncs.lua"}, 
    {required = true, name = 'moonloader', var = 'moonloader', localFile = "moonloader.lua"}, 
    {required = true, name = 'ffi', var = 'ffi'},
    {required = true, name = 'memory', var = 'mem'},
    {required = true, name = 'vkeys', var = 'vk', localFile = "vkeys.lua"},
    {required = true, name = 'game.keys', var = 'gkeys',
        localFiles = {
            "game/globals.lua", 
            "game/keys.lua", 
            "game/models.lua", 
            "game/weapons.lua"
        }
    },
    {required = true, name = 'windows.message', var = 'wm',
        localFiles = {
            "windows/init.lua",
            "windows/message.lua"
        }
    },
    {required = true, name = 'akacross.mimgui', var = 'imgui',
        localFiles = {
            "akacross/mimgui/init.lua",
            "akacross/mimgui/loader.lua",
            "akacross/mimgui/guard.lua",
            "akacross/mimgui/settings.lua",
            "akacross/mimgui/v1_72/init.lua",
            "akacross/mimgui/v1_72/imgui.lua",
            "akacross/mimgui/v1_72/cdefs.lua",
            "akacross/mimgui/v1_72/dx9.lua",
            "akacross/mimgui/v1_72/win32.lua",
            "akacross/mimgui/v1_72/cimguidx9_v1_72.dll",
            "akacross/mimgui/v1_92_8/init.lua",
            "akacross/mimgui/v1_92_8/imgui.lua",
            "akacross/mimgui/v1_92_8/cdefs.lua",
            "akacross/mimgui/v1_92_8/dx9.lua",
            "akacross/mimgui/v1_92_8/win32.lua",
            "akacross/mimgui/v1_92_8/cimguidx9_v1_92_8.dll"
        }
    },
    {required = true, name = 'encoding', var = 'encoding',
        localFiles = {
            "encoding.lua",
            "iconv.dll"
        }
    },
    {required = true, name = 'fAwesome5', var = 'fa', localFile = "fAwesome5.lua", resourceFile = "fonts/fa-solid-900.ttf"},
    {required = false, name = 'samsungSans', resourceFile = "fonts/SamsungSans-Medium.ttf"},
    {required = true, name = 'akacross.notifications', var = 'notification', localFile = "akacross/notifications.lua"},
    {required = true, name = 'samp.events', var = 'sampev',
        localFiles = {
            "samp/events.lua",
            "samp/raknet.lua",
            "samp/synchronization.lua",
            "samp/events/bitstream_io.lua",
            "samp/events/core.lua",
            "samp/events/extra_types.lua",
            "samp/events/handlers.lua",
            "samp/events/utils.lua"
        }
    },
    {required = true, name = 'akacross.carbJsonConfig', var = 'cjc', localFile = "akacross/carbJsonConfig.lua"},
    {required = true, name = "akacross.downloads", var = "downloadManager", localFile = "akacross/downloads.lua"},
    {required = true, name = "akacross.colors", var = "colors", localFile = "akacross/colors.lua"},
    {required = true, name = "akacross.imgui_funcs", var = "imgui_funcs", localFile = "akacross/imgui_funcs.lua"}, -- 0.2.2: mouseCapture/mouseAllUp/mouseCaptureReset. The file had already grown them under a _VERSION still reading 0.2.1, so every install counted as satisfied and never redownloaded
    {required = true, name = "akacross.functions", var = "extra_funcs", localFile = "akacross/functions.lua"}, -- was missing from this manifest: fresh installs had nothing to download it and died at require()
    {required = true, name = "akacross.cursor", var = "cursorM", localFile = "akacross/cursor.lua"}, -- refcounted cursor/input/player-lock owner; shared with autologin
    -- UI scaling, promoted out of autobind/ui/scale.lua so the mods split off
    -- from autobind size through one implementation. autobind/ui/scale.lua is
    -- now a re-export of this, which makes the entry REQUIRED: without the file
    -- the shim's require fails and every scaleM.* call site dies with it.
    {required = true, name = "akacross.scale", var = "sharedScaleM", localFile = "akacross/scale.lua"},
    -- The window registry, promoted out of this entry (it was written against
    -- these five pieces: the `menu` descriptors, buildWindowSizes,
    -- clampWindowPositions, the cursorM.register loop and the render loop).
    -- REQUIRED: without it there is no render loop and no window draws at all.
    {required = true, name = "akacross.window", var = "windowM", localFile = "akacross/window.lua"}, -- 0.4.1: the pin must track the file - 0.4.0 scaled titlebarHeight, and an install left on 0.4.0 counts as satisfied and never redownloads
    --[[
        THE theme, since ui/style.lua 0.3.0 stopped carrying a second copy of
        it. Required, and listed here at all for a reason that predates that
        change: ui/menus.lua has required this file for its section/card
        helpers since it was split out, but nothing ever put it in this
        manifest - so the pre-require scan did not fetch it and a fresh install
        had nothing on disk to satisfy the require. The same hole, and the same
        fix, as akacross.functions above.
    ]]
    {required = true, name = "akacross.style", localFile = "akacross/style.lua"}, -- 0.8.0: the pin must track the file - 0.4.0 added titleBar(), and everything since (card, accent parameterisation) shipped under a pin that still said 0.4.0. It said 0.7.0 against an 0.8.0 file for the same reason; this is the second time
    -- The config registry. autobind.core requires it directly (it replaced the
    -- four hand-maintained load/save/reset/clear lists in there), so a missing
    -- file means no config layer at all: REQUIRED.
    {required = true, name = "akacross.config", var = "configM", localFile = "akacross/config.lua"},
    -- The library resolver. Not required to RUN: the init callback soft-requires
    -- it before any module, and resolves this release's manifest against every
    -- installed mod's (akacross.deps TIER 2). Listed so a missing copy is fetched.
    {required = false, name = "akacross.deps", localFile = "akacross/deps.lua"},
    -- SHA-256 for the manifest: deps soft-requires it to verify downloads and
    -- to tell a locally edited library from the published one. Optional - an
    -- install without it falls back to the parse check.
    {required = false, name = "akacross.hash", localFile = "akacross/hash.lua"},
    -- Per-username list profiles. autobind.skins and autobind.names are built
    -- on it and the vest check reads both, so a missing file means no skin or
    -- name matching at all: REQUIRED.
    {required = true, name = "akacross.profiles", localFile = "akacross/profiles.lua"},
    -- The shared roleplay facts (mute, identity, org, mode, lawyer). autobind
    -- feeds it and every mod split out of autobind derives the same facts from
    -- the same chat stream - see SPLIT_RP.md A3.
    {required = true, name = "akacross.login", var = "loginM", localFile = "akacross/login.lua"},
    {required = true, name = "akacross.rp", var = "rpM", localFile = "akacross/rp.lua"}, -- 0.2.2: defaulted->known now fires onProfile (see hud 1.4.41); a pin left at 0.1.0 keeps old installs on a copy that never fires it
    -- MoonLoader's D3D font layer: the refcounted font cache, the measurement
    -- and the alignment convention that hud.lua, badge.lua, hud.lua (the mod)
    -- and admintools each had a private copy of. REQUIRED: autobind.hud
    -- top-requires it, so a missing file means the module fails to load and
    -- the entry dies with it - the same contract akacross.scale/window/config
    -- already have.
    {required = true, name = "akacross.render", var = "renderM", localFile = "akacross/render.lua"},
    -- Leveled chat/console output (the `logger` global, /ab log). Required
    -- here so self-heal fetches it; the entry requires it itself earlier,
    -- before the autobind modules, since they make their scopes at load.
    {required = true, name = "akacross.log", var = "logM", localFile = "akacross/log.lua"},
    {required = true, name = "akacross.overlay_client", localFiles = {
        "akacross/overlay_client.lua", "akacross/overlay_host.lua",
        "akacross/overlay_queue.lua", "akacross/overlay_painter.lua",
        "akacross/overlay_windows.lua",
        "akacross/draw.lua", "akacross/draw_imgui.lua", "akacross/fonts.lua",
    }},
    -- The SA-MP textdraw pool reader. OPTIONAL and guarded at its one call
    -- site: it is new to the shared runtime, and an install whose
    -- lib/akacross/ predates it must still start. Without it the object-loading
    -- notice falls back to matching the server's colour tokens directly.
    {required = false, name = "akacross.textdraw", var = "textdrawM", localFile = "akacross/textdraw.lua"},
    -- One owner per dialog across scripts, and the local dialog-id blocks.
    -- Required: without it nothing drives the locker/storage dialogs at all.
    {required = true, name = "akacross.dialog", var = "dialogM", localFile = "akacross/dialog.lua"},
    {required = true, name = "akacross.gangzones", localFile = "akacross/gangzones.lua"},
    -- Cross-script ownership arbitration. autobind does not use it - it claims
    -- nothing now that gearbox/speedo and the map/router have their own mods.
    -- It stays in the manifest purely as the shipping vehicle: `driving` and
    -- `fastmap` soft-require it and neither has a bootstrap of its own, so this
    -- is what puts the file on disk. required = false: never block startup on it.
    {required = false, name = "akacross.claims", localFile = "akacross/claims.lua"},
    -- Same deal: the shared rebind editor is used by `driving` and `fastmap`,
    -- not by autobind (which has its own, older one in autobind/keybinds.lua).
    -- Listed so the bootstrap ships it; never required to start autobind.
    {required = false, name = "akacross.hotkeys", localFile = "akacross/hotkeys.lua"},
    {required = false, name = "akacross.keybinds", localFile = "akacross/keybinds.lua"}, -- UI editor over the shared UI-free hotkey runtime
    -- Likewise the shared Interface tab (UI scale + the mod's own overlay
    -- scale). autobind has its own settings UI and does not use it.
    {required = false, name = "akacross.interface", localFile = "akacross/interface.lua"},
    --[[
        The shared pivot list and colour editor. autobind wrote both, and they
        were lifted out when vstorage needed them; ui/style.lua 0.2.2 re-exports
        the shared copies under the same names rather than keeping a second set.

        REQUIRED as of ui/style.lua 0.3.0. It was optional while that file
        kept byte-identical local copies to fall back on; those are gone, so
        there is one implementation and this is where it comes from. Safe to
        harden because the pre-require scan above already fetches every
        localFile before any autobind module is required - the fallback was
        covering a case that could not happen.
    ]]
    {required = true, name = "akacross.ui", localFile = "akacross/ui.lua"},
    {required = true, name = "akacross.textures", var = "textureLoaderM", localFile = "akacross/textures.lua"},
    {required = true, name = "akacross.font_atlas", var = "fontAtlasM", localFile = "akacross/font_atlas.lua"},
    {required = true, name = "akacross.player", localFile = "akacross/player.lua"},
    {required = false, name = "autobind.modules", 
        localFiles = {
            "autobind/core.lua",
            "autobind/utils.lua",
            "autobind/errors.lua",
            "autobind/keybinds.lua", 
            "autobind/commands.lua", 
            "autobind/capture.lua", 
            "autobind/chat.lua", 
            "autobind/skins.lua",
            "autobind/names.lua",
            "autobind/vest.lua", 
            "autobind/lockers.lua", 
            "autobind/features.lua", 
            "autobind/hud.lua",
            -- autobind/camera.lua is NOT here: the sticky camera became its own
            -- mod (camera.lua + lib/camera/) in 83a1e24, which deleted the
            -- `Camera` config table from this file. The module was left behind
            -- on disk and in this list, so self-heal kept downloading and
            -- validating a file nothing requires - and it still read `Camera`,
            -- which is why the unresolved-globals audit flagged it. See
            -- docs/SPLIT_RP.md and lib/camera/camera.lua's own header, which
            -- already said "autobind's copy has been deleted".
            "autobind/ui/scale.lua",
            "autobind/ui/style.lua",
            "autobind/ui/widgets.lua", 
            "autobind/ui/menus.lua"
        }
    }
}

-- Moonloader 26 already provides these functions in moonloader.asi.
-- Moonloader 27 and newer depend on an external memory.lua. If it is
-- missing, the script will not download it automatically. The player must
-- downgrade to Moonloader 26 or install the required memory.lua manually.

-- 404-poison guard: a raw-URL 404 returns an HTML error page that the
-- downloader happily saves as .lua, and the next require() then bricks the
-- install. Every downloaded file must pass this BEFORE being trusted:
-- non-empty, not an error page, and .lua files must actually parse.
local function validateDownloadedFile(path)
    local file = io.open(path, "rb")
    if not file then
        return false, "unreadable"
    end
    local head = file:read(256) or ""
    file:close()
    if #head == 0 then
        return false, "empty file"
    end
    if head:find("^%s*<") or head:find("^%s*404") then
        return false, "error page (404?)"
    end
    if path:lower():find("%.lua$") then
        local chunk, parseErr = loadfile(path)
        if not chunk then
            return false, "Lua parse: " .. tostring(parseErr)
        end
    end
    return true
end

-- Install a staged download over its target. os.rename fails under
-- Wine/Windows while ANY handle is still attached to either file (seen
-- 2026-07-16: the downloader's handle on a just-finished .new); fall back
-- to a byte copy, which only needs write access to the target.
local function installStagedFile(staging, target)
    os.remove(target)
    if os.rename(staging, target) then
        return true
    end
    local src = io.open(staging, "rb")
    if not src then
        return false, "cannot read staged file"
    end
    local content = src:read("*a")
    src:close()
    local dst, openErr = io.open(target, "wb")
    if not dst then
        return false, "cannot write target: " .. tostring(openErr)
    end
    dst:write(content)
    dst:close()
    os.remove(staging)
    return true
end

-- Startup barrier: the bootstrap main() below waits on this instead of
-- reloading the script. `ready` flips at the very end of the dependency
-- callback; `runMain` is the real main loop the callback assigns; `failed`
-- carries a fatal bootstrap error; `downloadResult` hands the async
-- download outcome to the main coroutine; `initCallback` is the deferred
-- init when dependencies had to be downloaded first.
local startup = {
    ready = false, failed = nil, runMain = nil, downloadResult = nil,
    initCallback = nil, t0 = os.clock(),
    -- drives the native progress window (see the bootstrap onD3DPresent):
    -- status one of checking/downloading/initializing/failed; current = file
    -- being fetched; done/total = counters; message = failure detail
    progress = { status = "checking", current = "", done = 0, total = 0, message = nil },
}
--[[
    Startup timing, at debug level in the `startup` category.

    Most of these run before the logger exists, so they are kept here and
    handed to it when it is made (initLogger), where they wait with everything
    else for the saved levels. A stage at warn or worse is printed straight
    away while there is no logger: that is the failure path, and a script that
    dies during startup never gets as far as loading its config.
]]
local startupPending = {}
local function startupStage(msg, level)
    level = level or 'debug'
    local line = ("%.2fs %s"):format(os.clock() - startup.t0, msg)
    if logger then
        logger.scope('startup').log(level, line)
    elseif level == 'error' or level == 'warn' then
        print(("[%s] startup: %s"):format(level:upper(), line))
    else
        startupPending[#startupPending + 1] = {level, line}
    end
end

-- A path existing is not enough: a zero-byte or unreadable file (crashed
-- download, disk hiccup) must count as MISSING so it goes back through the
-- validated download path instead of poisoning a require() later.
local function fileMissingOrEmpty(path)
    if not doesFileExist(path) then
        return true
    end
    local file = io.open(path, "rb")
    if not file then
        return true
    end
    local size = file:seek("end")
    file:close()
    return not size or size == 0
end

local function downloadFiles(fileTable, onCompleteCallback)
    -- count the whole batch BEFORE starting any download: a callback that
    -- fires synchronously (tiny/cached file) must not zero the counter
    -- while later files are still unqueued
    local total = #fileTable
    local completed = 0
    local finished = false

    startup.progress.status = "downloading"
    startup.progress.total = total
    startup.progress.done = 0

    local function onAllDownloadsDone()
        -- Validate OUTSIDE the download callbacks: MoonLoader fires status
        -- 6 before the downloader flushes/closes the file, so reading it
        -- in-callback can see 0 bytes (the "first file is empty" bug -
        -- and the earlier os.remove on that open handle failed silently,
        -- which is why a manual reload used to "fix" it: the bytes had
        -- flushed by then). errors.lua is NOT loaded on this pre-module
        -- path - raw lua_thread.create must stay.
        lua_thread.create(function()
            wait(250) -- settle: let the downloader flush and close handles
            local invalidFiles = {}
            for _, file in ipairs(fileTable) do
                local okFile, why
                for attempt = 1, 8 do
                    okFile, why = validateDownloadedFile(file.path)
                    if okFile or (why ~= "empty file" and why ~= "unreadable") then
                        break -- valid, or definitively bad (error page / parse failure)
                    end
                    startupStage(("still waiting on %s (attempt %d: %s)"):format(file.path, attempt, why))
                    wait(250)
                end
                if okFile then
                    startupStage("validated " .. file.path)
                else
                    if os.remove(file.path) then
                        startupStage(("discarded invalid download %s (%s)"):format(file.path, tostring(why)), "warn")
                    else
                        startupStage(("invalid download %s (%s) could not be deleted - possibly still mid-write; it will be re-checked next launch"):format(file.path, tostring(why)), "warn")
                    end
                    table.insert(invalidFiles, {url = file.url, path = file.path, reason = why})
                end
            end
            onCompleteCallback(#invalidFiles == 0, invalidFiles)
        end)
    end

    if total == 0 then
        onCompleteCallback(false, {})
        return
    end

    for _, file in ipairs(fileTable) do
        local folderPath = file.path:match("^(.*)[\\/].+$")
        if folderPath and #folderPath > 0 then
            createDirectory(folderPath)
        end

        startup.progress.current = file.url:match("([^/]+)$") or file.url
        startupStage("downloading " .. file.url)
        downloadUrlToFile(file.url, file.path, function(id, status, p1, p2)
            if status == 6 and not finished then
                completed = completed + 1
                startup.progress.done = completed
                startup.progress.current = file.url:match("([^/]+)$") or file.url
                if completed >= total then
                    finished = true
                    startup.progress.status = "validating"
                    onAllDownloadsDone()
                end
            end
        end)
    end
end

local missingFiles = {}
local function checkAndDownloadDependencies(callback)
    for _, dep in ipairs(dependencies) do
        local filesMissing = false

        local libFiles = dep.localFiles or (dep.localFile and { dep.localFile })
        if libFiles then
            for _, file in ipairs(libFiles) do
                local fullPath = Paths.libraries .. file:gsub("/", "\\")
                if fileMissingOrEmpty(fullPath) then
                    filesMissing = true
                    table.insert(missingFiles, {
                        url = Urls.libraries .. file,
                        path = fullPath
                    })
                end
            end
        end

        if dep.resourceFile then
            local fullPath = Paths.resource .. dep.resourceFile:gsub("/", "\\")
            if fileMissingOrEmpty(fullPath) then
                filesMissing = true
                table.insert(missingFiles, {
                    url = Urls.resource .. dep.resourceFile,
                    path = fullPath
                })
            end
        end
    end

    -- An akacross.deps older than 0.5.0 cannot resolve release manifests, and
    -- only MISSING files are fetched above. Replace it once per script version:
    -- the marker stops a branch still serving the old copy from being refetched
    -- on every launch.
    do
        local depsPath = Paths.libraries .. "akacross\\deps.lua"
        if not fileMissingOrEmpty(depsPath) then
            local file = io.open(depsPath, "rb")
            local text = file and file:read("*a") or ""
            if file then file:close() end
            if not text:find("function deps.sync", 1, true) then
                local markerPath = Paths.settings .. ".depsboot"
                local marker = io.open(markerPath, "rb")
                local seen = marker and marker:read("*a")
                if marker then marker:close() end
                if seen ~= scriptVersion then
                    createDirectory(Paths.settings)
                    marker = io.open(markerPath, "wb")
                    if marker then marker:write(scriptVersion); marker:close() end
                    table.insert(missingFiles, {url = Urls.libraries .. "akacross/deps.lua", path = depsPath})
                end
            end
        end
    end

    startupStage(("dependency scan: %d file(s) missing or empty"):format(#missingFiles))
    if #missingFiles == 0 then
        callback()
        return
    end

    -- Deferred init: downloads run async and validate in a background
    -- thread; the bootstrap main() coroutine picks up the result via the
    -- startup barrier and runs the init callback itself - no reload.
    startup.initCallback = callback
    downloadFiles(missingFiles, function(downloadResult, invalidFiles)
        startup.downloadResult = { ok = downloadResult, invalid = invalidFiles or {} }
    end)
end

-- Bootstrap main: SAMP-FREE. Runs at game load and drives only the
-- dependency phase - scan, download (native progress window, no chat),
-- validate, then in-place init once ready. NO SAMP calls here: SAMPFUNCS/
-- CLEO and the SAMP API need not exist yet; the SAMP gate lives in
-- startup.runMain (the real init). Reload stays only as the fallback if
-- in-place init fails.
function main()
    local defaultFont = Files.trebucbd
    assert(doesFileExist(defaultFont), string.format('[%s] Font "%s" doesn\'t exist!', shortName:upper(), defaultFont))

    if #missingFiles > 0 then
        startup.progress.status = "downloading"
        startupStage(("%d dependency file(s) missing - downloading"):format(#missingFiles), "warn")
    end

    local lastHeartbeat = os.clock()
    while true do
        if startup.ready and startup.runMain then break end

        if startup.failed then
            startup.progress.status = "failed"
            startup.progress.message = startup.failed
            startupStage("startup failed: " .. tostring(startup.failed), "error")
            wait(-1)
        end

        -- downloads that never complete (dead network) would otherwise be
        -- silent forever; keep a low-frequency heartbeat in the log
        if os.clock() - lastHeartbeat > 30 then
            lastHeartbeat = os.clock()
            startupStage("still waiting on dependency downloads...")
        end

        if startup.downloadResult then
            local result = startup.downloadResult
            startup.downloadResult = nil
            if result.ok and startup.initCallback then
                startup.progress.status = "initializing"
                startupStage("downloads validated - initializing in place (no reload)", "info")
                local okInit, initErr = pcall(startup.initCallback)
                if okInit and startup.repairing then
                    wait(-1) -- akacross.deps reloads the script once the repair lands
                end
                if not okInit or not startup.ready then
                    -- fallback: the old full-reload path, kept as safety net
                    startupStage("in-place init failed" .. (initErr and (": " .. tostring(initErr)) or "") .. " - reloading script as fallback", "error")
                    wait(500)
                    thisScript():reload()
                    wait(-1)
                end
            else
                for _, file in ipairs(result.invalid) do
                    startupStage(("download failed: %s -> %s"):format(file.url, tostring(file.reason)), "error")
                end
                startup.failed = #result.invalid > 0
                    and "dependency downloads failed validation (see log)"
                    or "dependency downloads failed (connection?)"
            end
        end

        wait(50)
    end

    startup.runMain()
end

-- Native progress window for the dependency phase - MoonLoader core render
-- API only (no SAMP, no downloaded lib like mimgui, which may itself be
-- downloading). Draws a small centred panel while there is work to show;
-- the real onD3DPresent (defined in the init callback) overwrites this
-- global once init completes, so the window vanishes on its own. Every draw
-- is pcall-guarded - a render hiccup must never break the bootstrap.
local bootstrapFont = nil
local function drawBootstrapWindow()
    local p = startup.progress
    -- nothing to show: no downloads in flight and not in a failed state
    if startup.ready then return end
    if p.status ~= "downloading" and p.status ~= "validating"
       and p.status ~= "initializing" and p.status ~= "failed" then
        return
    end

    if not bootstrapFont then
        bootstrapFont = renderCreateFont("Trebuchet MS", 9, 0x1 + 0x4) -- bold + antialias
    end

    local sw, sh = getScreenResolution()
    local w, h = 360, 74
    local x, y = (sw - w) / 2, sh * 0.80
    local bg     = 0xE6000000
    local border = 0xFF2D7D46
    local white  = 0xFFFFFFFF
    local grey   = 0xFFB0B0B0
    local red    = 0xFFBA4747

    renderDrawBoxWithBorder(x, y, w, h, bg, 1.0, border)

    renderFontDrawText(bootstrapFont, "autobind {A0A0A0}- preparing", x + 12, y + 8, white)

    local line, colr
    if p.status == "failed" then
        line = "Failed: " .. tostring(p.message or "see log")
        colr = red
    elseif p.status == "downloading" then
        line = ("Downloading dependencies  %d / %d"):format(p.done, math.max(p.total, 1))
        colr = white
    elseif p.status == "validating" then
        line = "Validating downloads..."
        colr = white
    else
        line = "Initializing..."
        colr = white
    end
    renderFontDrawText(bootstrapFont, line, x + 12, y + 30, colr)

    if p.current and #p.current > 0 and p.status == "downloading" then
        local name = #p.current > 46 and (p.current:sub(1, 43) .. "...") or p.current
        renderFontDrawText(bootstrapFont, "{909090}" .. name, x + 12, y + 50, grey)
    end
end

function onD3DPresent()
    -- bootstrap-only handler; replaced by the real one after init
    if terminating then return end
    pcall(drawBootstrapWindow)
end

local okScript, resultScript = pcall(checkAndDownloadDependencies, function()
statusMessages = {success = {}, failed = {}}
startupStage("dependencies present - initializing")

--[[
    LIBRARY SYNC, before a single module is required.

    akacross.deps resolves this release's manifest (lib/autobind/manifest.lua)
    against every other installed mod's and repairs what is missing, stale or
    incompatible - reading versions from file text, so a stale module that would
    crash on require() is still caught. It reloads the script when done. A
    library another installed mod needs older is left alone and logged.

    With no manifest for this exact version (a working copy, or an entry that
    arrived through a pre-b57 updater) it fetches it first: the branch copy when
    its version matches - it may carry maintainer edits - else this version's
    tag.
]]
do
    local okDeps, depsM = pcall(require, 'akacross.deps')
    if okDeps and type(depsM) == 'table' and depsM.sync then
        local repairing = depsM.sync{
            label = shortName:upper(),
            mod = scriptName,
            version = scriptVersion,
            manifestUrls = {
                Urls.libraries .. scriptName .. "/manifest.lua",
                ("https://gitlab.com/akacross/%s/-/raw/%s/lib/%s/manifest.lua"):format(scriptName, scriptVersion, scriptName),
            },
            reload = function() thisScript():reload() end,
        }
        if repairing then
            startup.repairing = true
            startup.progress.status = "downloading"
            startupStage("repairing libraries from the release manifest - reloading when done", "warn")
            return
        end
    else
        startupStage("akacross.deps is missing or older than 0.5.0 - library versions not checked this launch", "warn")
    end
end

--[[
    THE LOGGER (akacross.log): the script's shared one, which is also what
    the modules' require('akacross.log').scope(...) calls reach.

    Nothing it is given is shown until the config loads and syncLogSettings
    applies the player's levels (see core.onConfigsLoaded below); until then it
    holds what it is given, startup stages included. Required like any other
    library: the bootstrap above has already fetched it if it was missing.
]]
local saveLogSettings -- assigned once core and Settings exist
logger = require('akacross.log').new{
    shared = true,
    name = scriptName,   -- on each line of logs\akacross.log, which every mod shares
    chat = function(text)
        if chatMessageTemp then chatMessageTemp(text, clr_WHITE, clr_GREY) end
    end,
    onChange = function(l) if saveLogSettings then saveLogSettings(l) end end,
}
for _, pending in ipairs(startupPending) do
    logger.scope('startup').log(pending[1], pending[2])
end
startupPending = {}

-- The entry's own scopes, in one table: this callback is one function, and
-- Lua caps a function at 200 locals.
local logs = {
    startup = logger.scope('startup'),
    config = logger.scope('config'),
    ui = logger.scope('ui'),
    hud = logger.scope('hud'),
    assets = logger.scope('assets'),
    cursor = logger.scope('cursor'),
    lockers = logger.scope('lockers'),
    features = logger.scope('features'),
    capture = logger.scope('capture'),
    rp = logger.scope('rp'),
}

-- (SAMP-API compat - RakLua/SF.lua, or SAMPFUNCS - was loaded at the very
-- top of the script; the download phase stays SAMP-call-free regardless.)

-- Modules split out of this file live in lib/autobind/ and load into this
-- same Lua state (most functions stay global transitionally). utils must load
-- before the dependency loop below: it provides compareVersions and
-- removeScriptPath, which the loop's version checks and error paths use.
-- Self-owned code that ships with every release (autobind modules +
-- akacross libs). updateScript re-downloads this whole set together with
-- the entry so a new entry can never run against stale modules - the
-- script version acts as the master version of the set. The release
-- manifest (update.json `files`) overrides this list when present, which
-- also covers files a NEW version adds that this entry doesn't know about.
local updateFiles = {}
for _, dep in ipairs(dependencies) do
    if dep.name == "autobind.modules" or dep.name:find("^akacross%.") then
        for _, depFile in ipairs(dep.localFiles or {dep.localFile}) do
            table.insert(updateFiles, depFile)
        end
    end
end

local core = require('autobind.core')
core.setup({
    Paths = Paths, Files = Files, Urls = Urls,
    scriptPath = scriptPath, scriptName = scriptName, scriptVersion = scriptVersion,
    scriptUrl = scriptUrl, shortName = shortName, workingDir = workingDir,
    getBranchFile = getBranchFile, setBranch = setBranch,
    getBranchUrl = function(branch) return getBranchUrl(scriptUrl, branch) end,
    updateFiles = updateFiles, validateFile = validateDownloadedFile,
    installFile = installStagedFile
})
local utils = require('autobind.utils')
utils.init(core)
local errors = require('autobind.errors') -- provides safeCall/captureError globals; logs to logs/autobind/errors-*.log and optionally reports to a Sentry-compatible API (config/autobind/errors.json)
errors.init(core)
-- Wanted list + charges moved to the `wanted` mod (config/wanted/, SPLIT_RP.md B3).
local keybindsM = require('autobind.keybinds') -- de-globalized: use keybindsM.* (locker-key setup/reset, decodeKeyLParam, renderKeybinds)
local commandsM = require('autobind.commands') -- de-globalized: use commandsM.* (registrars, clientCommands table)
commandsM.init(core)
local captureM = require('autobind.capture') -- de-globalized: use captureM.* (capture loops, gangzone pool cache, updateFaction)
local skinsM = require('autobind.skins') -- per-username skin profiles (pure; init runs after loadAllConfigs)
local namesM = require('autobind.names') -- per-username name profiles, same machinery (akacross.profiles)
local vestM = require('autobind.vest') -- de-globalized: use vestM.* (resetAccepterAndBodyguard + vest send/accept)
local lockersM = require('autobind.lockers') -- NOT `lockers`: that's the entry's runtime state table (shadowing hazard)
lockersM.init(core)
local hudM = require('autobind.hud') -- de-globalized: use hudM.* (createFonts/createFont/drawElements/dragElements)
local scaleM = require('autobind.ui.scale') -- centralized resolution-aware UI scaling (leaf: only requires mimgui). See docs/RESPONSIVE_UI_PLAN.md

--[[
    Cross-script ownership (akacross.claims): autobind claims exactly ONE
    thing, and only since b54.

    It claims nothing for the extractions - gearbox/speedo went to `driving`,
    the map/router to `fastmap`, the wanted list to `wanted` and vehicle
    storage to `vstorage`, and every one of those was DELETED here rather than
    left to arbitrate. A deleted feature has nothing to contend for, and those
    mods declare `supersedes = {'autobind'}` and win by default against a
    script that never claims.

    THE EXCEPTION IS THE FACTION BADGE, which was never extracted. `badge.lua`
    and `hud` both draw the same badge off the same player colour, this element
    still draws its own, and before b54 all three drew at once. So the HUD
    module claims `badge.render` at a negative priority - it loses to both, and
    the element goes quiet instead of stacking a third badge on screen. The
    setup lives next to the element that reads it; see lib/autobind/hud.lua.
]]
--[[
    GUARDED, because this line runs BEFORE the version-pin check below.

    The pin bumped to 0.3.1 for exactly this function, and the pin machinery
    redownloads and reloads a stale module - but it does so ~100 lines further
    down. An install carrying hud 0.3.0 would reach this call first and die on
    `attempt to call field 'setupClaims' (a nil value)`, never getting far
    enough to be repaired. The pin fixes the next launch; this stops the one
    that discovers the problem from being the one that breaks.
]]
if hudM.setupClaims then hudM.setupClaims(scriptName) end
local widgetsM = require('autobind.ui.widgets') -- before ui.style: pivotTypes there uses getImGuiFontIcon at load
local styleM = require('autobind.ui.style')
-- de-globalized (widgets + style): the exports are bound by name here so
-- the many call sites below read unchanged as entry locals
local getImGuiFontIcon, createFontMenuElement = widgetsM.getImGuiFontIcon, widgetsM.createFontMenuElement
local imguiRGBA, pivotTypes = styleM.imguiRGBA, styleM.pivotTypes
local apply_custom_style, editColor, undoColor = styleM.apply_custom_style, styleM.editColor, styleM.undoColor
-- setupWindowDraggingAndSize is no longer bound here: akacross.window places
-- every window now (styleM still exports it for anything else that wants it).
local customTitleBar, updateButtonColor = styleM.customTitleBar, styleM.updateButtonColor
local menusM = require('autobind.ui.menus') -- de-globalized: use menusM.* (settings-tab and top-menu renderers)
local editorM = require('autobind.ui.element_editor') -- the on-screen editor for the text elements
menusM.init(core)
local featuresM = require('autobind.features') -- de-globalized: use featuresM.*; owns sampev.onSendCommand/onTogglePlayerSpectating/onCreate3DText + the dialogIds registry
local chatM = require('autobind.chat') -- owns sampev.onServerMessage (single slot; do not redefine here); de-globalized, use chatM.*
chatM.init(core)
startupStage("autobind modules required")

for _, dep in ipairs(dependencies) do
    if dep.required then
        local ok, mod = safeRequire(dep.name)
        local depName = dep.name:gsub("^.-%.", "")
        if ok then
            table.insert(statusMessages.success, depName)
            --[[
                `var` is optional, and the guard is the point.

                Until now every required dep happened to carry one and every
                var-less dep happened to be optional, so `_G[dep.var] = mod`
                was never reached with a nil key - an invariant nothing stated
                and nothing checked. Promoting akacross.ui to required without
                adding a var hit `_G[nil] = mod`, which throws "table index is
                nil" from inside the pcall around init: the entry stopped
                halfway, AFTER autobind.features had registered its sampev
                handlers and BEFORE `Settings` existed, so the script reported
                "failed to load", stayed resident, and then died on the first
                /command when debugMessage indexed a nil Settings.

                A required dep that no call site wants as a global is the
                normal case now that the modules are de-globalized, so the loop
                has to accept one.
            ]]
            if dep.var then _G[dep.var] = mod end

            if dep.callback then
                local okCallback, callback = pcall(dep.callback, mod)
                if not okCallback then
                    table.insert(statusMessages.failed, ("%s (%s) | Callback failed: %s"):format(depName, removeScriptPath(mod), callback))
                end
            end
        else
            table.insert(statusMessages.failed, ("%s (%s)"):format(depName, removeScriptPath(mod)))
            -- post-mortem: log WHY the require failed (missing vs empty vs
            -- corrupt/parse) instead of leaving just the require error
            for _, depFile in ipairs(dep.localFiles or (dep.localFile and {dep.localFile}) or {}) do
                local depPath = Paths.libraries .. depFile:gsub("/", "\\")
                if depFile:lower():find("%.lua$") then
                    local okFile, why = validateDownloadedFile(depPath)
                    if not okFile then
                        startupStage(("dependency %s: %s failed validation: %s"):format(depName, depFile, tostring(why)), "error")
                    end
                elseif fileMissingOrEmpty(depPath) then
                    startupStage(("dependency %s: %s is missing or empty"):format(depName, depFile), "error")
                end
            end
        end
    end
end

logs.startup.debug("loaded modules: %s", table.concat(statusMessages.success, ", "))
if #statusMessages.failed > 0 then
    logs.startup.error("failed to load modules: %s", table.concat(statusMessages.failed, ", "))
end
startupStage("dependency loop done")


script_dependencies(table.unpack(statusMessages.success))

require('akacross.functions').install_globals()

encoding.default = 'CP1251'
u8 = encoding.UTF8

downloads = downloadManager:initialize({
    maxConcurrentDownloads = 25,
    timeout = 15,
    userAgent = "MyApp/1.0",
    maxRetries = 3,
    tempDir = getWorkingDirectory() .. '\\temp\\'
})

new, str, sizeof, copy = imgui.new, ffi.string, ffi.sizeof, ffi.copy
ped, h = playerPed, playerHandle

hzrpHealth = new.int(5000000)
isLoadingObjects = new.bool(false)
chatInputActive = new.bool(false)
isGameFocused = new.bool(true)
isPlayerAFK = new.bool(false)
isPlayerStoned = new.bool(false)
isPlayerSpectating = new.bool(false)
autoReboot_Script = new.bool(false)
PausedLength = new.int(0)
statsCmdSent = new.bool(false)
loginM.setup{
    rp = rpM,
    log = require('akacross.log').scope('commands'),
    allowed = function()
        return not checkTimer(timers.Muted)
            and ((not isPlayerAFK[0] and isGameFocused[0]) or isPlayerSpectating[0])
    end,
    onStats = function(event)
        if event == 'welcome' or event == 'sent' then
            statsCmdSent[0] = true
        elseif event == 'timeout' or event == 'reset' or event == 'manual' then
            statsCmdSent[0] = false
        end
        -- The reply parser owns its delayed clear, including trailing lines.
    end,
}
ATMObjectId = new.int(19324)

screenRes = imgui.ImVec2(0, 0)
screenRes.x, screenRes.y = getScreenResolution()

mousePos = imgui.ImVec2(0, 0)
mousePos.x, mousePos.y = getCursorPos()

-- Config Tables
--
-- SPLIT_RP.md A2: Settings was a 26-key grab-bag read from 144 sites, mixing
-- script infrastructure with per-feature toggles, and every mod split out of
-- autobind would have inherited a copy of it. The feature toggles now live with
-- their feature (Radio, Automation, AutoVest's frisk rules, Faction's backup),
-- and what is left here is genuinely script-wide.
--
-- The moved keys stay below marked DEPRECATED for one release: cjc merges a
-- config file into its table key by key, so deleting them outright would drop
-- the user's saved values on the floor. core.migrateConfigs copies each one to
-- its new home once (gated on configVersion), after which these are dead
-- weight and can be deleted.
Settings = {
    configVersion = new.int(0),   -- schema version; see core.migrateConfigs
    -- akacross.log: what shows in chat (0 off .. 5 trace), set in the
    -- Logging section of the settings or with /ab log. moonloader.log always
    -- gets errors and warnings whatever this is.
    logLevel = new.int(0),
    logAreas = new.char[256](""), -- areas turned on, "capture=debug,vest=debug"
    -- DEPRECATED, migrated to logLevel (schema v2)
    enableDebugMessages = new.bool(false),
    checkForUpdatesAtStart = new.bool(true),
    updateInProgress = new.bool(false),
    lastVersion = new.char[32](""),
    fetchBeta = new.bool(false),
    autoReconnect = new.bool(true),
    mode = new.char[32]("Civilian"),
    blankMessagesAtConnection = new.bool(true),
    -- DEPRECATED, migrated to Automation
    autoRepair = new.bool(true),
    autoFind = new.bool(true),
    autoPicklockOnFail = new.bool(true),
    autoPicklockOnSuccess = new.bool(false),
    autoFarm = new.bool(false),
    -- DEPRECATED, migrated to Radio
    noRadio = new.bool(false),
    favoriteRadio = new.int(6),
    AllowPlayerRadio = new.bool(true),
    HZRadio = new.bool(true),
    LoginMusic = new.bool(true),
    -- DEPRECATED, migrated to Faction
    callSecondaryBackup = new.bool(false),
    -- DEPRECATED, migrated to AutoVest
    mustTargetToFrisk = new.bool(false),
    mustAimToFrisk = new.bool(true),
    friskOnlyInjured = new.bool(true),
    uiScale = new.float(1.0), -- user UI-scale multiplier (Phase 3 slider); 1.0 = auto resolution scaling only
    --[[
        Whether a menu left open when you quit comes back open next launch.

        windows.json records the open state either way; this only decides
        whether it is APPLIED at startup. Recording regardless is what lets the
        toggle be flipped back on and still restore something sensible, and it
        keeps the file's meaning stable rather than making it conditional.

        Defaults true, which is what the script has always done - the setting
        exists to turn that OFF, so an existing install sees no change.
    ]]
    restoreOpenWindows = new.bool(true)
}

-- Radio and audio: /gameradio, /playerradio, /hzradio, /loginmusic.
Radio = {
    noRadio = new.bool(false),
    favoriteRadio = new.int(6),
    AllowPlayerRadio = new.bool(true),
    HZRadio = new.bool(true),
    LoginMusic = new.bool(true)
}

-- The "do it for me" toggles, one per command: /autofind, /autofarm,
-- /autopicklock, and auto-accepting repair offers.
Automation = {
    autoFind = new.bool(true),
    autoFarm = new.bool(false),
    autoPicklockOnFail = new.bool(true),
    autoPicklockOnSuccess = new.bool(false),
    autoRepair = new.bool(true)
}

Family = {
    name = new.char[32](""),
    frequency = new.int(0),
    turf = new.bool(false),
    point = new.bool(false),
    disableAfterCapturing = new.bool(true)
}

Faction = {
    type = new.char[32](""),
    callSecondaryBackup = new.bool(false),   -- SPLIT_RP.md A2, was Settings
    frequency = new.int(0),
    turf = new.bool(true),
    modifyRadioChat = new.bool(false),
    autoBadge = new.bool(true),
    showCades = new.bool(true),
    showCadesLocal = new.bool(false),
    showSpikes = new.bool(true),
    showSpikesLocal = new.bool(false),
    showFlares = new.bool(true),
    showCones = new.bool(true),
    activeFactions = {
        LSPD = new.bool(true),
        ARES = new.bool(true),
        FBI = new.bool(true),
        GOV = new.bool(false),
        SASD = new.bool(true)
    }
}

AutoVest = {
    autoGuard = new.bool(true),
    -- frisk rules: who the frisk keybind is allowed to target (SPLIT_RP.md A2)
    mustTargetToFrisk = new.bool(false),
    mustAimToFrisk = new.bool(true),
    friskOnlyInjured = new.bool(true),
    guardFeatures = new.bool(true),
    acceptFeatures = new.bool(true),
    price = new.int(200),
    everyone = new.bool(false),
    useSkins = new.bool(false),
    useNames = new.bool(false),
    autoFetchSkins = new.bool(true),
    autoFetchNames = new.bool(false),
    donor = new.bool(false),
    skins = {["123"] = true, ["124"] = true},
    names = {["Cross_Lynch"] = true, ["Allen_Lynch"] = true},
    skinsUrl = new.char[256](Urls.skins),
    namesUrl = new.char[256](Urls.names)
}

-- Per-username skin profiles, owned by autobind.skins. AutoVest.skins /
-- skinsUrl / autoFetchSkins above are kept only so the first user seeded can
-- inherit them (see ensureUser in lib/autobind/skins.lua).
SkinProfiles = {
    migrated = false,
    lastUser = "",
    users = {}
}
-- Same shape, owned by autobind.names; AutoVest.names/namesUrl/autoFetchNames
-- stay declared only for its one-time migration.
NameProfiles = {
    migrated = false,
    lastUser = "",
    users = {}
}

Elements = {
    OfferedTo = {
        enable = new.bool(true),
        pos = imgui.ImVec2(screenRes.x / 6.0, screenRes.y / 2 + 25),
        font = new.char[32]("Arial"),
        size = new.int(9),
        flags = {BOLD = new.bool(true), ITALICS = new.bool(false), BORDER = new.bool(true), SHADOW = new.bool(true), UNDERLINE = new.bool(false), STRIKEOUT = new.bool(false)},
        align = new.char[32]("left"),
        colors = {text = clr_WHITE, value = clr_LIGHTBLUE}
    },
    OfferedFrom = {
        enable = new.bool(true),
        pos = imgui.ImVec2(screenRes.x / 6.0, screenRes.y / 2 + 50),
        font = new.char[32]("Arial"),
        size = new.int(9),
        flags = {BOLD = new.bool(true), ITALICS = new.bool(false), BORDER = new.bool(true), SHADOW = new.bool(true), UNDERLINE = new.bool(false), STRIKEOUT = new.bool(false)},
        align = new.char[32]("left"),
        colors = {text = clr_WHITE, value = clr_LIGHTBLUE}
    },
    PedsCount = {
        enable = new.bool(true),
        pos = imgui.ImVec2(screenRes.x / 6.0, screenRes.y / 2 + 75),
        font = new.char[32]("Arial"),
        size = new.int(9),
        flags = {BOLD = new.bool(true), ITALICS = new.bool(false), BORDER = new.bool(true), SHADOW = new.bool(true), UNDERLINE = new.bool(false), STRIKEOUT = new.bool(false)},
        align = new.char[32]("left"),
        colors = {text = clr_REALRED, value = clr_WHITE}
    },
    AutoFind = {
        enable = new.bool(true),
        pos = imgui.ImVec2(screenRes.x / 6.0, screenRes.y / 2 + 100),
        font = new.char[32]("Arial"),
        size = new.int(9),
        flags = {BOLD = new.bool(true), ITALICS = new.bool(false), BORDER = new.bool(true), SHADOW = new.bool(true), UNDERLINE = new.bool(false), STRIKEOUT = new.bool(false)},
        align = new.char[32]("left"),
        colors = {text = clr_REALRED, value = clr_WHITE}
    },
    LastBackup = {
        enable = new.bool(true),
        pos = imgui.ImVec2(screenRes.x / 6.0, screenRes.y / 2 + 125),
        font = new.char[32]("Arial"),
        size = new.int(9),
        flags = {BOLD = new.bool(true), ITALICS = new.bool(false), BORDER = new.bool(true), SHADOW = new.bool(true), UNDERLINE = new.bool(false), STRIKEOUT = new.bool(false)},
        align = new.char[32]("left"),
        colors = {text = clr_REALRED, value = clr_WHITE}
    },
    FactionBadge = {
        enable = new.bool(true),
        pos = imgui.ImVec2(screenRes.x / 6.0, screenRes.y / 2 + 150),
        font = new.char[32]("Arial"),
        size = new.int(9),
        flags = {BOLD = new.bool(true), ITALICS = new.bool(false), BORDER = new.bool(true), SHADOW = new.bool(true), UNDERLINE = new.bool(false), STRIKEOUT = new.bool(false)},
        align = new.char[32]("left")
    }
}

CurrentPlayerInfo = {
    name = new.char[32](""),
    id = new.int(-1),
    welcomeMessage = new.bool(false),
    currentServerName = new.char[64](""),
    currentServerIP = new.char[64](""),
    currentServerPort = new.int(-1)
}

Windows = {
    positions = {
        Confirm = imgui.ImVec2(screenRes.x / 2, screenRes.y / 2),
        Settings = imgui.ImVec2(screenRes.x / 2, screenRes.y / 2),
        Skins = imgui.ImVec2(screenRes.x / 2, screenRes.y / 2),
        Names = imgui.ImVec2(screenRes.x / 2, screenRes.y / 2),
        ATM = imgui.ImVec2(screenRes.x / 2, screenRes.y / 2),
    },
    -- Persisted open/closed state per window. Each menu[name].window bool is a
    -- SHARED reference to the matching entry here (wired right after the menu
    -- table), so Windows is the master: this saves to windows.json on exit and
    -- restores on load - a window left open reappears open. Defaults mirror the
    -- menu table's originals. Confirm (the transient update prompt) is
    -- deliberately omitted so it can't auto-reopen on launch.
    states = {
        Settings = new.bool(false),
        Names = new.bool(false),
        Skins = new.bool(false),
        ATM = new.bool(false),
    },
    --[[
        THE DEFAULTS ONLY. Every one of these is a live colour picker on the
        Display page and is saved to windows.json, so a user who has chosen a
        colour keeps it - this is what a fresh install and a Reset land on.

        Cyan #3ACFDE rather than the old #800080 purple, so autobind opens
        looking like the rest of this author's mods; `main` is the one fed to
        akacross.style.apply, which pushes it through the section headings, the
        card, the checkmarks, the slider grabs and the tab highlights. The three
        alphas below are the ones the purple carried (0.6 / 0.5 / 0.4 for
        resting, hovered and active), kept so only the hue moved.

        The title bar is the dark panel colour instead of the accent: the bar is
        chrome, and the accent is reserved for what is live inside it. Same
        split every other mod here makes, and the same #1A2029 they pass.

        Built from literals rather than from imguiRGBA, which is a chat/RP
        palette (TEAM_GROVE_COLOR, NEWBIE, ...) and not the place for a UI
        theme accent. `rgb` keeps the four call sites honest about which byte is
        which.
    ]]
    colors = (function()
        local function rgb(hex, a)
            return imgui.ImVec4(
                math.floor(hex / 0x10000) % 0x100 / 255,
                math.floor(hex / 0x100) % 0x100 / 255,
                hex % 0x100 / 255,
                a)
        end
        local ACCENT = 0x3ACFDE   -- autofps cyan, the shared family accent
        local PANEL  = 0x1A2029   -- the bar and card fill it sits on
        return {
            titleBar = rgb(PANEL, 1.0),
            main     = rgb(ACCENT, 0.6),
            mainAlt  = imgui.ImVec4(imguiRGBA.DARKGREY.x, imguiRGBA.DARKGREY.y, imguiRGBA.DARKGREY.z, imguiRGBA.DARKGREY.w),
            hovered  = rgb(ACCENT, 0.5),
            active   = rgb(ACCENT, 0.4),
            text     = imgui.ImVec4(imguiRGBA.WHITE.x, imguiRGBA.WHITE.y, imguiRGBA.WHITE.z, imguiRGBA.WHITE.w),
        }
    end)()
}

maxLockerKits = 6
Lockers = {
    BlackMarket = {
        Kit1 = {1, 4, 11},
        Kit2 = {1, 4, 13},
        Kit3 = {1, 4, 12},
        maxKits = new.int(3),
        Locations = {}
    },
    FactionLocker = {
        Kit1 = {1, 2, 10, 11},
        Kit2 = {1, 2, 10, 11},
        Kit3 = {1, 2, 10, 11},
        maxKits = new.int(3),
        Locations = {}
    }
}

TimeAndWeather = {
    hour = new.int(12),
    minute = new.int(0),
    modifyTime = new.bool(true),
    serverHour = new.int(0),
    serverMinute = new.int(0),
    weather = new.int(2),
    modifyWeather = new.bool(true),
    serverWeather = new.int(0),
    enableSun = new.bool(true)
}

-- Wanted list + charges config moved to the `wanted` mod (config/wanted/).

-- FastMap/Gps config moved to the `fastmap` mod (config/fastmap/).

-- Camera config moved to the `camera` mod (config/camera.json).
-- Gearbox/Speedo config moved to the `driving` mod (config/driving/).

Keybinds = {
    Accept = {Toggle = new.bool(true), Keys = {VK_MENU, VK_V}, Types = {'KeyDown', 'KeyPressed'}},
    Offer = {Toggle = new.bool(true), Keys = {VK_MENU, VK_O}, Types = {'KeyDown', 'KeyPressed'}},
    BlackMarket1 = {Toggle = new.bool(false), Keys = {VK_MENU, VK_1}, Types = {'KeyDown', 'KeyPressed'}},
    BlackMarket2 = {Toggle = new.bool(false), Keys = {VK_MENU, VK_2}, Types = {'KeyDown', 'KeyPressed'}},
    BlackMarket3 = {Toggle = new.bool(false), Keys = {VK_MENU, VK_3}, Types = {'KeyDown', 'KeyPressed'}},
    FactionLocker1 = {Toggle = new.bool(false), Keys = {VK_MENU, VK_X}, Types = {'KeyDown', 'KeyPressed'}},
    FactionLocker2 = {Toggle = new.bool(false), Keys = {VK_MENU, VK_C}, Types = {'KeyDown', 'KeyPressed'}},
    FactionLocker3 = {Toggle = new.bool(false), Keys = {VK_MENU, VK_V}, Types = {'KeyDown', 'KeyPressed'}},
    BikeBind = {Toggle = new.bool(true), Keys = {VK_SHIFT, VK_W}, Types = {'KeyDown', 'KeyDown'}},
    Frisk = {Toggle = new.bool(false), Keys = {VK_MENU, VK_F}, Types = {'KeyDown', 'KeyPressed'}},
    TakePills = {Toggle = new.bool(true), Keys = {VK_F12}, Types = {'KeyPressed'}},
    AcceptDeath = {Toggle = new.bool(true), Keys = {VK_OEM_PLUS}, Types = {'KeyPressed'}},
    RequestBackup = {Toggle = new.bool(true), Keys = {VK_MENU, VK_B}, Types = {'KeyDown', 'KeyPressed'}},
    Reconnect = {Toggle = new.bool(true), Keys = {VK_SHIFT, VK_0}, Types = {'KeyDown', 'KeyPressed'}},
    UsePot = {Toggle = new.bool(true), Keys = {VK_F2}, Types = {'KeyPressed'}},
    UseCrack = {Toggle = new.bool(true), Keys = {VK_F3}, Types = {'KeyPressed'}},
    ReloadWeapon = {Toggle = new.bool(true), Keys = {VK_R}, Types = {'KeyPressed'}},
    FirstAid = {Toggle = new.bool(true), Keys = {VK_F1}, Types = {'KeyPressed'}},
}
-- FastMap / GpsWaypoint / GpsClear moved to the `fastmap` mod (its own
-- config/fastmap/keybinds.json). The old keys stay in config/autobind/keybinds.json
-- until the user resets: unread, and dropped from the file on the next save.

-- Default Configs
DefaultSettings = deepCopyCdata(Settings)
DefaultFamily = deepCopyCdata(Family)
DefaultFaction = deepCopyCdata(Faction)
DefaultAutoVest = deepCopyCdata(AutoVest)
DefaultElements = deepCopyCdata(Elements)
DefaultCurrentPlayerInfo = deepCopyCdata(CurrentPlayerInfo)
DefaultWindows = deepCopyCdata(Windows)
DefaultLockers = deepCopyCdata(Lockers)
DefaultTimeAndWeather = deepCopyCdata(TimeAndWeather)
DefaultKeybinds = deepCopyCdata(Keybinds)

-- The player's log levels live in settings.json; these move them between the
-- config and the logger. core runs the sync after every load and reset, so
-- /loadall and a factory reset take effect without a reload. The first sync
-- is also what releases everything the logger has held since startup.
local function syncLogSettings()
    logger.load{level = Settings.logLevel[0], areas = str(Settings.logAreas)}
end
saveLogSettings = function(l)
    local state = l.state()
    Settings.logLevel[0] = state.level
    setBuffer(Settings.logAreas, state.areas)
    core.configs():save('settings')
end
core.onConfigsLoaded = syncLogSettings

-- Clear and Load Configs
core.loadAllConfigs()

-- Migrate installs that still have the former static GitLab endpoint saved in
-- autovest.json. Keep user-edited URLs intact; only replace the old default.
if _str(AutoVest.skinsUrl) == branchPrefix .. "skins.json" then
    setBuffer(AutoVest.skinsUrl, autoVestSkinsUrl)
end

skinsM.init({
    store = SkinProfiles,
    fetchJson = core.fetchJsonDataDirectlyFromURL,
    save = function() core.configs():save('skinprofiles') end,
    legacy = function()
        return {url = _str(AutoVest.skinsUrl), skins = AutoVest.skins, autoFetch = AutoVest.autoFetchSkins[0]}
    end
})

namesM.setDefaultUrl(Urls.names)
namesM.init({
    store = NameProfiles,
    fetchJson = core.fetchJsonDataDirectlyFromURL,
    save = function() core.configs():save('nameprofiles') end,
    legacy = function()
        return {url = _str(AutoVest.namesUrl), names = AutoVest.names, autoFetch = AutoVest.autoFetchNames[0]}
    end
})

-- UI scaling (Phase 3): own all scaling ourselves. Disable mimgui's built-in
-- DPI font/style scaling so it can't double-apply on top of scaleM (guarded for
-- mimgui builds without the setter). Then seed scaleM with the persisted
-- UI-scale multiplier BEFORE the scaled constants + font atlas bake below, so
-- the whole UI is built at the user's scale. No rebuild callbacks are
-- registered yet, so this just sets the factor. OS DPI is folded in later, at
-- OnInitialize, once the renderer exists.
pcall(function() imgui.SetDpiScalingMode(0) end)
scaleM.recompute(Settings.uiScale[0])

chatMessageTemp = function(message, color, prefixColor)
    if isSampAvailable() then
        sampAddChatMessage(("[%s] {%06x}%s"):format(shortName:upper(), color and color or clr_WHITE, message), prefixColor)
    end
end

invalidAnimsSet = {
    [1158] = true, [1159] = true, [1160] = true, [1161] = true, [1162] = true,
    [1163] = true, [1164] = true, [1165] = true, [1166] = true, [1167] = true,
    [1069] = true, [1070] = true, [746] = true
}


extraBadges = {
    [clr_WHITE] = "No Badge",
    [clr_TEAM_MED_COLOR] = "LSFMD",
    [clr_TEAM_NEWS_COLOR] = "SANEWS",
    [clr_DD] = "DD",
    [clr_YELLOW] = "PB",
    [clr_TWRED] = "MW",
    [clr_ORANGE] = "Prisoner"
}

turfNames = {
    [0] = "East Beach",
    [1] = "Las Colinas",
    [2] = "Playa del Seville",
    [3] = "Los Flores",
    [4] = "East Los Santos East",
    [5] = "East Los Santos West",
    [6] = "Jefferson",
    [7] = "Glen Park",
    [8] = "Ganton",
    [9] = "North Willowfield",
    [10] = "South Willowfield",
    [11] = "Idlewood",
    [12] = "El Corona",
    [13] = "Little Mexico",
    [14] = "Commerce",
    [15] = "Pershing Square",
    [16] = "Verdant Bluffs",
    [17] = "LSI Airport",
    [18] = "Ocean Docks",
    [19] = "Downtown Los Santos",
    [20] = "Mulholland Intersection",
    [21] = "Temple",
    [22] = "Mulholland",
    [23] = "Market",
    [24] = "Vinewood",
    [25] = "Marina",
    [26] = "Verona Beach",
    [27] = "Richman",
    [28] = "Rodeo",
    [29] = "Santa Maria Beach",
    [30] = "Dillimore",
    [31] = "Blueberry",
    [32] = "Montgomery",
    [33] = "Palomino Creek"
}

pointNames = {
    [0] = "Fossil Fuel Company",
    [1] = "Materials Pickup 1",
    [2] = "Drug Factory",
    [3] = "Materials Factory 1",
    [4] = "Drug House",
    [5] = "Materials Pickup 2",
    [6] = "Crack Lab",
    [7] = "Materials Factory 2",
    [8] = "Auto Export Company",
    [9] = "Materials Pickup 3",
    [10] = "Sprunk Factory",
    [11] = "Materials Factory 3"
}

locationTypes = {}
for id, name in pairs(turfNames) do
    locationTypes[name] = "turf"
end

for id, name in pairs(pointNames) do
    locationTypes[name] = "point"
end

factionData = {
    LSPD = {
        enabled = Faction.activeFactions.LSPD,
        skins = {
            71,
            306,
            307,
            280,
            266,
            281,
            265,
            267,
            300,
            301,
            284,
            285
        },
        color = clr_TEAM_BLUE_COLOR,
        ranks = {
            [1] = "Cadet",
            [2] = "Officer",
            [3] = "Corporal",
            [4] = "Sergeant",
            [5] = "Lieutenant",
            [6] = "Captain",
            [7] = "Chief"
        }
    },
    ARES = {
        enabled = Faction.activeFactions.ARES,
        skins = {
            165,
            166,
            164,
            163,
            61,
            287,
            191,
            179,
            206,
            73,
            253
        },
        color = clr_ARES,
        ranks = {
            [1] = "Recruit",
            [2] = "Operative",
            [3] = "Specialist",
            [4] = "Staff Sergeant",
            [5] = "Major",
            [6] = "Vice Commander",
            [7] = "Commander"
        },
    },
    FBI = {
        enabled = Faction.activeFactions.FBI,
        skins = {
            286,
            294,
            120,
            57,
            141,
            150
        },
        color = clr_TEAM_FBI_COLOR,
        ranks = {
            [1] = "Intern",
            [2] = "Agent",
            [3] = "Special Agent",
            [4] = "Senior Agent",
            [5] = "Supervisory Agent",
            [6] = "Chief of Staff",
            [7] = "Director"
        }
    },
    GOV = {
        enabled = Faction.activeFactions.GOV,
        skins = {
            -- Already in other factions
        },
        color = clr_GOV,
        ranks = {
            [1] = "Chief Justice",
            [2] = "Staff",
            [3] = "Senior Staff",
            [4] = "Supervisor",
            [5] = "Judge",
            [6] = "Commissioner",
            [7] = "Senator"
        }
    },
    SASD = {
        enabled = Faction.activeFactions.SASD,
        skins = {
            309,
            282,
            302,
            310,
            311,
            283,
            288
        },
        color = clr_SASD,
        ranks = {
            [1] = "Trainee",
            [2] = "Trooper",
            [3] = "Deputy",
            [4] = "Senior Deputy",
            [5] = "Chief Deputy",
            [6] = "Undersheriff",
            [7] = "Sheriff"
        }
    }
}

factions = {
    colors = {}, 
    skins = {}, 
    names = {}, 
    ranks = {}, 
    badges = {}, 
    active = {},
    enteredTurf = new.bool(false)
}


for name, faction in pairs(factionData) do
    if faction.enabled[0] then
        captureM.updateFaction(name, false)
    end
end
currentGangZone = new.int(-1)
turfAltColor = ffi.new("uint32_t[1]", 0xAA3333AA)

autoCapture = new.bool(false)
usingSprunk = new.bool(false)
currentRadio = new.int(0)

timers = {
	Vest = {timer = vestM.setDonorGuardTime(false), last = 0, sentTime = 0, timeOut = 5.0},
	Accept = {timer = 0.5, last = 0},
	Heal = {timer = 13.0, last = 0},
    Pot = {timer = 6.5, last = 0},
    Crack = {timer = 6.5, last = 0},
	Find = {timer = 20.0, last = 0, sentTime = 0, timeOut = 5.0},
	Muted = {timer = 13.0, last = 0},
	Binds = {timer = 0.1, last = {}},
    Capture = {timer = 1.5, last = 0, sentTime = 0, timeOut = 5.0},
    Sprunk = {timer = 0.2, last = 0},
    Point = {timer = 180.0, last = 0},
    AFK = {timer = 90.0, last = 0, sentTime = 0, timeOut = 5.0},
    Pause = {timer = 2.5, last = 0}
}
timersDefaults = deepCopyCdata(timers)

accepter = {
	enable = new.bool(false),
	received = new.bool(false),
	playerName = new.char[24](""),
	playerId = new.int(-1),
    distance = new.float(0),
    price = new.int(0),
    thread = nil
}
accepterDefaults = deepCopyCdata(accepter)

bodyguard = {
    enable = new.bool(true),
	received = new.bool(false),
	playerName = new.char[24](""),
	playerId = new.int(-1),
    price = new.int(0)
}
bodyguardDefaults = deepCopyCdata(bodyguard)

autofind = {
	enable = new.bool(false),
    received = new.bool(false),
	playerName = new.char[24](""),
	playerId = new.int(-1),
    counter = new.int(0),
    location = new.char[32]("")
}
autofindDefaults = deepCopyCdata(autofind)

backup = {
    enable = new.bool(false),
    playerName = new.char[24](""),
    playerId = new.int(-1),
    location = new.char[32]("")
}
backupDefaults = deepCopyCdata(backup)

farmer = {
    farming = new.bool(false),
    harvesting = new.bool(false),
    harvestingCount = new.int(0)
}
farmerDefaults = deepCopyCdata(farmer)

family = {
    pointColor = ffi.new("uint32_t[1]", 0x8C0000FF),
    pointAltColor = ffi.new("uint32_t[1]", 0x8C000080),
    enteredPoint = new.bool(false),
    enteredTurf = new.bool(false),
    preventHealTimer = new.bool(false)
}
familyDefaults = deepCopyCdata(family)

lockers = {
    BlackMarket = {
        name = "Black Market",
        command = "/bm",
        isBindActive = false,
        isProcessing = false,
        maxSelections = 6,
        getItemFrom = 0,
        gettingItem = false,
        currentKey = nil,
        obtainedItems = {},
        currentKit = 1,
        thread = nil,
        Items = {
            [1] = {label = 'Health/Armor', index = 2, weapon = nil, price = 350},
            [2] = {label = 'Silenced', index = 6, weapon = 23, price = 150, group = 2, priority = 1},
            [3] = {label = '9mm', index = 7, weapon = 22, price = 200, group = 2, priority = 2},
            [4] = {label = 'Deagle', index = 13, weapon = 24, price = 1000, group = 2, priority = 3},
            [5] = {label = 'Shotgun', index = 8, weapon = 25, price = 400, group = 3, priority = 1},
            [6] = {label = 'Spas-12', index = 16, weapon = 27, price = 2250, group = 3, priority = 2},
            [7] = {label = 'MP5', index = 9, weapon = 29, price = 550, group = 4, priority = 3},
            [8] = {label = 'UZI', index = 10, weapon = 28, price = 700, group = 4, priority = 2},
            [9] = {label = 'Tec-9', index = 11, weapon = 32, price = 700, group = 4, priority = 1},
            [10] = {label = 'Country Rifle', index = 12, weapon = 33, price = 850, group = 6, priority = 1},
            [11] = {label = 'Sniper Rifle', index = 17, weapon = 34, price = 3850, group = 6, priority = 2},
            [12] = {label = 'AK-47', index = 14, weapon = 30, price = 1400, group = 5, priority = 1},
            [13] = {label = 'M4', index = 15, weapon = 31, price = 1400, group = 5, priority = 2}
        },
        ExclusiveGroups = {
            [1] = {2, 3, 4},  -- Handguns: Silenced, 9mm, Deagle
            [2] = {5, 6},    -- Shotguns: Shotgun, Spas-12
            [3] = {7, 8, 9},  -- SMGs: MP5, UZI, Tec-9
            [4] = {10, 11},    -- Rifles: Country Rifle, Sniper Rifle
            [5] = {12, 13}    -- Assault Rifles: AK-47, M4
        },
        combineGroups = {
            {2, 3, 4, 5, 6, 7, 8, 9},
            {10, 11, 12, 13, 1}
        }
    },
    FactionLocker = {
        name = "Faction Locker",
        command = "/locker",
        isBindActive = false,
        isProcessing = false,
        maxSelections = 8,
        getItemFrom = 0,
        gettingItem = false,
        currentKey = nil,
        obtainedItems = {},
        currentKit = 1,
        thread = nil,
        Items = {
            [1] = {label = 'Deagle', index = 0, weapon = 24, price = nil},
            [2] = {label = 'Shotgun', index = 1, weapon = 25, price = nil, group = 3, priority = 1},
            [3] = {label = 'SPAS-12', index = 2, weapon = 27, price = 2250, group = 3, priority = 2}, -- ARES: 3200
            [4] = {label = 'MP5', index = 3, weapon = 29, price = 150}, -- ARES: 250
            [5] = {label = 'M4', index = 4, weapon = 31, price = 1400, group = 5, priority = 2}, -- ARES: 2100
            [6] = {label = 'AK-47', index = 5, weapon = 30, price = 1400, group = 5, priority = 1}, -- ARES: 2100
            [7] = {label = 'Teargas', index = 6, weapon = 17, price = nil},
            [8] = {label = 'Camera', index = 7, weapon = 43, price = nil},
            [9] = {label = 'Sniper', index = 8, weapon = 34, price = 4550}, -- ARES: 5500
            [10] = {label = 'Armor', index = 9, weapon = nil, price = nil},
            [11] = {label = 'Health', index = 10, weapon = nil, price = nil},
            [12] = {label = 'Baton/Mace', index = 11, weapon = nil, price = nil}
        },
        ExclusiveGroups = {
            [1] = {2, 3},  -- Group 1: Shotgun, SPAS-12
            [2] = {5, 6},  -- Group 2: M4, AK-47
            [3] = {8, 12} -- Group 3: Camera, Baton/Mace
        },
        combineGroups = {
            {1, 4, 9}, -- Deagle, MP5, Sniper
            {2, 3}, -- Shotgun, SPAS-12
            {5, 6}, -- M4, AK-47
            {10, 11}, -- Health, Armor
            {7, 8} -- Teargas, Camera
        }
    }
}
lockersDefaults = deepCopyCdata(lockers)

-- update-check state (updateStatus/currentContent) is owned by core now;
-- read it via core.getUpdateStatus()/core.getCurrentContent()

updateStatusIcons = {
    up_to_date = function(showIcon) 
        return (showIcon and getImGuiFontIcon("CHECK") .. ' '  or '') .. 'Up to date' 
    end,
    new_version = function(showIcon) 
        return (showIcon and getImGuiFontIcon("RETWEET") .. ' '  or '') .. 'New Version' 
    end,
    outdated = function(showIcon) 
        return (showIcon and getImGuiFontIcon("EXCLAMATION_TRIANGLE") .. ' '  or '') .. 'Outdated' 
    end,
    failed = function(showIcon)
        return (showIcon and getImGuiFontIcon("EXCLAMATION_TRIANGLE") .. ' '  or '') .. 'Failed' 
    end,
    beta_version = function(showIcon)
        return (showIcon and getImGuiFontIcon("RETWEET") .. ' ' or '') .. 'Beta Version'
    end,
    checking = function(showIcon)
        return (showIcon and getImGuiFontIcon("SYNC") .. ' ' or '') .. 'Checking'
    end,
    -- installed build is NEWER than the channel's release: a development copy,
    -- or a beta build with Beta switched off. Not an update state at all.
    ahead = function(showIcon)
        return (showIcon and getImGuiFontIcon("ARROW_UP") .. ' ' or '') .. 'Ahead of release'
    end
}

updateTypeStyles = {
    up_to_date = "success",
    new_version = "info",
    outdated = "warn",
    failed = "error",
    beta_version = "info",
    checking = "info",
    ahead = "info"
}

-- memoized: window title() closures call this every frame with static text
local titleBarCache = {}
titleBar = function(message)
    local cached = titleBarCache[message]
    if not cached then
        cached = ("{%06x}%s{%06x} %s - %s"):format(clr_GREEN, getImGuiFontIcon("CANNABIS"), clr_WHITE, shortName:upper(), message)
        titleBarCache[message] = cached
    end
    return cached
end

-- skins only: the map atlases went with the `fastmap` mod.
safeToCreateTextures = {
    skins = new.bool(false)
}

menuDefaultFlags = imgui.WindowFlags.NoTitleBar +
                   imgui.WindowFlags.NoResize +
                   imgui.WindowFlags.NoMove +
                   imgui.WindowFlags.NoCollapse +
                   imgui.WindowFlags.NoScrollbar +
                   imgui.WindowFlags.NoScrollWithMouse

menuDefaultConditions = function()
    return checkChatDialogScoreboardConsolePause(false, false, true, false, false) and
           sampGetChatDisplayMode() > 0 and
           not isKeyDown(VK_F10)
end

menu = {
    Confirm = {
        flags = menuDefaultFlags,
        title = function() return titleBar("Update Script") end,
        window = new.bool(false),
        conditions = menuDefaultConditions,
        pos = Windows.positions.Confirm,
        size = imgui.ImVec2(580, 500),
        pivot = imgui.ImVec2(0.5, 0.5),
        update = new.bool(false),
        dragging = new.bool(true),
        titlebarHeight = new.int(30),
        borderSize = new.float(1),
        overlay = new.bool(false),
        role = windowM.ROLE_WINDOW,
        allowCursor = new.bool(true)
    },
	Settings = {
        flags = menuDefaultFlags,
        title = function()
            return titleBar("Type '{%06x}/ab help{%06x}' for more info."):format(clr_GREY, clr_WHITE)
        end,
		window = new.bool(false),
        conditions = menuDefaultConditions,
        pos = Windows.positions.Settings,
        -- The body is MEASURED now (menus.lua bodySize), so this is the whole
        -- window rather than a number that had to agree with a stack of
        -- hand-positioned children. The pages scroll inside whatever is left
        -- after the card, the tab bar and the footer. 456 is measured in
        -- moondev: Black Market's seven weapon rows (the tallest real
        -- content; Lockers' side panels just take whatever height is left)
        -- end ~20px above the footer. Keybinds is a grid that scrolls anyway.
        size = imgui.ImVec2(588, 456),
        pivot = imgui.ImVec2(0.5, 0.5),
		pageId = 1,
        dragging = new.bool(true),
        titlebarHeight = new.int(30),
        borderSize = new.float(1),
        overlay = new.bool(false),
        role = windowM.ROLE_WINDOW,
        allowCursor = new.bool(true)
	},
	Names = {
        flags = menuDefaultFlags,
        title = function() return titleBar("Names") end,
		window = new.bool(false),
        conditions = menuDefaultConditions,
        pos = Windows.positions.Names,
        size = imgui.ImVec2(640, 440),
        pivot = imgui.ImVec2(0.5, 0.5),
        dragging = new.bool(true),
        titlebarHeight = new.int(30),
        borderSize = new.float(1),
        overlay = new.bool(false),
        role = windowM.ROLE_WINDOW,
        allowCursor = new.bool(true)
	},
	Skins = {
        flags = menuDefaultFlags,
        title = function() return titleBar("Skins") end,
		window = new.bool(false),
        conditions = menuDefaultConditions,
        pos = Windows.positions.Skins,
        size = imgui.ImVec2(640, 520),
        pivot = imgui.ImVec2(0.5, 0.5),
		selected = -1,
        dragging = new.bool(true),
        titlebarHeight = new.int(30),
        borderSize = new.float(1),
        overlay = new.bool(false),
        role = windowM.ROLE_WINDOW,
        allowCursor = new.bool(true)
	},
    ATM = {
        flags = menuDefaultFlags,
        title = function() 
            return titleBar("ATM")
        end,
        window = new.bool(false),
        conditions = menuDefaultConditions,
        pos = Windows.positions.ATM,
        size = imgui.ImVec2(380, 256),
        pivot = imgui.ImVec2(0.5, 0.5),
        dragging = new.bool(true),
        titlebarHeight = new.int(30),
        borderSize = new.float(1),
        overlay = new.bool(false),
        role = windowM.ROLE_WINDOW,
        allowCursor = new.bool(true),
        handBalance = new.int(0),
        bankBalance = new.int(0),
        inputAmount = new.char[24](""),
        inputTarget = new.char[32](""),
        _targetPlaceholder = new.char[32]("ID or Username..."),
        _targetFocus = new.bool(true)
    },
}

-- Make windows.json the master for each window's open state: point every
-- menu[name].window at the shared Windows.states[name] bool (loaded from
-- windows.json before this runs, written back on exit via saveAllConfigs). The
-- throwaway bool the menu table just created is dropped. Confirm has no states
-- entry, so it keeps its own transient bool and never auto-reopens.
--[[
    ...unless the user has turned that off (Settings > Display > "Reopen menus
    on launch"). Then the window gets a fresh bool of its own, and the entry in
    Windows.states is left exactly as windows.json had it.

    NOT by clearing the shared bools, which is what this did first: the menu and
    Windows.states are the SAME cdata, so zeroing them to keep the windows shut
    also zeroed the record, and saveAllConfigs then wrote the cleared values back
    on exit. Turning the toggle off once destroyed what had been open, and
    turning it back on reopened nothing. Verified under moondev: with the first
    version, off -> on -> relaunch left Settings closed.

    Unsharing instead means the toggle only decides whether the saved state is
    APPLIED. The file keeps what it had, so switching back on reopens what was
    open when the user last quit with it on.
]]
local restoreOpen = Settings.restoreOpenWindows[0]

for name, stateBool in pairs(Windows.states) do
    if menu[name] then
        menu[name].window = restoreOpen and stateBool or new.bool(false)
    end
end

-- ---------------------------------------------------------------------------
-- Window registry (akacross.window)
-- ---------------------------------------------------------------------------
-- The `menu` table above stays the single source of truth: each entry IS the
-- registry spec, so every menu[name].field reader elsewhere (ui/menus reads it
-- 62 times) keeps working untouched. `open` is aliased onto the same
-- Windows.states bool the loop above just wired in.
--
-- This replaces five pieces the entry used to own: buildWindowSizes,
-- clampWindowPositions, setupWindowDraggingAndSize, the cursorM.register loop
-- and the ~95-line render loop with its hand-counted PopStyleVar literals.
-- The `style` and `draw` hooks are attached later, next to renderFunctions,
-- because they need menusM and perfStats - the registry reads both at
-- render time, so attaching them after registration is fine.
windowRegistry = windowM.new{
    screenRes = screenRes,
    mousePos = mousePos,
    log = function(msg) logs.ui.error(msg) end,
    -- non-overlay windows get the same custom chrome as before
    onTitleBar = customTitleBar
}

-- Screen-text elements (autobind.hud). Same injection shape as the window
-- registry above: the module falls back to these as globals when an older
-- entry never calls init, so the two files can update independently.
hudM.init{
    elements = Elements,
    screenRes = screenRes,
    mousePos = mousePos,
    log = function(msg) logs.hud.warn(msg) end,
    -- the on-screen editor can run without the settings window open
    editing = function() return editorM.editing() end
}

-- The text elements are edited on screen, next to the text, rather than from
-- rows in the settings tabs. See autobind.ui.element_editor.
editorM.init{
    hud = hudM,
    defaults = function() return DefaultElements end,
    settingsOpen = function() return menu.Settings.window[0] end,
    setSettingsOpen = function(open) menu.Settings.window[0] = open end,
    accent = function() return Windows.colors.main end,
    font = function() return fontData.medium and fontData.medium.ptr end,
    log = function(msg) logs.hud.warn(msg) end,
}
-- Asked before the registry's own closers (later registrations go first), so
-- Escape lets go of a selected element before it closes the settings window.
windowM.addEscape(editorM.escapeArmed, editorM.escape)
-- The editor draws into autobind's ImGui frame without being a registered
-- window; without this the compositor drops that frame whenever no menu is open.
if windowM.addContent then
    windowM.addContent(function() return editorM.standalone() and windowM.LAYER_WINDOW or nil end)
end

-- Resolution-aware window sizing (see docs/RESPONSIVE_UI_PLAN.md): scale the
-- fixed-pixel default sizes and title-bar heights by the UI factor, then clamp
-- each to the screen so nothing can render off-screen or overflow. Sizes mutate IN PLACE, so anything holding a
-- reference to one stays live. Each sizer captures its window's ORIGINAL
-- size/titlebar once (_baseSize/_baseTitlebar) and always derives from those,
-- so repeated rebuilds never compound.
local scaledSizeWindows = {
    Confirm = true, Settings = true, Names = true,
    Skins = true, ATM = true
}

-- Registration order is the baseline within the interactive layer. ImGui focus
-- now owns the live z-order: opening, clicking or dragging an older window
-- brings that window forward, and Escape follows that focus.
local windowOrder = {
    "Settings", "Names", "Skins", "ATM",
    "Confirm"
}

for _, name in ipairs(windowOrder) do
    local data = assert(menu[name], "menu entry missing: " .. name)
    data.open = data.window          -- the registry's name for the same cdata bool
    data.sizer = function(size)
        if scaledSizeWindows[name] and size then
            data._baseSize = data._baseSize or { x = size.x, y = size.y }
            size.x = scaleM.i(data._baseSize.x)
            size.y = scaleM.i(data._baseSize.y)
            scaleM.clampToScreen(size)
        end
        -- title-bar height feeds both the drag math and the title child region;
        -- keep it proportional to the (now scaled) title font. Overlays use -1.
        if data.titlebarHeight and data.titlebarHeight[0] > 0 then
            data._baseTitlebar = data._baseTitlebar or data.titlebarHeight[0]
            data.titlebarHeight[0] = scaleM.i(data._baseTitlebar)
        end
    end
    windowRegistry:add(name, data)
end

-- windowOrder is hand-written, so a window added to `menu` without being listed
-- there would simply never render. Fail loudly at load instead.
for name in pairs(menu) do
    assert(windowRegistry:get(name), "window missing from windowOrder: " .. name)
end

-- Sizes, then the on-screen clamp: buildSizes() clamps as its last step, so one
-- call is the old buildWindowSizes + clampWindowPositions pair. Positions are
-- absolute px persisted across sessions, so one saved at a larger resolution -
-- or a window that has since grown - would otherwise strand a window off-screen
-- with its titlebar unreachable. Re-runs on every UI-scale / resolution change.
windowRegistry:buildSizes()
scaleM.onRebuild(function() windowRegistry:buildSizes() end)

-- ui/menus.lua's "recenter the windows" button calls this global; keep it as
-- the entry's name for the registry's clamp.
function clampWindowPositions()
    windowRegistry:clamp()
end

-- Apply a UI-scale / resolution change. MUST run on the render thread - it is
-- invoked only from the OnFrame before-frame hook (uiScaleDirty). rebuildFontAtlas
-- calls mimgui CreateFontsTexture (D3D device work); doing that off the render
-- thread - e.g. from a lua_thread - crashes the game. recompute() fires the CPU
-- rebuilds (window sizes/constants + position reclamp); rebuildFontAtlas re-bakes
-- fonts crisp at the new factor; apply_custom_style re-applies scaled style.
uiScaleDirty = false
function commitUIScale()
    scaleM.recompute(Settings.uiScale[0])
    rebuildFontAtlas()
    apply_custom_style(Windows.colors.main)
end

-- #2 Live resolution-change DETECTION (lua_thread, between frames): only reads
-- the screen size and flags a change - the mimgui work happens on the render
-- thread via uiScaleDirty (never touch the renderer from here).
lua_thread.create(function()
    while true do
        wait(1000)
        local w, h = getScreenResolution()
        if w and w > 0 and (w ~= screenRes.x or h ~= screenRes.y) then
            screenRes.x, screenRes.y = w, h
            uiScaleDirty = true
            logs.ui.debug("resolution changed to %dx%d", w, h)
        end
    end
end)

initFunctions = {
    function()
        commandsM.registerClientCommands()
    end,
    function()
        hudM.createFonts()
    end,
    function()
        timers.Vest.timer = vestM.setDonorGuardTime(AutoVest.donor[0])

        local currentTime = os.clock()
        for name, timer in pairs(timers) do
            if name == "Pause" then
                timer.last = currentTime
            end

            if timer.timer and type(timer.last) == "number" and name ~= "AFK" then
                timer.last = currentTime - timer.timer
            end
            if timer.sendTime and type(timer.sentTime) == "number" then
                timer.sentTime = currentTime - timer.timeOut
            end
        end
    end,
    function()
        if TimeAndWeather.modifyWeather[0] then
            setWeather(TimeAndWeather.weather[0])
        end

        if TimeAndWeather.modifyTime[0] then
            setTime(TimeAndWeather.hour[0], TimeAndWeather.minute[0])
        end

        toggleSun(TimeAndWeather.enableSun[0])
    end,
    function()
        keybindsM.setupLockerKeyFunctions()
    end,
    function()
    end,
    function()
        core.checkAutoFetches()
    end,
    function()
        core.downloadImageFiles()
    end,
    function()
        if Settings.updateInProgress[0] then
            formattedAddChatMessage(("You have successfully upgraded from Version: %s to %s"):format(_str(Settings.lastVersion), scriptVersion))
            Settings.updateInProgress[0] = false
            Settings()
        end

        if Settings.checkForUpdatesAtStart[0] then
            core.updateCheck(function()
                local status = core.getUpdateStatus()
                notification.Notification("Update", updateStatusIcons[status](false) or "Update", updateTypeStyles[status] or "error", 8.0)
            end)
        end
    end
}

function setupRadio()
    safeThread("thread:entry:2", function()
        if isCharInAnyCar(ped) and not Radio.noRadio[0] then
            setRadioChannel(12)
            wait(1000)
        end

        toggleRadio(Radio.noRadio[0])

        if Radio.noRadio[0] then
            wait(1000)
            setRadioChannel(Radio.favoriteRadio[0] or 0)
        end
        return
    end)
end

-- The real main loop. Assigned to the startup barrier instead of defining
-- global main(): the bootstrap main() is already running when deferred
-- (post-download) init happens, so it dispatches here once ready.
startup.runMain = function()
    core.checkImageFiles()

    if not isSampLoaded() or not isSampfuncsLoaded() then return end

    while not isSampAvailable() do wait(100) end

    -- Found a bug fix on blasthk that fixes subroutine SetSpawnInfo a buffer overflow and it was possible to overwrite memory starting from an address 0x460773
    mem.fill(0x460773, 0x90, 7, false)

    local unusedFiles = {
        "blackmarket.json",
        "factionlocker.json",
        "windowpos.json",
        "vehicles.json",
        "currentplayer.json"
    }
    for _, file in ipairs(unusedFiles) do
        if doesFileExist(Paths.settings .. file) then
            os.remove(Paths.settings .. file)
            logs.config.info("removed unused file %s", file)
        end
    end
    
    commandsM.registerAutobindCommands()
    setupRadio()

    safeThread("thread:entry:3", function()
        for index, func in ipairs(initFunctions) do
            local ok, result = safeCall("init:" .. index, func)
            if not ok then
                formattedAddChatMessage(string.format("Error initializing function: %s, ID: %d", removeScriptPath(result), index), clr_YELLOW)
            end
            wait(150)
        end

        formattedAddChatMessage(("%s has initialized! {%06x}Type /%s or /ab help."):format(scriptVersion, clr_GREY, shortName))
        notification.Notification(scriptName:upperFirst(), ("%s has initialized!"):format(scriptVersion), "success", 8.0)
        print(("%s has initialized! Version: %s"):format(scriptName:upperFirst(), scriptVersion))

        if CurrentPlayerInfo.welcomeMessage[0] and sampGetGamestate() == 3 then
            formattedAddChatMessage("You can use '/ab detectmode' to resync the script.")
        end

        while sampGetGamestate() ~= 3 do wait(500) end

        local _, gzPoolPtr = captureM.refreshGangZonePool() -- primes capture's module-owned cache
        if not gzPoolPtr or gzPoolPtr == 0 then
            logs.capture.warn("gangzone pool not found - turf and point tracking is off")
        end

        local ip, port = sampGetCurrentServerAddress()
        local servername = sampGetCurrentServerName()
        
        setBuffer(CurrentPlayerInfo.currentServerName, servername)
        setBuffer(CurrentPlayerInfo.currentServerIP, ip)
        CurrentPlayerInfo.currentServerPort[0] = port

        chatM.setMessageHandlers()

        -- Detection lives in akacross.rp now (0.2.0+), so this and wanted and
        -- anything else on the runtime get ONE answer instead of three
        -- hand-rolled server-name matches that could disagree. Falls back to
        -- the old inline match on an older copy of the module, because a mod
        -- must not stop working because a shared file is behind.
        local rpProfile
        if rpM.detect then
            rpProfile = rpM.detect(servername)
        elseif servername and servername:find("Paraiso") then
            rpProfile = rpM.profiles.prp
        end
        rpProfile = rpProfile or rpM.profiles.hrp
        rpM.setup{script = scriptName, profile = rpProfile}
        logs.rp.debug("profile set to %s", tostring(rpProfile.name))

        return
    end)

    --[[
        Claim ownership is cached until the registry is re-read, so this is
        what makes a badge.lua or hud loaded (or unloaded) mid-session take
        effect on the FactionBadge element. Throttled rather than per frame
        because resolving reads a file.
    ]]
    local CLAIM_REFRESH = 2.0
    local lastClaimRefresh = -math.huge

    local function mainTick()
        loginM.tick()
        isLoadingObjects[0] = loginM.loadingObjects() and true or false
        loginM.tickStats()
        local ok, result = safeCall("main:listenToFunctions", featuresM.listenToFunctions)
        if not ok then
            logs.features.error("feature tick failed: %s", removeScriptPath(result))
        end

        local now = os.clock()
        -- The local toggle is cheap to inspect and should release/claim
        -- immediately; only the shared registry read is throttled below.
        if hudM.syncBadgeClaim then hudM.syncBadgeClaim() end
        if (now - lastClaimRefresh) >= CLAIM_REFRESH then
            lastClaimRefresh = now
            -- Guarded for the same reason as setupClaims: this tick starts
            -- before the pin has had a chance to repair a stale module.
            if hudM.refreshClaims then hudM.refreshClaims() end
        end

        pumpTextureLoader()
        errors.update()
    end

    while true do wait(0)
        safeCall("main:tick", mainTick)
    end
end

function onScriptTerminate(scr, quitGame)
	if scr == script.this then
        -- Close the exit gate first: every step below can yield or fault, and
        -- the renderer must not still be drawing while it does.
        terminating = true
        -- Drop our registry entry, so the badge goes back to whoever is left
        -- rather than resolving against a dead claimant.
        safeCall("terminate:claims", function()
            local okClaims, claimsMod = pcall(require, 'akacross.claims')
            if okClaims and type(claimsMod) == 'table' and claimsMod.shutdown then
                claimsMod.shutdown()
            end
        end)
        -- each step individually protected: one failing step must not skip
        -- config saving, and errors.shutdown goes LAST so anything captured
        -- during teardown still gets persisted
        safeCall("terminate:textures", function()
            for k, tex in pairs(imguiTextures) do
                if tex then
                    imgui.ReleaseTexture(tex)
                end
            end
        end)

        safeCall("terminate:downloads", function()
            if downloads and downloads.uninitialize then
                downloads:uninitialize()
                downloads = nil
            end
        end)

        safeCall("terminate:commands", function()
            for _, command in pairs(commandsM.clientCommands) do
                sampUnregisterChatCommand(command.cmd)
                if command.alt then
                    for _, alt in ipairs(command.alt) do
                        sampUnregisterChatCommand(alt)
                    end
                end
            end
        end)

        safeCall("terminate:configs", function()
            core.saveAllConfigs()
        end)

        errors.shutdown()
	end
end

-- ---------------------------------------------------------------------------
-- Dialogs (akacross.dialog)
-- ---------------------------------------------------------------------------
-- One owner per LOGICAL dialog across scripts (SPLIT_RP.md A4). Two scripts that
-- both know how to drive a dialog register the same logical name, claims
-- resolves a single owner, and the loser stays completely passive - it neither
-- sends a second dialog response nor hides the dialog from the owner. Two
-- responses on one dialog is not a race that settles itself: the server reads
-- the second as a fresh selection against the menu the first one opened.
--
-- `vehicleStorage` was the first real use of this and is gone with the feature
-- (it is `vstorage`'s alone now). The locker dialogs below are the remaining
-- contenders, and B4 is what will exercise it next.
dialogM.setup{script = scriptName}

dialogM.register("locker.blackMarket", {
    match = function() return true end,
    handle = function(d)
        local ok, handled = safeCall("dialog:BlackMarket", lockersM.handleLockerDialog, d.id, d.title, lockers.BlackMarket, {
            mainWords = {{"Black Market"}}
        })
        if not ok then
            logs.lockers.error("Black Market dialog failed: %s", removeScriptPath(handled))
            return nil
        end
        return handled
    end
})

dialogM.register("locker.faction", {
    match = function() return true end,
    handle = function(d)
        local ok, handled = safeCall("dialog:FactionLocker", lockersM.handleLockerDialog, d.id, d.title, lockers.FactionLocker, {
            mainWords = {{"LSPD", "FBI", "ARES"}, {"Equipment", "Weapons"}},
            intermediateWords = {{"LSPD", "FBI", "ARES"}, {"Menu"}},
            intermediateMenuIndex = 1
        })
        if not ok then
            logs.lockers.error("Faction Locker dialog failed: %s", removeScriptPath(handled))
            return nil
        end
        return handled
    end
})

function sampev.onShowDialog(id, style, title, button1, button2, text)
    loginM.feedDialog()
    return dialogM.dispatch(id, style, title, button1, button2, text)
end

function sampev.onSendDialogResponse(dialogId, button, listboxId, input)
    loginM.dialogClosed()
    if featuresM.handleLocalDialogResponse(dialogId, button, listboxId, input) then
        return false -- response to one of our shimmed local dialogs; keep it off the wire
    end

end

function sampev.onDisplayGameText(style, time, text)
    if style == 3 and time == 5000 and text == "~w~You are ~b~stoned" then
        isPlayerStoned[0] = true
    end

    if style == 1 and time == 5000 and text:find("Jail Time Left") then
        local seconds = tonumber(text:match("Jail Time Left: (%d+)")) or 0
        if seconds >= 1 then
            local hours = math.floor(seconds / 3600)
            local remainingSeconds = seconds % 3600
            local minutes = math.floor(remainingSeconds / 60)
            local secs = remainingSeconds % 60
            
            local function AddS(time)
                return time ~= 1 and "s" or ""
            end
            local timeStr = string.format(" %d sec%s~n~~w~ ", secs, AddS(secs))
            if hours > 0 then
                timeStr = string.format("~n~~y~%d hour%s ~w~%d min%s~n~~w~ ", hours, AddS(hours), minutes, AddS(minutes))
            elseif minutes > 0 then
                timeStr = string.format(" %d min%s~n~~w~%d sec%s~n~~w~ ", minutes, AddS(minutes), secs, AddS(secs))
            end
            
            local newText = text:gsub("Jail Time Left: %d+ sec", "Jail Time Left:" .. timeStr)
            printStyledString(newText, time, 2)
            return false
        end
    end
end

function sampev.onSendClientJoin()
    loginM.reset()
    vestM.resetAccepterAndBodyguard()

    CurrentPlayerInfo.welcomeMessage[0] = false
    backup.enable[0] = false
    statsCmdSent[0] = false
end

function sampev.onPlayerQuit(playerId, reason)
    if playerId == accepter.playerId[0] then
        setBuffer(accepter.playerName, "")
        accepter.playerId[0] = -1
    end

    if playerId == bodyguard.playerId[0] then
        setBuffer(bodyguard.playerName, "")
        bodyguard.playerId[0] = -1
    end

    if Automation.autoFind[0] then
        if playerId == autofind.playerId[0] then
            formattedAddChatMessage("The player you were finding has disconnected, you are no longer finding anyone.")
            autofind.enable[0] = false
            setBuffer(autofind.playerName, "")
            autofind.playerId[0] = -1
        end
    end

    if playerId == backup.playerId[0] then
        setBuffer(backup.playerName, "")
        backup.playerId[0] = -1
        setBuffer(backup.location, "")
    end
end

-- Connection events feed the reconnect system in akacross.functions. The key
-- picks the delay profile there: banned/kicked back off far harder than a
-- plain connection loss, which is what made the old instant retry useless.
local connectionEvents = {
    {
        key = 'closed',
        title = 'Server closed the connection',
        listener = 'onConnectionClosed'
    },
    {
        key = 'lost',
        title = 'Lost connection to the server',
        listener = 'onConnectionLost'
    },
    {
        key = 'password',
        title = 'Wrong server password',
        listener = 'onConnectionPasswordInvalid'
    },
    {
        key = 'rejected',
        title = 'Connection rejected',
        listener = 'onConnectionRejected'
    },
    {
        key = 'banned',
        title = 'You are banned from this server',
        listener = 'onConnectionBanned'
    },
    {
        key = 'failed',
        title = 'Connection attempt failed',
        listener = 'onConnectionAttemptFailed'
    },
    {
        key = 'noslot',
        title = 'Server is full',
        listener = 'onConnectionNoFreeSlot'
    }
}

function reconnectMessage(key, title)
    if not Settings.autoReconnect[0] then
        -- still say what happened, just don't dial back
        formattedAddChatMessage(title .. ". (auto reconnect is off, use /recon)")
        return
    end

    reconnectToServer(key, {label = title})
end

for _, v in ipairs(connectionEvents) do
    sampev[v.listener] = function(reason)
        loginM.reset()
        local title = v.title
        -- onConnectionRejected is the only one carrying a payload
        if v.key == 'rejected' and tonumber(reason) then
            title = ("%s (reason %d)"):format(title, reason)
        end
        reconnectMessage(v.key, title)
    end
end

-- confirms a run without waiting for the gamestate poll to catch up
function sampev.onConnectionRequestAccepted(ip, port, playerId, challenge)
    reconnectSucceeded()
end

function sampev.onSetPlayerTime(hour, minute)
    if TimeAndWeather then
        TimeAndWeather.serverHour[0] = hour
        TimeAndWeather.serverMinute[0] = minute
        if TimeAndWeather.modifyTime[0] then
            return {TimeAndWeather.hour[0], TimeAndWeather.minute[0]}
        end
    end
end

function sampev.onSetWeather(weatherId)
    if TimeAndWeather then
        TimeAndWeather.serverWeather[0] = weatherId
        if TimeAndWeather.modifyWeather[0] then
            return {TimeAndWeather.weather[0]}
        end
    end
end

function sampev.onPlayAudioStream(url, position, radius, usePosition)
    if url:match("^https://hzgaming.net/horizonfm/radio.pls$") and not Radio.HZRadio[0] then
        return false
    elseif url:match("^https://hzgaming.net/zhao/sounds%/%w+.mp3$") and not Radio.LoginMusic[0] then
        formattedAddChatMessage("You have login music disabled, type /loginmusic to enable it.")
        return false
    elseif isCharInAnyCar(ped) and not Radio.AllowPlayerRadio[0] then
        return false
    end
end

--[[
    The server announces object streaming with a textdraw, which is the only
    signal a client gets for it.

    Matched on the STRIPPED text (akacross.textdraw). The patterns used to
    carry the server's colour tokens - `~r~Objects loading...` - so a cosmetic
    change server-side would silently stop the loading flag from ever being
    set, and everything gated on it would start firing during a load. The words
    are the signal; the colour is not.
]]
function sampev.onShowTextDraw(id, data)
    if type(data) ~= 'table' or type(data.text) ~= 'string' then return end
    loginM.feedTextDraw(data.text)
    isLoadingObjects[0] = loginM.loadingObjects() and true or false
end

local bikeBindActive = false
local bikeBindData = {
    {
        name = "bike",
        ids = {[481] = true, [509] = true, [510] = true},
        key = gkeys.vehicle.ACCELERATE, 
        keyState1 = 0, keyState2 = 255, 
        ms = 5
    },
    {
        name = "moto",
        ids = {[448] = true, [461] = true, [462] = true, [463] = true, [468] = true, [471] = true, [521] = true, [522] = true, [523] = true, [581] = true, [586] = true}, 
        key = gkeys.vehicle.STEERUP_STEERDOWN,
        keyState1 = 255, keyState2 = -64, 
        ms = 1
    }
}

-- body split out so the moonloader-called global can run it protected: an
-- unhandled error in onD3DPresent kills the whole script
local function d3dPresentTick()
    if not isSampLoaded() or not isSampAvailable() or not isSampfuncsLoaded() then return end

    if isCharOnAnyBike(ped) and Keybinds.BikeBind.Toggle[0] then
        if not keycheck(Keybinds.BikeBind) then
            goto skipBikeBind 
        end

        local veh = storeCarCharIsInNoSave(ped)
        if isCarInAirProper(veh) or getCarSpeed(veh) < 0.1 then
            goto skipBikeBind
        end

        local model = getCarModel(veh)
        for _, data in pairs(bikeBindData) do
            if data.ids[model] then
                if not bikeBindActive then
                    bikeBindActive = true
                    setGameKeyState(data.key, data.keyState1)
                    safeThread("thread:entry:4", function(ms, key, keyState)
                        wait(ms)
                        setGameKeyState(key, keyState)
                        bikeBindActive = false
                    end, data.ms, data.key, data.keyState2)
                end
            end
        end

        ::skipBikeBind::
    end

    if isPauseMenuActive() or sampIsScoreboardOpen() or sampGetChatDisplayMode() == 0 or isKeyDown(VK_F10) then
        goto skipOnD3DPresent
    end

    local ok, result = safeCall("d3d:drawElements", hudM.drawElements)
    if not ok then
        logs.hud.error("drawing the elements failed: %s", removeScriptPath(result))
        goto skipOnD3DPresent
    end

    -- Dragging moved into the ImGui frame with the on-screen editor
    -- (editorM.render), where a click on a menu is ImGui's and never grabs
    -- the element underneath.

    ::skipOnD3DPresent::
end

function onD3DPresent()
    if terminating then return end
    safeCall("callback:onD3DPresent", d3dPresentTick)
end

local function LOWORD(d) return bit.band(d, 0xFFFF) end
local function HIWORD(d) return bit.band(bit.rshift(d, 16), 0xFFFF) end

local function windowMessageTick(msg, wparam, lparam)
    if msg == wm.WM_MOUSEMOVE then
        local x = LOWORD(lparam)
        local y = HIWORD(lparam)
        if mousePos.x ~= x or mousePos.y ~= y then
            mousePos.x = x
            mousePos.y = y
        end
    end

    --[[if msg == wm.WM_SIZE then
        if wparam ~= 1 then
            local w = LOWORD(lparam)
            local h = HIWORD(lparam)
            if screenRes.x ~= w or screenRes.y ~= h then
                screenRes.x, screenRes.y = w, h
                debugMessage(string.format("WM_SIZE: %dx%d", w, h), true, true)
            end
        end
    elseif msg == wm.WM_DISPLAYCHANGE then
        local w = LOWORD(lparam)
        local h = HIWORD(lparam)
        if screenRes.x ~= w or screenRes.y ~= h then
            screenRes.x, screenRes.y = w, h
            debugMessage(string.format("WM_DISPLAYCHANGE: %dx%d", w, h), true, true)
        end
    end]]


    if msg == wm.WM_SETFOCUS then
        local currentTime = os.clock()
        PausedLength[0] = currentTime - timers.Pause.last   
        timers.Pause.last = currentTime
        isGameFocused[0] = true

        if isPlayerAFK[0] or (currentTime - timers.AFK.last >= timers.AFK.timer) then
            setTimer(timers.AFK.timer, timers.AFK)
            isPlayerAFK[0] = false
        end
    elseif msg == wm.WM_KILLFOCUS then
        isGameFocused[0] = false
        timers.Pause.last = os.clock()
    end

    -- Escape closes the focused menu instead of opening the game's pause screen.
    -- This was a block right here that walked menuData.states itself; it lives
    -- in akacross.window now so every mod gets the same answer, and it still
    -- checks the scan code (that is what lparam is for) so a key remapped to
    -- VK_ESCAPE cannot stand in for the real one.
    windowM.escapeKey(msg, wparam, lparam)
end

function onWindowMessage(msg, wparam, lparam)
    safeCall("callback:onWindowMessage", windowMessageTick, msg, wparam, lparam)
end

function computeAtlasRect(a, id)
    local W, H = a.atlas_sizes[1][1], a.atlas_sizes[1][2]
    local cw, ch = a.cell_size[1], a.cell_size[2]
    local p = a.padding or 0
    local cols = math.floor((W + p) / (cw + p))
    local per = cols * math.floor((H + p) / (ch + p))
    local base = a.first_id or 0
    local rel = id - base
    if rel < 0 then return nil end
    local idx = rel % per
    return { atlas = math.floor(rel / per), x = p + (idx % cols) * (cw + p), y = p + math.floor(idx / cols) * (ch + p), w = cw, h = ch }
end

function getTextureRect(a, id)
    local rec = computeAtlasRect(a, id)
    if not rec then return end
    local page = (rec.atlas or 0) + 1

    local sizes = a.atlas_sizes[page]
    if not sizes then return end -- id beyond the last atlas page (out-of-range skin id)
    local W, H = sizes[1], sizes[2]
    local u0, v0 = rec.x / W, rec.y / H
    local u1, v1 = (rec.x + rec.w) / W, (rec.y + rec.h) / H

    return u0, v0, u1, v1
end

-- Font atlas sizes scale with resolution (scale.font(x) == x at 1080p). The
-- scaled value becomes the logical size everywhere: it is what gets baked into
-- the atlas (AddFontFromFileTTF) and what loadFontIcons uses, so icons stay
-- aligned with text. Positions/layout that read these sizes stay consistent.
-- `base` = design (1.0x) size; rebuildFontAtlas() re-derives the bake size from
-- it at the current factor (#4 crisp re-scale, in-game DX9 validation).
fontData = {
    x2large = {
        base = 18.0,
        size = new.float(scaleM.font(18.0)),
        ptr = nil
    },
    xlarge = {
        base = 16.0,
        size = new.float(scaleM.font(16.0)),
        ptr = nil
    },
    large = {
        base = 14.0,
        size = new.float(scaleM.font(14.0)),
        ptr = nil
    },
    medium = {
        base = 12.0,
        size = new.float(scaleM.font(12.0)),
        ptr = nil
    },
    small = {
        base = 10.0,
        size = new.float(scaleM.font(10.0)),
        ptr = nil
    },
    xsmall = {
        base = 8.0,
        size = new.float(scaleM.font(8.0)),
        ptr = nil
    }
}

imguiTextures = {
    skins = nil
}

--- Which manifest asset supplies which texture, for the lazy fetch above.
--- Keyed by the texture name the loader uses; the paths match ASSETS.
textureAssets = {
    skins = 'autobind/sa_skins.dds',
}

local textureLoader = textureLoaderM.new{
    imgui = imgui,
    textures = imguiTextures,
    ready = function(name) return safeToCreateTextures[name][0] end,
    path = function(name, exists)
        local dds = Files[name .. 'Dds']
        -- a DDS the release replaced loses to the PNG: after a failed DDS
        -- fetch, the PNG is the fallback that was fetched in its place
        local stale = core.isAssetStale and core.isAssetStale(textureAssets[name])
        if dds and exists(dds) and not (stale and exists(Files[name])) then return dds end
        return exists(Files[name]) and Files[name] or nil
    end,
    fetch = function(name, done)
        local assetPath = textureAssets[name]
        if not assetPath or not core.syncAssets then return false end
        -- fetchLazyAsset re-checks the images itself, after marking the fetch
        -- tried, so a stale asset whose download fails still becomes ready
        local started
        if core.fetchLazyAsset then
            started = core.fetchLazyAsset(assetPath, done)
        else
            started = core.syncAssets(assetPath, function()
                done()
                core.checkImageFiles()
            end)
        end
        if started then logs.assets.debug("%s: fetching %s", name, assetPath) end
        return started
    end,
    debug = function(message) logs.assets.debug(message) end,
}

function pumpTextureLoader() return textureLoader:pump() end
function waitAndLoadTexture(name) return textureLoader:want(name) end

local fontRebuildOrder = { "medium", "x2large", "xlarge", "large", "small", "xsmall" }
local fontAtlas = fontAtlasM.new{
    imgui = imgui,
    scale = scaleM,
    label = 'uiscale',
    ready = function() return fontDefaultPath ~= nil end,
    build = function(fonts)
        for _, key in ipairs(fontRebuildOrder) do
            local font = fontData[key]
            font.size[0] = scaleM.font(font.base)
            font.ptr = fonts:AddFontFromFileTTF(fontDefaultPath, font.size[0])
            if fa then
                imgui_funcs.loadFontIcons(true, font.size[0], fa.min_range, fa.max_range, Files.fawesome5)
            end
        end
    end,
}

imgui.OnInitialize(function()
    imgui.GetIO().IniFilename = nil

    -- Phase 3 DPI fold. The font atlas is about to bake at the resolution x
    -- user-scale factor; record that as the baked baseline. Then fold the OS
    -- DPI into scaleM (fires the rebuild callbacks so layout constants match),
    -- and apply DPI to fonts via FontGlobalScale instead of re-baking the atlas
    -- (FontGlobalScale = current / baked = DPI). D==1.0 for ~all setups, so
    -- this is a no-op there. Guarded for mimgui builds without GetDpiScale.
    fontAtlas:seed()
    local okDpi, d = pcall(function() return imgui.GetDpiScale() end)
    scaleM.setDpi(okDpi and d or 1.0)
    fontAtlas:fallback()

    local defaultFont = Files.trebucbd
    assert(doesFileExist(defaultFont), string.format('[%s] Font "%s" doesn\'t exist!', shortName:upper(), defaultFont))
    if doesFileExist(Files.samsungSans) then
        defaultFont = Files.samsungSans
    else
        logs.ui.debug("Samsung Sans not found, using the default font")
    end
    fontDefaultPath = defaultFont -- reused by rebuildFontAtlas() for the crisp re-bake
    for _, font in pairs(fontData) do
        font.ptr = imgui.GetIO().Fonts:AddFontFromFileTTF(defaultFont, font.size[0])
        if fa then
            imgui_funcs.loadFontIcons(true, font.size[0], fa.min_range, fa.max_range, Files.fawesome5)
        end
    end
    if not fa then
        logs.ui.warn("Font Awesome not found - icons will not be displayed")
    end

    apply_custom_style(Windows.colors.main)

    -- Nothing is requested here any more: the map atlases went to the `fastmap`
    -- mod, and the skins atlas is requested by the skins/names menus on first
    -- open rather than paid for at startup.
end)

-- #4 Crisp fonts at scale: re-bake the atlas at the current factor so scaled
-- glyphs are sharp instead of FontGlobalScale-upsampled. Called ONLY from
-- commitUIScale on the render thread - CreateFontsTexture is D3D device work and
-- crashes off-thread; and the OLD texture MUST be released (InvalidateFontsTexture)
-- before re-creating, or DX9 faults. All-or-nothing under pcall; on failure it
-- latches failures in the shared helper and falls back to FontGlobalScale.
function rebuildFontAtlas()
    return fontAtlas:rebuild()
end

noBackground = imgui.ImVec4(0, 0, 0, 0)
windowMinSize = imgui.ImVec2(0, 0)
windowSpacing = imgui.ImVec2(0, 0)
mainWindowColor = new.float[4](1, 1, 1, 1)
mainAltWindowColor = new.float[4](1, 1, 1, 1)
titleBarWindowColor = new.float[4](1, 1, 1, 1)
hoveredWindowColor = new.float[4](1, 1, 1, 1)
activeWindowColor = new.float[4](1, 1, 1, 1)
textWindowColor = new.float[4](1, 1, 1, 1)


button_size_small2 = scaleM.v2(15, 15)
cursorMenuPos = scaleM.v2(8, 38)


-- menu.Confirm.size is already scaled (window-size pass above); scale the
-- chrome offsets subtracted from it too, so the child fills it proportionally.
confirmChildSize = imgui.ImVec2(menu.Confirm.size.x - scaleM.f(10), menu.Confirm.size.y - scaleM.f(38))
confirmGitLinkSize = scaleM.v2(0, 25) -- width measured per frame (label + copy icon)
confirmBetaSize = scaleM.v2(55, 25)
confirmCopyBtnSize = scaleM.v2(19, 19)
confirmChangesBtnSize = scaleM.v2(80, 25)
confirmBtnSize = imgui.ImVec2(menu.Confirm.size.x / 3 - scaleM.f(6), scaleM.f(30))


-- Phase 2 inline sweep: pixel sizes/spacings scale; column/row counts, char
-- buffers and icon strings do not. Child sizes derive from the already-scaled
-- window sizes, with their chrome offsets scaled to match.
skinImageSize = scaleM.v2(50, 80)
skinSpacing = new.float(scaleM.f(10.0))


lockerWinPadding = scaleM.v2(8, 4)
lockerAddBtnSize = scaleM.v2(82, 20)

keybindSize = scaleM.v2(85, 60)
keybindSpacing = new.float(scaleM.f(80.0))
keybindColumns = new.int(3)
keybindItemSpacing = scaleM.v2(2, 2)

keyEditorPadding = scaleM.v2(8, 6)
keyEditorComboWidth = new.float(scaleM.f(50.0))
keyEditorAddBtnSize = scaleM.v2(35, 0)
keyEditorRemoveBtnSize = scaleM.v2(14, 18.5)

-- ATM
-- NEW - renderATM built this ImVec2 inline on every frame. Every other window
-- in this file hoists its child size to a scaled constant and rebuilds it in
-- rebuildScaledConstants; the ATM was the one that did not.
atmChildSize = imgui.ImVec2(menu.ATM.size.x, menu.ATM.size.y - scaleM.f(35))
atmBtnSize = scaleM.v2(90, 34)
atmBtnSpacing = new.float(scaleM.f(15))
atmDepositColor = imgui.ImVec4(0.18, 0.7, 0.38, 1)
atmDepositHoverClr = imgui.ImVec4(0.22, 0.8, 0.42, 1)
atmDepositActClr = imgui.ImVec4(0.14, 0.6, 0.32, 1)

atmWithdrawColor = imgui.ImVec4(0.18, 0.38, 0.7, 1)
atmWithdrawHoverClr = imgui.ImVec4(0.22, 0.42, 0.8, 1)
atmWithdrawActClr = imgui.ImVec4(0.14, 0.32, 0.6, 1)

atmTransferColor = imgui.ImVec4(0.7, 0.55, 0.18, 1)
atmTransferHoverClr = imgui.ImVec4(0.8, 0.62, 0.22, 1)
atmTransferActClr = imgui.ImVec4(0.6, 0.48, 0.14, 1)

-- Font Menu
fontMenuPadding = scaleM.v2(8, 4)
fontMenuItemSpacing = scaleM.v2(8, 2)
--[[
    The element row's columns.

    `toggle` is 52 rather than 40 because the theme's FramePadding went from
    (4,3) to the shared (8,4) and ItemInnerSpacing from 4 to 7: the checkbox
    plus its "On"/"Off" caption no longer fitted, and a fixed column CLIPS
    rather than wraps - the label rendered as "Of". Anything that sets a
    column width has to be re-checked when the frame metrics move.
]]
fontMenuColumnWidths = {
    toggle = new.float(scaleM.f(52)),
    alignment = new.float(scaleM.f(78)),
    flags = new.float(scaleM.f(78)),
    fontName = new.float(scaleM.f(85)),
    fontSize = new.float(scaleM.f(50)),
    textColor = new.float(scaleM.f(60)),
    valueColor = new.float(scaleM.f(60))
}

commonSizes = {}
for i = 4, 72 do
    table.insert(commonSizes, i)
end
table.sort(commonSizes)

menuData = {states = {}, previous = {}}
for name, data in pairs(menu) do
    menuData.states[name] = data.window
    menuData.previous[name] = new.bool(data.window[0])
end

sideMenuButtons = {
    {
        name = "Logo",
        id = 1,
        icon = getImGuiFontIcon("CANNABIS"),
        tooltip = "Click me!",
        color = Windows.colors.main,
        hoveredColor = Windows.colors.hovered,
        activeColor = Windows.colors.active,
        textColor = imguiRGBA["GREEN"],
        font = "x2large",
        action = function()
            local randomMessage = getRandomMessage({
                "Smoke weed every day!",
                "420 blaze it!",
                "Pass the joint!",
                "High times ahead!",
                "Green is good!",
                "Puff puff pass!",
                "Let's roll!",
                "Time to chill!",
                "Going green!",
                "Light it up!",
                "Going to the bakers!",
                "Keep it lit!",
                "Stay lifted!",
                "Elevate your mind!",
                "Inhale the good vibes!"
            })
            notification.Notification(scriptName:upperFirst(), randomMessage, "success", math.random(5, 10))
        end
    },
    {
        name = "Save",
        id = 2,
        icon = getImGuiFontIcon("SAVE"),
        tooltip = 'Save configuration',
        color = Windows.colors.mainAlt,
        hoveredColor = Windows.colors.hovered,
        activeColor = Windows.colors.active,
        textColor = Windows.colors.text,
        font = "medium",
        action = function()
            core.saveAllConfigs()
            notification.Notification(scriptName:upperFirst(), "All configurations saved successfully!", "success", 8.0)
        end
    },
    {
        name = "Reload",
        id = 3,
        icon = getImGuiFontIcon("SYNC"),
        tooltip = 'Reload configuration',
        color = Windows.colors.mainAlt,
        hoveredColor = Windows.colors.hovered,
        activeColor = Windows.colors.active,
        textColor = Windows.colors.text,
        font = "medium",
        action = function()
            core.loadAllConfigs()
            notification.Notification(scriptName:upperFirst(), "All configurations reloaded successfully!", "success", 8.0)
        end
    },
    {
        name = "Reset",
        id = 4,
        icon = getImGuiFontIcon("ERASER"),
        tooltip = 'Load default configuration',
        color = Windows.colors.mainAlt,
        hoveredColor = Windows.colors.hovered,
        activeColor = Windows.colors.active,
        textColor = Windows.colors.text,
        font = "medium",
        action = function()
            core.resetAllConfigs()

            hudM.createFonts()

            keybindsM.resetLockerKeyFunctions()
            keybindsM.setupLockerKeyFunctions()

            core.checkAutoFetches()

            notification.Notification(scriptName:upperFirst(), "All configurations reset successfully!", "success", 8.0)
        end
    },
    {
        name = "Update",
        id = 5,
        icon = function() return updateStatusIcons[core.getUpdateStatus()](true) or "Update" end,
        tooltip = 'Update Menu',
        color = updateButtonColor(),
        hoveredColor = Windows.colors.hovered,
        activeColor = Windows.colors.active,
        textColor = Windows.colors.text,
        font = "small",
        action = function()
            menu.Confirm.update[0] = true
            menu.Confirm.window[0] = true
        end
    }
}


currentLockerType = new.int(1)
topMenuButtons = {
    {
        id = 1,
        icon = getImGuiFontIcon("COGS") .. " Autobind",
        tooltip = "Open Autobind",
        render = function() menusM.renderAutoBind() end
    },
    {
        id = 2,
        icon = getImGuiFontIcon("SHIELD_ALT") .. " Bodyguard",
        tooltip = "Open Bodyguard",
        render = function() menusM.renderGuard() end
    },
    {
        id = 3,
        icon = getImGuiFontIcon("SHOPPING_CART") .. " Lockers",
        tooltip = "Open Lockers",
        render = function() lockersM.renderLockers() end
    },
    {
        id = 4,
        icon = getImGuiFontIcon("KEYBOARD") .. " Keybinds",
        tooltip = "Open Keybinds",
        render = function() keybindsM.renderKeybinds() end
    },
    {
        id = 5,
        icon = function(mode) return mode == "Faction" and getImGuiFontIcon("USER_SHIELD") .. " Factions" or getImGuiFontIcon("USER_COG") .. " Families" end,
        tooltip = function(mode) return "Open " .. (mode == "Faction" and "Factions" or "Families") end,
        render = function(mode) menusM.renderGroups(mode) end
    },
    --[[
        Display: UI scale and the window colours.

        Its own tab rather than the tail of the Autobind page. Those are the
        settings that change how the mod LOOKS, and they were sharing a scroll
        with the ones that change what it DOES - so finding them meant knowing
        they were at the bottom of an unrelated page. The sibling mods keep the
        same split; this is where autobind's equivalent goes.
    ]]
    {
        id = 6,
        icon = getImGuiFontIcon("SLIDERS_H") .. " Display",
        tooltip = "UI scale, window placement and logging",
        render = function() menusM.renderDisplay() end
    },
    --[[
        Colors, split off Display (b55).

        Six pickers under four scale/window rows did not fit the 480px body,
        so the last of them ("Text") was below the fold on the one page you
        have to be able to SEE while you change it. Separate ids rather than a
        sub-section, so `/ab colors` can land on it the way every other page
        is reachable.
    ]]
    {
        id = 7,
        icon = getImGuiFontIcon("PALETTE") .. " Colors",
        tooltip = "The accent and the window chrome",
        render = function() menusM.renderColors() end
    },
}

-- Phase 3 live rebuild: re-derive every scaled layout constant from its base
-- literals at the current factor. Registered with scaleM so the UI-scale slider
-- and the init-time DPI fold re-run it. Window sizes are handled by the
-- separately-registered windowRegistry:buildSizes() (registered earlier, and
-- scaleM fires callbacks in registration order, so it runs first); this runs
-- after, so the child sizes derived from those window sizes are correct. State cdata
-- that the user edits is deliberately NOT touched here.
-- IMPORTANT: this mirrors the inline definitions above - keep the two in sync.
function rebuildScaledConstants()
    -- main menu / Settings pages / Confirm window
    button_size_small2 = scaleM.v2(15, 15)
    cursorMenuPos = scaleM.v2(8, 38)
    confirmChildSize = imgui.ImVec2(menu.Confirm.size.x - scaleM.f(10), menu.Confirm.size.y - scaleM.f(38))
    confirmGitLinkSize = scaleM.v2(0, 25) -- width measured per frame (label + copy icon)
    confirmBetaSize = scaleM.v2(55, 25)
    confirmCopyBtnSize = scaleM.v2(19, 19)
    confirmChangesBtnSize = scaleM.v2(80, 25)
    confirmBtnSize = imgui.ImVec2(menu.Confirm.size.x / 3 - scaleM.f(6), scaleM.f(30))
    -- Skins / Names / Lockers / Keybinds inner panels
    skinImageSize = scaleM.v2(50, 80)
    skinSpacing = new.float(scaleM.f(10.0))
    lockerWinPadding = scaleM.v2(8, 4)
    lockerAddBtnSize = scaleM.v2(82, 20)
    keybindSize = scaleM.v2(85, 60)
    keybindSpacing = new.float(scaleM.f(80.0))
    keybindItemSpacing = scaleM.v2(2, 2)
    keyEditorPadding = scaleM.v2(8, 6)
    keyEditorComboWidth = new.float(scaleM.f(50.0))
    keyEditorAddBtnSize = scaleM.v2(35, 0)
    keyEditorRemoveBtnSize = scaleM.v2(14, 18.5)
    -- leaf constants (ATM / font menu / side buttons / pages)
    atmChildSize = imgui.ImVec2(menu.ATM.size.x, menu.ATM.size.y - scaleM.f(35))
    atmBtnSize = scaleM.v2(90, 34)
    atmBtnSpacing = new.float(scaleM.f(15))
    fontMenuPadding = scaleM.v2(8, 4)
    fontMenuItemSpacing = scaleM.v2(8, 2)
    fontMenuColumnWidths.toggle[0]     = scaleM.f(52)
    fontMenuColumnWidths.alignment[0]  = scaleM.f(78)
    fontMenuColumnWidths.flags[0]      = scaleM.f(78)
    fontMenuColumnWidths.fontName[0]   = scaleM.f(85)
    fontMenuColumnWidths.fontSize[0]   = scaleM.f(50)
    fontMenuColumnWidths.textColor[0]  = scaleM.f(60)
    fontMenuColumnWidths.valueColor[0] = scaleM.f(60)
end
scaleM.onRebuild(rebuildScaledConstants)

local renderFunctions = {
    Settings = {renderMenu = menusM.renderMainSettings, parameters = {}},
    Confirm = {renderMenu = menusM.renderConfirm, parameters = {}},
    Names = {renderMenu = menusM.renderNames, parameters = {}},
    Skins = {renderMenu = menusM.renderSkins, parameters = {}},
    ATM = {renderMenu = menusM.renderATM, parameters = {}},
}

-- render labels precomputed: the dispatcher runs per window per frame and
-- must not concat its safeCall component each time
for name, rf in pairs(renderFunctions) do
    rf.label = "render:" .. name
end

-- ---------------------------------------------------------------------------
-- Window style + draw hooks (akacross.window)
-- ---------------------------------------------------------------------------
-- The registry counts what a `style` hook pushes and pops exactly that, so the
-- old PopStyleVar(5) / PopStyleColor(2) / PopFont literals are gone: a push can
-- no longer drift from a count written somewhere else and corrupt the ImGui
-- stack for every window drawn after it. Same pushes, same order as before.
for name, rf in pairs(renderFunctions) do
    local data = menu[name]

    data.draw = function()
        local t0 = perfStats.enabled and os.clock() or nil
        local ok, result = safeCall(rf.label, rf.renderMenu, table.unpack(rf.parameters))
        if t0 then
            local ms = (os.clock() - t0) * 1000
            local prev = perfStats.windows[name]
            perfStats.windows[name] = prev and (prev * 0.9 + ms * 0.1) or ms
        end
        if not ok then
            logs.ui.error("%s failed: %s", name, removeScriptPath(result))
        end
    end

    --[[
        Default chrome.

        This used to push `windowPadding`, which was ImVec2(0, 0) - so every
        menu window overrode the theme's WindowPadding with nothing, and the
        whole UI sat flush against its own border: section headings started at
        x=0 on the frame, and anything that nudged the cursor left of the origin
        (the element rows do, by 8px) drew off the window and was clipped.

        The zero existed for the fake titlebar, which has to span edge to edge.
        It never needed the window to be unpadded to do that - customTitleBar
        positions itself with SetCursorPos(titleMainPos), and titleMainPos is
        (0, 0) in window-local coordinates, which is the true corner whatever
        the padding is. So the titlebar keeps working and the body gets the
        padding the theme already defines.

        Nothing is pushed here now: the window inherits akacross.style's
        WindowPadding, which is the point of having one theme.
    ]]
    data.style = function(p)
        p:varFloat(imgui.StyleVar.WindowBorderSize, data.borderSize[0])
    end
end

-- Preview disk state once per opening. Check again also invalidates the plans;
-- the renderer must not rescan installed files periodically while menus sit open.
menu.Confirm.onOpen = function() core.invalidateReleasePlan() end

-- /ab perf: UI performance monitor (docs/UI_OPTIMIZATION_PLAN.md Phase A).
-- windows[name] = EMA render ms; allocKB = signed Lua heap delta during UI
-- submission (not total allocations when GC runs); everything is inert
-- behind one boolean when disabled.
perfStats = {
    enabled = false,
    windows = {},
    frameMs = 0,
    allocKB = 0,
    fps = 0,
    frameDtMs = 0,
    gcDrops = 0,
    skinImages = 0,
    skinImageLimit = nil,
    drawCommands = 0, vertices = 0, indices = 0,
    vertexCapacity = 0, indexCapacity = 0,
    texturesBefore = {0, 0, 0, 0, 0},
    texturesAfter = {0, 0, 0, 0, 0},
    texturesSubmitted = {0, 0, 0, 0, 0},
}

-- The before-frame hook sees the PREVIOUS completed frame, after presentation
-- (including deferred presentation). GetDrawData during the draw callback
-- would be invalid. These are context-wide counts, including the perf overlay.
local function perfTextureStatus(counts)
    for i = 1, 5 do counts[i] = 0 end
    if imgui._IMGUI_VERSION ~= '1.92.8' then return end
    local textures = imgui.GetPlatformIO().Textures
    for i = 0, textures.Size - 1 do
        local status = tonumber(textures.Data[i].Status) + 1
        counts[status] = (counts[status] or 0) + 1
    end
end

local function perfDrawData()
    local data = imgui.GetDrawData()
    if data == nil or not data.Valid then return end
    local modern = imgui._IMGUI_VERSION == '1.92.8'
    local commands, vertexCapacity, indexCapacity = 0, 0, 0
    for i = 0, data.CmdListsCount - 1 do
        local list = modern and data.CmdLists.Data[i] or data.CmdLists[i]
        commands = commands + list.CmdBuffer.Size
        vertexCapacity = vertexCapacity + list.VtxBuffer.Capacity
        indexCapacity = indexCapacity + list.IdxBuffer.Capacity
    end
    perfStats.drawCommands, perfStats.vertices, perfStats.indices = commands, data.TotalVtxCount, data.TotalIdxCount
    perfStats.vertexCapacity, perfStats.indexCapacity = vertexCapacity, indexCapacity
    for i = 1, 5 do perfStats.texturesBefore[i] = perfStats.texturesSubmitted[i] end
    perfTextureStatus(perfStats.texturesAfter)
end

local perfOverlayPos = imgui.ImVec2(10, 220)
local perfOverlayFlags = imgui.WindowFlags.NoDecoration + imgui.WindowFlags.AlwaysAutoResize
    + imgui.WindowFlags.NoFocusOnAppearing + imgui.WindowFlags.NoBringToFrontOnFocus
    + imgui.WindowFlags.NoMouseInputs + imgui.WindowFlags.NoNav + imgui.WindowFlags.NoSavedSettings
local function renderPerfOverlay()
    imgui.SetNextWindowPos(perfOverlayPos, imgui.Cond.FirstUseEver)
    imgui.SetNextWindowBgAlpha(0.65)
    if imgui.Begin("##ab_perf", nil, perfOverlayFlags) then
        imgui.Text(string.format("UI %.2f ms | heap delta %+.1f KB/f | %.0f fps", perfStats.frameMs, perfStats.allocKB, perfStats.fps))
        imgui.Text(string.format("Images %d | commands %d | vtx %d | idx %d", perfStats.skinImages,
            perfStats.drawCommands, perfStats.vertices, perfStats.indices))
        for name, ms in pairs(perfStats.windows) do
            imgui.Text(string.format("  %s: %.2f ms", name, ms))
        end
    end
    imgui.End()
end

-- The perf window draws outside windowRegistry. Keep its frame in the
-- compositor even when every menu is closed, just like the standalone editor.
local function perfContentLayer()
    return perfStats.enabled and windowM.LAYER_OVERLAY or nil
end
if windowM.addContent then windowM.addContent(perfContentLayer) end

local mainFrame = imgui.OnFrame(function() return not terminating end,
function()
    if perfStats.enabled then perfDrawData() end
    -- before-frame hook (runs on the render thread, BEFORE NewFrame): the only
    -- safe place to re-bake the font atlas. Slider Apply / resolution change set
    -- uiScaleDirty; the mimgui work is done here, never from a lua_thread.
    if uiScaleDirty then
        uiScaleDirty = false
        commitUIScale()
    end
end,
function(self)
    if not isSampLoaded() or not isSampAvailable() or not isSampfuncsLoaded() then return end

    local perfT0, perfMem0
    if perfStats.enabled then
        perfT0 = os.clock()
        perfMem0 = collectgarbage("count")
        perfStats.skinImages = 0
        local frameDt = imgui.GetIO().DeltaTime -- backend wall clock, not process CPU time
        if frameDt > 0 and frameDt < 1 then
            perfStats.frameDtMs = perfStats.frameDtMs == 0 and frameDt * 1000
                or perfStats.frameDtMs * 0.95 + frameDt * 1000 * 0.05
            perfStats.fps = 1000 / perfStats.frameDtMs
        end
    end

    -- Cursor / input / player-lock is owned entirely by akacross.cursor (see
    -- the registration block after this subscription). Nothing here touches
    -- self.HideCursor, showCursor or lockPlayerControl any more: the manager
    -- re-derives the state from the live set of open windows every frame, so
    -- closing one window can no longer steal the cursor from another and a
    -- missed edge (Escape, a window closed by its own conditions, an error
    -- mid-frame) cannot leave it stranded. What is left below is the per-window
    -- open/close bookkeeping, unchanged.
    for key, state in pairs(menuData.states) do
        if not menuData.previous[key][0] and state[0] and menu[key].allowCursor[0] then
            if key == "Skins" then
            end

        end

        if menuData.previous[key][0] and not state[0] and menu[key].allowCursor[0] then
            if key == "Settings" then

            end

            if key == "Confirm" then
                menu[key].update[0] = false
            end

        end
        menuData.previous[key][0] = state[0]
    end

    --[[
        The floating "Color Editor" window was here.

        It was a raw imgui.Begin outside akacross.window: no registry entry, so
        no clamp, no cursor ownership and no Escape; a hard-coded unscaled
        SetNextWindowPos(10, 610) that is off-screen on anything below 720p and
        wrong at every UI scale; and a "Re-Apply Style" button, because editing
        a colour did not re-apply the theme by itself.

        Those editors are the Colors group in the Display section now
        (ui/menus.lua, renderAutoBind), laid out like vstorage's and wanted's,
        re-applying on change. `/ab editcolors` opens the settings window there.
    ]]

    -- Style, place, draw, unwind. The registry submits overlays first, then
    -- interactive windows, while ImGui focus owns order inside the latter.
    -- Each window's style/draw hooks were attached where renderFunctions is
    -- defined; the registry owns the push/pop accounting and guarantees End()
    -- and the style unwind even if a draw throws.
    -- Passive toasts are submitted before registered windows so they never
    -- jump above a menu just because a fresh notification arrived.
    notification.RenderNotifications()
    local _, escapeClosed = windowRegistry:render()
    -- after the menus, so their windows already own the mouse this frame
    local okEditor, editorErr = pcall(editorM.render)
    if not okEditor then logs.hud.error("element editor failed: %s", removeScriptPath(tostring(editorErr))) end
    -- Escape is resolved after ImGui refreshes which root window is focused.
    -- Refresh cursor ownership immediately so it drops on the closing frame.
    if escapeClosed then cursorM.update() end
    if perfStats.enabled and perfT0 then
        perfStats.frameMs = perfStats.frameMs * 0.9 + (os.clock() - perfT0) * 1000 * 0.1
        local delta = collectgarbage("count") - perfMem0
        perfStats.allocKB = perfStats.allocKB * 0.95 + delta * 0.05
        if delta < 0 then perfStats.gcDrops = perfStats.gcDrops + 1 end
        renderPerfOverlay()
    end
    -- Modal content is intentionally submitted last. Unlike passive toasts it
    -- is an interactive window and should sit above every Autobind surface.
    notification.RenderModalNotifications()
    if perfStats.enabled then perfTextureStatus(perfStats.texturesSubmitted) end
end)

-- ---------------------------------------------------------------------------
-- Cursor / input / player-lock ownership (akacross.cursor)
-- ---------------------------------------------------------------------------
-- Hand mimgui's only subscription in this script to the manager: from here on
-- it owns mainFrame.HideCursor / .LockPlayer, and mimgui stays the single
-- actuator of showCursor/lockPlayerControl. Every window then registers as a
-- consumer, and the manager keeps a per-frame reference count of who still
-- needs what. Two windows open + one closed still leaves the cursor up; the
-- last one closing drops it. Registration order does not matter, and nothing
-- has to be unregistered on close.
-- `spawned` is deliberately off: the menus are opened at the login/class-
-- selection screen too, and gating the cursor on sampIsLocalPlayerSpawned()
-- there just makes an open window unusable. The `playing` guard still covers
-- the case the spec actually cares about (game loading / cutscene, where there
-- is no world to point at), and every window's own conditions() decide whether
-- it renders at all.
--
-- The SAMPFUNCS console / SA-MP dialog / scoreboard / SA-MP-cursor guards are
-- cursor-only by design (see the module): they drop OUR pointer so there are
-- never two on screen, while the menus keep rendering and keep taking clicks.
cursorM.setup({
    guards = { spawned = false },
    debug = false,
    -- Two kinds arrive here: "a guard blocked the cursor" notices, which fire
    -- only when the reason changes and explain a pointer that did not appear
    -- (info), and the manager's own update failing (error).
    log = function(msg)
        msg = tostring(msg):gsub('^%[cursor%] ', '')
        if msg:find('failed', 1, true) then logs.cursor.error(msg) else logs.cursor.info(msg) end
    end
})
cursorM.attach(mainFrame)

notification.AttachCursor(cursorM, 'autobind', function()
        return isSampLoaded() and isSampAvailable() and isSampfuncsLoaded()
end)

-- One consumer per window, keyed "autobind:<name>" exactly as before. The
-- registry uses its own visible() as the condition, which is the same predicate
-- that decides whether the window renders, so a window can never hold the
-- cursor while it is invisible. `input` is true for every window (overlays
-- included) because handleWindowDragging drags them via imgui.IsMouseClicked,
-- and no autobind window locks the player (no entry sets lockPlayer).
windowRegistry:attachCursor(cursorM, "autobind")
-- editing the screen text without the settings window needs a pointer too
cursorM.register("autobind:elementEditor", {
    condition = function() return editorM.standalone() end,
    cursor = true,
    input = true,
    lock = false,
})
windowRegistry:attachLayers("autobind")

-- The shared roleplay facts are derived independently in every Lua state
-- (SPLIT_RP.md A3). Log what THIS state derived, so it can be compared against
-- autobind's own identity handling while the extracted mods are being built -
-- the two must always agree, since they read the same chat lines.
-- Registered once here rather than in the connect block, which runs again on
-- every reconnect and would stack duplicate listeners.
rpM.onIdentity(function(me)
    logs.rp.debug("identity: name=%s mode=%s org=%s rank=%s lawyer=%s",
        tostring(me.name), tostring(me.mode), tostring(me.org),
        tostring(me.rank), tostring(me.lawyer))
end)

-- Every sampev handler (entry + modules) is now assigned; wrap them all so
-- a handler error is captured/reported instead of killing the script.
errors.wrapSampEvents()

startupStage("initialization complete - ready")
startup.ready = true

end) -- End of checkAndDownloadDependencies

if not okScript then
    -- whatever the logger was still holding for the config goes out now, at
    -- the default levels, or the errors that led here would never be seen
    if logger and logger.load then pcall(logger.load, {}) end
    print(("[ERROR] startup: %s"):format(tostring(resultScript)))
end

--[[
    A FAILED INIT MUST NOT STAY RESIDENT, AND MUST NOT STAY SILENT.

    Three things went wrong the first time this was needed, and each is handled
    below.

    1. THE HANDLERS OUTLIVE THE FAILURE. autobind.features registers
       sampev.onSendCommand / onTogglePlayerSpectating / onCreate3DText, and
       autobind.chat registers onServerMessage, all at REQUIRE time - near the
       top of init, long before the state they read (`Settings`, `timers`, the
       window registry) exists. Everything after that runs inside the pcall
       above, so a throw leaves live handlers over a half-built script, and the
       next chat line or /command dies inside one of them with no visible
       connection to what actually broke. Two separate crash reports came in
       that way, each pointing at a different innocent file.

       So the handlers are stripped here rather than left to fire. Removing
       them by name would be a list that drifts as handlers are added; every
       `on*` function on the table goes instead. samp.events is per Lua state,
       and MoonLoader gives each script its own, so this is autobind's copy and
       touches no other script.

    2. THE FAILURE WAS INVISIBLE IN THE LOG. The message went to
       sampAddChatMessage when SA-MP was up and to print() otherwise - so a
       reload while in-game reported the failure to chat only, and
       moonloader.log showed the error followed by MoonLoader's own "Loaded
       successfully" with nothing in between. It now always prints, and
       additionally goes to chat when there is a chat to go to.

    3. unload() ALONE DID NOT TAKE. Called straight from the main chunk it did
       not stop the handlers firing 13 seconds later. scriptHelper already hit
       this and defers its self-unload through a thread; the same is done here.
       Stripping the handlers above is what actually makes the script inert, so
       the unload is cleanup rather than the fix.
]]
if not okScript then
    local message = ("%s %s failed to load."):format(scriptName, scriptVersion)
    print(message)
    if isSampAvailable() then
        sampAddChatMessage(message, 0xBA4747)
    end

    local okEv, events = pcall(require, 'samp.events')
    if okEv and type(events) == 'table' then
        local stale = {}
        for name, value in pairs(events) do
            if type(name) == 'string' and name:sub(1, 2) == 'on' and type(value) == 'function' then
                stale[#stale + 1] = name
            end
        end
        for _, name in ipairs(stale) do events[name] = nil end
        print(("%s: %d event handler(s) removed; the script is inert.")
            :format(scriptName, #stale))
    end

    lua_thread.create(function()
        wait(0)
        thisScript():unload()
    end)
end
