--[[
    autobind.core - shared context and the config load/save/reset layer.
    Loaded with require() into the same Lua state as the main script.

    The entry script owns Paths/Files/Urls (its dependency bootstrap needs
    them before any module can load); it hands them to this module once via
    M.setup. Other modules read them from here (core.Paths, core.Files, ...).

    De-globalized: every function is module-local and exported on M (the
    entry uses core.*, commands/menus keep the core table their init
    receives). The update check is the shared release's (M.useRelease).
]]

local M = { _VERSION = '0.5.1', _COMPAT = '0.5.0' }  -- 0.5.1: assets through deps.syncAssets (the helper this module carried, shared)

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

--[[
    THE RELEASE (akacross.updater 0.3.0) owns what this module used to: the
    update check and its status, the main/beta channel, the plan, the install,
    Reinstall, the downgrade, the integrity check and the changelog. The entry
    makes it and hands it over; these delegates keep errors.lua and the menus
    asking the same questions they always did.
]]
local release
function M.useRelease(r) release = r; M.release = r end

--- {state = 'unverified' | 'clean' | 'modified', own, runtime, reason}
function M.integrity()
    if not release then return {state = 'unverified', own = {}, runtime = {}, reason = 'no release yet'} end
    return release:integrity()
end
function M.integritySummary() return release and release:integritySummary() or 'not verified' end

--[[
    Cross-script ownership (akacross.claims)

    A feature extracted into its own mod claims the same name autobind claims,
    declares `supersedes = {'autobind'}`, and wins while it is loaded - so
    autobind's copy goes quiet with nothing deleted and no flag to remember to
    flip back. That is what makes running both side by side a safe way to
    verify an extraction (docs/SPLIT_RP.md phase B).

    Soft by design, and it degrades to OWNED: a missing claims module, an
    unreadable registry or a throwing call must never silently disable a
    feature in the only script running. autobind claims nothing it does not
    implement, so "I own it" is the correct answer when there is nobody to
    arbitrate with.
]]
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
    autobind's NoRadio writes the instruction at 0x4EB9A0 (akacross.functions
    toggleRadio); radio.lua's NoRadio patches the same one. Both claim
    `game.radio` while their toggle is on, radio supersedes autobind, and only
    the owner writes - two scripts restoring each other's bytes was the bug.

    Reconciled every tick, not written once: autobind writes while the claim
    is its own OR nobody's (turning NoRadio off releases the claim, and the
    radio still has to come back), and stays out while radio holds it. When
    radio lets go - unloaded, or its NoRadio off - the patch may no longer be
    what this setting asks for, so radioWritten is forgotten while radio owns
    it and the next tick writes it again.
]]
local radioWritten = nil   -- what autobind last wrote to 0x4EB9A0 (nil: nothing since radio had it)
function M.setNoRadio(on)
    on = on and true or false
    if claimSet then claimSet:want('game.radio', on) end
    local owner = claimSet and claimSet:owner('game.radio')
    if owner ~= nil and not owns('game.radio') then radioWritten = nil return end
    if radioWritten ~= on then toggleRadio(on); radioWritten = on end
end

--[[
    Config registry (akacross.config)

    Was four hand-maintained lists of the same names - clear, load, save, reset -
    where adding a config meant editing four places and forgetting one was
    silent. The entry's own b49 note records exactly that failure (gearbox.json
    and speedo.json "would silently never persist"). Now each config is
    registered once and all four operations derive from the registry, which is
    also what every mod split out of autobind will use over its own directory.

    Paths are unchanged: the set is opened on Paths.settings (config/<script>/),
    the same directory Files.* is built from, so every existing .json is picked
    up in place.
]]
--[[
    The set itself is the ENTRY's since 0.4.6 (autobind.lua, `cfg`), built the
    way every mod builds one - registrations with a schema each, autosave on -
    and handed here with useConfigSet before the first loadAllConfigs. This
    module keeps what is autobind's own: the cross-file migrations and the
    load/save/reset entry points the commands and menus call.
]]
local configSet

function M.useConfigSet(set) configSet = set end

local function ensureSet()
    assert(configSet, 'autobind.core: no config set - the entry calls core.useConfigSet(cfg) first')
    return configSet
end

-- Kept as a no-op for call-site compatibility: clearing is now part of load(),
-- where it belongs (it must only run when the file exists, or the emptied table
-- is what gets written out as the initial config).
local function clearConfigs() end

--[[
    Config schema migrations (SPLIT_RP.md A2)

    Settings.configVersion records which migrations have run. Each one is
    one-shot and idempotent: re-running load (e.g. /loadall) re-checks the
    version and does nothing.

    v0 -> v1  The Settings grab-bag split. Feature toggles moved to Radio,
              Automation, AutoVest (frisk rules) and Faction (backup). cjc
              merges a file into its table key by key, so a user upgrading has
              their values sitting in settings.json under the OLD names; the
              deprecated keys are still declared in the entry purely so cjc
              loads them and this can copy them across. Once every install has
              run this, both the deprecated declarations and this migration can
              go.

    v1 -> v2  The debug on/off flag (enableDebugMessages) became a log
              level. An install that had it on gets debug, which is what it
              was seeing; one that had it off stays off.

    Runs AFTER load, so cjc has already captured the pristine defaults for
    reset() - a factory reset should return the defaults, not the values
    inherited from the old schema.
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

-- The registry itself, for callers that need one config rather than all of them
-- (M.configs():save('settings')).
local function configs()
    return ensureSet()
end

--[[
    Can the download manager do `method`?

    `downloads` is built in the entry from akacross.downloads, a SHARED file
    in lib/akacross. An install can end up holding a copy without the method
    (reported in the wild: "attempt to call method 'queueFetch' (a nil
    value)"), or with no manager at all, and calling it anyway throws out of
    the update check and every auto-fetch. So each entry point checks first,
    reports the problem once, and fails the way a failed download already
    fails: the caller's callback fires with no data on the next tick, and the
    path it already has for "the network said no" takes over.
]]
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

-- Fire `fn` on the next tick: a real download never completes inside the
-- call that queued it, and callers set their "checking..." state after it.
local function later(fn, ...)
    local args = {...}
    if lua_thread and lua_thread.create then
        lua_thread.create(function() fn(unpack(args)) end)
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

-- A texture is usable when EITHER its DDS variant or its PNG exists (the
-- loader prefers the DDS).
-- Only the skins atlas now: the map sets moved out with the `fastmap` mod,
-- along with resource/autobind/sa_map*. Leaving them here would have autobind
-- re-download 39 MB it no longer draws.
-- `asset` is the DDS's manifest path, the same one autobind.lua's ASSETS and
-- textureAssets name.
local imageSets = {
    { name = "Skins", flag = "skins", dds = "skinsDds", png = "skins", asset = "autobind/sa_skins.dds" }
}

--[[
    THE INSTALLED RELEASE'S MANIFEST (lib/<mod>/manifest.lua), which is what
    says which ASSETS this build draws with and what they should hash to. A
    working copy has none; everything below then falls back to the old
    "download it when it is missing" behaviour.
]]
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

--[[
    Bring the release's assets into resource/. A hash that does not match means
    the published asset CHANGED, so it is fetched again - the case the
    fetch-only-when-missing rule could never see. `only` fetches one asset
    (the lazy skin atlas, when the Skins window first asks for it).

    cb(ok, message, count). Returns false when there is no manifest to work
    from, so the caller can fall back.
]]
local function syncAssets(only, cb)
    local m = releaseManifest()
    local okDeps, depsM = pcall(require, 'akacross.deps')
    if not (m and okDeps and type(depsM) == 'table' and depsM.syncAssets) then return false end
    return depsM.syncAssets({
        manifest = m,
        workDir = workingDir,
        resourceDir = Paths.resource,
        only = only,
        -- one callback carries both progress and trouble; only the trouble
        -- is worth a warning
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

--[[
    A LAZY ASSET THAT IS PRESENT BUT OUT OF DATE. The texture loader fetches
    only while a texture is not ready, and ready used to mean "the file
    exists" - so an install holding an older atlas loaded it, drew the old
    layout into the new Skins grid, and never fetched the republished one.

    So an asset whose hash does not match the release is held back until one
    fetch of it has been tried this session. That fetch either replaces it
    (the download is verified against the same hash) or fails, and after a
    failure the old file is still better than no texture at all. The check is
    the manifest's own plan, so it hashes through deps' size+mtime cache: the
    atlas is read whole only when it actually changed.
]]
local staleAssets, fetchTried = {}, {}

local function assetIsStale(path)
    local m = path and releaseManifest()
    local okDeps, depsM = pcall(require, 'akacross.deps')
    if not (m and okDeps and type(depsM) == 'table' and depsM.planAssets) then return false end
    local row = depsM.planAssets(m, {workDir = workingDir, resourceDir = Paths.resource, only = path}).rows[1]
    return row ~= nil and row.action == 'update'
end

--- Whether the installed copy of a manifest asset is known not to be the
--- release's. The texture loader skips such a DDS when the PNG is there.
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

--- The lazy fetch for one asset. Marked tried BEFORE checkImageFiles runs
--- again, success or not, so a failed download cannot re-trigger every frame.
local function fetchLazyAsset(path, cb)
    return syncAssets(path, function(ok, message, count)
        fetchTried[path] = true
        checkImageFiles()
        if cb then cb(ok, message, count) end
    end)
end

local function downloadImageFiles()
    -- With a release manifest the assets are hashed, so a REPUBLISHED atlas
    -- reaches installs that already hold the old one. The list below is the
    -- fallback for a working copy (no manifest) and for releases that predate
    -- the assets section.
    if syncAssets(nil, function() checkImageFiles() end) then
        checkImageFiles()
        return
    end

    -- DDS preferred (replace=false: only missing files download, so this
    -- also backfills DDS on installs that already have the PNGs). On a DDS
    -- failure the PNG is fetched as a fallback.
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
    -- data is nil when the fetch fails (downloads 1.1.0 reports failures
    -- instead of silently never calling back)
    -- Skins and names: the current username's active profile, when it is a
    -- URL profile with auto-fetch on. Both validate the whole response before
    -- they replace anything (akacross.profiles).
    require('autobind.skins').autoFetch()
    require('autobind.names').autoFetch()
end

-- Wiring points (entry via core.*, commands/menus via their init-kept core
-- table). downloadFilesFromURL is internal-only and not exported.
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
