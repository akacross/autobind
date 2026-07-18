script_name("autobind")
script_version("1.8.32b32")
script_authors("akacross")
script_url("https://gitlab.com/akacross/autobind/")

-- SAMP-API compat layer (RakLua + SF.lua) is loaded LATER — see
-- loadSampCompat() past the dependency download below. The whole
-- dependency/download phase runs with zero SAMP dependency (at game load,
-- no SAMPFUNCS/CLEO needed), so the compat libs must not be required here.

local scriptPath = thisScript().path
local scriptName = thisScript().name
local scriptVersion = thisScript().version
local scriptDesc = thisScript().description
local scriptUrl = thisScript().url
local defaultBranch = "beta"
local shortName = "ab"
local workingDir = getWorkingDirectory()

local versionTypes = {
    [-1] = "lower",
    [0] = "equal",
    [1] = "higher"
}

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
    mapIcons = Paths.assets .. 'sa_map_icons.png',
    map = Paths.assets .. 'sa_map.png',
    mapHD = Paths.assets .. 'sa_map_hd.png',
    skins = Paths.assets .. 'sa_skins.png',
    -- DXT-compressed variants: ~zero decode cost vs 1.5-1.8s per PNG; the
    -- texture loader prefers <name>Dds when the file exists (mapIcons has
    -- no DDS: its width isn't DXT block-aligned and it decodes in ~56ms)
    mapDds = Paths.assets .. 'sa_map.dds',
    mapHDDds = Paths.assets .. 'sa_map_hd.dds',
    skinsDds = Paths.assets .. 'sa_skins.dds'
}

local configFilesNames = {
    "settings", "family", "faction", "autovest", "elements", "currentplayerinfo", "windows", "lockers", "vehiclestorage", 
    "timeandweather", "wanted", "charges", "fastmap", "keybinds"
}
for _, configName in ipairs(configFilesNames) do
    Files[configName] = Paths.settings .. configName .. ".json"
end

local currentBranches = {
    main = "main",
    beta = "beta"
}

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
end

local function getBranchFile()
    local file = io.open(Files.branch, "r")
    if file then
        local content = file:read("*a")
        file:close()
        if content then
            content = content:match("%w+")
            if content and currentBranches[content] then
                return currentBranches[content]
            end
        end
    end
    return currentBranches.main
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

local function setBranch(branch)
    branchPrefix = getBranchUrl(scriptUrl, branch)
    setBranchFile(branch)
    updateBranchUrls()
end

local assetsUrl = getBranchUrl("https://gitlab.com/akacross/assets/", "main")
local Urls = {
    libraries = branchPrefix .. "lib/",
    resource = branchPrefix .. "resource/",
    script = branchPrefix .. scriptName .. ".lua",
    update = branchPrefix .. "update.json",
    changelog = branchPrefix .. "changelog.json",
    skins = branchPrefix .. "skins.json",
    names = branchPrefix .. "names.json",
    charges = branchPrefix .. "charges.json",
    mapImage = assetsUrl .. "sa_map.png",
    mapHDImage = assetsUrl .. "sa_map_hd.png",
    mapIcons = assetsUrl .. "sa_map_icons.png",
    skinImage = assetsUrl .. "sa_skins.png",
    mapImageDds = assetsUrl .. "sa_map.dds",
    mapHDImageDds = assetsUrl .. "sa_map_hd.dds",
    skinImageDds = assetsUrl .. "sa_skins.dds"
}

function updateBranchUrls()
    Urls.libraries = branchPrefix .. "lib/"
    Urls.resource = branchPrefix .. "resource/"
    Urls.script = branchPrefix .. scriptName .. ".lua"
    Urls.update = branchPrefix .. "update.json"
    Urls.changelog = branchPrefix .. "changelog.json"
    Urls.skins = branchPrefix .. "skins.json"
    Urls.names = branchPrefix .. "names.json"
    Urls.charges = branchPrefix .. "charges.json"
    Urls.mapImage = assetsUrl .. "sa_map.png"
    Urls.mapHDImage = assetsUrl .. "sa_map_hd.png"
    Urls.mapIcons = assetsUrl .. "sa_map_icons.png"
    Urls.skinImage = assetsUrl .. "sa_skins.png"
    Urls.mapImageDds = assetsUrl .. "sa_map.dds"
    Urls.mapHDImageDds = assetsUrl .. "sa_map_hd.dds"
    Urls.skinImageDds = assetsUrl .. "sa_skins.dds"
end

local function safeRequire(moduleName)
    local ok, result = pcall(require, moduleName)
    return ok, result
end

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
    {required = true, name = 'mimgui', var = 'imgui',
        localFiles = {
            "mimgui/cdefs.lua",
            "mimgui/cimguidx9.dll",
            "mimgui/dx9.lua",
            "mimgui/imgui.lua",
            "mimgui/init.lua",
            "mimgui/win32.lua"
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
    {required = true, name = 'notifications', var = 'notification', localFile = "notifications.lua"},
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
    {required = true, name = 'carbJsonConfig', var = 'cjc', localFile = "carbJsonConfig.lua"},
    {required = true, name = "akacross.downloads", var = "downloadManager", localFile = "akacross/downloads.lua", version = "1.1.1"},
    {required = true, name = "akacross.colors", var = "colors", localFile = "akacross/colors.lua", version = "0.1.4"},
    {required = true, name = "akacross.imgui_funcs", var = "imgui_funcs", localFile = "akacross/imgui_funcs.lua", version = "0.2.0"},
    {required = true, name = "akacross.functions", var = "extra_funcs", localFile = "akacross/functions.lua", version = "0.0.2"}, -- was missing from this manifest: fresh installs had nothing to download it and died at require()
    {required = false, name = "autobind.modules", 
        localFiles = {
            "autobind/core.lua",
            "autobind/utils.lua",
            "autobind/errors.lua",
            "autobind/fastmap.lua", 
            "autobind/wanted.lua", 
            "autobind/keybinds.lua", 
            "autobind/commands.lua", 
            "autobind/capture.lua", 
            "autobind/chat.lua", 
            "autobind/vest.lua", 
            "autobind/lockers.lua", 
            "autobind/features.lua", 
            "autobind/hud.lua", 
            "autobind/ui/style.lua", 
            "autobind/ui/widgets.lua", 
            "autobind/ui/menus.lua"
        }
    },
    -- SAMP-API compatibility libs (RakLua + SF.lua + sampapi). Listed so
    -- the download bootstrap self-heals a missing/partial install instead
    -- of dying at require. required=false: fetched only when a file is
    -- missing/empty; deliberately NOT in update.json `files` (186 sampapi
    -- files would bloat every atomic update — they rarely change).
    -- GENERATED: regenerate if the vendored trees change.
    {required = false, name = "raklua_compat",
        localFiles = {
            "RakLua.lua",
            "RakLuaDll.dll",
        }
    },
    {required = false, name = "sflua_compat",
        localFiles = {
            "SFlua/basic.lua",
            "SFlua/cdef/bitstream.lua",
            "SFlua/cdef/dxut.lua",
            "SFlua/cdef/stringcompressor.lua",
            "SFlua/chat.lua",
            "SFlua/color.lua",
            "SFlua/deathwindow.lua",
            "SFlua/dialog.lua",
            "SFlua/game.lua",
            "SFlua/gangzone.lua",
            "SFlua/init.lua",
            "SFlua/input.lua",
            "SFlua/label.lua",
            "SFlua/netgame.lua",
            "SFlua/object.lua",
            "SFlua/pickup.lua",
            "SFlua/player.lua",
            "SFlua/raknet.lua",
            "SFlua/scoreboard.lua",
            "SFlua/textdraw.lua",
            "SFlua/vehicle.lua",
        }
    },
    {required = false, name = "sampapi_compat",
        localFiles = {
            "sampapi/CMatrix.lua",
            "sampapi/CPoint.lua",
            "sampapi/CRect.lua",
            "sampapi/CVector.lua",
            "sampapi/init.lua",
            "sampapi/metatype.lua",
            "sampapi/shared.lua",
            "sampapi/v037r1/AimStuff.lua",
            "sampapi/v037r1/Animation.lua",
            "sampapi/v037r1/CActor.lua",
            "sampapi/v037r1/CActorPool.lua",
            "sampapi/v037r1/CAudio.lua",
            "sampapi/v037r1/CAudioStream.lua",
            "sampapi/v037r1/CCamera.lua",
            "sampapi/v037r1/CChat.lua",
            "sampapi/v037r1/CChatBubble.lua",
            "sampapi/v037r1/CConfig.lua",
            "sampapi/v037r1/CDeathWindow.lua",
            "sampapi/v037r1/CDialog.lua",
            "sampapi/v037r1/CEntity.lua",
            "sampapi/v037r1/CFonts.lua",
            "sampapi/v037r1/CGame.lua",
            "sampapi/v037r1/CGangZonePool.lua",
            "sampapi/v037r1/CHelpDialog.lua",
            "sampapi/v037r1/CHttpClient.lua",
            "sampapi/v037r1/CInput.lua",
            "sampapi/v037r1/CLabel.lua",
            "sampapi/v037r1/CLabelPool.lua",
            "sampapi/v037r1/CLicensePlate.lua",
            "sampapi/v037r1/CLocalPlayer.lua",
            "sampapi/v037r1/CMenu.lua",
            "sampapi/v037r1/CMenuPool.lua",
            "sampapi/v037r1/CNetGame.lua",
            "sampapi/v037r1/CNetStats.lua",
            "sampapi/v037r1/CObject.lua",
            "sampapi/v037r1/CObjectEdit.lua",
            "sampapi/v037r1/CObjectMaterialText.lua",
            "sampapi/v037r1/CObjectPool.lua",
            "sampapi/v037r1/CObjectSelection.lua",
            "sampapi/v037r1/CPed.lua",
            "sampapi/v037r1/CPickupPool.lua",
            "sampapi/v037r1/CPlayerInfo.lua",
            "sampapi/v037r1/CPlayerPool.lua",
            "sampapi/v037r1/CPlayerTags.lua",
            "sampapi/v037r1/CRemotePlayer.lua",
            "sampapi/v037r1/CScoreboard.lua",
            "sampapi/v037r1/CSpawnScreen.lua",
            "sampapi/v037r1/CSrvNetStats.lua",
            "sampapi/v037r1/CTextDraw.lua",
            "sampapi/v037r1/CTextDrawPool.lua",
            "sampapi/v037r1/CTextDrawSelection.lua",
            "sampapi/v037r1/CVehicle.lua",
            "sampapi/v037r1/CVehiclePool.lua",
            "sampapi/v037r1/Commands.lua",
            "sampapi/v037r1/ControllerState.lua",
            "sampapi/v037r1/Debug.lua",
            "sampapi/v037r1/DebugScript.lua",
            "sampapi/v037r1/Exception.lua",
            "sampapi/v037r1/GUI.lua",
            "sampapi/v037r1/InputHandler.lua",
            "sampapi/v037r1/KeyStuff.lua",
            "sampapi/v037r1/RPC.lua",
            "sampapi/v037r1/Scripting.lua",
            "sampapi/v037r1/Settings.lua",
            "sampapi/v037r1/SpecialAction.lua",
            "sampapi/v037r1/Synchronization.lua",
            "sampapi/v037r1/VehicleSelection.lua",
            "sampapi/v037r1/v037r1.zip",
            "sampapi/v037r3/AimStuff.lua",
            "sampapi/v037r3/Animation.lua",
            "sampapi/v037r3/CActor.lua",
            "sampapi/v037r3/CActorPool.lua",
            "sampapi/v037r3/CAudio.lua",
            "sampapi/v037r3/CAudioStream.lua",
            "sampapi/v037r3/CCamera.lua",
            "sampapi/v037r3/CChat.lua",
            "sampapi/v037r3/CChatBubble.lua",
            "sampapi/v037r3/CConfig.lua",
            "sampapi/v037r3/CDeathWindow.lua",
            "sampapi/v037r3/CDialog.lua",
            "sampapi/v037r3/CEntity.lua",
            "sampapi/v037r3/CFont.lua",
            "sampapi/v037r3/CFonts.lua",
            "sampapi/v037r3/CGame.lua",
            "sampapi/v037r3/CGangZonePool.lua",
            "sampapi/v037r3/CHelpDialog.lua",
            "sampapi/v037r3/CHttpClient.lua",
            "sampapi/v037r3/CInput.lua",
            "sampapi/v037r3/CLabel.lua",
            "sampapi/v037r3/CLabelPool.lua",
            "sampapi/v037r3/CLicensePlate.lua",
            "sampapi/v037r3/CLocalPlayer.lua",
            "sampapi/v037r3/CMenu.lua",
            "sampapi/v037r3/CMenuPool.lua",
            "sampapi/v037r3/CNetGame.lua",
            "sampapi/v037r3/CNetStats.lua",
            "sampapi/v037r3/CObject.lua",
            "sampapi/v037r3/CObjectEdit.lua",
            "sampapi/v037r3/CObjectMaterialText.lua",
            "sampapi/v037r3/CObjectPool.lua",
            "sampapi/v037r3/CObjectSelection.lua",
            "sampapi/v037r3/CPed.lua",
            "sampapi/v037r3/CPickupPool.lua",
            "sampapi/v037r3/CPlayerInfo.lua",
            "sampapi/v037r3/CPlayerPool.lua",
            "sampapi/v037r3/CPlayerTags.lua",
            "sampapi/v037r3/CRemotePlayer.lua",
            "sampapi/v037r3/CScoreboard.lua",
            "sampapi/v037r3/CSpawnScreen.lua",
            "sampapi/v037r3/CSrvNetStats.lua",
            "sampapi/v037r3/CTextDraw.lua",
            "sampapi/v037r3/CTextDrawPool.lua",
            "sampapi/v037r3/CTextDrawSelection.lua",
            "sampapi/v037r3/CVehicle.lua",
            "sampapi/v037r3/CVehiclePool.lua",
            "sampapi/v037r3/Commands.lua",
            "sampapi/v037r3/ControllerState.lua",
            "sampapi/v037r3/DebugScript.lua",
            "sampapi/v037r3/Exception.lua",
            "sampapi/v037r3/GUI.lua",
            "sampapi/v037r3/InputHandler.lua",
            "sampapi/v037r3/KeyStuff.lua",
            "sampapi/v037r3/RPCHandlers.lua",
            "sampapi/v037r3/Scripting.lua",
            "sampapi/v037r3/Settings.lua",
            "sampapi/v037r3/SpecialAction.lua",
            "sampapi/v037r3/Synchronization.lua",
            "sampapi/v037r5/AimStuff.lua",
            "sampapi/v037r5/Animation.lua",
            "sampapi/v037r5/CActor.lua",
            "sampapi/v037r5/CActorPool.lua",
            "sampapi/v037r5/CAudio.lua",
            "sampapi/v037r5/CAudioStream.lua",
            "sampapi/v037r5/CCamera.lua",
            "sampapi/v037r5/CChat.lua",
            "sampapi/v037r5/CChatBubble.lua",
            "sampapi/v037r5/CConfig.lua",
            "sampapi/v037r5/CDeathWindow.lua",
            "sampapi/v037r5/CDialog.lua",
            "sampapi/v037r5/CEntity.lua",
            "sampapi/v037r5/CFont.lua",
            "sampapi/v037r5/CFonts.lua",
            "sampapi/v037r5/CGame.lua",
            "sampapi/v037r5/CGangZonePool.lua",
            "sampapi/v037r5/CHelpDialog.lua",
            "sampapi/v037r5/CHttpClient.lua",
            "sampapi/v037r5/CInput.lua",
            "sampapi/v037r5/CLabel.lua",
            "sampapi/v037r5/CLabelPool.lua",
            "sampapi/v037r5/CLicensePlate.lua",
            "sampapi/v037r5/CLocalPlayer.lua",
            "sampapi/v037r5/CMenu.lua",
            "sampapi/v037r5/CMenuPool.lua",
            "sampapi/v037r5/CNetGame.lua",
            "sampapi/v037r5/CNetStats.lua",
            "sampapi/v037r5/CObject.lua",
            "sampapi/v037r5/CObjectEdit.lua",
            "sampapi/v037r5/CObjectMaterialText.lua",
            "sampapi/v037r5/CObjectPool.lua",
            "sampapi/v037r5/CObjectSelection.lua",
            "sampapi/v037r5/CPed.lua",
            "sampapi/v037r5/CPickupPool.lua",
            "sampapi/v037r5/CPlayerInfo.lua",
            "sampapi/v037r5/CPlayerPool.lua",
            "sampapi/v037r5/CPlayerTags.lua",
            "sampapi/v037r5/CRemotePlayer.lua",
            "sampapi/v037r5/CScoreboard.lua",
            "sampapi/v037r5/CSpawnScreen.lua",
            "sampapi/v037r5/CSrvNetStats.lua",
            "sampapi/v037r5/CTextDraw.lua",
            "sampapi/v037r5/CTextDrawPool.lua",
            "sampapi/v037r5/CTextDrawSelection.lua",
            "sampapi/v037r5/CVehicle.lua",
            "sampapi/v037r5/CVehiclePool.lua",
            "sampapi/v037r5/Commands.lua",
            "sampapi/v037r5/ControllerState.lua",
            "sampapi/v037r5/DebugScript.lua",
            "sampapi/v037r5/Exception.lua",
            "sampapi/v037r5/GUI.lua",
            "sampapi/v037r5/InputHandler.lua",
            "sampapi/v037r5/KeyStuff.lua",
            "sampapi/v037r5/RPCHandlers.lua",
            "sampapi/v037r5/Scripting.lua",
            "sampapi/v037r5/Settings.lua",
            "sampapi/v037r5/SpecialAction.lua",
            "sampapi/v037r5/Synchronization.lua",
        }
    },
}

if getMoonloaderVersion() >= 27 then
    for _, dep in ipairs(dependencies) do
        if dep.name == "memory" then
            dep.localFile = "memory.lua"
        end
    end
end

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
local function startupStage(msg)
    print(("[startup] %.2fs %s"):format(os.clock() - startup.t0, msg))
end

-- SAMP-API compatibility layer, loaded AFTER the dependency phase so the
-- download bootstrap needs neither SAMP nor these libs. Default: RakLua +
-- SF.lua (works WITHOUT SAMPFUNCS.asi / CLEO.asi). To use SAMPFUNCS + CLEO
-- instead (they provide the SAMP API themselves), comment out the RakLua +
-- sflua lines below. pcall-guarded: a missing/broken compat lib surfaces in
-- the native window instead of a hard crash.
local function loadSampCompat()
    local ok, err = pcall(function()
        local RakLua = require('RakLua')
        RakLua.defineSampLuaCompatibility()
        pcall(require, 'sflua')
    end)
    if not ok then
        startup.failed = "SAMP compatibility libraries failed to load: " .. tostring(err)
        startupStage(startup.failed)
        return false
    end
    startupStage("SAMP compat (RakLua/SF.lua) loaded")
    return true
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
        -- in-callback can see 0 bytes (the "first file is empty" bug —
        -- and the earlier os.remove on that open handle failed silently,
        -- which is why a manual reload used to "fix" it: the bytes had
        -- flushed by then). errors.lua is NOT loaded on this pre-module
        -- path — raw lua_thread.create must stay.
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
                        startupStage(("discarded invalid download %s (%s)"):format(file.path, tostring(why)))
                    else
                        startupStage(("invalid download %s (%s) could not be deleted — possibly still mid-write; it will be re-checked next launch"):format(file.path, tostring(why)))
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

    startupStage(("dependency scan: %d file(s) missing or empty"):format(#missingFiles))
    if #missingFiles == 0 then
        callback()
        return
    end

    -- Deferred init: downloads run async and validate in a background
    -- thread; the bootstrap main() coroutine picks up the result via the
    -- startup barrier and runs the init callback itself — no reload.
    startup.initCallback = callback
    downloadFiles(missingFiles, function(downloadResult, invalidFiles)
        startup.downloadResult = { ok = downloadResult, invalid = invalidFiles or {} }
    end)
end

-- Bootstrap main: SAMP-FREE. Runs at game load and drives only the
-- dependency phase — scan, download (native progress window, no chat),
-- validate, then in-place init once ready. NO SAMP calls here: SAMPFUNCS/
-- CLEO and the SAMP API need not exist yet; the SAMP gate lives in
-- startup.runMain (the real init). Reload stays only as the fallback if
-- in-place init fails.
function main()
    local defaultFont = Files.trebucbd
    assert(doesFileExist(defaultFont), string.format('[%s] Font "%s" doesn\'t exist!', shortName:upper(), defaultFont))

    if #missingFiles > 0 then
        startup.progress.status = "downloading"
        startupStage(("%d dependency file(s) missing — downloading"):format(#missingFiles))
    end

    local lastHeartbeat = os.clock()
    while true do
        if startup.ready and startup.runMain then break end

        if startup.failed then
            startup.progress.status = "failed"
            startup.progress.message = startup.failed
            startupStage("startup failed: " .. tostring(startup.failed))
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
                startupStage("downloads validated — initializing in place (no reload)")
                local okInit, initErr = pcall(startup.initCallback)
                if not okInit or not startup.ready then
                    -- fallback: the old full-reload path, kept as safety net
                    startupStage("in-place init failed" .. (initErr and (": " .. tostring(initErr)) or "") .. " — reloading script as fallback")
                    wait(500)
                    thisScript():reload()
                    wait(-1)
                end
            else
                for _, file in ipairs(result.invalid) do
                    print(("[startup] failed: %s -> %s"):format(file.url, tostring(file.reason)))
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

-- Native progress window for the dependency phase — MoonLoader core render
-- API only (no SAMP, no downloaded lib like mimgui, which may itself be
-- downloading). Draws a small centred panel while there is work to show;
-- the real onD3DPresent (defined in the init callback) overwrites this
-- global once init completes, so the window vanishes on its own. Every draw
-- is pcall-guarded — a render hiccup must never break the bootstrap.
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
    pcall(drawBootstrapWindow)
end

local okScript, resultScript = pcall(checkAndDownloadDependencies, function()
statusMessages = {success = {}, failed = {}}
startupStage("dependencies present — initializing")

-- Load the SAMP-API compat layer NOW (past the download gate): every
-- dependency, RakLua/SF.lua/sampapi included, is present and validated at
-- this point. A failure here sets startup.failed and aborts init (surfaced
-- by the native window); runMain's SAMP gate handles "SAMP not up yet".
if not loadSampCompat() then return end

-- Modules split out of this file live in lib/autobind/ and load into this
-- same Lua state (most functions stay global transitionally; fastmap is
-- fully module-scoped — use fastmap.*). utils must load before the
-- dependency loop below: it provides compareVersions and
-- removeScriptPath, which the loop's version checks and error paths use.
-- Self-owned code that ships with every release (autobind modules +
-- akacross libs). updateScript re-downloads this whole set together with
-- the entry so a new entry can never run against stale modules — the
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
local fastmap = require('autobind.fastmap') -- de-globalized: all access via fastmap.* (renderMap, fastmapIconSizesUpdate)
require('autobind.wanted') -- not bound to a local: the entry has a global `wanted` state table it must not shadow
require('autobind.keybinds')
require('autobind.commands').init(core)
require('autobind.capture')
require('autobind.vest')
local lockersM = require('autobind.lockers') -- NOT `lockers`: that's the entry's runtime state table (shadowing hazard)
lockersM.init(core)
require('autobind.hud')
require('autobind.ui.widgets') -- before ui.style: pivotTypes there uses getImGuiFontIcon at load
require('autobind.ui.style')
require('autobind.ui.menus').init(core)
require('autobind.features')          -- owns dialogIds + sampev.onSendCommand/onTogglePlayerSpectating/onCreate3DText
require('autobind.chat').init(core)   -- owns clrRGBA + sampev.onServerMessage (single slots; do not redefine here)
startupStage("autobind modules required")

local staleLibs, satisfiedLibs = {}, {}
for _, dep in ipairs(dependencies) do
    if dep.required then
        local ok, mod = safeRequire(dep.name)
        local depName = dep.name:gsub("^.-%.", "")
        if ok then
            table.insert(statusMessages.success, depName)
            _G[dep.var] = mod

            if dep.callback then
                local okCallback, callback = pcall(dep.callback, mod)
                if not okCallback then
                    table.insert(statusMessages.failed, ("%s (%s) | Callback failed: %s"):format(depName, removeScriptPath(mod), callback))
                end
            end

            if dep.version and dep.localFile then
                local installedVersion = mod._VERSION or "0.0.0"
                local cmp = compareVersions(installedVersion, dep.version)
                print("Version check for " .. depName .. " (" .. installedVersion .. ") " .. versionTypes[cmp])
                if cmp == -1 then
                    table.insert(staleLibs, {name = depName, file = dep.localFile, installed = installedVersion, required = dep.version})
                else
                    table.insert(satisfiedLibs, dep.localFile)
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
                        startupStage(("dependency %s: %s failed validation: %s"):format(depName, depFile, tostring(why)))
                    end
                elseif fileMissingOrEmpty(depPath) then
                    startupStage(("dependency %s: %s is missing or empty"):format(depName, depFile))
                end
            end
        end
    end
end

print("Loaded modules: " .. table.concat(statusMessages.success, ", "))
if #statusMessages.failed > 0 then
    print("Failed to load modules: " .. table.concat(statusMessages.failed, ", "))
end
startupStage("dependency loop done")

-- Module pins: autobind's own modules are versioned as a set by the script
-- version, but a pre-b25 updateScript (single-file) leaves them stale when
-- it installs a newer entry. Pinning the modules this entry depends on lets
-- the same staged-redownload machinery below heal such installs. Bump a
-- module's _VERSION and its pin here whenever the entry starts relying on
-- new behavior in it.
for _, pin in ipairs({
    -- 0.2.1 pins deliberately step past the 0.2.0 depsync markers left by
    -- the b25 in-callback-rename bug, so affected installs retry
    {name = "core",    mod = core,    file = "autobind/core.lua",    required = "0.2.1"},
    {name = "fastmap", mod = fastmap, file = "autobind/fastmap.lua", required = "0.2.3"},
    -- pinned for the b30 crash fix: guarantees the safe player-id helpers
    -- reach installs even if only the entry updated (see CRASH_ANALYSIS.md)
    {name = "utils",   mod = utils,   file = "autobind/utils.lua",   required = "0.2.0"},
}) do
    local installedVersion = (pin.mod and pin.mod._VERSION) or "0.0.0"
    if compareVersions(installedVersion, pin.required) == -1 then
        table.insert(staleLibs, {name = pin.name, file = pin.file, installed = installedVersion, required = pin.required})
    else
        table.insert(satisfiedLibs, pin.file)
    end
end

-- Version-pin enforcement (the depends contract): a required lib older than
-- its pin in `dependencies` is redownloaded — staged to .new, validated,
-- installed — and the script reloads ONCE to pick it up. depsync.json
-- records the required version last attempted per file, so a repo that
-- still serves the old lib cannot cause a download/reload loop; the record
-- clears itself once the pin is satisfied.
do
    local depsyncFile = Paths.settings .. "depsync.json"
    local function readDepsync()
        local file = io.open(depsyncFile, "r")
        if not file then return {} end
        local content = file:read("*a")
        file:close()
        if not content or content:find("^%s*$") then return {} end
        local okDecode, data = pcall(decodeJson, content)
        return (okDecode and type(data) == "table") and data or {}
    end
    local function writeDepsync(data)
        local file = io.open(depsyncFile, "w")
        if not file then return end
        file:write(encodeJson(data))
        file:close()
    end

    local depsync = readDepsync()
    local dirty = false
    for _, libFile in ipairs(satisfiedLibs) do
        if depsync[libFile] ~= nil then
            depsync[libFile] = nil
            dirty = true
        end
    end

    local toFetch = {}
    for _, lib in ipairs(staleLibs) do
        if depsync[lib.file] == lib.required then
            print(("Lib %s is still %s (need %s) after a previous redownload — the repo may not carry it yet, skipping."):format(lib.name, lib.installed, lib.required))
        else
            table.insert(toFetch, lib)
        end
    end

    if #toFetch == 0 then
        if dirty then writeDepsync(depsync) end
    else
        local pending = #toFetch
        local results = {}
        local function onOneDone()
            pending = pending - 1
            if pending > 0 then return end
            -- install OUTSIDE the download callbacks: when status 6 fires
            -- the downloader can still hold the .new handle, which makes
            -- os.rename fail under Wine/Windows (bit fastmap.lua on
            -- 2026-07-16 — the bigger file lost the race, core.lua won it)
            safeThread("thread:entry:depsync", function()
                wait(500)
                local installedCount = 0
                for _, res in ipairs(results) do
                    if res.valid then
                        local okInstall, installErr = installStagedFile(res.staging, res.target)
                        if okInstall then
                            installedCount = installedCount + 1
                            -- marker guards the served-version-still-old loop;
                            -- cleared next launch once the pin is satisfied
                            depsync[res.lib.file] = res.lib.required
                        else
                            -- deliberately NO marker: an install failure
                            -- should retry next launch, not get stuck
                            print(("Could not install the %s update (%s) — will retry next launch."):format(res.lib.name, tostring(installErr)))
                        end
                    else
                        os.remove(res.staging)
                        depsync[res.lib.file] = res.lib.required -- repo serves garbage; skip until the pin moves
                        print(("Downloaded %s update failed validation (%s) — keeping the current version."):format(res.lib.name, res.why))
                    end
                end
                writeDepsync(depsync)
                if installedCount > 0 then
                    print(("Updated %d outdated librar%s — reloading to apply."):format(installedCount, installedCount == 1 and "y" or "ies"))
                    wait(500)
                    thisScript():reload()
                end
            end)
        end

        for _, lib in ipairs(toFetch) do
            local target = Paths.libraries .. lib.file:gsub("/", "\\")
            local staging = target .. ".new"
            os.remove(staging) -- clear a leftover from an earlier failed attempt
            print(("Lib %s is outdated (%s < %s), downloading update..."):format(lib.name, lib.installed, lib.required))
            downloadUrlToFile(Urls.libraries .. lib.file, staging, function(id, status)
                if status ~= 6 then return end
                local okFile, why = validateDownloadedFile(staging)
                table.insert(results, {lib = lib, staging = staging, target = target, valid = okFile, why = why})
                onOneDone()
            end)
        end
    end
end

startupStage("version pins checked")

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
ATMObjectId = new.int(19324)

screenRes = imgui.ImVec2(0, 0)
screenRes.x, screenRes.y = getScreenResolution()

mousePos = imgui.ImVec2(0, 0)
mousePos.x, mousePos.y = getCursorPos()

chargeList = {Charges = {}}

-- Config Tables
Settings = {
    enableDebugMessages = new.bool(false),
    checkForUpdatesAtStart = new.bool(false),
    updateInProgress = new.bool(false),
    lastVersion = new.char[32](""),
    fetchBeta = new.bool(false),
    autoReconnect = new.bool(true),
    autoRepair = new.bool(true),
    autoFind = new.bool(true),
    autoPicklockOnFail = new.bool(true),
    autoPicklockOnSuccess = new.bool(false),
    autoFarm = new.bool(false),
    noRadio = new.bool(false),
    favoriteRadio = new.int(6),
    callSecondaryBackup = new.bool(false),
    notifySkins = new.bool(false),
    notifyMaps = new.bool(false),
    notifyMapIcons = new.bool(false),
    mode = new.char[32]("Civilian"),
    AllowPlayerRadio = new.bool(true),
    HZRadio = new.bool(true),
    LoginMusic = new.bool(true),
    mustTargetToFrisk = new.bool(false),
    mustAimToFrisk = new.bool(true),
    friskOnlyInjured = new.bool(true),
    blankMessagesAtConnection = new.bool(true)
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
    frequency = new.int(0),
    turf = new.bool(true),
    modifyRadioChat = new.bool(false),
    autoBadge = new.bool(true),
    hideChargeReporter = new.bool(false),
    hideArrestReporter = new.bool(false),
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
    currentServerPort = new.int(-1),
}

Windows = {
    positions = {
        Confirm = imgui.ImVec2(screenRes.x / 2, screenRes.y / 2),
        Settings = imgui.ImVec2(screenRes.x / 2, screenRes.y / 2),
        VehicleStorage = imgui.ImVec2(screenRes.x / 2, screenRes.y / 2),
        Skins = imgui.ImVec2(screenRes.x / 2, screenRes.y / 2),
        Charges = imgui.ImVec2(screenRes.x / 2, screenRes.y / 2),
        Names = imgui.ImVec2(screenRes.x / 2, screenRes.y / 2),
        FastMap = imgui.ImVec2(screenRes.x / 2, screenRes.y / 2),
        Wanted = imgui.ImVec2(screenRes.x / 2, screenRes.y / 2),
        ATM = imgui.ImVec2(screenRes.x / 2, screenRes.y / 2),
        MiniMap = imgui.ImVec2(screenRes.x - (screenRes.x * 0.5), screenRes.y - (screenRes.y * 0.5))
    },
    colors = {
        titleBar = imgui.ImVec4(imguiRGBA.TWPURPLE.x, imguiRGBA.TWPURPLE.y, imguiRGBA.TWPURPLE.z, imguiRGBA.TWPURPLE.w),
        main = imgui.ImVec4(imguiRGBA.TWPURPLEALT.x, imguiRGBA.TWPURPLEALT.y, imguiRGBA.TWPURPLEALT.z, imguiRGBA.TWPURPLEALT.w),
        mainAlt = imgui.ImVec4(imguiRGBA.DARKGREY.x, imguiRGBA.DARKGREY.y, imguiRGBA.DARKGREY.z, imguiRGBA.DARKGREY.w),
        hovered = imgui.ImVec4(imguiRGBA.TWPURPLEALT2.x, imguiRGBA.TWPURPLEALT2.y, imguiRGBA.TWPURPLEALT2.z, imguiRGBA.TWPURPLEALT2.w),
        active = imgui.ImVec4(imguiRGBA.TWPURPLEALT3.x, imguiRGBA.TWPURPLEALT3.y, imguiRGBA.TWPURPLEALT3.z, imguiRGBA.TWPURPLEALT3.w),
        text = imgui.ImVec4(imguiRGBA.WHITE.x, imguiRGBA.WHITE.y, imguiRGBA.WHITE.z, imguiRGBA.WHITE.w)
    }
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

VehicleStorage = {
    Vehicles = {},
    enable = new.bool(true),
    menu = new.bool(true),
    chatInput = new.bool(true),
    chatInputText = new.bool(false),
    ShowBackground = new.bool(true),
    BackgroundColor = imgui.ImVec4(imguiRGBA.BLACK.x, imguiRGBA.BLACK.y, imguiRGBA.BLACK.z, imguiRGBA.BLACK.w),
    ShowBorder = new.bool(true),
    BorderColor = imgui.ImVec4(imguiRGBA.WHITE.x, imguiRGBA.WHITE.y, imguiRGBA.WHITE.z, imguiRGBA.WHITE.w),
    BorderSize = new.float[1](2.0),
    Pivot = imgui.ImVec2(0.5, 0.0),
    Padding = imgui.ImVec2(8.0, 8.0),
    Rounding = new.float[1](5.0)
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

Wanted = {
    Enabled = new.bool(false),
    List = {},
    BackgroundColor = imgui.ImVec4(imguiRGBA.BLACK.x, imguiRGBA.BLACK.y, imguiRGBA.BLACK.z, imguiRGBA.BLACK.w),
    ShowBackground = new.bool(true),
    BorderColor = imgui.ImVec4(imguiRGBA.WHITE.x, imguiRGBA.WHITE.y, imguiRGBA.WHITE.z, imguiRGBA.WHITE.w),
    ShowBorder = new.bool(true),
    RefreshColor = clr_TEAM_GROVE_COLOR,
    ShowRefresh = new.bool(true),
    ShowPreview = new.bool(true),
    AFKTextColor = clr_TWRED,
    MostWantedColor = clr_TWRED,
    ShowAFK = new.bool(true),
    BorderSize = new.float[1](2.0),
    Pivot = imgui.ImVec2(0.5, 1.0),
    Padding = imgui.ImVec2(8.0, 8.0),
    Rounding = new.float[1](5.0),
    Stars = new.bool(true),
    Ping = new.bool(false),
    Timer = new.float[1](8.0),
    Expiry = {
        disconnected = new.float[1](10.0),
        lawyerd = new.float[1](10.0),
        processed = new.float[1](10.0),
        cleared = new.float[1](10.0)
    }
}

Charges = {
    List = {}
}

FastMap = {
    Enable = new.bool(false),
    UseHD = new.bool(false),
    FixedNorth = new.bool(true),
    Waypoint = new.bool(false),
    AutoWaypoint = new.bool(false),
    WaypointPos = imgui.ImVec2(0, 0),
    IconScale = new.float[1](2.0),
    IconSizes = {
        Checkpoint = new.float[1](3.5),
        Icon = new.float[1](2.5),
        Vehicle = new.float[1](2.0),
        Player = new.float[1](3.2),
        MainPlayer = new.float[1](2.0),
        Compass = new.float[1](3.8)
    }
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
    FastMap = {Toggle = new.bool(true), Keys = {VK_M}, Types = {'KeyPressed'}}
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
DefaultVehicleStorage = deepCopyCdata(VehicleStorage)
DefaultTimeAndWeather = deepCopyCdata(TimeAndWeather)
DefaultWanted = deepCopyCdata(Wanted)
DefaultCharges = deepCopyCdata(Charges)
DefaultFastMap = deepCopyCdata(FastMap)
DefaultKeybinds = deepCopyCdata(Keybinds)

-- Clear and Load Configs
clearConfigs()
loadAllConfigs()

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

statusVehicleColors = {
    Stored = imguiRGBA["REALRED"],
    Spawned = imguiRGBA["REALGREEN"],
    Occupied = imguiRGBA["YELLOW"],
    Damaged = imguiRGBA["ORANGE"],
    Disabled = imguiRGBA["RED"],
    Impounded = imguiRGBA["GREEN"]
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
        updateFaction(name, false)
    end
end

gangZoneData = nil
gangZonePoolPtr = nil
currentGangZone = new.int(-1)
radarTrace = nil
centerPlayerOnMap = new.bool(false)
turfAltColor = ffi.new("uint32_t[1]", 0xAA3333AA)

autoCapture = new.bool(false)
usingSprunk = new.bool(false)
currentRadio = new.int(0)
factionChargeReporter = nil
factionArrestReporter = nil

timers = {
	Vest = {timer = setDonorGuardTime(false), last = 0, sentTime = 0, timeOut = 5.0},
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

wanted = {
    wantedTypes = {"disconnected", "lawyerd", "processed", "cleared"},
    lawyer = new.bool(true),
    listReceived = new.bool(false),
    lastUpdate = new.float(0)
}
wantedDefaults = deepCopyCdata(wanted)

vehicles = {
    populating = new.bool(false),
    spawning = new.bool(false),
    currentIndex = new.int(-1),
    initialFetch = new.bool(false)
}
vehiclesDefaults = deepCopyCdata(vehicles)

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

elementDragged = new.bool(false)

updateStatus = "up_to_date"
currentContent = {
    version = "N/A",
    lastversion = "N/A",
    updatedBy = "N/A",
    date = string.format("%02d/%02d/%02d", os.date("%m"), os.date("%d"), os.date("%Y")),
    time = string.format("%02d:%02d", os.date("%H"), os.date("%M")),
    commitURL = "N/A"
}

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
    end
}

updateTypeStyles = {
    up_to_date = "success",
    new_version = "info",
    outdated = "warn",
    failed = "error",
    beta_version = "info",
    checking = "info"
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

safeToCreateTextures = {
    map = new.bool(false),
    mapHD = new.bool(false),
    mapIcons = new.bool(false),
    skins = new.bool(false)
}

menuDefaultFlags = imgui.WindowFlags.NoTitleBar + imgui.WindowFlags.NoResize + imgui.WindowFlags.NoMove + imgui.WindowFlags.NoCollapse
menuDefaultOverlayFlags = imgui.WindowFlags.NoMove + imgui.WindowFlags.NoDecoration
menuDefaultConditions = function() return checkChatDialogScoreboardConsolePause(false, false, true, false, true) and sampGetChatDisplayMode() > 0 and not isKeyDown(VK_F10) end
menu = {
    Confirm = {
        flags = menuDefaultFlags,
        title = function() return titleBar("Update Script") end,
        window = new.bool(false),
        conditions = menuDefaultConditions,
        pos = Windows.positions.Confirm,
        size = imgui.ImVec2(282, 160),
        pivot = imgui.ImVec2(0.5, 0.5),
        update = new.bool(false),
        dragging = new.bool(true),
        titlebarHeight = new.int(30),
        borderSize = new.float(1),
        overlay = new.bool(false),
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
        size = imgui.ImVec2(588, 410),
        pivot = imgui.ImVec2(0.5, 0.5),
		pageId = 1,
        dragging = new.bool(true),
        titlebarHeight = new.int(30),
        borderSize = new.float(1),
        overlay = new.bool(false),
        allowCursor = new.bool(true)
	},
    Charges = {
        flags = menuDefaultFlags,
        title = function() return titleBar("Charges") end,
		window = new.bool(false),
        conditions = menuDefaultConditions,
        pos = Windows.positions.Charges,
        size = imgui.ImVec2(575, 420),
        pivot = imgui.ImVec2(0.5, 0.5),
        dragging = new.bool(true),
        titlebarHeight = new.int(30),
        borderSize = new.float(1),
        overlay = new.bool(false),
        allowCursor = new.bool(true)
    },
	Names = {
        flags = menuDefaultFlags,
        title = function() return titleBar("Names") end,
		window = new.bool(false),
        conditions = menuDefaultConditions,
        pos = Windows.positions.Names,
        size = imgui.ImVec2(495, 218),
        pivot = imgui.ImVec2(0.5, 0.5),
        dragging = new.bool(true),
        titlebarHeight = new.int(30),
        borderSize = new.float(1),
        overlay = new.bool(false),
        allowCursor = new.bool(true)
	},
	Skins = {
        flags = menuDefaultFlags,
        title = function() return titleBar("Skins") end,
		window = new.bool(false),
        conditions = menuDefaultConditions,
        pos = Windows.positions.Skins,
        size = imgui.ImVec2(495, 439),
        pivot = imgui.ImVec2(0.5, 0.5),
		selected = -1,
        editingSkins = new.bool(false),
        dragging = new.bool(true),
        titlebarHeight = new.int(30),
        borderSize = new.float(1),
        overlay = new.bool(false),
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
        size = imgui.ImVec2(350, 256),
        pivot = imgui.ImVec2(0.5, 0.5),
        dragging = new.bool(true),
        titlebarHeight = new.int(30),
        borderSize = new.float(1),
        overlay = new.bool(false),
        allowCursor = new.bool(true),
        handBalance = new.int(0),
        bankBalance = new.int(0),
        inputAmount = new.char[24](""),
        inputTarget = new.char[32](""),
        _targetPlaceholder = new.char[32]("ID or Username..."),
        _targetFocus = new.bool(true)
    },
    VehicleStorage = {
        -- title scans the vehicle table; cache it at 2 Hz instead of every
        -- frame (UI plan Phase C)
        titleCache = { stamp = -1, text = "" },
        title = function()
            local cache = menu.VehicleStorage.titleCache
            local now = os.clock()
            if now - cache.stamp <= 0.5 then
                return cache.text
            end
            cache.stamp = now

            local vehicles = _str(CurrentPlayerInfo.name) ~= "" and VehicleStorage.Vehicles[_str(CurrentPlayerInfo.name)] or nil
            if vehicles then
                local spawnedVehicles = 0
                for _, vehicle in pairs(vehicles) do
                    if vehicle.status == "Spawned" or vehicle.status == "Occupied" or vehicle.status == "Damaged" then
                        spawnedVehicles = spawnedVehicles + 1
                    end
                end

                cache.text = ("%s - Vehicle Storage [%s/4] - (Slots Available: %s)"):format(shortName:upper(), spawnedVehicles, 20 - #vehicles)
            else
                cache.text = ("%s - Vehicle Storage"):format(shortName:upper())
            end
            return cache.text
        end,
        flags = menuDefaultOverlayFlags,
		window = new.bool(false),
        conditions = function() return VehicleStorage.enable[0] and menuDefaultConditions() end,
        pos = Windows.positions.VehicleStorage,
        size = imgui.ImVec2(338, 165),
        pivot = VehicleStorage.Pivot,
        dragging = new.bool(false),
        titlebarHeight = new.int(-1),
        borderSize = VehicleStorage.BorderSize,
        overlay = new.bool(true),
        allowCursor = new.bool(false)
    },
    Wanted = {
        title = function() return titleBar("Wanted List") end,
        flags = menuDefaultOverlayFlags,
        window = new.bool(true),
        conditions = function() return Wanted.Enabled[0] and wanted.lawyer[0] and menuDefaultConditions() and wanted.listReceived[0] end,
        pos = Windows.positions.Wanted,
        size = imgui.ImVec2(0, 0),
        pivot = Wanted.Pivot,
        dragging = new.bool(true),
        titlebarHeight = new.int(-1),
        borderSize = Wanted.BorderSize,
        overlay = new.bool(true),
        allowCursor = new.bool(false)
    },
    FastMap = {
        flags = menuDefaultOverlayFlags,
        title = function() 
            return titleBar("Fast Map")
        end,
		window = new.bool(false),
        conditions = function() return FastMap.Enable[0] and menuDefaultConditions() end,
        pos = Windows.positions.FastMap,
        size = imgui.ImVec2(screenRes.x - 380, screenRes.y - 380),
        pivot = imgui.ImVec2(0.5, 0.5),
        dragging = new.bool(true),
        titlebarHeight = new.int(-1),
        borderSize = new.float(12),
        overlay = new.bool(true),
        allowCursor = new.bool(true)
	},
    MiniMap = {
        flags = menuDefaultOverlayFlags,
        title = function() 
            return titleBar("Mini Map")
        end,
		window = new.bool(true),
        conditions = function() return FastMap.Enable[0] and menuDefaultConditions() and not menu.FastMap.window[0] end,
        pos = Windows.positions.MiniMap,
        size = imgui.ImVec2(350, 350),
        pivot = imgui.ImVec2(0.5, 0.5),
        dragging = new.bool(true),
        titlebarHeight = new.int(-1),
        borderSize = new.float(6),
        overlay = new.bool(true),
        allowCursor = new.bool(false)
    }
}

initFunctions = {
    function()
        registerClientCommands()
        debugMessage("registerClientCommands initialized", true, true)
    end,
    function()
        createFonts()
        debugMessage("Fonts initialized", true, true)
    end,
    function()
        timers.Vest.timer = setDonorGuardTime(AutoVest.donor[0])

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
        debugMessage("Timers initialized", true, true)
    end,
    function()
        if TimeAndWeather.modifyWeather[0] then
            setWeather(TimeAndWeather.weather[0])
        end

        if TimeAndWeather.modifyTime[0] then
            setTime(TimeAndWeather.hour[0], TimeAndWeather.minute[0])
        end

        toggleSun(TimeAndWeather.enableSun[0])
        debugMessage("Weather/Time/Sun initialized", true, true)
    end,
    function()
        setupLockerKeyFunctions()
        debugMessage("Locker Key Functions initialized", true, true)
    end,
    function()
        checkAutoFetches()
        debugMessage("Auto Fetch finished", true, true)
    end,
    function()
        downloadImageFiles()
        debugMessage("Checking Images finished", true, true)
    end,
    function()
        if Settings.updateInProgress[0] then
            formattedAddChatMessage(("You have successfully upgraded from Version: %s to %s"):format(_str(Settings.lastVersion), scriptVersion))
            Settings.updateInProgress[0] = false
            Settings()
        end

        if Settings.checkForUpdatesAtStart[0] then
            updateCheck(function()
                notification.Notification("Update", updateStatusIcons[updateStatus](false) or "Update", updateTypeStyles[updateStatus] or "error", 8.0)
            end)
        end
        debugMessage("Update Checks Finished", true, true)
    end
}

colorEditor = new.bool(false)

function setupRadio()
    safeThread("thread:entry:2", function()
        if isCharInAnyCar(ped) and not Settings.noRadio[0] then
            setRadioChannel(12)
            wait(1000)
        end

        toggleRadio(Settings.noRadio[0])

        if Settings.noRadio[0] then
            wait(1000)
            setRadioChannel(Settings.favoriteRadio[0] or 0)
        end
        return
    end)
end

pickupMarkers = {}
function sampev.onCreatePickup(id, model, pickupType, position)
    pickupMarkers[id] = {model = model, pickupType = pickupType, x = position.x, y = position.y, z = position.z}
end

function sampev.onDestroyPickup(id)
    pickupMarkers[id] = nil
end

function disableF1KeyAndDialog()
    local addresses = {
        F1KeyHandler = {['R1'] = 0x713D6, ['R3'] = 0x752C6},
        ShowHelpDialog = {['R1'] = 0x713F2, ['R3'] = 0x752E2}
    }
    local pointer = getModuleHandle("samp.dll")
    local version = getSampVersion()
    if not addresses.F1KeyHandler[version] or not addresses.ShowHelpDialog[version] then return end
    mem.fill(pointer + addresses.F1KeyHandler[version], 0x90, 28, true)
    mem.fill(pointer + addresses.ShowHelpDialog[version], 0x90, 5, true)
end

function setCharSpeed(ped, speed)
    if speed < 0 then speed = 0 end
    if speed > 15 then speed = 15 end

    local _, _, vz = getCharVelocity(ped)
    local heading = getCharHeading(ped)
    local rad = math.rad(heading)
    local vx = math.sin(rad) * speed
    local vy = math.cos(rad) * speed

    setCharVelocity(ped, vx, vy, vz)
end

-- The real main loop. Assigned to the startup barrier instead of defining
-- global main(): the bootstrap main() is already running when deferred
-- (post-download) init happens, so it dispatches here once ready.
startup.runMain = function()
    checkImageFiles()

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
            debugMessage("Removed unused file: " .. file, true, true)
        end
    end
    
    registerAutobindCommands()
    --disableF1KeyAndDialog()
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

        if CurrentPlayerInfo.welcomeMessage[0] and sampGetGamestate() == 3 then
            formattedAddChatMessage("You can use '/ab detectmode' to resync the script.")
        end

        while sampGetGamestate() ~= 3 do wait(500) end

        debugMessage("Gamestate: " .. sampGetGamestate(), true, true)

        gangZonePoolPtr = sampGetGangzonePoolPtr()
        debugMessage(string.format("Gangzone Pool Pointer: 0x%X", gangZonePoolPtr), true, true)

        if gangZonePoolPtr then
            gangZoneData = ffi.cast('struct stGangzonePool*', gangZonePoolPtr)
        end

        radarTrace = ffi.cast("struct tRadarTrace*", 0xBA86F0)

        if FastMap.AutoWaypoint[0] then
            if FastMap.Waypoint[0] and FastMap.WaypointPos.x ~= 0 and FastMap.WaypointPos.y ~= 0 then
                placeWaypoint(FastMap.WaypointPos.x, FastMap.WaypointPos.y, 0)
                debugMessage("Waypoint placed at: " .. FastMap.WaypointPos.x .. ", " .. FastMap.WaypointPos.y, true, true)
            end
        else
            FastMap.Waypoint[0] = false
        end

        debugMessage("Fast Map has initialized!", true, true)

        local ip, port = sampGetCurrentServerAddress()
        local servername = sampGetCurrentServerName()
        
        copy(CurrentPlayerInfo.currentServerName, servername, sizeof(CurrentPlayerInfo.currentServerName))
        copy(CurrentPlayerInfo.currentServerIP, ip, sizeof(CurrentPlayerInfo.currentServerIP))
        CurrentPlayerInfo.currentServerPort[0] = port

        setMessageHandlers()
        
        return
    end)

    local function mainTick()
        displayRadar(not FastMap.Enable[0])

        local ok, result = safeCall("main:listenToFunctions", listenToFunctions)
        if not ok then
            debugMessage("listenToFunctions error: " .. removeScriptPath(result), true, true)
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
        -- each step individually protected: one failing step must not skip
        -- config saving, and errors.shutdown goes LAST so anything captured
        -- during teardown still gets persisted
        safeCall("terminate:textures", function()
            for k, tex in pairs(imguiTextures) do
                if tex then
                    imgui.ReleaseTexture(tex)
                end
            end
            print("Textures released.")
        end)

        safeCall("terminate:downloads", function()
            if downloads and downloads.uninitialize then
                downloads:uninitialize()
                downloads = nil
                print("Downloads uninitialized.")
            end
        end)

        safeCall("terminate:commands", function()
            for _, command in pairs(clientCommands) do
                sampUnregisterChatCommand(command.cmd)
                if command.alt then
                    for _, alt in ipairs(command.alt) do
                        sampUnregisterChatCommand(alt)
                    end
                end
            end
            print("Commands Unregistered.")
        end)

        safeCall("terminate:configs", function()
            saveAllConfigs()
            print("Configs saved.")
        end)

        errors.shutdown()
	end
end

function fetchVehicleStorage()
    formattedAddChatMessage("Your vehicle storage has been reset, populating vehicles...")
    vehicles.initialFetch[0] = false
    vehicles.populating[0] = true
    sampSendChat("/vst")
end

function initializeVehicleStorage()
    local playerName, playerId = updateCurrentPlayer(false)
    if not playerName or not playerId then
        formattedAddChatMessage("Current playing player not found!")
        return
    end

    VehicleStorage.Vehicles = VehicleStorage.Vehicles or {}
    VehicleStorage.Vehicles[playerName] = VehicleStorage.Vehicles[playerName] or {}

    if VehicleStorage.Vehicles[playerName] then
        if #VehicleStorage.Vehicles[playerName] < 1 then
            fetchVehicleStorage()
        end

        for _, vehicle in pairs(VehicleStorage.Vehicles[playerName]) do
            if vehicle.status and vehicle.status ~= "Stored" and vehicle.status ~= "Disabled" and vehicle.status ~= "Impounded" then
                vehicle.status = "Stored"
            end
        end
    end
end

function resetVehicleStorage()
    local playerName, playerId = updateCurrentPlayer(false)
    if not playerName or not playerId then
        formattedAddChatMessage("Current playing player not found!")
        return
    end

    VehicleStorage.Vehicles[playerName] = {}
    fetchVehicleStorage()
end

function updateVehicleStorage(status, vehName)
    local playerName, playerId = updateCurrentPlayer(false)
    if not playerName or not playerId then
        formattedAddChatMessage("Current playing player not found!")
        return
    end

    if vehicles.currentIndex[0] ~= -1 then
        if playerName and playerName ~= "" then
            local currentIndex = vehicles.currentIndex[0] + 1
            VehicleStorage.Vehicles[playerName] = VehicleStorage.Vehicles[playerName] or {}

            if VehicleStorage.Vehicles[playerName][currentIndex] ~= nil then
                VehicleStorage.Vehicles[playerName][currentIndex].status = status
            else
                print("Vehicle not found", playerName, currentIndex, status)
            end
        else
            print("Current player not found")
        end
    else
        if vehName then
            print("Vehicles.currentIndex not found", vehName)
        else
            print("Vehicles.currentIndex not found")
        end
    end
end

function findVehiclesByName(vehList, partialName)
    local results = {}
    partialName = partialName:lower()
    for _, vehData in ipairs(vehList) do
        if vehData.vehicle and vehData.vehicle:lower():find(partialName, 1, true) then
            table.insert(results, vehData)
        end
    end
    return results
end

function sampev.onShowDialog(id, style, title, button1, button2, text)
    if title:find("Horizon Roleplay Points") then
        debugMessage(text, false, true)
    end

    if title:find("Horizon Roleplay Turfs") then
        debugMessage(text, false, true)
    end

    if title:find("Vehicle storage") and style == 2 then
        local ok, newText = safeCall("dialog:VehicleStorage", DialogVehicleStorage, id, style, title, button1, button2, text)
        if not ok then
            debugMessage(newText, false, true)
            goto skipDialog
        end

        if newText ~= nil then
            return newText
        end
    end
    
    local okBM, handledBM = safeCall("dialog:BlackMarket", lockersM.handleLockerDialog, id, title, lockers.BlackMarket, {
        mainWords = {{"Black Market"}}
    })
    if not okBM then
        debugMessage(string.format("onShowDialog locker error (Black Market): %s", removeScriptPath(handledBM)), true, true)
        goto skipDialog
    end
    if handledBM ~= nil then 
        return handledBM
    end

    local okFL, handledFL = safeCall("dialog:FactionLocker", lockersM.handleLockerDialog, id, title, lockers.FactionLocker, {
        mainWords = {{"LSPD", "FBI", "ARES"}, {"Equipment", "Weapons"}},
        intermediateWords = {{"LSPD", "FBI", "ARES"}, {"Menu"}},
        intermediateMenuIndex = 1
    })
    if not okFL then
        debugMessage(string.format("onShowDialog locker error (Faction Locker): %s", removeScriptPath(handledFL)), true, true)
        goto skipDialog
    end
    if handledFL ~= nil then 
        return handledFL
    end

    ::skipDialog::
end

function sampev.onSendDialogResponse(dialogId, button, listboxId, input)
    if handleLocalDialogResponse(dialogId, button, listboxId, input) then
        return false -- response to one of our shimmed local dialogs; keep it off the wire
    end

    local vehicle, status, location = input:match("Vehicle: ([^|]+) | Status: ([^|]+) | Location: (.+)")
    if vehicle and status and location and button == 1 then
        vehicles.currentIndex[0] = listboxId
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
    resetAccepterAndBodyguard()

    clearWantedList()

    CurrentPlayerInfo.welcomeMessage[0] = false
    backup.enable[0] = false
    statsCmdSent[0] = false
end

playerMarkers = {}
function sampev.onMarkersSync(markers)
    for _, marker in ipairs(markers) do
        if marker.playerId then
            marker.coords = marker.coords or {x = 0, y = 0, z = 0}
            playerMarkers[marker.playerId] = {active = marker.active or false, x = marker.coords.x or 0, y = marker.coords.y or 0, z = marker.coords.z or 0}
        end
    end
end

function sampev.onPlayerQuit(playerId, reason)
    if playerId == accepter.playerId[0] then
        copy(accepter.playerName, "", sizeof(accepter.playerName))
        accepter.playerId[0] = -1
    end

    if playerId == bodyguard.playerId[0] then
        copy(bodyguard.playerName, "", sizeof(bodyguard.playerName))
        bodyguard.playerId[0] = -1
    end

    if Settings.autoFind[0] then
        if playerId == autofind.playerId[0] then
            formattedAddChatMessage("The player you were finding has disconnected, you are no longer finding anyone.")
            autofind.enable[0] = false
            copy(autofind.playerName, "", sizeof(autofind.playerName))
            autofind.playerId[0] = -1
        end
    end

    if playerId == backup.playerId[0] then
        copy(backup.playerName, "", sizeof(backup.playerName))
        backup.playerId[0] = -1
        copy(backup.location, "", sizeof(backup.location))
    end

    if playerMarkers[playerId] then
        playerMarkers[playerId] = nil
    end
end

function reconnectMessage(type)
    if Settings.autoReconnect[0] then
        formattedAddChatMessage("Connection " .. type .. ", attempting to reconnect...")
        reconnectToServer()
        return false
    end
end

local sampEvents = {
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
        title = 'Unacceptable NickName',
        listener = 'onConnectionRejected'
    },
    {
        key = 'banned',
        title = 'You are banned from this server',
        listener = 'onConnectionBanned'
    }
}

for _, v in ipairs(sampEvents) do
    sampev[v.listener] = function()
        reconnectMessage(v.key)
    end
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
    if url:match("^https://hzgaming.net/horizonfm/radio.pls$") and not Settings.HZRadio[0] then
        return false
    elseif url:match("^https://hzgaming.net/zhao/sounds%/%w+.mp3$") and not Settings.LoginMusic[0] then
        formattedAddChatMessage("You have login music disabled, type /loginmusic to enable it.")
        return false
    elseif isCharInAnyCar(ped) and not Settings.AllowPlayerRadio[0] then
        return false
    end
end

function sampev.onShowTextDraw(id, data)
    if data.text:match("~r~Objects loading...") then
        isLoadingObjects[0] = true
    end

    if data.text:match("~g~Objects loaded!") then
        isLoadingObjects[0] = false
    end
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

local heavyWeapons = {[22] = true, [25] = true, [26] = true, [27] = true, [28] = true, [30] = true, [31] = true, [32] = true, [33] = true, [34] = true}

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

    local ok, result = safeCall("d3d:drawElements", drawElements)
    if not ok then
        debugMessage(string.format("onD3DPresent drawElements error: %s", removeScriptPath(result)), true, true)
        goto skipOnD3DPresent
    end

    if menu.Settings.window[0] then
        local ok, result = safeCall("d3d:dragElements", dragElements)
        if not ok then
            debugMessage(string.format("onD3DPresent dragElements error: %s", removeScriptPath(result)), true, true)
            goto skipOnD3DPresent
        end
    end

    ::skipOnD3DPresent::
end

function onD3DPresent()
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

    if msg == wm.WM_SIZE then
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

    --[[if msg == wm.WM_KEYFIRST then
        print(vk.id_to_name(wparam) or wparam)
        local repeatCount, scanCode, extended, altDown, wasDown, released = decodeKeyLParam(lparam)
        print(repeatCount, scanCode, extended, altDown, wasDown, released)
    end]]

    if wparam == VK_ESCAPE and msg ~= wm.WM_CHAR then
        local repeatCount, scanCode, extended, altDown, wasDown, released = decodeKeyLParam(lparam)
        if scanCode == 1 then
            local anyMenuOpen = false
            for key, state in pairs(menuData.states) do
                if state[0] and not menu[key].overlay[0] then
                    anyMenuOpen = true
                    break
                end
            end
            if anyMenuOpen then
                if msg == wm.WM_KEYDOWN or msg == wm.WM_SYSKEYDOWN then
                    if not wasDown then
                        consumeWindowMessage(true, false)
                        escapePressed[0] = true
                    end
                end
            end
        end
    end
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

fontData = {
    x2large = {
        size = new.float(18.0),
        ptr = nil
    },
    xlarge = {
        size = new.float(16.0),
        ptr = nil
    },
    large = {
        size = new.float(14.0),
        ptr = nil
    },
    medium = {
        size = new.float(12.0),
        ptr = nil
    },
    small = {
        size = new.float(10.0),
        ptr = nil
    },
    xsmall = {
        size = new.float(8.0),
        ptr = nil
    }
}

imguiTextures = {
    skins = nil,
    map = nil,
    mapHD = nil,
    mapIcons = nil
}

-- Async texture loader (asset plan Phase 0+1). A lanes worker reads the
-- file bytes off the game thread (disk stalls live there); the main thread
-- turns them into the D3D texture (that part MUST stay on the render
-- thread); creations are staggered to at most ONE per main-loop tick so
-- four PNG decodes can never stack into a single frame. Per-texture
-- read/create timings are printed (Phase 0 data for the DDS decision).
local textureLoader = {
    queue = {},     -- name -> true: wanted, waiting on flag/file
    reading = {},   -- name -> true: byte-read lane in flight
    pending = {},   -- name -> {bytes, readMs}: ready to create
    failed = {},    -- name -> true: gave up this session
    linda = nil,
    laneGen = nil
}

local function textureLoaderSyncRead(name, path)
    local t0 = os.clock()
    local file = io.open(path, "rb")
    local bytes = file and file:read("*a")
    if file then file:close() end
    if bytes and #bytes > 0 then
        textureLoader.pending[name] = { bytes = bytes, readMs = (os.clock() - t0) * 1000, sync = true }
    else
        textureLoader.failed[name] = true
        print(string.format("[assets] %s: file read failed (sync)", name))
    end
end

local function textureLoaderStartRead(name, path)
    if textureLoader.laneGen == nil then
        local ok, err = pcall(function()
            -- the dep loop only injects required=true deps into _G and lanes
            -- is required=false — require it directly (cached instance,
            -- already configured by akacross.downloads at dependency time)
            local lanesMod = require('lanes')
            if lanesMod.configure then pcall(lanesMod.configure) end
            textureLoader.linda = lanesMod.linda()
            -- explicit package path/cpath ONLY (same pattern as downloads/
            -- errors lanes): without it lanes tries to transfer MoonLoader's
            -- package.preload C functions into the lane and fails with
            -- "not found in destination transfer database"
            textureLoader.laneGen = lanesMod.gen('*', {
                package = {
                    path = package.path,
                    cpath = package.cpath,
                },
            },
            function(linda, key, filePath)
                local t0 = os.clock()
                local file, openErr = io.open(filePath, "rb")
                if not file then
                    linda:send(key, { error = tostring(openErr) })
                    return
                end
                local bytes = file:read("*a")
                file:close()
                if not bytes or #bytes == 0 then
                    linda:send(key, { error = "empty file" })
                    return
                end
                linda:send(key, { bytes = bytes, readMs = (os.clock() - t0) * 1000 })
            end)
        end)
        if not ok then
            textureLoader.laneGen = false -- lanes unavailable: fall back to sync reads
            debugMessage("texture loader: lanes unavailable, sync fallback (" .. tostring(err) .. ")", false, true)
        end
    end

    if textureLoader.laneGen then
        local ok, err = pcall(textureLoader.laneGen, textureLoader.linda, "tex_" .. name, path)
        if ok then
            textureLoader.reading[name] = true
            return
        end
        debugMessage("texture loader: lane start failed, sync fallback (" .. tostring(err) .. ")", false, true)
    end

    textureLoaderSyncRead(name, path)
end

function pumpTextureLoader()
    local loader = textureLoader

    for name in pairs(loader.queue) do
        if imguiTextures[name] ~= nil or loader.failed[name] then
            loader.queue[name] = nil
        elseif not loader.reading[name] and not loader.pending[name]
            and safeToCreateTextures[name][0] then
            -- prefer the DXT-compressed variant: ~zero decode vs seconds
            local ddsPath = Files[name .. "Dds"]
            local path = (ddsPath and doesFileExist(ddsPath)) and ddsPath
                or (doesFileExist(Files[name]) and Files[name] or nil)
            if path then
                textureLoaderStartRead(name, path)
            end
        end
    end

    if loader.linda then
        for name in pairs(loader.reading) do
            local key, val = loader.linda:receive(0, "tex_" .. name)
            if key and val then
                loader.reading[name] = nil
                if val.bytes then
                    loader.pending[name] = { bytes = val.bytes, readMs = val.readMs or 0 }
                else
                    loader.failed[name] = true
                    print(string.format("[assets] %s: read failed: %s", name, tostring(val.error)))
                end
            end
        end
    end

    -- at most ONE texture creation per tick: this is the piece that must
    -- run on the render thread, so it is the piece we ration
    local name, data = next(loader.pending)
    if not name then return end
    loader.pending[name] = nil

    local t0 = os.clock()
    local tex = imgui.CreateTextureFromFileInMemory(data.bytes, #data.bytes)
    local createMs = (os.clock() - t0) * 1000
    if tex then
        imguiTextures[name] = tex
        print(string.format("[assets] %s: read %.0f ms (%s), create %.0f ms, %.0f KB",
            name, data.readMs or 0, data.sync and "sync" or "worker", createMs, #data.bytes / 1024))
    else
        loader.failed[name] = true
        print(string.format("[assets] %s: texture creation failed after %.0f ms", name, createMs))
    end
end

-- Request a texture. Idempotent and cheap: renderers may call it every
-- frame (skins/names menus and the HD map request on demand).
function waitAndLoadTexture(textureName)
    if imguiTextures[textureName] == nil and not textureLoader.failed[textureName] then
        textureLoader.queue[textureName] = true
    end
end

imgui.OnInitialize(function()
    imgui.GetIO().IniFilename = nil

    local defaultFont = Files.trebucbd
    assert(doesFileExist(defaultFont), string.format('[%s] Font "%s" doesn\'t exist!', shortName:upper(), defaultFont))
    if doesFileExist(Files.samsungSans) then
        debugMessage("Font Samsung Sans found, using it as default font.", true, true)
        defaultFont = Files.samsungSans
    else
        debugMessage("Font Samsung Sans not found, using default font.", true, true)
    end

    for _, font in pairs(fontData) do
        font.ptr = imgui.GetIO().Fonts:AddFontFromFileTTF(defaultFont, font.size[0])
        if fa then
            imgui_funcs.loadFontIcons(true, font.size[0], fa.min_range, fa.max_range, Files.fawesome5)
        end
    end
    if not fa then
        debugMessage("Font Awesome not found, icons will not be displayed.", true, true)
    end

    apply_custom_style(Windows.colors.main)

    -- always wanted early: base map + icons (MiniMap is on by default).
    -- mapHD is requested by fastmap when the HD toggle is on; the skins
    -- atlas is requested by the skins/names menus on first open.
    waitAndLoadTexture("map")
    waitAndLoadTexture("mapIcons")
end)

noBackground = imgui.ImVec4(0, 0, 0, 0)
windowPadding = imgui.ImVec2(0, 0)
windowMinSize = imgui.ImVec2(0, 0)
windowSpacing = imgui.ImVec2(0, 0)
paddingWanted = new.float[2](0, 0)
mainWindowColor = new.float[4](1, 1, 1, 1)
mainAltWindowColor = new.float[4](1, 1, 1, 1)
titleBarWindowColor = new.float[4](1, 1, 1, 1)
hoveredWindowColor = new.float[4](1, 1, 1, 1)
activeWindowColor = new.float[4](1, 1, 1, 1)
textWindowColor = new.float[4](1, 1, 1, 1)

button_size_small = imgui.ImVec2(75, 75)
button_size_large = imgui.ImVec2(165, 75)
child_size1 = imgui.ImVec2(85, 380)
child_size2 = imgui.ImVec2(515, 88)
child_size_pages = imgui.ImVec2(513, 278)
child_size_bottom = imgui.ImVec2(400, 20)
button_size_small2 = imgui.ImVec2(15, 15)
cursorMenuPos = imgui.ImVec2(8, 38)

titleMainPos = imgui.ImVec2(0, 0)
titleTextPos = imgui.ImVec2(10, 9)
titleCloseBtnSize = imgui.ImVec2(30, 30)

confirmChildSize = imgui.ImVec2(menu.Confirm.size.x - 10, menu.Confirm.size.y - 38)
confirmGitLinkPos = imgui.ImVec2(195, 0)
confirmGitLinkSize = imgui.ImVec2(65, 25)
confirmLinkCopyPos = imgui.ImVec2(250, 3)
confirmBetaPos = imgui.ImVec2(145, 0)
confirmBetaSize = imgui.ImVec2(45, 25)
confirmCopyBtnSize = imgui.ImVec2(18, 18)
confirmChangesBtnSize = imgui.ImVec2(75, 30)
confirmBtnSize = imgui.ImVec2(menu.Confirm.size.x / 3 - 6, 30)

mainWidthSpacing = new.float(1.0)
mainHeightSpacing = new.float(1.0)
mainNumColumns = new.int(4)
mainNumRows = new.int(2)
mainButtonWidth = ((child_size2.x - (mainNumColumns[0] - 1) * mainWidthSpacing[0]) / mainNumColumns[0]) - 1
mainButtonHeight = ((child_size2.y - (mainNumRows[0] - 1) * mainHeightSpacing[0]) / mainNumRows[0]) - 6.5
mainButtonSize = imgui.ImVec2(mainButtonWidth, mainButtonHeight)
mainPagesCursorPos = imgui.ImVec2(76, 30)
mainPageRendersCursorPos = imgui.ImVec2(75, 105)
mainBottomCursorPos = imgui.ImVec2(80, 385)

skinColumns = new.int(8)
skinImageSize = imgui.ImVec2(50, 80)
skinBlankSize = imgui.ImVec2(58, 86)
skinSpacing = new.float(10.0)
skinScrollSize = new.float(8.0)
skinSelectedText = new.char[256]()
skinLinkIcon = getImGuiFontIcon("LINK")
skinChildSize = imgui.ImVec2(menu.Skins.size.x - 8, menu.Skins.size.y - 8)
skinUrlWidth = new.float(menu.Skins.size.x / 1.5)
skinSelectedWidth = new.float(menu.Skins.size.x - 43)
skinReturnIcon = getImGuiFontIcon("ARROW_LEFT")
skinReturnButtonSize = imgui.ImVec2(20, 20)

NewNames = {}
NameBuffer = new.char[128]("Name")
NameItemSpacing = imgui.ImVec2(4, 4)
NameLinkIcon = getImGuiFontIcon("LINK")
NameAddButtonSize = imgui.ImVec2(154, 18)
NameChildSize = imgui.ImVec2(menu.Names.size.x - 12, menu.Names.size.y - 8)
NameUrlWidth = new.float(menu.Names.size.x / 1.5)
NameInputWidth = new.float(140.0)
NameRowCount = new.int(3)

lockerWinPadding = imgui.ImVec2(8, 4)
lockerAddBtnSize = imgui.ImVec2(82, 20)

keybindSize = imgui.ImVec2(85, 60)
keybindSpacing = new.float(80.0)
keybindColumns = new.int(3)
keybindItemSpacing = imgui.ImVec2(2, 2)

keyEditorPadding = imgui.ImVec2(8, 6)
keyEditorComboWidth = new.float(50.0)
keyEditorAddBtnSize = imgui.ImVec2(35, 0)
keyEditorRemoveBtnSize = imgui.ImVec2(14, 18.5)

-- Charges
chargeChildSize = imgui.ImVec2(menu.Charges.size.x - 20, menu.Charges.size.y - 30)
chargeColumns = new.int(2)
chargeColumnWidth = new.float(chargeChildSize.x / chargeColumns[0])
chargeFrameBgClr = imgui.ImVec4(0.200, 0.216, 0.259, 1.00)
chargeFrameBgActClr = imgui.ImVec4(0.200, 0.216, 0.259, 1.00)
chargeFrameBgHoverClr = imgui.ImVec4(0.200, 0.216, 0.259, 1.00)
chargeFrameCheckMarkClr = imgui.ImVec4(0.200, 0.216, 0.259, 1.00)
chargeFrameTextClr = imgui.ImVec4(0.200, 0.216, 0.259, 1.00)
chargeDisabledCheckBox = new.bool(false)
chargeWinPadding = imgui.ImVec2(8, 4)

-- Vehicle Storage
vehicleStorageBgClr = new.float[4](VehicleStorage.BackgroundColor.x, VehicleStorage.BackgroundColor.y, VehicleStorage.BackgroundColor.z, VehicleStorage.BackgroundColor.w)
vehicleStorageBgAlpha = new.float[1](vehicleStorageBgClr[3] * 100)

vehicleStorageBorderClr = new.float[4](VehicleStorage.BorderColor.x, VehicleStorage.BorderColor.y, VehicleStorage.BorderColor.z, VehicleStorage.BorderColor.w)
vehicleStorageBorderAlpha = new.float[1](vehicleStorageBorderClr[3] * 100)

vehicleStorageWinPadding = imgui.ImVec2(8, 4)

-- Wanted
wantedRefreshClrs = colors.convertColor(Wanted.RefreshColor, true, false)
wantedRefreshClr = new.float[3](wantedRefreshClrs.r, wantedRefreshClrs.g, wantedRefreshClrs.b)

wantedAFKClrs = colors.convertColor(Wanted.AFKTextColor, true, false)
wantedAFKClr = new.float[3](wantedAFKClrs.r, wantedAFKClrs.g, wantedAFKClrs.b)

wantedBgClr = new.float[4](Wanted.BackgroundColor.x, Wanted.BackgroundColor.y, Wanted.BackgroundColor.z, Wanted.BackgroundColor.w)
wantedBgAlpha = new.float[1](wantedBgClr[3] * 100)

wantedBorderClr = new.float[4](Wanted.BorderColor.x, Wanted.BorderColor.y, Wanted.BorderColor.z, Wanted.BorderColor.w)
wantedBorderAlpha = new.float[1](wantedBorderClr[3] * 100)

mostWantedClrs = colors.convertColor(Wanted.MostWantedColor, true, false)
mostWantedClr = new.float[3](mostWantedClrs.r, mostWantedClrs.g, mostWantedClrs.b)

wantedPreviewPos = imgui.ImVec2((child_size_pages.x / 2) + 20, (child_size_pages.y / 2) + 45)
wantedPreviewSize = imgui.ImVec2(225, 90)
wantedPreviewPadding = imgui.ImVec2(4, 4)

displayWanted = {}
for _, state in ipairs({
    {charges = 0, active = false, disconnected = true, demo = true, ping = 55, id = 25},
    {charges = 0, active = false, processed = true, demo = true, ping = 56, id = 22},
    {charges = 0, active = false, cleared = true, demo = true, ping = 57, id = 39},
    {charges = 0, active = false, lawyerd = true, demo = true, ping = 58, id = 45},
    {charges = 6, active = true, cleared = false, demo = true, ping = 59, id = 55},
    {charges = 4, active = true, cleared = false, demo = true, ping = 60, id = 68}
}) do
    table.insert(displayWanted, {
        name = "Player Name",
        id = state.id,
        charges = state.charges,
        timestamp = -1,
        active = state.active,
        lawyerd = state.lawyerd or false,
        disconnected = state.disconnected or false,
        processed = state.processed or false,
        cleared = state.cleared or false,
        updated = state.active,
        markedDeactivated = not state.active,
        demo = state.demo,
        ping = state.ping
    })
end

mapOuterMarginSizeInTiles = 34 -- Max 34
customMapData = {
    FastMap = {
        childSize = menu.FastMap.size,--imgui.ImVec2(menu.FastMap.size.x, menu.FastMap.size.y),
        zoom = new.float(2.0),
        targetZoom = new.float(2.0),
        minZoom = new.float(0.525),
        maxZoom = new.float(3.0),
        zooming = new.bool(false),
        zoomAnchorWorldX = nil,
        zoomAnchorWorldY = nil,
        zoomAnchorCursorX = nil,
        zoomAnchorCursorY = nil,
        displayIconsOnEdge = new.bool(true),
        sizes = {
            Checkpoint = new.float(0),
            Icon = new.float(0),
            Vehicle = new.float(0),
            Player = new.float(0),
            MainPlayer = new.float(0),
            Compass = new.float(0)
        },
        borderSizes = {
            Checkpoint = new.float(1.5),
            Vehicle = new.float(1.5),
            Player = new.float(2.0),
            MainPlayer = new.float(3.0),
            Compass = new.float(2.0)
        }
    },
    MiniMap = {
        childSize = menu.MiniMap.size,--imgui.ImVec2(menu.MiniMap.size.x, menu.MiniMap.size.y),
        zoom = new.float(2.0),
        targetZoom = new.float(2.0),
        minZoom = new.float(0.525),
        maxZoom = new.float(3.0),
        zooming = new.bool(false),
        zoomAnchorWorldX = nil,
        zoomAnchorWorldY = nil,
        zoomAnchorCursorX = nil,
        zoomAnchorCursorY = nil,
        displayIconsOnEdge = new.bool(true),
        sizes = {
            Checkpoint = new.float(0),
            Icon = new.float(0),
            Vehicle = new.float(0),
            Player = new.float(0),
            MainPlayer = new.float(0),
            Compass = new.float(0)
        },
        borderSizes = {
            Checkpoint = new.float(1.5),
            Vehicle = new.float(1.5),
            Player = new.float(2.0),
            MainPlayer = new.float(3.0),
            Compass = new.float(2.0)
        }
    }
}

fastmap.fastmapIconSizesUpdate("FastMap")
fastmap.fastmapIconSizesUpdate("MiniMap")

ignoreMapIcons = {
    {x = 1099.5510253906, y = 1601.4969482422},
    {x = 2695.6240234375, y = -1704.6879882813},
    {x = 0, y = 999999},
    {x = 999999, y = 0},
    {x = -999999, y = 0},
    {x = 0, y = -999999}
}

wasWaypointPlaced = new.bool(false)

escapePressed = new.bool(false)
isDragging = new.bool(false)
lastMouseX = new.float(0)
lastMouseY = new.float(0)
baseSize = new.int(256)
fastmapOceanOffsets = imgui.ImVec4(0.5833333333333334, 0.9166666666666666, 0.6666666666666666, 1.0)

atmBtnSize = imgui.ImVec2(90, 34)
atmBtnSpacing = new.float(15)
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
fontMenuPadding = imgui.ImVec2(8, 4)
fontMenuItemSpacing = imgui.ImVec2(8, 2)
fontMenuColumnWidths = {
    toggle = new.float(40),
    alignment = new.float(78),
    flags = new.float(78),
    fontName = new.float(85),
    fontSize = new.float(50),
    textColor = new.float(60),
    valueColor = new.float(60)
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
                "Light it up!"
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
            saveAllConfigs()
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
            clearConfigs()
            loadAllConfigs()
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
            resetAllConfigs()

            createFonts()

            resetLockerKeyFunctions()
            setupLockerKeyFunctions()

            vehicles.initialFetch[0] = false
            vehicles.populating[0] = true
            sampSendChat("/vst")

            checkAutoFetches()

            notification.Notification(scriptName:upperFirst(), "All configurations reset successfully!", "success", 8.0)
        end
    },
    {
        name = "Update",
        id = 5,
        icon = function() return updateStatusIcons[updateStatus](true) or "Update" end,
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

cursor_positions_y_buttons1 = {}
for i, _ in ipairs(sideMenuButtons) do
    cursor_positions_y_buttons1[i] = (i - 1) * 76
end

currentLockerType = new.int(1)
minimapSize = new.float[2](menu["MiniMap"].size.x, menu["MiniMap"].size.y)
topMenuButtonsPadding = imgui.ImVec2(10, 10)
topMenuButtons = {
    {
        id = 1,
        icon = getImGuiFontIcon("COGS") .. " Autobind",
        tooltip = "Open Autobind",
        render = function() renderAutoBind() end,
        padding = topMenuButtonsPadding
    },
    {
        id = 2,
        icon = getImGuiFontIcon("SHIELD_ALT") .. " Bodyguard",
        tooltip = "Open Bodyguard",
        render = function() renderGuard() end,
        padding = topMenuButtonsPadding
    },
    {
        id = 3,
        icon = getImGuiFontIcon("SHOPPING_CART") .. " Lockers",
        tooltip = "Open Lockers",
        render = function() lockersM.renderLockers() end,
        padding = topMenuButtonsPadding
    },
    {
        id = 4,
        icon = getImGuiFontIcon("KEYBOARD") .. " Keybinds",
        tooltip = "Open Keybinds",
        render = function() renderKeybinds() end,
        padding = topMenuButtonsPadding
    },
    {
        id = 5,
        icon = function(mode) return mode == "Faction" and getImGuiFontIcon("USER_SHIELD") .. " Factions" or getImGuiFontIcon("USER_COG") .. " Families" end,
        tooltip = function(mode) return "Open " .. (mode == "Faction" and "Factions" or "Families") end,
        render = function(mode) renderGroups(mode) end,
        padding = topMenuButtonsPadding
    },
    {
        id = 6,
        icon = getImGuiFontIcon("STAR") .. " Wanted",
        tooltip = "Open Wanted",
        render = function() renderWanted() end,
        padding = topMenuButtonsPadding
    },
    {
        id = 7,
        icon = getImGuiFontIcon("CAR") .. " VStorage",
        tooltip = "Open Vehicle Storage",
        render = function() renderVehicleStorage() end,
        padding = topMenuButtonsPadding
    },
    {
        id = 8,
        icon = getImGuiFontIcon("MAP") .. " Fast Map",
        tooltip = "Open Fast Map",
        render = function() renderFastMapSettings() end,
        padding = topMenuButtonsPadding
    },
}

chargeData = {
    count = 0,
    fine = 0,
    time = 0
}

local renderFunctions = {
    Settings = {renderMenu = renderMainSettings, parameters = {}},
    Confirm = {renderMenu = renderConfirm, parameters = {}},
    Charges = {renderMenu = renderChargeMenu, parameters = {}},
    Names = {renderMenu = renderNames, parameters = {}},
    Skins = {renderMenu = renderSkins, parameters = {}},
    ATM = {renderMenu = renderATM, parameters = {}},
    VehicleStorage = {renderMenu = renderVStorageMenu, parameters = {}},
    Wanted = {renderMenu = renderWantedMenu, parameters = {}},
    FastMap = {renderMenu = fastmap.renderMap, parameters = {"FastMap"}},
    MiniMap = {renderMenu = fastmap.renderMap, parameters = {"MiniMap"}}
}

-- render labels precomputed: the dispatcher runs per window per frame and
-- must not concat its safeCall component each time
for name, rf in pairs(renderFunctions) do
    rf.label = "render:" .. name
end

local wantedOverlayCache = { stamp = -1, sizeX = 0, sizeY = 0 }

-- /ab perf: UI performance monitor (docs/UI_OPTIMIZATION_PLAN.md Phase A).
-- windows[name] = EMA render ms; allocKB = EMA of Lua heap growth per frame
-- (GC collections show up as drops and are ignored); everything is inert
-- behind one boolean when disabled.
perfStats = {
    enabled = false,
    windows = {},
    frameMs = 0,
    allocKB = 0,
    fps = 0,
    lastFrame = 0,
    lastMem = 0
}

local perfOverlayPos = imgui.ImVec2(10, 220)
local perfOverlayFlags = imgui.WindowFlags.NoDecoration + imgui.WindowFlags.AlwaysAutoResize
    + imgui.WindowFlags.NoFocusOnAppearing + imgui.WindowFlags.NoNav + imgui.WindowFlags.NoSavedSettings
local function renderPerfOverlay()
    imgui.SetNextWindowPos(perfOverlayPos, imgui.Cond.FirstUseEver)
    imgui.SetNextWindowBgAlpha(0.65)
    if imgui.Begin("##ab_perf", nil, perfOverlayFlags) then
        imgui.Text(string.format("UI %.2f ms | alloc %.1f KB/f | %.0f fps", perfStats.frameMs, perfStats.allocKB, perfStats.fps))
        for name, ms in pairs(perfStats.windows) do
            imgui.Text(string.format("  %s: %.2f ms", name, ms))
        end
    end
    imgui.End()
end

sampCursorActive = new.bool(false)
imgui.OnFrame(function() return true end,
function(self)
    if not isSampLoaded() or not isSampAvailable() or not isSampfuncsLoaded() then return end

    local perfT0
    if perfStats.enabled then
        perfT0 = os.clock()
        local mem = collectgarbage("count")
        local memDelta = mem - perfStats.lastMem
        if memDelta >= 0 then
            perfStats.allocKB = perfStats.allocKB * 0.95 + memDelta * 0.05
        end
        local frameDt = perfT0 - perfStats.lastFrame
        if frameDt > 0 and frameDt < 1 then
            perfStats.fps = perfStats.fps * 0.95 + (1 / frameDt) * 0.05
        end
        perfStats.lastFrame = perfT0
    end

    if escapePressed[0] then
        for key, state in pairs(menuData.states) do
            if not menu[key].overlay[0] then
                if state[0] then
                    state[0] = false

                    if key == "Settings" then
                        
                    end

                    if key == "VehicleStorage" then
                        menu[key].dragging[0] = false
                    end

                    if key == "FastMap" then
                        centerPlayerOnMap[0] = false
                    end
                end
                menuData.previous[key][0] = false
            end
        end

        self.HideCursor = not needCursor()
        print(string.format("Hide Cursor: %s [Escape]", self.HideCursor))
        
        escapePressed[0] = false
    else
        if (sampIsCursorActive() and sampIsChatInputActive()) ~= sampCursorActive[0] and not isSampfuncsConsoleActive() and not sampIsScoreboardOpen() then
            sampCursorActive[0] = sampIsCursorActive()
            if not self.HideCursor then
                print("sampCursorActive:",sampCursorActive[0])
                self.HideCursor = sampCursorActive[0]
            end
        end

        for key, state in pairs(menuData.states) do
            if not menuData.previous[key][0] and state[0] and menu[key].allowCursor[0] then
                if not sampCursorActive[0] then
                    self.HideCursor = not needCursor()
                end
                print(string.format("Hide Cursor: %s [Open]", self.HideCursor))

                if key == "Settings" then
                    paddingWanted[0] = Wanted.Padding.x
                    paddingWanted[1] = Wanted.Padding.y
                end

                if key == "Skins" then
                end

                if key == "FastMap" then
                    fastmap.fastmapIconSizesUpdate("FastMap")
                    refreshGangZonePool()
                end
            end

            if menuData.previous[key][0] and not state[0] and menu[key].allowCursor[0] then
                if not sampCursorActive[0] then
                    self.HideCursor = not needCursor()
                end
                print(string.format("Hide Cursor: %s [Close]", self.HideCursor))

                if key == "Settings" then

                end

                if key == "Confirm" then
                    menu[key].update[0] = false
                end

                if key == "VehicleStorage" then
                    menu[key].dragging[0] = false
                end

                if key == "FastMap" then
                    centerPlayerOnMap[0] = false
                end
            end
            menuData.previous[key][0] = state[0]
        end
    end

    if colorEditor[0] then
        imgui.SetNextWindowPos(imgui.ImVec2(10, 610), imgui.Cond.FirstUseEver)
        imgui.SetNextWindowSize(imgui.ImVec2(600, 800), imgui.Cond.FirstUseEver)
        if imgui.Begin("Color Editor", colorEditor, imgui.WindowFlags.NoResize) then
            imgui.PushFont(fontData.medium.ptr)

            editColor('##Title Bar Color Editor', titleBarWindowColor, Windows.colors.titleBar, "Title Bar Color", true)
            undoColor(Windows.colors.titleBar, DefaultWindows.colors.titleBar, "Title Bar", true)

            editColor('##Main Color Editor', mainWindowColor, Windows.colors.main, "Main Window Color", true)
            undoColor(Windows.colors.main, DefaultWindows.colors.main, "Main", true)


            editColor('##Main Alt Color Editor', mainAltWindowColor, Windows.colors.mainAlt, "Main Alt Window Color", true)
            undoColor(Windows.colors.mainAlt, DefaultWindows.colors.mainAlt, "Main Alt", true)


            editColor('##Hovered Color Editor', hoveredWindowColor, Windows.colors.hovered, "Hovered Window Color", true)
            undoColor(Windows.colors.hovered, DefaultWindows.colors.hovered, "Hovered", true)


            editColor('##Active Color Editor', activeWindowColor, Windows.colors.active, "Active Window Color", true)
            undoColor(Windows.colors.active, DefaultWindows.colors.active, "Active", true)


            editColor('##Text Color Editor', textWindowColor, Windows.colors.text, "Text Color", true)
            undoColor(Windows.colors.text, DefaultWindows.colors.text, "Text", true)

            if imgui.Button("Re-Apply Style") then
                apply_custom_style(Windows.colors.main)
            end

            imgui.ShowStyleEditor()

            imgui.PopFont()
        end
        imgui.End()
    end

    for name, _ in pairs(menu) do
        if menu[name].window[0] and menu[name].conditions() then
            imgui.PushStyleVarVec2(imgui.StyleVar.WindowPadding, windowPadding)
            if name == "VehicleStorage" then
                imgui.PushStyleColor(imgui.Col.WindowBg, VehicleStorage.ShowBackground[0] and VehicleStorage.BackgroundColor or noBackground)
                imgui.PushStyleColor(imgui.Col.Border, VehicleStorage.ShowBorder[0] and VehicleStorage.BorderColor or noBackground)
                imgui.PushStyleVarFloat(imgui.StyleVar.WindowBorderSize, VehicleStorage.BorderSize[0])
                imgui.PushStyleVarFloat(imgui.StyleVar.WindowRounding, VehicleStorage.Rounding[0])
                imgui.PushStyleVarFloat(imgui.StyleVar.FrameRounding, VehicleStorage.Rounding[0])
                imgui.PushStyleVarFloat(imgui.StyleVar.ScrollbarSize, 10)
            elseif name == "Wanted" then
                imgui.PushFont(fontData.xlarge.ptr)
                imgui.PushStyleColor(imgui.Col.WindowBg, Wanted.ShowBackground[0] and Wanted.BackgroundColor or noBackground)
                imgui.PushStyleColor(imgui.Col.Border, Wanted.ShowBorder[0] and Wanted.BorderColor or (Wanted.ShowBackground[0] and Wanted.BackgroundColor or noBackground))
                imgui.PushStyleVarFloat(imgui.StyleVar.WindowBorderSize, Wanted.BorderSize[0])
                imgui.PushStyleVarFloat(imgui.StyleVar.WindowRounding, Wanted.Rounding[0])
                imgui.PushStyleVarVec2(imgui.StyleVar.WindowPadding, Wanted.Padding)
                imgui.PushStyleVarVec2(imgui.StyleVar.WindowMinSize, windowMinSize)

                -- rebuilt at 4 Hz instead of per frame (UI plan Phase C):
                -- suspect lines + window measurement are the overlay's whole
                -- per-frame cost; pings/counts changing 250 ms later is
                -- imperceptible. The size lerp below still runs every frame.
                local now = os.clock()
                if now - wantedOverlayCache.stamp > 0.25 then
                    wantedOverlayCache.stamp = now
                    local textLines = {}
                    if Wanted.List and #Wanted.List > 0 then
                        for i, entry in ipairs(Wanted.List) do
                            table.insert(textLines, formatWantedString(entry, Wanted.Ping[0], Wanted.Stars[0]))
                        end
                    else
                        textLines[1] = "No current wanted suspects."
                    end
                    wantedOverlayCache.sizeX, wantedOverlayCache.sizeY = imgui_funcs.calculateWindowSize(textLines, Wanted.Padding)
                    renderFunctions.Wanted.parameters[1] = textLines
                end

                if menu.Wanted.size.x ~= wantedOverlayCache.sizeX then
                    menu.Wanted.size.x = lerp(menu.Wanted.size.x, wantedOverlayCache.sizeX, 0.5)
                end
                if menu.Wanted.size.y ~= wantedOverlayCache.sizeY then
                    menu.Wanted.size.y = lerp(menu.Wanted.size.y, wantedOverlayCache.sizeY, 0.5)
                end
            else
                if name == "FastMap" or name == "MiniMap" then
                    imgui.PushStyleColor(imgui.Col.WindowBg, noBackground)
                end
                imgui.PushStyleVarFloat(imgui.StyleVar.WindowBorderSize, menu[name].borderSize[0])
            end
            setupWindowDraggingAndSize(name)
            if imgui.Begin(name, menu[name].window, menu[name].flags) then
                if not menu[name].overlay[0] then
                    customTitleBar(name, menu[name].title())
                end
                local rf = renderFunctions[name]
                local t0 = perfStats.enabled and os.clock() or nil
                local ok, result = safeCall(rf.label, rf.renderMenu, table.unpack(rf.parameters))
                if t0 then
                    local ms = (os.clock() - t0) * 1000
                    local prev = perfStats.windows[name]
                    perfStats.windows[name] = prev and (prev * 0.9 + ms * 0.1) or ms
                end
                if not ok then
                    debugMessage(string.format("%s error: %s", name, removeScriptPath(result)), true, true)
                end
            end
            imgui.End()
            if name == "VehicleStorage" then
                imgui.PopStyleVar(5)
                imgui.PopStyleColor(2)
            elseif name == "Wanted" then
                imgui.PopStyleVar(5)
                imgui.PopStyleColor(2)
                imgui.PopFont()
            else
                imgui.PopStyleVar(2)
                if name == "FastMap" or name == "MiniMap" then
                    imgui.PopStyleColor()
                end
            end
        end
    end
    if perfStats.enabled and perfT0 then
        perfStats.frameMs = perfStats.frameMs * 0.9 + (os.clock() - perfT0) * 1000 * 0.1
        perfStats.lastMem = collectgarbage("count")
        renderPerfOverlay()
    end
end).HideCursor = true

-- Every sampev handler (entry + modules) is now assigned; wrap them all so
-- a handler error is captured/reported instead of killing the script.
errors.wrapSampEvents()

startupStage("initialization complete — ready")
startup.ready = true

end) -- End of checkAndDownloadDependencies

if resultScript then
    print("resultScript:")
    print(resultScript)
end

if not okScript then
    local message = ("%s %s failed to load."):format(scriptName, scriptVersion)
    if isSampAvailable() then
        sampAddChatMessage(message, 0xBA4747)
    else
        print(message)
    end
end