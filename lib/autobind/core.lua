--[[
    autobind.core - shared context and the config load/save/reset layer. The
    entry owns Paths/Files/Urls (its bootstrap needs them first) and hands
    them over in M.setup; modules read core.Paths, core.Files, ... The
    update check is the shared release's (M.useRelease).
]]

local M = { _VERSION = '0.5.2', _COMPAT = '0.5.0' }

-- The third-party libraries autobind's release carries and repairs (lanes,
-- socket, ssl, samp.events, ...); no other mod ships them. The manifest
-- generator reads SHIPS from this file (literal paths); our own files are
-- found through the requires.
local SHIPS = { -- luacheck: ignore
    'ltn12.lua', 'mime.lua', 'mime/core.dll', 'ssl.dll', 'ssl.lua', 'ssl/https.lua', 'socket.lua',
    'socket/core.dll', 'socket/ftp.lua', 'socket/headers.lua', 'socket/http.lua', 'socket/smtp.lua',
    'socket/tp.lua', 'socket/url.lua', 'lfs.dll', 'lanes.lua', 'lanes/core.dll', 'vector3d.lua',
    'inicfg.lua', 'sampfuncs.lua', 'moonloader.lua', 'vkeys.lua', 'game/globals.lua',
    'game/keys.lua', 'game/models.lua', 'game/weapons.lua', 'windows/init.lua',
    'windows/message.lua', 'encoding.lua', 'iconv.dll', 'fAwesome5.lua',
    'samp/events.lua', 'samp/raknet.lua', 'samp/synchronization.lua',
    'samp/events/bitstream_io.lua', 'samp/events/core.lua', 'samp/events/extra_types.lua',
    'samp/events/handlers.lua', 'samp/events/utils.lua',
}

local logM = require('akacross.log')
local logConfig = logM.scope('config')
local logAssets = logM.scope('assets')

-- entry-script context, injected once via M.setup
local Paths, Files, Urls
local scriptPath, scriptVersion, shortName, workingDir

function M.setup(ctx)
    Paths, Files, Urls = ctx.Paths, ctx.Files, ctx.Urls
    scriptPath, scriptVersion = ctx.scriptPath, ctx.scriptVersion
    shortName, workingDir = ctx.shortName, ctx.workingDir
    M.Paths, M.Files, M.Urls = ctx.Paths, ctx.Files, ctx.Urls
    M.scriptPath = ctx.scriptPath
    M.scriptName = ctx.scriptName
    M.scriptVersion = ctx.scriptVersion
    M.scriptUrl = ctx.scriptUrl
    M.shortName = ctx.shortName
    M.workingDir = ctx.workingDir
    M.getBranchFile = ctx.getBranchFile
    M.setBranch = ctx.setBranch
    M.getBranchUrl = ctx.getBranchUrl -- per-branch raw URL prefix (for cross-branch manifest checks)
end

-- The release (akacross.updater) owns the update check, the channel, the plan,
-- install, reinstall, downgrade, integrity and changelog; these delegates keep
-- errors.lua and the menus asking what they always asked.
local release
function M.useRelease(r) release = r; M.release = r end

--- {state = 'unverified' | 'clean' | 'modified', own, runtime, reason}
function M.integrity()
    if not release then return {state = 'unverified', own = {}, runtime = {}, reason = 'no release yet'} end
    return release:integrity()
end
function M.integritySummary() return release and release:integritySummary() or 'not verified' end

-- Cross-script ownership (akacross.claims): an extracted mod claims what autobind
-- claims and supersedes it. Degrades to OWNED (no claims module, an unreadable
-- registry, a throwing call): autobind claims only what it implements.
local claimSet
--- The entry's claim set (akacross.claims), handed over once it is made.
function M.useClaims(set) claimSet = set end

--- Claim names for this script (the set's want).
local function claim(...)
    if not claimSet then return end
    for i = 1, select('#', ...) do claimSet:want(select(i, ...), true) end
end

--- Do we own `name`? True until the set exists, and when claims cannot be read.
local function owns(name)
    if not claimSet then return true end
    return claimSet:owns(name)
end

--[[
    NoRadio writes 0x4EB9A0 (akacross.functions toggleRadio), and so does
    radio.lua's. Both claim `game.radio` while their toggle is on; radio
    supersedes autobind, and only the owner writes. Reconciled every tick:
    autobind writes while the claim is its own or nobody's, stays out while
    radio holds it, and forgets radioWritten then, so the next tick after
    radio lets go writes again.
]]
local radioWritten = nil   -- what autobind last wrote to 0x4EB9A0 (nil: nothing since radio had it)
function M.setNoRadio(on)
    on = on and true or false
    if claimSet then claimSet:want('game.radio', on) end
    local owner = claimSet and claimSet:owner('game.radio')
    if owner ~= nil and not owns('game.radio') then radioWritten = nil return end
    if radioWritten ~= on then toggleRadio(on); radioWritten = on end
end

-- The config set is the entry's (`cfg`, handed over with useConfigSet before the
-- first loadAllConfigs); this module keeps the cross-file migrations and the
-- load/save/reset entry points the commands and menus call. Paths.settings is
-- config/<script>/.
local configSet

function M.useConfigSet(set) configSet = set end

local function ensureSet()
    assert(configSet, 'autobind.core: no config set - the entry calls core.useConfigSet(cfg) first')
    return configSet
end

-- A no-op for its callers: clearing is part of load() (only when the file
-- exists).
local function clearConfigs() end

--[[
    Config schema migrations (Settings.configVersion), each one-shot:

    v0 -> v1  The Settings split: feature toggles moved to Radio, Automation,
              AutoVest (frisk rules) and Faction (backup). The deprecated keys
              stay declared in the entry so cjc loads their old values for
              this to copy.
    v1 -> v2  enableDebugMessages became a log level (on -> debug).

    After load, so cjc's reset defaults stay pristine.
]]
local CONFIG_VERSION = 2

local function migrateConfigs()
    if not Settings.configVersion then return false end
    local from = Settings.configVersion[0]
    if from >= CONFIG_VERSION then return false end

    local copied = 0
    if from < 1 then
        local moved = {
            {Radio,      {'noRadio', 'favoriteRadio', 'AllowPlayerRadio', 'HZRadio', 'LoginMusic'}},
            {Automation, {'autoFind', 'autoFarm', 'autoPicklockOnFail', 'autoPicklockOnSuccess', 'autoRepair'}},
            {AutoVest,   {'mustTargetToFrisk', 'mustAimToFrisk', 'friskOnlyInjured'}},
            {Faction,    {'callSecondaryBackup'}},
        }
        for _, entry in ipairs(moved) do
            local dest, keys = entry[1], entry[2]
            for _, key in ipairs(keys) do
                if dest and dest[key] ~= nil and Settings[key] ~= nil then
                    local okCopy = pcall(function() dest[key][0] = Settings[key][0] end)
                    if okCopy then copied = copied + 1 end
                end
            end
        end
    end

    if from < 2 and Settings.logLevel and Settings.enableDebugMessages
        and Settings.enableDebugMessages[0] then
        Settings.logLevel[0] = 4      -- debug
        copied = copied + 1
    end

    Settings.configVersion[0] = CONFIG_VERSION
    ensureSet():save()

    logConfig.info("migrated %d setting(s) to schema v%d", copied, CONFIG_VERSION)
    return true
end

--- Set by the entry: runs after every load and reset, so what depends on a
--- config value (the log levels) follows /loadall and a factory reset.
M.onConfigsLoaded = nil

local function loaded()
    if M.onConfigsLoaded then M.onConfigsLoaded() end
end

local function loadAllConfigs()
    ensureSet():load()
    migrateConfigs()
    loaded()
end

local function saveAllConfigs()
    ensureSet():save()
end

local function resetAllConfigs()
    ensureSet():reset()
    loaded()
end

-- The registry itself, for one config (M.configs():save('settings')).
local function configs()
    return ensureSet()
end

-- Can the download manager do `method`? An install can hold an akacross.downloads
-- without it (or no manager at all): the problem is reported once and the
-- caller's callback fires with no data on the next tick, like a failed
-- download.
local reportedMissing = {}
local function downloadsCan(method)
    if downloads ~= nil and type(downloads[method]) == 'function' then return true end
    if not reportedMissing[method] then
        reportedMissing[method] = true
        logToFile(("download manager has no %s (akacross.downloads %s) - skipping; " ..
            "reinstalling autobind restores it"):format(method,
            tostring(downloads and downloads._VERSION or 'missing')), "error")
    end
    return false
end

-- Fire `fn` on the next tick: a real download never completes inside the call
-- that queued it.
local function later(fn, ...)
    local args = {...}
    if lua_thread and lua_thread.create then
        local creator = coroutine.running()
        lua_thread.create(function()
            local _ = creator   -- holds its creator coroutine: see deps.thread
            fn(unpack(args))
        end)
    else
        fn(unpack(args))
    end
end

local function downloadFilesFromURL(urls, progress, callback)
    if not downloadsCan('queueDownloads') then
        later(callback, false, {})
        return
    end
    local function onComplete(downloadsFinished, fileData)
        callback(downloadsFinished, fileData)
    end

    local function onProgress(progressData, file)
        if progressData and file then
            logAssets.trace("%s: %.0f%%", file.url, progressData.fileProgress or 0)
        end
    end

    downloads:queueDownloads(urls, onComplete, progress and onProgress or nil)
end

local function fetchJsonDataDirectlyFromURL(url, callback)
    -- Always fires its callback, even with no manager: nil is "fetch failed".
    if not downloadsCan('queueFetch') then
        later(callback, nil)
        return
    end
    local function onComplete(decodedData)
        callback(decodedData)
    end

    downloads:queueFetch(url, onComplete)
end

-- A texture is usable when its DDS or its PNG exists (the loader prefers the
-- DDS). Only the skins atlas (the maps are fastmap's). `asset` is the DDS's
-- manifest path, as in ASSETS and textureAssets.
local imageSets = {
    { name = "Skins", flag = "skins", dds = "skinsDds", png = "skins", asset = "autobind/sa_skins.dds" }
}

-- The installed release's manifest (lib/<mod>/manifest.lua): which assets this
-- build draws with and their hashes. A working copy has none (fetch when
-- missing).
local installedManifest
local function releaseManifest()
    if installedManifest ~= nil then return installedManifest or nil end
    local okDeps, depsM = pcall(require, 'akacross.deps')
    if not (okDeps and type(depsM) == 'table' and depsM.loadManifest) then
        installedManifest = false
        return nil
    end
    local m = depsM.loadManifest(Paths.libraries .. M.scriptName .. "\\manifest.lua")
    installedManifest = m or false
    return m
end
M.releaseManifest = releaseManifest

-- Bring the release's assets into resource/: a mismatched hash means a
-- republished asset, fetched again. `only` fetches one (the lazy skin atlas).
-- cb(ok, message, count). false without a manifest (the caller falls back).
local function syncAssets(only, cb)
    local m = releaseManifest()
    local okDeps, depsM = pcall(require, 'akacross.deps')
    if not (m and okDeps and type(depsM) == 'table' and depsM.syncAssets) then return false end
    return depsM.syncAssets({
        manifest = m,
        workDir = workingDir,
        resourceDir = Paths.resource,
        only = only,
        -- Progress and trouble share the callback; only trouble warns.
        log = function(msg)
            msg = tostring(msg)
            if msg:find('discard') or msg:find('invalid') or msg:find('fail') or msg:find('could not') then
                logAssets.warn(msg)
            else
                logAssets.debug(msg)
            end
        end,
    }, function(ok, message, count)
        if not ok then
            logToFile(("asset sync failed: %s"):format(tostring(message)), "error")
            logAssets.warn("sync failed: %s", tostring(message))
        elseif (count or 0) > 0 then
            formattedAddChatMessage(("Updated %d game asset(s)."):format(count))
        end
        if cb then cb(ok, message, count) end
    end)
end

-- A lazy asset present but out of date is held back until one fetch of it was
-- tried this session (the loader fetches only what is not ready): that fetch
-- replaces it, or fails and the old file is better than none. The hashing goes
-- through deps' size+mtime cache.
local staleAssets, fetchTried = {}, {}

local function assetIsStale(path)
    local m = path and releaseManifest()
    local okDeps, depsM = pcall(require, 'akacross.deps')
    if not (m and okDeps and type(depsM) == 'table' and depsM.planAssets) then return false end
    local row = depsM.planAssets(m, {workDir = workingDir, resourceDir = Paths.resource, only = path}).rows[1]
    return row ~= nil and row.action == 'update'
end

--- Whether the installed copy of a manifest asset is known not to be the
--- release's (the loader then skips the DDS for the PNG).
local function isAssetStale(path) return staleAssets[path] == true end

local function checkImageFiles()
    local firstMissing = nil
    for _, set in ipairs(imageSets) do
        if set.asset then staleAssets[set.asset] = assetIsStale(set.asset) end
        if set.asset and staleAssets[set.asset] and not fetchTried[set.asset] then
            -- not ready: the loader's fetch replaces it before anything draws
            safeToCreateTextures[set.flag][0] = false
        elseif (set.dds and doesFileExist(Files[set.dds])) or doesFileExist(Files[set.png]) then
            safeToCreateTextures[set.flag][0] = true
        elseif not firstMissing then
            firstMissing = set.name
        end
    end
    if firstMissing then
        return false, firstMissing
    end
    return true
end

--- The lazy fetch for one asset, marked tried before checkImageFiles runs again
--- (a failed download must not re-trigger every frame).
local function fetchLazyAsset(path, cb)
    return syncAssets(path, function(ok, message, count)
        fetchTried[path] = true
        checkImageFiles()
        if cb then cb(ok, message, count) end
    end)
end

local function downloadImageFiles()
    -- With a release manifest the assets are hashed; the list below is the
    -- fallback for a working copy and older releases.
    if syncAssets(nil, function() checkImageFiles() end) then
        checkImageFiles()
        return
    end

    -- DDS preferred (replace=false: only missing files, which also backfills DDS
    -- beside existing PNGs); on a DDS failure the PNG.
    local downloadList = {
        {name = "Skins", url = Urls.skinImageDds, path = Files.skinsDds, fallbackUrl = Urls.skinImage, fallbackPath = Files.skins, replace = false},
    }
    downloadFilesFromURL(downloadList, true, function(success, fileData)
        if success then
            checkImageFiles()
            return
        end

        local fallbacks = {}
        for _, failure in ipairs(fileData and fileData.failures or {}) do
            local file = failure.file
            if file and file.fallbackUrl and not doesFileExist(file.fallbackPath) then
                table.insert(fallbacks, {name = file.name, url = file.fallbackUrl, path = file.fallbackPath, replace = false})
            end
        end

        local function finish()
            local ok, failed = checkImageFiles()
            if not ok then
                logAssets.warn("%s could not be downloaded", tostring(failed))
            end
        end

        if #fallbacks > 0 then
            downloadFilesFromURL(fallbacks, true, finish)
        else
            finish()
        end
    end)
end

local function checkAutoFetches()
    -- data is nil when the fetch fails.
    -- Skins and names: the current user's active profile, when it is a URL
    -- profile with auto-fetch; the whole response is validated first.
    require('autobind.skins').autoFetch()
    require('autobind.names').autoFetch()
end

-- Wiring points (the entry via core.*, commands/menus via their init's core).
M.clearConfigs = clearConfigs
M.configs = configs
M.migrateConfigs = migrateConfigs
M.claim = claim
M.owns = owns
M.loadAllConfigs = loadAllConfigs
M.saveAllConfigs = saveAllConfigs
M.resetAllConfigs = resetAllConfigs
M.fetchJsonDataDirectlyFromURL = fetchJsonDataDirectlyFromURL
M.checkImageFiles = checkImageFiles
M.syncAssets = syncAssets
M.fetchLazyAsset = fetchLazyAsset
M.isAssetStale = isAssetStale
M.downloadImageFiles = downloadImageFiles
M.checkAutoFetches = checkAutoFetches

return M
