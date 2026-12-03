-- SPDX-License-Identifier: GPL-3.0-or-later
script_name("autobind")
script_description("Faction and family automation for SA-MP roleplay: vest offers, locker kits, capture timing, keybinds and a full settings UI.")
script_version("1.8.32b81")
script_authors("akacross")
script_url("https://github.com/akacross/autobind")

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
local scriptUrl = 'https://updates.akacross.com/akacross/autobind/'   -- branch URLs append to it
local defaultBranch = "beta"
local shortName = "ab"
local MOD_ID = 'autobind'
local REPO_URL = 'https://updates.akacross.com/akacross/autobind'
local RELEASE_REF = scriptVersion   -- autobind's tags carry no 'v' (1.8.32b67)

-- Exit gate: set in onScriptTerminate so the draw callback stops before the D3D
-- teardown (docs/CRASH_ANALYSIS.md step 0).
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
    -- The map atlases are fastmap's; only the skins atlas is autobind's.
}

local configFilesNames = {
    "settings", "radio", "automation", "family", "faction", "autovest", "elements", "currentplayerinfo", "windows",
    "lockers", "timeandweather", "keybinds"
}
-- Features moved to their own mods (driving, wanted, camera, vstorage) left their
-- old files under config/autobind/: each mod copied them, and they stay for a
-- user who removes that mod. autobind no longer reads or writes them.
for _, configName in ipairs(configFilesNames) do
    Files[configName] = Paths.settings .. configName .. ".json"
end

local currentBranches = {
    main = "main",
    beta = "beta"
}

-- The channel, cached between writes and invalidated on write (a failed write
-- leaves the old channel on disk, which the next read then finds). setBranchFile
-- is the only writer; a hand edit of branch.txt lands on the next switch or
-- reload.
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

-- AutoVest's skins come from the account-scoped API (the envelope carries
-- version/timestamp metadata for future cache validation).
local autoVestSkinsUrl = "https://akacross.com/api/skins?user_id=3e8289af-7728-465f-aad6-0e1a4d2ee9f7&entry_number=1&format=json"

local function setBranch(branch)
    branchPrefix = getBranchUrl(scriptUrl, branch)
    setBranchFile(branch)
    updateBranchUrls()
end

local assetsUrl = getBranchUrl("https://updates.akacross.com/akacross/assets/", "main")

--[[
    The assets this release draws with, for the release manifest. Paths are
    relative to resource/; the generator (lib/akacross/test/manifest.lua
    --assets-root) hashes each, so a republished atlas reaches installs.
    `lazy`: the ~19 MB skin atlas is fetched when the Skins window first
    opens (waitAndLoadTexture). `fallback`: the PNG, tried once if the DDS
    download fails.
]]
local ASSETS = {
    {
        -- Literal paths and URLs: the generator reads this table from the file.
        path = 'autobind/sa_skins.dds',
        url = 'https://updates.akacross.com/akacross/assets/-/raw/main/sa_skins.dds',
        lazy = true,
        fallback = {
            path = 'autobind/sa_skins.png',
            url = 'https://updates.akacross.com/akacross/assets/-/raw/main/sa_skins.png',
        },
    },
    -- fAwesome5's icons and the UI face, synced at startup with every non-lazy
    -- asset (core.downloadImageFiles, by the manifest's hash).
    {
        path = 'fonts/fa-solid-900.ttf',
        url = 'https://updates.akacross.com/akacross/autobind/-/raw/main/resource/fonts/fa-solid-900.ttf',
    },
    {
        path = 'fonts/SamsungSans-Medium.ttf',
        url = 'https://updates.akacross.com/akacross/autobind/-/raw/main/resource/fonts/SamsungSans-Medium.ttf',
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
    DEPENDENCIES, required in order by the shared bootstrap below; `var`
    entries are published as globals after it (autobind's body and
    lib/autobind read them that way: imgui, sampev, fa, ...). Version minimums
    are the release manifest's (lib/autobind/manifest.lua). MoonLoader 26
    provides the memory functions; 27+ needs an external memory.lua, which is
    never downloaded (downgrade to 26 or install it by hand).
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
    {name = 'akacross.chat_gate_client', var = 'chatGateM', required = false}, -- hide/rewrite for the client only
    {name = 'akacross.gangzones',     },
    {name = 'akacross.ui',            },
    {name = 'akacross.textures',       var = 'textureLoaderM'},
    {name = 'akacross.font_atlas',     var = 'fontAtlasM'},
    {name = 'akacross.player',        },
}

-- ---------------------------------------------------------------------------
-- Bootstrap (BOOT-2/3): the same bytes in every mod - only the identity locals
-- (MOD_ID, REPO_URL, RELEASE_REF) and DEPENDENCIES above it differ. All it can
-- leave to the shared runtime is deps.boot (sync this release's manifest,
-- repair, load); what stays here fetches lib/akacross/deps.lua itself when it
-- is missing or too old to boot. Natives only: it repairs what it would import.
-- lib/akacross/test/entry_check.lua fails any entry whose copy has drifted.
-- ---------------------------------------------------------------------------
local function bootstrapDeps()
    if type(lua_thread) ~= 'table' or type(downloadUrlToFile) ~= 'function' then return false end
    local wd = getWorkingDirectory()
    local path = wd .. '\\lib\\akacross\\deps.lua'
    local f = io.open(path, 'rb')
    local text = f and f:read('*a') or ''
    if f then f:close() end
    if text:find('function deps.boot', 1, true) then return false end

    -- this release's manifest, for THIS version only: it names deps.lua's URL
    -- (the shared runtime's tag the release was built with)
    local function manifestAt(file)
        local h = io.open(file, 'rb')
        local chunk = h and loadstring(h:read('*a') or '')
        if h then h:close() end
        if not chunk then return nil end
        local ok, m = pcall(setfenv(chunk, {}))
        return ok and type(m) == 'table' and m.version == scriptVersion and type(m.files) == 'table' and m or nil
    end
    -- download, prove it, install, reload
    local function fetch(url, target, proven)
        local staging = target .. '.new'
        createDirectory(target:match('^(.*)\\'))
        os.remove(staging)
        downloadUrlToFile(url, staging, function(_, status)
            if status ~= 6 then return end
            lua_thread.create(function()
                wait(750)   -- status 6 fires before the handle closes
                if not proven(staging) then os.remove(staging) return end
                os.remove(target)
                if not os.rename(staging, target) then
                    -- Wine/Windows: rename fails while any handle is open
                    local src = io.open(staging, 'rb')
                    local dst = src and io.open(target, 'wb')
                    if dst then dst:write(src:read('*a')); dst:close() end
                    if src then src:close() end
                    os.remove(staging)
                end
                thisScriptRef:reload()
            end)
        end)
    end

    local say = '[' .. shortName:upper() .. '] lib/akacross/deps.lua is ' .. (#text > 0 and 'too old' or 'missing')
    local manifestPath = wd .. '\\lib\\' .. MOD_ID .. '\\manifest.lua'
    local m = manifestAt(manifestPath)
    if not m then
        print(say .. " - fetching this release's manifest to find it")
        fetch(REPO_URL .. '/-/raw/' .. RELEASE_REF .. '/lib/' .. MOD_ID .. '/manifest.lua', manifestPath, manifestAt)
        return true
    end
    local spec = m.files['akacross/deps.lua']
    local url = type(spec) == 'table' and type(spec.url) == 'string' and spec.url:find('^https://') and spec.url
    if not url then return false end
    if #text > 0 then
        -- an old copy is replaced at most once per version: a tag still
        -- serving it must not be refetched every launch
        local marker = wd .. '\\config\\' .. MOD_ID .. '\\.depsboot'
        local mf = io.open(marker, 'rb')
        local seen = mf and mf:read('*a')
        if mf then mf:close() end
        if seen == scriptVersion then return false end
        createDirectory(wd .. '\\config\\' .. MOD_ID)
        mf = io.open(marker, 'wb')
        if mf then mf:write(scriptVersion); mf:close() end
    end
    print(say .. ' - fetching it, then repairing the rest')
    fetch(url, path, function(file) return loadfile(file) ~= nil end)
    return true
end
if bootstrapDeps() then
    function main() wait(-1) end
    return
end

-- deps.boot: sync against this release's manifest (fetched once when absent),
-- repair what is missing, then load DEPENDENCIES in order. `repairing` means a
-- download is under way and the script reloads when it lands, so this
-- instance parks; a failed load has printed what is missing and installed a
-- main() that repeats it in chat - a module cannot end the chunk that called it.
local okDeps, deps = pcall(require, 'akacross.deps')
if not (okDeps and type(deps) == 'table' and deps.boot) then
    print('[' .. shortName:upper() .. '] cannot start - lib/akacross/deps.lua is unavailable')
    return
end
local modules, depReport, repairing = deps.boot{
    mod = MOD_ID, repo = REPO_URL, ref = RELEASE_REF, version = scriptVersion,
    label = shortName:upper(), script = thisScriptRef, dependencies = DEPENDENCIES,
}
if repairing then
    function main() wait(-1) end
    return
end
if not depReport.ok then return end

-- autobind's body reads its modules as globals.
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


-- The logger (akacross.log), the script's shared one. It holds everything,
-- startup stages included, until the config loads and syncLogSettings applies
-- the player's levels (core.onConfigsLoaded).
local saveLogSettings -- assigned once core and Settings exist
local logM = modules.logM
local cmdM = modules.cmdM
local hotkeysM = modules.hotkeysM
local claimsM = modules.claimsM
local updaterM = modules.updaterM
local updateUiM = modules.updateUiM
local pad = modules.pad -- game keys pressed for the player (bike binds)
local log = logM.setup{name = scriptName,   -- on each line of logs\akacross.log, which every mod shares
    -- The levels live in settings.json (syncLogSettings), not log.txt.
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


-- Modules split out of this file live in lib/autobind/ and load into this Lua
-- state.
local core = require('autobind.core')
core.setup({
    Paths = Paths, Files = Files, Urls = Urls,
    scriptPath = scriptPath, scriptName = scriptName, scriptVersion = scriptVersion,
    scriptUrl = scriptUrl, shortName = shortName, workingDir = workingDir,
    getBranchFile = getBranchFile, setBranch = setBranch,
    getBranchUrl = function(branch) return getBranchUrl(scriptUrl, branch) end,
})

-- The release (akacross.updater): main and beta channels, the ahead state with
-- its opt-in downgrade, Reinstall, the per-file plan, integrity and the
-- changelog. State: config/autobind/update.json; a channel switch also moves
-- branch.txt and the URLs (setBranch). Settings' fetchBeta / updateInProgress /
-- lastVersion are read once, when update.json is first written.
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
local errors = require('autobind.errors') -- safeCall/captureError globals; logs/autobind/errors-*.log, optional Sentry-compatible reports (config/autobind/errors.json)
errors.init(core)
local keybindsM = require('autobind.keybinds') -- the bind set, locker keys, renderKeybinds
local commandsM = require('autobind.commands') -- registrars, the clientCommands table
commandsM.init(core)
local captureM = require('autobind.capture') -- capture loops, gangzone pool cache, updateFaction
local skinsM = require('autobind.skins') -- per-username skin profiles (pure; init runs after loadAllConfigs)
local namesM = require('autobind.names') -- per-username name profiles, same machinery (akacross.profiles)
local vestM = require('autobind.vest') -- vest send/accept, resetAccepterAndBodyguard
local lockersM = require('autobind.lockers') -- NOT `lockers`: that's the entry's runtime state table (shadowing hazard)
lockersM.init(core)
local hudM = require('autobind.hud') -- createFonts/createFont/drawElements/dragElements
local scaleM = require('autobind.ui.scale') -- resolution-aware UI scaling (docs/RESPONSIVE_UI_PLAN.md)

-- Cross-script ownership: autobind claims only the faction badge, at priority
-- -10, losing `badge.render` to badge.lua (0) and hud (10); the HUD module
-- claims it while the element is on (lib/autobind/hud.lua). The extracted
-- features were deleted here and their mods supersede autobind. core asks the
-- set for the commands an extracted mod supersedes.
local claimSet = claimsM.join{script = scriptName, priority = -10, log = log}
core.useClaims(claimSet)
hudM.useClaims(claimSet)
local widgetsM = require('autobind.ui.widgets') -- before ui.style: pivotTypes there uses getImGuiFontIcon at load
local styleM = require('autobind.ui.style')
-- The widget and style exports bound by name, as entry locals.
local getImGuiFontIcon, createFontMenuElement = widgetsM.getImGuiFontIcon, widgetsM.createFontMenuElement
local imguiRGBA, pivotTypes = styleM.imguiRGBA, styleM.pivotTypes
local apply_custom_style, editColor, undoColor = styleM.apply_custom_style, styleM.editColor, styleM.undoColor
local customTitleBar, updateButtonColor = styleM.customTitleBar, styleM.updateButtonColor
local menusM = require('autobind.ui.menus') -- the settings tabs and top-menu renderers
local editorM = require('autobind.ui.element_editor') -- the on-screen editor for the text elements
menusM.init(core)
local featuresM = require('autobind.features') -- owns sampev.onSendCommand/onTogglePlayerSpectating/onCreate3DText and the dialogIds registry
local chatM = require('autobind.chat') -- owns sampev.onServerMessage (one slot per state: never redefine it here)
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
-- Settings is what is script-wide; feature toggles live with their feature
-- (Radio, Automation, AutoVest's frisk rules, Faction's backup). Keys marked
-- DEPRECATED stay for their one-time move (core.migrateConfigs, gated on
-- configVersion): cjc merges key by key, so dropping them would lose the
-- saved values.
Settings = {
    configVersion = new.int(0),   -- schema version; see core.migrateConfigs
    -- akacross.log: what shows in chat (0 off .. 5 trace), from the Logging
    -- section or /ab log. moonloader.log always gets errors and warnings.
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
    uiScale = new.float(1.0), -- the user's UI-scale multiplier; 1.0 = resolution scaling only
    -- Whether a menu left open at quit reopens next launch. windows.json records
    -- the open state either way; this decides whether it is applied.
    restoreOpenWindows = new.bool(true),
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
    -- Open/closed state per window: each menu[name].window is the SAME cdata as
    -- its entry here (wired after the menu table), saved to windows.json on exit
    -- and restored on load.
    states = {
        Settings = new.bool(false),
        Names = new.bool(false),
        Skins = new.bool(false),
        ATM = new.bool(false),
    },
    -- The defaults; each is a live colour picker on the Display page, saved to
    -- windows.json. `main` is the accent fed to akacross.style.apply (cyan
    -- #3ACFDE); the alphas are resting, hovered and active. The title bar is the
    -- dark panel colour #1A2029 (chrome), the accent kept for what is live.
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

-- The bind set (akacross.hotkeys), made before the configs load, so it holds the
-- shipped chords; autobind.keybinds polls it and draws its editor. Menu's
-- action is that module's.
local bindSet = hotkeysM.set{binds = Keybinds, rows = keybindsM.ROWS, menu = true, log = log}
keybindsM.useSet(bindSet)

-- The player's log levels live in settings.json: core syncs them after every
-- load and reset (/loadall, a factory reset), and the first sync releases what
-- the logger has held since startup.
local function syncLogSettings()
    logger.load{level = Settings.logLevel[0], areas = str(Settings.logAreas)}
end
saveLogSettings = function(l)
    local state = l.state()
    Settings.logLevel[0] = state.level
    setBuffer(Settings.logAreas, state.areas)
    core.configs():save('settings')
end
-- ...and the Interface tab's pending scale follows the loaded one.
core.onConfigsLoaded = function()
    syncLogSettings()
    -- a file in which every bind is empty gets the shipped chords back
    bindSet:repair(core.configs(), 'keybinds')
    require('akacross.interface').resync(Settings.uiScale)
end

--[[
    config/autobind/ - the config set (core still runs the cross-file
    migrations, Settings.configVersion, after each load). Each file declares
    a schema (layouts in config/autobind/layouts.txt; wrong types back to
    their defaults; uiScale clamped); autosave writes two quiet seconds after
    a change settles. Clear hooks get the raw file text and clear only what
    the file restores, so a default added later survives.
]]
local cfg
do
    local function mentions(raw, key) return raw:find('"' .. tostring(key) .. '"', 1, true) ~= nil end
    local configM = modules.configM
    cfg = configM.open('autobind', {
        dir = Paths.settings,
        log = function(msg) logs.config.warn(msg) end,
    })
    cfg:register('settings', Settings, {schema = {version = 1, ranges = {uiScale = {0.5, 5.0}},
        -- the old renderer switch: mimgui is the only renderer
        conform = function(t) t.imguiText = nil end}})
    cfg:register('radio', Radio, {schema = {version = 1}})
    cfg:register('automation', Automation, {schema = {version = 1}})
    cfg:register('family', Family, {schema = {version = 1}})
    cfg:register('faction', Faction, {schema = {version = 1}})
    cfg:register('autovest', AutoVest, {schema = {version = 1}, clear = function(t, raw)
        if mentions(raw, 'skins') then t.skins = {} end
        if mentions(raw, 'names') then t.names = {} end
    end})
    -- Per-username profiles: a user the file no longer contains must not survive
    -- the load.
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

-- An install still holding the former static GitLab endpoint gets the new one;
-- user-edited URLs are kept.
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

-- Scaling is ours alone: mimgui's DPI scaling is off (guarded for builds without
-- the setter), and scaleM gets the saved multiplier before the scaled constants
-- and the font atlas are built. The OS DPI is folded in at OnInitialize.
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
    -- The installed build is NEWER than the channel's release (a development copy,
    -- or a beta build with Beta off): not an update state.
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
        -- The whole window: the body is measured (menus.lua bodySize) and the
        -- pages scroll in what the card, tab bar and footer leave. 456 is
        -- measured in moondev (Black Market's seven weapon rows end ~20px above
        -- the footer).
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

-- windows.json is the master for each window's open state: every
-- menu[name].window becomes the shared Windows.states[name] bool - unless
-- "Reopen menus on launch" is off: then the window gets a fresh bool and
-- Windows.states keeps what windows.json had (shared bools cleared at startup
-- would be saved back cleared).
local restoreOpen = Settings.restoreOpenWindows[0]

for name, stateBool in pairs(Windows.states) do
    if menu[name] then
        menu[name].window = restoreOpen and stateBool or new.bool(false)
    end
end

-- ---------------------------------------------------------------------------
-- Window registry (akacross.window)
-- ---------------------------------------------------------------------------
-- Each `menu` entry IS the registry spec (ui/menus reads menu[name].field
-- directly); `open` aliases the Windows.states bool. The `style` and `draw`
-- hooks are attached later, next to renderFunctions (they need menusM and
-- perfStats).
-- The shared UI half (akacross.app) with autobind's own parts: its title bar
-- (customTitleBar), its user-chosen theme (apply_custom_style), six faces with
-- the Font Awesome glyphs merged (`medium` is Fonts[0]) published as the
-- `fontData` global, its cursor log, toast condition and element-editor
-- consumer. `spawned` is off: the menus open at the login screens too.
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
    -- "A guard blocked the cursor" notices (info, on a change of reason) and the
    -- manager's own update failing (error).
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

-- Screen-text elements (autobind.hud), injected like the registry (the module
-- falls back to globals for an entry that never calls init).
hudM.init{
    elements = Elements,
    screenRes = screenRes,
    mousePos = mousePos,
    log = function(msg) logs.hud.warn(msg) end,
    -- the on-screen editor can run without the settings window open
    editing = function() return editorM.editing() end,
    hides = true   -- d3dPresentTick calls hideElements when it skips the draw
}

-- The text elements are edited on screen (autobind.ui.element_editor); the boxes
-- move and resize while the layout is edited.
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
-- Asked before the registry's closers (later ones go first): Escape lets go of a
-- selected element before it closes the settings window.
windowM.addEscape(editorM.escapeArmed, editorM.escape)
-- The editor draws into autobind's frame without being a registered window: keep
-- that frame composited when no menu is open, standalone or in layout mode.
if windowM.addContent then
    windowM.addContent(function() return editorM.editing() and windowM.LAYER_WINDOW or nil end,
        function()   -- held away from the outlines
            local x, y = getCursorPos()
            if not editorM.busyAt(x, y, 16) then return windowM.IDLE_HZ end
        end)
end

-- Resolution-aware window sizes (docs/RESPONSIVE_UI_PLAN.md): the default sizes
-- and title-bar heights scaled by the UI factor and clamped to the screen, in
-- place. Each sizer derives from its window's original size (_baseSize /
-- _baseTitlebar), so rebuilds never compound.
local scaledSizeWindows = {
    Settings = true, Names = true,
    Skins = true, ATM = true
}

-- Registration order is the baseline within the interactive layer; ImGui focus
-- owns the live z-order (and Escape follows it).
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
        -- The title-bar height feeds the drag math and the title region; it
        -- follows the scaled title font. Overlays use -1.
        if data.titlebarHeight and data.titlebarHeight[0] > 0 then
            data._baseTitlebar = data._baseTitlebar or data.titlebarHeight[0]
            data.titlebarHeight[0] = scaleM.i(data._baseTitlebar)
        end
    end
    windowRegistry:add(name, data)
end

-- A window missing from windowOrder would never render: fail loudly at load.
for name in pairs(menu) do
    assert(windowRegistry:get(name), "window missing from windowOrder: " .. name)
end

-- Sizes, then the on-screen clamp (buildSizes() clamps last): saved absolute
-- positions can strand a window off-screen at a smaller resolution. Re-runs on
-- every UI-scale or resolution change.

-- ui/menus.lua's "recenter the windows" button calls this global.
function clampWindowPositions()
    windowRegistry:clamp()
end

-- Apply a UI-scale / resolution change - only on the render thread (the OnFrame
-- before-frame hook, uiScaleDirty): rebuildFontAtlas does D3D device work and
-- crashes the game from a lua_thread. recompute() rebuilds the sizes and
-- reclamps; rebuildFontAtlas re-bakes; apply_custom_style re-applies the style.

-- Resolution-change detection (a lua_thread, between frames): it only flags the
-- change; the render thread does the work (uiScaleDirty).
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

-- The main tick reconciles the radio patch with the claim, once setupRadio made
-- the first write.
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

-- The real main loop, assigned to the startup barrier (the bootstrap main() is
-- already running and dispatches here once ready).
startup.runMain = function()
    core.checkImageFiles()

    if not isSampLoaded() then return end
    -- the SA-MP API is SAMPFUNCS' (and it needs CLEO for its opcodes)
    if not isSampfuncsLoaded() then log.error('SAMPFUNCS (with CLEO) is required - not starting') return end

    while not isSampAvailable() do wait(100) end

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

        -- The server profile (and the chat handlers) is akacross.rp's.

        return
    end)

    -- Each step is its own nested /perf row (thread:autobind/<step>). Off, a flag
    -- check and a call.
    local perfOk, perfM = pcall(require, 'akacross.perf')
    local timed = (perfOk and type(perfM) == 'table' and perfM.timed)
        or function(_, fn, ...) return fn(...) end

    -- made once, not per frame: the two calls the entry check looks for
    local function claimsTick() claimSet:tick() end
    local function configPoll() cfg:poll(getGameTimer()) end

    -- `slow`: the steps whose clocks count seconds (login, /stats, the claims,
    -- errors, config) run 20 times a second, not every frame; input and the
    -- feature timers (keybinds) stay every frame.
    local SLOW_EVERY, slowAt = 0.05, -math.huge

    local function mainTick(slow)
        -- Input is injected from the game thread, before GTA processes vehicle
        -- controls (D3D present is a frame late).
        timed('thread:autobind/bikeBind', bikeBindTick)
        timed('thread:autobind/chatGate', chatM.pumpGate)
        if slow then
            rpM.tick()   -- server detection, once a second until a profile is known
            timed('thread:autobind/login', loginM.tick)
            isLoadingObjects[0] = loginM.loadingObjects() and true or false
            timed('thread:autobind/stats', loginM.tickStats)
        end
        local ok, result = timed('thread:autobind/features', safeCall, "main:listenToFunctions", featuresM.listenToFunctions)
        if not ok then
            logs.features.error("feature tick failed: %s", removeScriptPath(result))
        end

        -- The badge and radio claims follow their settings within a slow step
        -- (radio's patch is rewritten when radio hands it back); the set
        -- re-reads the registry every 2 s.
        if slow then
            timed('thread:autobind/badgeClaim', hudM.syncBadgeClaim)
            if radioSetUp then timed('thread:autobind/radio', core.setNoRadio, Radio.noRadio[0]) end
            timed('thread:autobind/claims', claimsTick)
            timed('thread:autobind/errors', errors.update)
        end

        timed('thread:autobind/textures', pumpTextureLoader)
    end

    while true do wait(0)
        local now = os.clock()
        local slow = now - slowAt >= SLOW_EVERY
        if slow then
            slowAt = now
            timed('thread:autobind/config', configPoll)
        end
        safeCall("main:tick", mainTick, slow)
    end
end

-- Another script came up (hud, badge.lua, radio): re-read the claims now.
function onScriptLoad() claimSet:loaded() end

function onScriptTerminate(scr, quitGame)
	if scr == thisScriptRef then
        -- Close the exit gate first.
        terminating = true
        pcall(cmdM.release, quitGame)   -- our chat commands; none while the game quits
        -- Drop our registry entry (the badge goes to whoever is left).
        safeCall("terminate:claims", function() claimSet:shutdown() end)
        -- Each step protected (a failure must not skip config saving);
        -- errors.shutdown last, so teardown errors are persisted.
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
-- One owner per logical dialog across scripts (SPLIT_RP.md A4): two responses on
-- one dialog would be read as a second selection. The locker dialogs below are
-- the contenders.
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

-- Connection events feed the reconnect system (akacross.functions); the key picks
-- the delay profile (banned and kicked back off far harder than a lost
-- connection).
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

function sampev.onSetWorldTime(hour)
    if TimeAndWeather then
        TimeAndWeather.serverHour[0] = hour
        if TimeAndWeather.modifyTime[0] then
            return {TimeAndWeather.hour[0]}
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

-- The server announces object streaming with a textdraw (the only signal).
-- Matched on the stripped text: the server's colour tokens are not the signal.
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

-- Like sprint: a complete edge every game tick. CPad::Update has copied NewState
-- to OldState when the main thread runs, so clearing the old state makes a fresh
-- press with no timer. From the game tick, not D3D present (after GTA consumed
-- this frame's controls).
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

-- Run protected: an error in onD3DPresent kills the whole script.
local function d3dPresentTick()
    if not isSampLoaded() or not isSampAvailable() or not isSampfuncsLoaded() then
        return hudM.hideElements()
    end

    if isPauseMenuActive() or sampIsScoreboardOpen() or sampGetChatDisplayMode() == 0 or isKeyDown(VK_F10) then
        hudM.hideElements()
        goto skipOnD3DPresent
    end

    local ok, result = safeCall("d3d:drawElements", hudM.drawElements)
    if not ok then
        logs.hud.error("drawing the elements failed: %s", removeScriptPath(result))
        safeCall("d3d:hideElements", hudM.hideElements)
        goto skipOnD3DPresent
    end

    -- Dragging is the on-screen editor's (editorM.render), inside the ImGui
    -- frame, where a click on a menu never grabs the element under it.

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

    -- Escape closes the focused menu instead of opening the pause screen
    -- (akacross.window; lparam's scan code means a remapped key cannot stand in).
    windowM.escapeKey(msg, wparam, lparam)
end

function onWindowMessage(msg, wparam, lparam)
    -- An armed rebind takes the key first (Escape cancels it).
    if bindSet:message(msg, wparam, lparam) then return end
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

--- Which manifest asset supplies which texture, for the lazy fetch (keyed by the
--- loader's texture name; the paths match ASSETS).
textureAssets = {
    skins = 'autobind/sa_skins.dds',
}

local textureLoader = textureLoaderM.new{
    imgui = imgui,
    textures = imguiTextures,
    ready = function(name) return safeToCreateTextures[name][0] end,
    path = function(name, exists)
        local dds = Files[name .. 'Dds']
        -- A DDS the release replaced loses to the PNG fetched in its place.
        local stale = core.isAssetStale and core.isAssetStale(textureAssets[name])
        if dds and exists(dds) and not (stale and exists(Files[name])) then return dds end
        return exists(Files[name]) and Files[name] or nil
    end,
    fetch = function(name, done)
        local assetPath = textureAssets[name]
        if not assetPath or not core.syncAssets then return false end
        -- fetchLazyAsset re-checks the images after marking the fetch tried, so a
        -- stale asset whose download fails still becomes ready.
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


-- Scaled layout constants: pixel sizes and spacings scale; column/row counts,
-- char buffers and icon strings do not. Child sizes derive from the scaled
-- window sizes.
skinImageSize = scaleM.v2(50, 80)
skinSpacing = new.float(scaleM.f(10.0))


lockerWinPadding = scaleM.v2(8, 4)
lockerAddBtnSize = scaleM.v2(82, 20)


-- ATM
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
-- The element row's columns. A fixed column clips rather than wraps: re-check
-- these when the frame metrics move (`toggle` holds the checkbox and its On/Off).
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
    -- Display: UI scale and the window colours (how the mod looks, apart from
    -- what it does).
    {
        id = 6,
        icon = getImGuiFontIcon("SLIDERS_H") .. " Display",
        tooltip = "UI scale, window placement and logging",
        render = function() menusM.renderDisplay() end
    },
    -- Colors, a page of its own (six pickers did not fit Display's body), with
    -- its own id so `/ab colors` lands on it.
    {
        id = 7,
        icon = getImGuiFontIcon("PALETTE") .. " Colors",
        tooltip = "The accent and the window chrome",
        render = function() menusM.renderColors() end
    },
}

-- Re-derive every scaled layout constant from its base literals at the current
-- factor (registered with scaleM: the UI-scale slider and the DPI fold re-run
-- it). windowRegistry:buildSizes() was registered first, so the child sizes
-- derived from window sizes are current. User-edited state cdata is not
-- touched. Mirrors the inline definitions above: keep the two in sync.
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

-- Render labels precomputed (no concat per window per frame).
for name, rf in pairs(renderFunctions) do
    rf.label = "render:" .. name
end

-- ---------------------------------------------------------------------------
-- Window style + draw hooks (akacross.window)
-- ---------------------------------------------------------------------------
-- The registry counts what a `style` hook pushes and pops exactly that.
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

    -- No window padding is pushed: the window inherits akacross.style's, and the
    -- title bar spans edge to edge on its own (customTitleBar draws at the
    -- window-local origin).
    data.style = function(p)
        p:varFloat(imgui.StyleVar.WindowBorderSize, data.borderSize[0])
    end
end

-- /ab perf: the UI performance monitor (docs/UI_OPTIMIZATION_PLAN.md Phase A).
-- windows[name] = EMA render ms; allocKB = the signed Lua heap delta during UI
-- submission (not total allocation when GC runs). Inert when off.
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

-- The before-frame hook sees the previous completed frame, after presentation;
-- GetDrawData in the draw callback would be invalid. Context-wide counts.
local function perfTextureStatus(counts)
    for i = 1, 5 do counts[i] = 0 end
    if (imgui._IMGUI_VERSION or '1.72') == '1.72' then return end
    local textures = imgui.GetPlatformIO().Textures
    for i = 0, textures.Size - 1 do
        local status = tonumber(textures.Data[i].Status) + 1
        counts[status] = (counts[status] or 0) + 1
    end
end

local function perfDrawData()
    local data = imgui.GetDrawData()
    if data == nil or not data.Valid then return end
    local modern = (imgui._IMGUI_VERSION or '1.72') ~= '1.72'
    local commands, vertexCapacity, indexCapacity = 0, 0, 0
    for i = 0, (modern and data.CmdLists.Size or data.CmdListsCount) - 1 do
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

-- The perf window draws outside the registry: keep its frame composited with
-- every menu closed.
local function perfContentLayer()
    return perfStats.enabled and windowM.LAYER_OVERLAY or nil
end
if windowM.addContent then windowM.addContent(perfContentLayer) end

-- The frame is akacross.app's; these are autobind's parts of it. perfT0/perfMem0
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

    -- Cursor, input and the player lock are akacross.cursor's (re-derived from
    -- the open windows every frame); this is only the per-window open/close
    -- bookkeeping.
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


    -- The registry submits overlays, then interactive windows (ImGui focus orders
    -- those), and guarantees End() and the style unwind when a draw throws.
    -- Passive toasts go first, so a fresh one never jumps above a menu.
end

local function frameAfterWindows(_, escapeClosed)
    -- after the menus, so their windows already own the mouse this frame
    local okEditor, editorErr = pcall(editorM.render)
    if not okEditor then logs.hud.error("element editor failed: %s", removeScriptPath(tostring(editorErr))) end
    -- Escape resolved after ImGui refreshed the focused root window; cursor
    -- ownership refreshed at once, so it drops on the closing frame.
    if escapeClosed then cursorM.update() end
    if perfStats.enabled and perfT0 then
        perfStats.frameMs = perfStats.frameMs * 0.9 + (os.clock() - perfT0) * 1000 * 0.1
        local delta = collectgarbage("count") - perfMem0
        perfStats.allocKB = perfStats.allocKB * 0.95 + delta * 0.05
        if delta < 0 then perfStats.gcDrops = perfStats.gcDrops + 1 end
        renderPerfOverlay()
    end
    -- Modals last: interactive, above every autobind surface.
end

local function frameAfterModals()
    if perfStats.enabled then perfTextureStatus(perfStats.texturesSubmitted) end
end

-- ---------------------------------------------------------------------------
-- Start the frame: akacross.app hands it to akacross.cursor, registers every
-- window as a consumer, joins the overlay host's layers and attaches the toasts.
-- The console / dialog / scoreboard guards drop our pointer only; the menus keep
-- rendering and taking clicks.
-- ---------------------------------------------------------------------------
updateUiM.attach(release, app)
app:start{
    beforeFrame = function() if perfStats.enabled then perfDrawData() end end,
    prepare = framePrepare,
    afterWindows = frameAfterWindows,
    afterModals = frameAfterModals,
}

-- Log what THIS state derived from the shared roleplay facts (SPLIT_RP.md A3), to
-- compare with the extracted mods'. Registered once here, not in the connect
-- block (which runs on every reconnect).
rpM.onIdentity(function(me)
    logs.rp.debug("identity: name=%s mode=%s org=%s rank=%s lawyer=%s",
        tostring(me.name), tostring(me.mode), tostring(me.org),
        tostring(me.rank), tostring(me.lawyer))
end)

-- Every sampev handler is assigned now: wrap them all so an error is captured
-- instead of killing the script.
errors.wrapSampEvents()

startupStage("initialization complete - ready")
startup.ready = true

end) -- End of init

if not okScript then
    -- Release what the logger held for the config, at the default levels, or the
    -- errors that led here are never seen.
    if logger and logger.load then pcall(logger.load, {}) end
    print(("[ERROR] startup: %s"):format(tostring(resultScript)))  -- print: init failed - the logger may be what broke
end

--[[
    A failed init must not stay resident or silent:

    1. Handlers registered at require time (autobind.features, autobind.chat)
       would fire over a half-built script, so every `on*` function on this
       state's samp.events table is stripped.
    2. The failure is always printed (moonloader.log), and also sent to chat
       when there is a chat.
    3. unload() straight from the main chunk did not stop the handlers; it is
       deferred through a thread (as scriptHelper does). Stripping the
       handlers is what makes the script inert.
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
