-- SPDX-License-Identifier: GPL-3.0-or-later
script_name("autobind")
script_description("Faction and family automation for SA-MP roleplay: vest offers, locker kits, capture timing, keybinds and a full settings UI.")
script_version("1.8.32b70")
script_authors("akacross")
script_url("https://gitlab.com/akacross/autobind")

-- Profiler first (akacross.perf): it has to see every wait() and event handler
-- this script registers. Inert until /perf turns it on for every mod at once.
do local ok, perf = pcall(require, 'akacross.perf'); if ok then perf.setup{env = getfenv(1)} end end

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

local thisScriptRef = thisScript()
local scriptPath = thisScriptRef.path
local scriptName = thisScriptRef.name
local scriptVersion = thisScriptRef.version
local scriptDesc = thisScriptRef.description
local scriptUrl = (tostring(thisScriptRef.url or '')):gsub('/*$', '/')   -- script_url is the bare repo URL; branch URLs append to it
local defaultBranch = "beta"
local shortName = "ab"
local MOD_ID = 'autobind'
local REPO_URL = 'https://gitlab.com/akacross/autobind'
local RELEASE_REF = scriptVersion   -- autobind's tags carry no 'v' (1.8.32b67)

-- Exit gate. Set true in onScriptTerminate so the OnFrame draw callback stops
-- before the D3D teardown. docs/CRASH_ANALYSIS.md step 0 (the #7/#8/#9 family):
-- the fault fires on a plain /q quit, drawing into a device that is being
-- released, so a renderer that keeps running through teardown is the exposure.
-- carbCrosshair.lua:824 is the reference implementation.
local terminating = false

-- SAMP-API layer (BOOT-6). SAMPFUNCS.asi + CLEO.asi provide the SA-MP Lua API
-- and are required: main() stops without them. RakLua + SF.lua (+ sampapi) is
-- a buggy, unmaintained stand-in for that pair; it is loaded when SAMPFUNCS is
-- absent only so the libraries that name the API resolve. Never downloaded.
if not isSampfuncsLoaded() then
    local ok, err = pcall(function()
        require('RakLua').defineSampLuaCompatibility()
        pcall(require, 'sflua')
    end)
    if not ok then
        print(("[%s] SAMP compatibility libraries (RakLua/SF.lua) are missing or broken: %s"):format(scriptName, tostring(err)))  -- print: before any library loads
        print(("[%s] Run with SAMPFUNCS.asi + CLEO.asi. Script cannot continue."):format(scriptName))  -- print: before any library loads
        return
    end
end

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

    getBranchFile WAS ON THE RENDER PATH (the old update window read it every
    frame); it is read at startup and on a channel switch now, but the cache
    stays: three to four file opens per frame is what it was written to stop.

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
        -- runs on a channel switch, long after the libraries loaded
        require('akacross.log').scope('update').warn('unable to write the branch file %s', Files.branch)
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
    -- The two fonts the old dependency scan fetched when missing (fAwesome5's
    -- icons and the UI face). Assets now: core.downloadImageFiles syncs every
    -- non-lazy asset at startup against the release manifest's hash.
    {
        path = 'fonts/fa-solid-900.ttf',
        url = 'https://gitlab.com/akacross/autobind/-/raw/main/resource/fonts/fa-solid-900.ttf',
    },
    {
        path = 'fonts/SamsungSans-Medium.ttf',
        url = 'https://gitlab.com/akacross/autobind/-/raw/main/resource/fonts/SamsungSans-Medium.ttf',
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

--[[
    DEPENDENCIES: what the entry requires, in order, through the shared
    bootstrap below - the same block every mod carries. `var` entries are
    published as globals after it: autobind's body and lib/autobind read them
    that way (imgui, sampev, fa, ...).

    WHERE THE VERSION MINIMUMS WENT (b57): the release manifest,
    lib/autobind/manifest.lua, generated per release with every file of the
    require closure at the version it was built against.

    Moonloader 26 already provides these functions in moonloader.asi.
    Moonloader 27 and newer depend on an external memory.lua. If it is
    missing, the script will not download it automatically. The player must
    downgrade to Moonloader 26 or install the required memory.lua manually.
]]
local DEPENDENCIES = {
    {name = 'moonloader',              var = 'moonloader'},
    {name = 'ffi',                     var = 'ffi'},
    {name = 'memory',                  var = 'mem'},
    {name = 'vkeys',                   var = 'vk'},
    {name = 'game.keys',               var = 'gkeys'},
    {name = 'akacross.pad',            var = 'pad'},
    {name = 'windows.message',         var = 'wm'},
    {name = 'akacross.mimgui',         var = 'imgui'},
    {name = 'encoding',                var = 'encoding'},
    {name = 'fAwesome5',               var = 'fa'},
    {name = 'akacross.notifications',  var = 'notification'},
    {name = 'samp.events',             var = 'sampev'},
    {name = 'akacross.carbJsonConfig', var = 'cjc'},
    {name = 'akacross.downloads',      var = 'downloadManager'},
    {name = 'akacross.colors',         var = 'colors'},
    {name = 'akacross.imgui_funcs',    var = 'imgui_funcs'},
    {name = 'akacross.functions',      var = 'extra_funcs'},
    {name = 'akacross.cursor',         var = 'cursorM'},
    {name = 'akacross.scale',          var = 'sharedScaleM'},
    {name = 'akacross.window',         var = 'windowM'},
    {name = 'akacross.app',            var = 'appM'},
    {name = 'akacross.updater',        var = 'updaterM'},    -- the release flow: check, offer, install, channels
    {name = 'akacross.update_ui',      var = 'updateUiM'},   -- its banner, section and update window
    {name = 'akacross.hotkeys',        var = 'hotkeysM'},   -- the bind set (editor: akacross.keybinds)
    {name = 'akacross.style',         },
    {name = 'akacross.config',         var = 'configM'},
    {name = 'akacross.profiles',      },
    {name = 'akacross.login',          var = 'loginM'},
    {name = 'akacross.rp',             var = 'rpM'},
    {name = 'akacross.render',         var = 'renderM'},
    {name = 'akacross.log',            var = 'logM'},
    {name = 'akacross.commands',       var = 'cmdM'},   -- chat commands, handed back on terminate
    {name = 'akacross.overlay_client',},
    {name = 'akacross.dialog',         var = 'dialogM'},
    {name = 'akacross.claims',         var = 'claimsM'},
    {name = 'akacross.chat_gate_client', var = 'chatGateM', required = false}, -- hide/rewrite for the client only     -- badge.render (and game.radio) against hud, badge, radio
    {name = 'akacross.gangzones',     },
    {name = 'akacross.ui',            },
    {name = 'akacross.textures',       var = 'textureLoaderM'},
    {name = 'akacross.font_atlas',     var = 'fontAtlasM'},
    {name = 'akacross.player',        },
}

-- Self-heal list: every file autobind has always served from its own repo when
-- missing - its lib/akacross and lib/autobind closure, plus the third-party
-- libraries the release ships (lanes, socket, ssl, samp.events, ...), which
-- autobind has always carried. The release manifest (lib/autobind/manifest.lua)
-- supersedes it whenever one is installed.
local OWN_FILES = {
    'ltn12.lua', 'mime.lua', 'mime/core.dll', 'ssl.dll', 'ssl.lua', 'ssl/https.lua', 'socket.lua',
    'socket/core.dll', 'socket/ftp.lua', 'socket/headers.lua', 'socket/http.lua', 'socket/smtp.lua',
    'socket/tp.lua', 'socket/url.lua', 'lfs.dll', 'lanes.lua', 'lanes/core.dll', 'vector3d.lua',
    'inicfg.lua', 'sampfuncs.lua', 'moonloader.lua', 'vkeys.lua', 'game/globals.lua',
    'game/keys.lua', 'game/models.lua', 'game/weapons.lua', 'akacross/pad.lua', 'windows/init.lua',
    'windows/message.lua', 'akacross/mimgui/init.lua', 'akacross/mimgui/loader.lua',
    'akacross/mimgui/guard.lua', 'akacross/mimgui/settings.lua', 'akacross/mimgui/v1_72/init.lua',
    'akacross/mimgui/v1_72/imgui.lua', 'akacross/mimgui/v1_72/cdefs.lua',
    'akacross/mimgui/v1_72/dx9.lua', 'akacross/mimgui/v1_72/win32.lua',
    'akacross/mimgui/v1_72/cimguidx9_v1_72.dll', 'akacross/mimgui/v1_92_8/init.lua',
    'akacross/mimgui/v1_92_8/imgui.lua', 'akacross/mimgui/v1_92_8/cdefs.lua',
    'akacross/mimgui/v1_92_8/dx9.lua', 'akacross/mimgui/v1_92_8/win32.lua',
    'akacross/mimgui/v1_92_8/cimguidx9_v1_92_8.dll', 'encoding.lua', 'iconv.dll', 'fAwesome5.lua',
    'akacross/notifications.lua', 'samp/events.lua', 'samp/raknet.lua', 'samp/synchronization.lua',
    'samp/events/bitstream_io.lua', 'samp/events/core.lua', 'samp/events/extra_types.lua',
    'samp/events/handlers.lua', 'samp/events/utils.lua', 'akacross/carbJsonConfig.lua',
    'akacross/downloads.lua', 'akacross/colors.lua', 'akacross/imgui_funcs.lua',
    'akacross/functions.lua', 'akacross/cursor.lua', 'akacross/scale.lua', 'akacross/window.lua', 'akacross/omp_browser.lua',
    'akacross/style.lua', 'akacross/config.lua', 'akacross/deps.lua', 'akacross/hash.lua',
    'akacross/profiles.lua', 'akacross/login.lua', 'akacross/rp.lua', 'akacross/render.lua',
    'akacross/log.lua', 'akacross/overlay_client.lua', 'akacross/overlay_host.lua',
    'akacross/overlay_queue.lua', 'akacross/overlay_painter.lua', 'akacross/overlay_windows.lua',
    'akacross/draw.lua', 'akacross/draw_imgui.lua', 'akacross/fonts.lua',
    'akacross/chat_gate_client.lua', 'akacross/chat_gate.lua', 'akacross/chat_gate_core.lua',
    'akacross/chat_hook.lua', 'akacross/textdraw.lua', 'akacross/dialog.lua',
    'akacross/gangzones.lua', 'akacross/claims.lua', 'akacross/hotkeys.lua',
    'akacross/keybinds.lua', 'akacross/interface.lua', 'akacross/ui.lua', 'akacross/textures.lua',
    'akacross/font_atlas.lua', 'akacross/player.lua', 'autobind/core.lua', 'autobind/utils.lua',
    'autobind/errors.lua', 'autobind/keybinds.lua', 'autobind/commands.lua', 'autobind/capture.lua',
    'autobind/chat.lua', 'autobind/skins.lua', 'autobind/names.lua', 'autobind/vest.lua',
    'autobind/lockers.lua', 'autobind/features.lua', 'autobind/hud.lua', 'autobind/ui/scale.lua',
    'autobind/ui/style.lua', 'autobind/ui/widgets.lua', 'autobind/ui/menus.lua',
    'akacross/element_editor.lua', 'akacross/overlay_toasts.lua', 'autobind/ui/element_editor.lua',
    'akacross/app.lua',
    'akacross/update_ui.lua', 'akacross/updater.lua',
    'akacross/commands.lua',
    'akacross/perf.lua', 'akacross/perf_host.lua',   -- /perf, every mod at once
    'akacross/badges.lua',
}

-- ---------------------------------------------------------------------------
-- Bootstrap (BOOT-2/3): the same bytes in every mod - only the identity locals
-- (MOD_ID, REPO_URL, RELEASE_REF), DEPENDENCIES and OWN_FILES above it differ.
-- lib/akacross/test/entry_check.lua fails any entry whose copy has drifted.
-- ---------------------------------------------------------------------------

-- Pinned to THIS release's tag, never a branch. A repair restores the bytes the
-- installed version shipped; fetching a missing file from main would install
-- newer code nobody asked for, which is an update - and updates are offered,
-- never pushed.
local LIB_URL = REPO_URL .. '/-/raw/' .. RELEASE_REF .. '/lib/'

-- Stage zero: fetch deps.lua itself when it is the file that is missing or too
-- old to run deps.prepare. Natives only - it repairs the thing it would import.
local function bootstrapDeps()
    if type(lua_thread) ~= 'table' or type(downloadUrlToFile) ~= 'function' then
        return false
    end
    local path = getWorkingDirectory() .. '\\lib\\akacross\\deps.lua'
    local probe = io.open(path, 'rb')
    local text = probe and probe:read('*a') or ''
    if probe then probe:close() end
    if text:find('function deps.prepare', 1, true) then return false end
    if #text > 0 then
        -- an old copy is replaced at most once per version: a tag still
        -- serving it must not be refetched every launch
        local markerDir = getWorkingDirectory() .. '\\config\\' .. MOD_ID
        local mf = io.open(markerDir .. '\\.depsboot', 'rb')
        local seen = mf and mf:read('*a')
        if mf then mf:close() end
        if seen == scriptVersion then return false end
        createDirectory(markerDir)
        mf = io.open(markerDir .. '\\.depsboot', 'wb')
        if mf then mf:write(scriptVersion); mf:close() end
    end

    print('[' .. shortName:upper() .. '] lib/akacross/deps.lua is ' .. (#text > 0 and 'too old' or 'missing') .. ' - fetching it, then repairing the rest')
    createDirectory(getWorkingDirectory() .. '\\lib')
    createDirectory(getWorkingDirectory() .. '\\lib\\akacross')
    local staging = path .. '.new'
    os.remove(staging)
    downloadUrlToFile(LIB_URL .. 'akacross/deps.lua', staging, function(_, status)
        if status == 6 then
            lua_thread.create(function()
                wait(750)   -- status 6 fires before the handle closes
                if not loadfile(staging) then os.remove(staging) return end
                os.remove(path)
                if not os.rename(staging, path) then
                    -- Wine/Windows: rename fails while any handle is open
                    local src = io.open(staging, 'rb')
                    local dst = src and io.open(path, 'wb')
                    if dst then dst:write(src:read('*a')); dst:close() end
                    if src then src:close() end
                    os.remove(staging)
                end
                thisScriptRef:reload()
            end)
        end
    end)
    return true
end

if bootstrapDeps() then
    function main() wait(-1) end
    return
end

-- Everything after stage zero is deps.prepare: sync against this release's
-- manifest (fetched once when absent), self-heal missing files, then load
-- DEPENDENCIES in order. `repairing` means a download is under way and the
-- script reloads when it lands, so this instance parks.
local okDeps, deps = pcall(require, 'akacross.deps')
if not (okDeps and type(deps) == 'table' and deps.prepare) then
    print('[' .. shortName:upper() .. '] cannot start - lib/akacross/deps.lua is unavailable')
    return
end
local modules, depReport, repairing = deps.prepare{
    label        = shortName:upper(),
    mod          = MOD_ID,
    version      = scriptVersion,
    manifestUrls = {   -- this version's manifest only; deps rejects any other version
        LIB_URL .. MOD_ID .. '/manifest.lua',
    },
    files        = OWN_FILES,
    baseUrl      = LIB_URL,
    markerDir    = getWorkingDirectory() .. '\\config\\' .. MOD_ID,
    reinstallUrl = REPO_URL .. '/-/releases',
    reload       = function() thisScriptRef:reload() end,
    dependencies = DEPENDENCIES,
}
if repairing then
    function main() wait(-1) end
    return
end
-- deps.load has already printed what is missing and installed a main() that
-- repeats it in chat; a module cannot abort the chunk that required it.
if not depReport.ok then return end

-- autobind's body reads its modules as globals (the old loop's _G[dep.var]).
for var, mod in pairs(modules) do _G[var] = mod end

-- Startup barrier: `ready` flips at the very end of the init below; `runMain`
-- is the real main loop it assigns. The bootstrap block has already repaired
-- or parked the script, so init runs straight through at load.
local startup = {ready = false, runMain = nil, t0 = os.clock()}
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
        print(("[%s] startup: %s"):format(level:upper(), line))  -- print: no logger yet, and this is the failure path
    else
        startupPending[#startupPending + 1] = {level, line}
    end
end

-- A path existing is not enough: a zero-byte or unreadable file (crashed
-- download, disk hiccup) must count as MISSING so it goes back through the
-- validated download path instead of poisoning a require() later.
-- main() only dispatches: init already ran (or failed, and the failure path at
-- the bottom unloads the script). The SA-MP gate lives in startup.runMain.
function main()
    local defaultFont = Files.trebucbd
    assert(doesFileExist(defaultFont), string.format('[%s] Font "%s" doesn\'t exist!', shortName:upper(), defaultFont))
    if not (startup.ready and startup.runMain) then wait(-1) end
    startup.runMain()
end

local okScript, resultScript = pcall(function()
startupStage("dependencies present - initializing")


--[[
    THE LOGGER (akacross.log): the script's shared one, which is also what
    the modules' require('akacross.log').scope(...) calls reach.

    Nothing it is given is shown until the config loads and syncLogSettings
    applies the player's levels (see core.onConfigsLoaded below); until then it
    holds what it is given, startup stages included. Required like any other
    library: the bootstrap above has already fetched it if it was missing.
]]
local saveLogSettings -- assigned once core and Settings exist
local logM = modules.logM
local cmdM = modules.cmdM
local hotkeysM = modules.hotkeysM
local claimsM = modules.claimsM
local updaterM = modules.updaterM
local updateUiM = modules.updateUiM
local pad = modules.pad -- game keys pressed for the player (bike binds)
local log = logM.setup{name = scriptName,   -- on each line of logs\akacross.log, which every mod shares
    -- the levels live in settings.json (syncLogSettings below), not log.txt,
    -- and nothing is shown until they are loaded
    state = false, buffer = true,
    chat = function(text)
        if chatMessageTemp then chatMessageTemp(text, clr_WHITE, clr_GREY) end
    end,
    onChange = function(l) if saveLogSettings then saveLogSettings(l) end end,
}
logger = log   -- the global startupStage and the failure path below read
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
local core = require('autobind.core')
core.setup({
    Paths = Paths, Files = Files, Urls = Urls,
    scriptPath = scriptPath, scriptName = scriptName, scriptVersion = scriptVersion,
    scriptUrl = scriptUrl, shortName = shortName, workingDir = workingDir,
    getBranchFile = getBranchFile, setBranch = setBranch,
    getBranchUrl = function(branch) return getBranchUrl(scriptUrl, branch) end,
})

--[[
    THE RELEASE (akacross.updater 0.3.0): the update flow every mod shares, and
    what autobind's own used to be - main and beta channels picked by the check,
    the ahead state with its opt-in downgrade, Reinstall, the per-file plan,
    the integrity check and the published changelog. Its state is
    config/autobind/update.json; the channel also moves branch.txt and the
    URLs below (setBranch). Settings' fetchBeta / updateInProgress /
    lastVersion are read once, the first time update.json is written.
]]
local release = updaterM.release{
    label = 'Autobind', mod = MOD_ID, repo = REPO_URL, version = scriptVersion,
    scriptPath = scriptPath, command = '/' .. shortName, channels = {'main', 'beta'},
    defaultBranch = getBranchFile(), log = log,
    say = function(t) formattedAddChatMessage(t) end,
    toast = function(text, kind) notification.Notification('Update', text, kind or 'info', 8.0) end,
    onChannel = function(branch) setBranch(branch) end,
    legacy = function()
        return {beta = Settings.fetchBeta[0], updateInProgress = Settings.updateInProgress[0],
                lastVersion = _str(Settings.lastVersion)}
    end,
    -- as before: the new files are in place, /ab reload swaps them in
    reload = function()
        formattedAddChatMessage(("Update installed! Type '/%s reload' to finish the update."):format(shortName))
        if autoReboot_Script[0] then script.load(workingDir .. "\\AutoReboot.lua") end
    end,
}
core.useRelease(release)
local utils = require('autobind.utils')
utils.init(core)
local errors = require('autobind.errors') -- provides safeCall/captureError globals; logs to logs/autobind/errors-*.log and optionally reports to a Sentry-compatible API (config/autobind/errors.json)
errors.init(core)
-- Wanted list + charges moved to the `wanted` mod (config/wanted/, SPLIT_RP.md B3).
local keybindsM = require('autobind.keybinds') -- de-globalized: use keybindsM.* (bind set, locker keys, renderKeybinds)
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
-- The claim set (akacross.claims) at priority -10: autobind loses badge.render
-- to badge.lua (0) and hud (10). core asks it for the commands an extracted
-- mod supersedes; the HUD module claims the badge while the element is on.
local claimSet = claimsM.join{script = scriptName, priority = -10, log = log}
core.useClaims(claimSet)
hudM.useClaims(claimSet)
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

-- deps.load required DEPENDENCIES above and logged what loaded and failed.
local loadedNames = {}
for _, name in ipairs(depReport.loaded) do loadedNames[#loadedNames + 1] = (name:gsub("^.-%.", "")) end
script_dependencies(table.unpack(loadedNames))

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
    -- Which replies are hidden and which are only read: see chat.lua.
    onStats = chatM.onLoginStats,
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
    -- DEPRECATED: the release's now (config/autobind/update.json). Read once,
    -- the first time that file is written, by its `legacy` hook.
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
}

Windows = {
    positions = {
        Settings = imgui.ImVec2(screenRes.x / 2, screenRes.y / 2),
        Skins = imgui.ImVec2(screenRes.x / 2, screenRes.y / 2),
        Names = imgui.ImVec2(screenRes.x / 2, screenRes.y / 2),
        ATM = imgui.ImVec2(screenRes.x / 2, screenRes.y / 2),
    },
    -- Persisted open/closed state per window. Each menu[name].window bool is a
    -- SHARED reference to the matching entry here (wired right after the menu
    -- table), so Windows is the master: this saves to windows.json on exit and
    -- restores on load - a window left open reappears open. Defaults mirror the
    -- menu table's originals.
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

-- The bind set (akacross.hotkeys): made before the configs load, so it holds
-- the shipped chords; autobind.keybinds polls it and draws its editor. Menu's
-- action is that module's (the menu table is built further down).
local bindSet = hotkeysM.set{binds = Keybinds, rows = keybindsM.ROWS, menu = true, log = log}
keybindsM.useSet(bindSet)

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
-- ...and the Interface tab's pending scale follows the loaded one, so it does
-- not offer to Apply the old value back after a load or a factory reset.
core.onConfigsLoaded = function()
    syncLogSettings()
    -- a file in which every bind is empty gets the shipped chords back
    bindSet:repair(core.configs(), 'keybinds')
    require('akacross.interface').resync(Settings.uiScale)
end

--[[
    config/autobind/ - the set every mod builds, here rather than in
    autobind.core (0.4.6), which still runs the cross-file migrations
    (Settings.configVersion) after each load. Each file declares a schema:
    akacross.config records its layout in config/autobind/layouts.txt, puts a
    value of the wrong type back to its default and clamps uiScale; autosave
    writes a change two quiet seconds after it settles.

    Clear hooks stop an on-disk list merging into a populated in-memory one.
    They receive the file's raw text and clear ONLY what that file will
    restore: clearing blind wipes entries the file does not contain, so a
    default added in a later version would come back EMPTY.
]]
local cfg
do
    local function mentions(raw, key) return raw:find('"' .. tostring(key) .. '"', 1, true) ~= nil end
    local configM = modules.configM
    cfg = configM.open('autobind', {
        dir = Paths.settings,
        log = function(msg) logs.config.warn(msg) end,
    })
    cfg:register('settings', Settings, {schema = {version = 1, ranges = {uiScale = {0.5, 5.0}}}})
    cfg:register('radio', Radio, {schema = {version = 1}})
    cfg:register('automation', Automation, {schema = {version = 1}})
    cfg:register('family', Family, {schema = {version = 1}})
    cfg:register('faction', Faction, {schema = {version = 1}})
    cfg:register('autovest', AutoVest, {schema = {version = 1}, clear = function(t, raw)
        if mentions(raw, 'skins') then t.skins = {} end
        if mentions(raw, 'names') then t.names = {} end
    end})
    -- per-username profiles, keyed by nickname: a stale in-memory user must
    -- not survive a load that no longer contains it
    cfg:register('skinprofiles', SkinProfiles, {schema = {version = 1}, clear = function(t, raw)
        if mentions(raw, 'users') then t.users = {} end
    end})
    cfg:register('nameprofiles', NameProfiles, {schema = {version = 1}, clear = function(t, raw)
        if mentions(raw, 'users') then t.users = {} end
    end})
    cfg:register('elements', Elements, {schema = {version = 1}})
    cfg:register('currentplayerinfo', CurrentPlayerInfo, {schema = {version = 1}})
    cfg:register('windows', Windows, {schema = {version = 1}})
    cfg:register('lockers', Lockers, {schema = {version = 1}, clear = function(t, raw)
        for key in pairs(t) do
            if type(t[key]) == "table" and mentions(raw, key) then
                for i = 1, 3 do
                    if mentions(raw, "Kit" .. i) then t[key]["Kit" .. i] = {} end
                end
                if mentions(raw, 'Locations') then t[key].Locations = {} end
            end
        end
    end})
    cfg:register('timeandweather', TimeAndWeather, {schema = {version = 1}})
    cfg:register('keybinds', Keybinds, {schema = {version = 1}, clear = hotkeysM.clearSaved})
    cfg:autosave{quiet = 2000}
    release:register(cfg)   -- config/autobind/update.json
    core.useConfigSet(cfg)
end

-- Clear and Load Configs
core.loadAllConfigs()
-- the channel update.json names wins over a stale branch.txt
if release:branch() ~= getBranchFile() then setBranch(release:branch()) end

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
-- the update status is the release's (release.status, akacross.updater)

updateStatusIcons = {
    -- not checked yet (the startup check is off by default): "Check for Update"
    idle = function(showIcon)
        return (showIcon and getImGuiFontIcon("SYNC") .. ' ' or '') .. 'Check for'
    end,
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
    idle = "info",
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
-- throwaway bool the menu table just created is dropped.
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
--[[
    The UI half every mod shares (akacross.app), with autobind's own parts:
    its title bar (customTitleBar) and its user-chosen theme
    (apply_custom_style), six faces with the Font Awesome glyphs merged into
    each - `medium` is Fonts[0] - published as the `fontData` global the
    modules read, and its cursor log, toast condition and element-editor
    consumer. `spawned` is deliberately off: the menus open at the login and
    class-selection screens too.
]]
local appM = modules.appM
local app = appM.new{
    imgui = imgui, scale = scaleM, style = require('akacross.style'), window = windowM, cursor = cursorM,
    notification = notification, fontAtlas = fontAtlasM, icons = require('akacross.ui'), imguiF = imgui_funcs,
    name = 'autobind', label = 'uiscale', log = logs.ui,
    alive = function() return not terminating end,
    applyStyle = function() apply_custom_style(Windows.colors.main) end,
    uiScale = Settings.uiScale,
    screenRes = screenRes, mousePos = mousePos,
    titleBar = customTitleBar,
    windowLog = function(msg) logs.ui.error(msg) end,
    fonts = {faces = {
        {name = 'medium', size = function() return scaleM.font(12.0) end, icons = true},
        {name = 'x2large', size = function() return scaleM.font(18.0) end, icons = true},
        {name = 'xlarge', size = function() return scaleM.font(16.0) end, icons = true},
        {name = 'large', size = function() return scaleM.font(14.0) end, icons = true},
        {name = 'small', size = function() return scaleM.font(10.0) end, icons = true},
        {name = 'xsmall', size = function() return scaleM.font(8.0) end, icons = true},
    }},
    guards = {spawned = false},
    -- Two kinds arrive here: "a guard blocked the cursor" notices, which fire
    -- only when the reason changes and explain a pointer that did not appear
    -- (info), and the manager's own update failing (error).
    cursorLog = function(msg)
        msg = tostring(msg):gsub('^%[cursor%] ', '')
        if msg:find('failed', 1, true) then logs.cursor.error(msg) else logs.cursor.info(msg) end
    end,
    notificationActive = function() return isSampLoaded() and isSampAvailable() and isSampfuncsLoaded() end,
    -- editing the screen text without the settings window needs a pointer too
    onWire = function()
        cursorM.register("autobind:elementEditor", {
            condition = function() return editorM.standalone() end,
            cursor = true, input = true, lock = false,
        })
    end,
}
windowRegistry = app.windows
fontData = app.fonts
core.app = app   -- ui/menus' Apply button reaches app:requestScale through it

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
-- The boxes move and resize while the layout is edited (akacross.window: the
-- Layout buttons in any mod's Interface section, or /layout).
windowM.addEditable()
editorM.init{
    hud = hudM,
    defaults = function() return DefaultElements end,
    editWhen = function() return windowM.editing() end,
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
    Settings = true, Names = true,
    Skins = true, ATM = true
}

-- Registration order is the baseline within the interactive layer. ImGui focus
-- now owns the live z-order: opening, clicking or dragging an older window
-- brings that window forward, and Escape follows that focus.
local windowOrder = {
    "Settings", "Names", "Skins", "ATM",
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

-- #2 Live resolution-change DETECTION (lua_thread, between frames): only reads
-- the screen size and flags a change - the mimgui work happens on the render
-- thread via uiScaleDirty (never touch the renderer from here).
lua_thread.create(function()
    while true do
        wait(1000)
        local w, h = getScreenResolution()
        if w and w > 0 and (w ~= screenRes.x or h ~= screenRes.y) then
            screenRes.x, screenRes.y = w, h
            app:requestScale()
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
        -- the post-update notice, then the startup check when it is turned on
        release:start()
    end
}

-- The main tick keeps the radio patch reconciled with the claim, but only
-- once setupRadio has made the first write (after its station dance).
local radioSetUp = false
local bikeBindTick
function setupRadio()
    safeThread("thread:entry:2", function()
        if isCharInAnyCar(ped) and not Radio.noRadio[0] then
            setRadioChannel(12)
            wait(1000)
        end

        core.setNoRadio(Radio.noRadio[0])
        radioSetUp = true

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

    if not isSampLoaded() then return end
    -- the SA-MP API is SAMPFUNCS' (and it needs CLEO for its opcodes)
    if not isSampfuncsLoaded() then log.error('SAMPFUNCS (with CLEO) is required - not starting') return end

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
        log.info("ready - %s %s, /%s help, /%s log", scriptName, scriptVersion, shortName, shortName)

        -- a config file the schema had to reset was backed up first; say where
        for _, note in ipairs(cfg:notes()) do formattedAddChatMessage(note, clr_YELLOW) end

        if CurrentPlayerInfo.welcomeMessage[0] and sampGetGamestate() == 3 then
            formattedAddChatMessage("You can use '/ab detectmode' to resync the script.")
        end

        while sampGetGamestate() ~= 3 do wait(500) end

        local _, gzPoolPtr = captureM.refreshGangZonePool() -- primes capture's module-owned cache
        if not gzPoolPtr or gzPoolPtr == 0 then
            logs.capture.warn("gangzone pool not found - turf and point tracking is off")
        end

        -- the server profile (and with it the chat handlers) is akacross.rp's:
        -- rpM.tick() in the main tick attaches it, rpM.onProfile switches them

        return
    end)

    -- Each step is its own nested /perf row (thread:autobind/<step>), so the
    -- loop's worst case can be pinned on the step that causes it. Off, a step
    -- is one flag check and a call.
    local perfOk, perfM = pcall(require, 'akacross.perf')
    local timed = (perfOk and type(perfM) == 'table' and perfM.timed)
        or function(_, fn, ...) return fn(...) end

    -- made once, not per frame: the two calls the entry check looks for
    local function claimsTick() claimSet:tick() end
    local function configPoll() cfg:poll(getGameTimer()) end

    local function mainTick()
        -- Input has to be injected from the game thread, before GTA processes
        -- vehicle controls; D3D present is one frame too late.
        timed('thread:autobind/bikeBind', bikeBindTick)
        rpM.tick()   -- server detection, once a second until a profile is known
        timed('thread:autobind/chatGate', chatM.pumpGate)
        timed('thread:autobind/login', loginM.tick)
        isLoadingObjects[0] = loginM.loadingObjects() and true or false
        timed('thread:autobind/stats', loginM.tickStats)
        local ok, result = timed('thread:autobind/features', safeCall, "main:listenToFunctions", featuresM.listenToFunctions)
        if not ok then
            logs.features.error("feature tick failed: %s", removeScriptPath(result))
        end

        -- the badge and radio claims follow their settings at once (the radio
        -- patch is rewritten when radio hands it back); the registry re-read
        -- is the set's, every 2 s
        timed('thread:autobind/badgeClaim', hudM.syncBadgeClaim)
        if radioSetUp then timed('thread:autobind/radio', core.setNoRadio, Radio.noRadio[0]) end
        timed('thread:autobind/claims', claimsTick)

        timed('thread:autobind/textures', pumpTextureLoader)
        timed('thread:autobind/errors', errors.update)
    end

    while true do wait(0)
        timed('thread:autobind/config', configPoll)
        safeCall("main:tick", mainTick)
    end
end

-- Another script came up (hud, badge.lua, radio): re-read the claims now.
function onScriptLoad() claimSet:loaded() end

function onScriptTerminate(scr, quitGame)
	if scr == thisScriptRef then
        -- Close the exit gate first: every step below can yield or fault, and
        -- the renderer must not still be drawing while it does.
        terminating = true
        pcall(cmdM.release, quitGame)   -- our chat commands; none while the game quits
        -- Drop our registry entry, so the badge goes back to whoever is left
        -- rather than resolving against a dead claimant.
        safeCall("terminate:claims", function() claimSet:shutdown() end)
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

        safeCall("terminate:configs", function()
            cfg:flush()   -- what is still pending; file I/O, safe on quit too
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
-- Server and roleplay facts (akacross.rp): one setup, fed from chat.lua's
-- onServerMessage, attached by rpM.tick(); the chat handlers follow the profile.
rpM.setup{script = scriptName, claims = claimsM, log = logs.rp.line}
rpM.onProfile(function(profile) chatM.setMessageHandlers(profile) end)

dialogM.setup{script = scriptName, claims = claimsM}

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

local bikeBindData = {
    {
        name = "bike",
        ids = {[481] = true, [509] = true, [510] = true},
        key = gkeys.vehicle.ACCELERATE,
        state = 255,
    },
    {
        name = "moto",
        ids = {[448] = true, [461] = true, [462] = true, [463] = true, [468] = true, [471] = true, [521] = true, [522] = true, [523] = true, [581] = true, [586] = true},
        key = gkeys.vehicle.STEERUP_STEERDOWN,
        state = -64,
    }
}

-- Just like sprint, inject a complete edge every game tick. CPad::Update has
-- already copied NewState to OldState when the main thread runs; clearing the
-- old state here makes the vehicle control see a fresh press without a timer
-- or a released frame. This has to run from the game tick, not D3D present:
-- rendering happens after GTA has consumed this frame's controls.
bikeBindTick = function()
    if not (isCharOnAnyBike(ped) and Keybinds.BikeBind.Toggle[0]
        and hotkeysM.match(Keybinds.BikeBind)) then return end

    local veh = storeCarCharIsInNoSave(ped)
    if isCarInAirProper(veh) or getCarSpeed(veh) < 0.1 then return end

    local model = getCarModel(veh)
    for _, data in ipairs(bikeBindData) do
        if data.ids[model] then
            pad.setKeyJustDown(data.key, data.state)
            return
        end
    end
end

-- Body split out so the MoonLoader-called global can run it protected: an
-- unhandled error in onD3DPresent kills the whole script.
local function d3dPresentTick()
    if not isSampLoaded() or not isSampAvailable() or not isSampfuncsLoaded() then return end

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
    -- An armed rebind takes the key first (Escape included: it cancels the
    -- rebind rather than closing the menu).
    if bindSet:message(msg, wparam) then return end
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




-- Phase 2 inline sweep: pixel sizes/spacings scale; column/row counts, char
-- buffers and icon strings do not. Child sizes derive from the already-scaled
-- window sizes, with their chrome offsets scaled to match.
skinImageSize = scaleM.v2(50, 80)
skinSpacing = new.float(scaleM.f(10.0))


lockerWinPadding = scaleM.v2(8, 4)
lockerAddBtnSize = scaleM.v2(82, 20)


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
            bindSet:reset()   -- cjc cannot reset binds; the set restores its own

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
        icon = function() return (updateStatusIcons[release.status] or updateStatusIcons.idle)(true) end,
        tooltip = 'Update Menu',
        color = updateButtonColor(),
        hoveredColor = Windows.colors.hovered,
        activeColor = Windows.colors.active,
        textColor = Windows.colors.text,
        font = "small",
        action = function() updateUiM.open(release) end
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
    -- main menu / Settings pages
    button_size_small2 = scaleM.v2(15, 15)
    cursorMenuPos = scaleM.v2(8, 38)
    -- Skins / Names / Lockers / Keybinds inner panels
    skinImageSize = scaleM.v2(50, 80)
    skinSpacing = new.float(scaleM.f(10.0))
    lockerWinPadding = scaleM.v2(8, 4)
    lockerAddBtnSize = scaleM.v2(82, 20)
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

-- The frame is akacross.app's (toasts, windows, modals, the scale commit in
-- the before-frame hook); these are autobind's parts of it. perfT0/perfMem0
-- carry the frame-time sample from prepare to afterWindows.
local perfT0, perfMem0
local function framePrepare(self)
    if not isSampLoaded() or not isSampAvailable() or not isSampfuncsLoaded() then return false end

    perfT0, perfMem0 = nil, nil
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
end

local function frameAfterWindows(_, escapeClosed)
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
end

local function frameAfterModals()
    if perfStats.enabled then perfTextureStatus(perfStats.texturesSubmitted) end
end

-- ---------------------------------------------------------------------------
-- Start the frame: akacross.app hands it to akacross.cursor (which owns
-- HideCursor/LockPlayer and re-derives them from the open windows every
-- frame), registers every window as a consumer, joins the overlay host's
-- layers and attaches the toasts. The SAMPFUNCS console / dialog / scoreboard
-- guards drop OUR pointer so there are never two on screen, while the menus
-- keep rendering and taking clicks.
-- ---------------------------------------------------------------------------
updateUiM.attach(release, app)
app:start{
    beforeFrame = function() if perfStats.enabled then perfDrawData() end end,
    prepare = framePrepare,
    afterWindows = frameAfterWindows,
    afterModals = frameAfterModals,
}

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

end) -- End of init

if not okScript then
    -- whatever the logger was still holding for the config goes out now, at
    -- the default levels, or the errors that led here would never be seen
    if logger and logger.load then pcall(logger.load, {}) end
    print(("[ERROR] startup: %s"):format(tostring(resultScript)))  -- print: init failed - the logger may be what broke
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
    print(message)  -- print: init failed - always on record, whatever broke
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
        print(("%s: %d event handler(s) removed; the script is inert.")  -- print: init failed
            :format(scriptName, #stale))
    end

    lua_thread.create(function()
        wait(0)
        thisScriptRef:unload()
    end)
end
