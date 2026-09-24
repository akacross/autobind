--[[
    autobind.core - shared context and the config load/save/reset layer.
    Loaded with require() into the same Lua state as the main script.

    The entry script owns Paths/Files/Urls (its dependency bootstrap needs
    them before any module can load); it hands them to this module once via
    M.setup. Other modules read them from here (core.Paths, core.Files, ...).

    De-globalized: every function is module-local and exported on M (the
    entry uses core.*, commands/menus keep the core table their init
    receives). This module owns the update-check state -
    updateStatus/currentContent are module-local, read through
    M.getUpdateStatus()/M.getCurrentContent() (they are REASSIGNED here,
    so consumers must not hold a stale binding).
]]

local M = { _VERSION = '0.4.5' }

local logM = require('akacross.log')
local logConfig = logM.scope('config')
local logAssets = logM.scope('assets')

-- entry-script context, injected once via M.setup
local Paths, Files, Urls
local scriptPath, scriptVersion, shortName, workingDir
local updateFiles, validateFile, installFile

function M.setup(ctx)
    Paths, Files, Urls = ctx.Paths, ctx.Files, ctx.Urls
    scriptPath, scriptVersion = ctx.scriptPath, ctx.scriptVersion
    shortName, workingDir = ctx.shortName, ctx.workingDir
    updateFiles = ctx.updateFiles or {}   -- lib-relative paths of self-owned code (fallback file set for updates)
    validateFile = ctx.validateFile       -- 404-poison/parse validator from the entry bootstrap
    installFile = ctx.installFile         -- staged-file installer with copy fallback (Wine rename quirk)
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

-- update-check state (module-owned; co-moved from the entry's init block).
-- Reassigned by applyUpdateStatus/failedUpdateStatus below - read it
-- through the M.get* accessors, never a cached binding.
local updateStatus = "up_to_date"
-- No release is known until a check succeeds. The date and time used to
-- default to NOW, so a failed or never-run check showed a plausible
-- "published today" and the update button went live on it; "N/A" is what
-- hasRelease() keys on instead.
local function noRelease()
    return {
        version = "N/A",
        lastversion = "N/A",
        updatedBy = "N/A",
        date = "N/A",
        time = "N/A",
        commitURL = "N/A"
    }
end
local currentContent = noRelease()

function M.getUpdateStatus() return updateStatus end
function M.getCurrentContent() return currentContent end

--- True only when a check has found a release: a version string and a real
--- publish date (mm/dd/yy). Read through M.getCurrentContent so a caller that
--- swaps the content (the update window's preview, a test) is honoured.
function M.hasRelease()
    local content = M.getCurrentContent()
    local status = M.getUpdateStatus()
    return type(content) == "table" and status ~= "checking" and status ~= "failed"
        and type(content.version) == "string" and content.version ~= "N/A"
        and type(content.date) == "string" and content.date:find("^%d+/%d+/%d+$") ~= nil
end

--[[
    What an update (or with force, a reinstall) of the release in hand would
    do, for the update window to SHOW before anything runs. Cached per release
    table and force flag until the preview is reopened or checked again.
    Planning reads installed manifests and files; a timer here used to repeat
    that disk work for both button previews on the render thread every 2s.
    Installation always makes its own fresh plan in deps.installRelease.

    -> {kind = "none" | "manifest" | "legacy", plan = <deps plan>, files = {...}}
       kind "legacy": update.json predates the manifest, so an update
       re-downloads every path in `files`; `files` lists them.
]]
local releasePlanCache = {}
function M.invalidateReleasePlan()
    releasePlanCache = {}
end

function M.releasePlan(force)
    local content = M.getCurrentContent()
    local hasRelease = M.hasRelease()
    local downgrade = M.getUpdateStatus() == "ahead"
    local cacheKey = (force and "force" or "update") .. (downgrade and ":back" or "")
    local cached = releasePlanCache[cacheKey]
    if cached and cached.content == content and cached.hasRelease == hasRelease then
        return cached.report
    end

    local report = {kind = "none"}
    if hasRelease then
        if type(content.modules) == "table" then
            local okDeps, depsM = pcall(require, "akacross.deps")
            if okDeps and type(depsM) == "table" and depsM.planRelease then
                report.kind = "manifest"
                report.downgrade = downgrade
                report.plan = depsM.planRelease({
                    manifest = content.modules, mod = M.scriptName,
                    force = force, downgrade = downgrade,
                })
            end
        end
        if report.kind == "none" then
            report.kind = "legacy"
            report.files = type(content.files) == "table" and content.files or updateFiles
        end
    end
    releasePlanCache[cacheKey] = {content = content, hasRelease = hasRelease, report = report}
    return report
end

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
local claimsM
local claimsTried = false

local function ensureClaims()
    if claimsTried then return claimsM end
    claimsTried = true
    local ok, mod = pcall(require, 'akacross.claims')
    if ok and type(mod) == 'table' and mod.setup then
        claimsM = mod
        pcall(mod.setup, {script = M.scriptName})
    end
    return claimsM
end

local function claim(...)
    local c = ensureClaims()
    if c then pcall(c.claim, ...) end
end

local function owns(name)
    local c = ensureClaims()
    if not c then return true end
    local ok, result = pcall(c.owns, name)
    if not ok then return true end
    return result and true or false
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
local configM = require('akacross.config')
local hotkeysM = require('akacross.hotkeys')
local configSet

-- Clear hooks exist to stop an on-disk list merging into a populated in-memory
-- one. They receive the file's raw text and clear ONLY what that file will
-- restore: clearing blind wipes entries the file does not contain, and the
-- merge afterwards only restores what IS in it - so a keybind (or locker kit)
-- added as a default in a later version came back EMPTY on any install whose
-- config predates it. The old clearConfigs had that bug.
local function mentions(raw, key)
    return raw:find('"' .. tostring(key) .. '"', 1, true) ~= nil
end

--[[
    Registration is lazy rather than done in M.setup for two reasons: the entry
    defines the config tables AFTER it calls setup, and cjc snapshots each
    table's DEFAULTS on first load to implement reset - so registering a table
    that has already been mutated would bake the mutation in as its default
    permanently. loadAllConfigs is the first thing to touch them, and nothing
    has changed them by then.
]]
local function ensureSet()
    if configSet then return configSet end

    configSet = configM.open('autobind', {
        dir = Paths.settings,
        -- akacross.config only reports failures: a file it could not load,
        -- save or reset
        log = function(msg) logConfig.warn(msg) end
    })

    configSet:register('settings', Settings)
    configSet:register('radio', Radio)
    configSet:register('automation', Automation)
    configSet:register('family', Family)
    configSet:register('faction', Faction)
    configSet:register('autovest', AutoVest, {clear = function(t, raw)
        if mentions(raw, 'skins') then t.skins = {} end
        if mentions(raw, 'names') then t.names = {} end
    end})
    -- Per-username skin and name profiles (autobind.skins/names, both on
    -- akacross.profiles). `users` is keyed by
    -- nickname, so a stale in-memory user must not survive a load that no
    -- longer contains it.
    configSet:register('skinprofiles', SkinProfiles, {clear = function(t, raw)
        if mentions(raw, 'users') then t.users = {} end
    end})
    configSet:register('nameprofiles', NameProfiles, {clear = function(t, raw)
        if mentions(raw, 'users') then t.users = {} end
    end})
    configSet:register('elements', Elements)
    configSet:register('currentplayerinfo', CurrentPlayerInfo)
    configSet:register('windows', Windows)
    configSet:register('lockers', Lockers, {clear = function(t, raw)
        for key in pairs(t) do
            if type(t[key]) == "table" and mentions(raw, key) then
                for i = 1, 3 do
                    if mentions(raw, "Kit" .. i) then t[key]["Kit" .. i] = {} end
                end
                if mentions(raw, 'Locations') then t[key].Locations = {} end
            end
        end
    end})
    configSet:register('timeandweather', TimeAndWeather)
    configSet:register('keybinds', Keybinds, {clear = hotkeysM.clearSaved})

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
    if not (m and okDeps and type(depsM) == 'table' and depsM.ensureAssets) then return false end
    depsM.ensureAssets(m, {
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
    return true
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

local function isValidManifest(data)
    return type(data) == "table" and type(data.version) == "string" and type(data.lastversion) == "string"
end

--[[
    "AHEAD": the installed build is NEWER than the channel's release.

    Two ways to get there, and both used to read as "up to date" with a live
    Update button that would quietly install an older entry over newer modules:
    a development copy (this repo IS the game folder), and a beta user who
    turns Beta off - the check then answers with main, which is behind.

    The window treats it as a downgrade, which is opt-in and pins this mod's
    own files to the older release (deps.pinOwnFiles).
]]
local function applyUpdateStatus(data)
    local compareNew = compareVersions(data.version, scriptVersion)
    local compareOld = compareVersions(data.lastversion, scriptVersion)
    if compareNew == -1 then
        updateStatus = "ahead"
    elseif compareNew == 0 then
        updateStatus = "up_to_date"
    elseif compareNew == 1 and compareOld ~= 1 then
        updateStatus = "new_version"
    elseif compareNew == 1 and compareOld == 1 and Settings.fetchBeta[0] then
        updateStatus = "beta_version"
    elseif compareOld == 1 then
        updateStatus = "outdated"
    end
    currentContent = data
end

--[[
    Which branches advertise the installed version, from the last check. It is
    what separates "a beta build with Beta switched off" (beta publishes it)
    from "a development build" (nobody does) - and a development build should
    not be asked for a manifest it can never have, so it records itself in the
    sync state, which is the same guard deps.sync reads.
]]
local channelVersions = {}

local function markChannels()
    local kind = M.releaseKind()
    local okDeps, depsM = pcall(require, "akacross.deps")
    if not (okDeps and type(depsM) == "table" and depsM.readSyncState) then return end
    local ok, state = pcall(depsM.readSyncState, workingDir)
    if not ok or type(state) ~= "table" then return end
    local key = "manifest:" .. tostring(M.scriptName)
    local want = (kind == "development") and scriptVersion or nil
    if state[key] ~= want then
        state[key] = want
        pcall(depsM.writeSyncState, state, workingDir)
    end
end

--- "release" (a branch publishes exactly this version), "beta_build" (only
--- beta does), "development" (neither) or "unknown" (no successful check yet).
function M.releaseKind()
    local main, beta = channelVersions.main, channelVersions.beta
    if not (main or beta) then return "unknown" end
    if main and compareVersions(main, scriptVersion) == 0 then return "release" end
    if beta and compareVersions(beta, scriptVersion) == 0 then return "beta_build" end
    if beta and compareVersions(scriptVersion, beta) == 1 then return "development" end
    if not beta and main and compareVersions(scriptVersion, main) == 1 then return "development" end
    return "release"
end

function M.channelVersions() return channelVersions end

--[[
    INTEGRITY: is the code running the code that was published?

    The release manifest carries a sha256 for every file it ships and for the
    entry (akacross.deps TIER 2, b58), and the update window already reports a
    file whose version matches the release but whose bytes do not as `modified`
    and leaves it alone. This asks the same question about the WHOLE install,
    once, so the rest of the script can act on the answer - errors.lua holds
    remote reports back rather than attributing someone's local edit to a
    published build.

    THE PREDICATE IS THE LOCAL MANIFEST, NOT releaseKind(). releaseKind needs a
    successful update check, so it is "unknown" offline and until the check
    lands - useless to anything that has to decide early. lib/autobind/
    manifest.lua ships WITH a release and records the version it was generated
    for, so `manifest.version == scriptVersion` already means "this is a
    published build, and here is what it is supposed to contain". A working
    copy has no manifest for its version (deps.sync is what notices) and is
    therefore `unverified` - exempt, which is the right answer for a build
    nobody published.

    A SHARED LIBRARY AT A DIFFERENT VERSION IS NOT MODIFIED. lib/akacross/* is
    shared with hud, fastmap, driving, wanted, vstorage and reports, and any of
    them may legitimately have installed a NEWER copy - that is what the
    version ranges are for. Only a file whose version is exactly what the
    manifest names, with different bytes, counts. That is deps.plan's own rule
    (deps.lua `action = 'modified'`), applied here to the whole set.

    Computed once per session and cached: file hashes are cached against size
    and mtime in config/akacross/hashes.lua, so this is a stat per file after
    the first launch. Nothing recomputes it if a file changes mid-session -
    an install that edits itself while running is not a case worth paying for
    every frame.
]]
local integrityResult
local INTEGRITY_UNVERIFIED = {state = "unverified", own = {}, runtime = {}, reason = "no manifest for this version"}

--- `own` is autobind's own code (the entry and lib/autobind/*), `runtime` the
--- shared lib/akacross/* libraries: they are different arguments, so they are
--- counted separately rather than summed into one number.
local function classify(path)
    return path:match("^akacross/") and "runtime" or "own"
end

local function computeIntegrity()
    local okDeps, depsM = pcall(require, "akacross.deps")
    if not (okDeps and type(depsM) == "table" and depsM.loadManifest and depsM.fileHash) then
        return {state = "unverified", own = {}, runtime = {}, reason = "akacross.deps is too old to verify"}
    end

    local manifestPath = workingDir .. "\\lib\\" .. M.scriptName .. "\\manifest.lua"
    local manifest = depsM.loadManifest(manifestPath)
    if not manifest or manifest.version ~= scriptVersion then
        return INTEGRITY_UNVERIFIED
    end

    local result = {state = "clean", own = {}, runtime = {}, version = manifest.version}

    -- the entry. It is the file this check lives in, so verifying it proves
    -- only that nobody edited it CARELESSLY - see the note on errors.lua.
    if manifest.entrySha256 then
        local actual = depsM.fileHash(scriptPath, workingDir)
        if actual and actual ~= manifest.entrySha256 then
            table.insert(result.own, M.scriptName .. ".lua")
        end
    end

    local libDir = workingDir .. "\\lib\\"
    for path, spec in pairs(manifest.files or {}) do
        if spec.sha256 then
            local file = libDir .. path:gsub("/", "\\")
            local meta = depsM.fileMeta(file)
            -- version differs: another mod installed a newer copy, or this one
            -- is older than the release and deps will repair it. Not an edit.
            if meta and (not spec.version or meta.version == spec.version) then
                local actual = depsM.fileHash(file, workingDir)
                if actual and actual ~= spec.sha256 then
                    table.insert(result[classify(path)], "lib/" .. path)
                end
            end
        end
    end
    pcall(depsM.flushHashCache)

    table.sort(result.own)
    table.sort(result.runtime)
    if #result.own > 0 or #result.runtime > 0 then result.state = "modified" end
    return result
end

--[[
    {state = "unverified" | "clean" | "modified", own = {paths}, runtime =
    {paths}, version, reason}. Never throws: a verifier that faults must not
    take the script with it, and "unverified" is the safe answer - it is what
    every working copy reports anyway.
]]
function M.integrity()
    if not integrityResult then
        local ok, result = pcall(computeIntegrity)
        integrityResult = (ok and type(result) == "table") and result or INTEGRITY_UNVERIFIED
    end
    return integrityResult
end

--- One line for a UI or a log: "verified", "3 file(s) modified" and so on.
function M.integritySummary()
    local r = M.integrity()
    if r.state == "unverified" then return "not verified (" .. (r.reason or "working copy") .. ")" end
    if r.state == "clean" then return "verified against the release" end
    local parts = {}
    if #r.own > 0 then parts[#parts + 1] = ("%d of autobind's own"):format(#r.own) end
    if #r.runtime > 0 then parts[#parts + 1] = ("%d shared akacross"):format(#r.runtime) end
    return ("edited locally: %s"):format(table.concat(parts, ", "))
end

local function failedUpdateStatus()
    updateStatus = "failed"
    currentContent = noRelease()
end

-- Channel-aware update check. The main/beta choice is made HERE, from both
-- release manifests: beta is used only when the user opted in
-- (Settings.fetchBeta) AND beta actually advertises something newer than
-- main - so beta users automatically come back to main once main catches
-- up, and a stale branch file can never strand anyone. On a transient
-- fetch failure the current channel is kept (no switching on guesses).
-- alpha/dev users are power users: their own manifest only, never switched.
local function updateCheck(callback)
    M.invalidateReleasePlan()
    local current = M.getBranchFile()
    updateStatus = "checking" -- immediate UI feedback while manifests fetch

    if current ~= "main" and current ~= "beta" then
        fetchJsonDataDirectlyFromURL(Urls.update, function(data)
            if isValidManifest(data) then
                channelVersions = {[current] = data.version}
                applyUpdateStatus(data)
                markChannels()
            else
                failedUpdateStatus()
            end
            if callback then callback() end
        end)
        return
    end

    local manifests = {}
    local pending = 2
    local function finish()
        channelVersions = {
            main = manifests.main and manifests.main.version or nil,
            beta = manifests.beta and manifests.beta.version or nil,
        }
        local target, manifest
        local mainManifest, betaManifest = manifests.main, manifests.beta

        if mainManifest and betaManifest then
            -- opted-in users take beta on a TIE as well (>=): enabling the
            -- Beta button must actually put you on the beta channel even
            -- while the branches are level. Main wins only when it is
            -- strictly newer (stale/abandoned beta, hotfix on main).
            if Settings.fetchBeta[0] and compareVersions(betaManifest.version, mainManifest.version) >= 0 then
                target, manifest = "beta", betaManifest
            else
                target, manifest = "main", mainManifest
            end
        elseif manifests[current] then
            -- the other branch's manifest didn't arrive: stay put
            target, manifest = current, manifests[current]
        end

        if not manifest then
            failedUpdateStatus()
            if callback then callback() end
            return
        end

        if target ~= current then
            M.setBranch(target)
            formattedAddChatMessage(target == "beta"
                and "Update channel switched to beta."
                or "Update channel switched to main (main is ahead of beta or beta updates are off).")
        end

        applyUpdateStatus(manifest)
        markChannels()
        if callback then callback() end
    end

    for _, branch in ipairs({"main", "beta"}) do
        fetchJsonDataDirectlyFromURL(M.getBranchUrl(branch) .. "update.json", function(data)
            if isValidManifest(data) then
                manifests[branch] = data
            end
            pending = pending - 1
            if pending == 0 then finish() end
        end)
    end
end

-- Staged, validated, all-or-nothing update of the WHOLE release set - the
-- entry plus every module/lib file the release ships. The file list comes
-- from the release manifest (update.json `files`, lib-relative paths) so a
-- new version can add files this entry doesn't know about; without it the
-- entry's own module+akacross set (ctx.updateFiles) is used. Everything
-- downloads to staging (.new), everything validates BEFORE anything
-- installs, and the entry swap happens LAST as the commit point - a failed
-- or 404-poisoned download leaves the current install untouched, and a new
-- entry can never land next to stale modules.
--[[
    WITH A RELEASE MANIFEST (update.json `modules`, b57+) the update goes
    through akacross.deps.installRelease instead: it resolves the new release's
    requirements against every OTHER installed mod, refuses when one of them
    would break (naming it), and downloads only the libraries that are missing,
    stale or incompatible - rather than overwriting every file in `files`,
    which could hand an older sibling mod a library it cannot use. The `files`
    path below stays for release branches published before the manifest.
]]
local function updateWithManifest(release, force)
    local okDeps, depsM = pcall(require, 'akacross.deps')
    if not (okDeps and type(depsM) == 'table' and depsM.installRelease) then return false end

    formattedAddChatMessage(force
        and ("Reinstalling %s..."):format(release.version)
        or ("Downloading %s and the libraries it needs..."):format(release.version))
    depsM.installRelease({
        manifest = release,
        force = force,
        downgrade = M.getUpdateStatus() == "ahead",
        mod = M.scriptName,
        scriptPath = scriptPath,
        log = function(msg) logToFile("update: " .. tostring(msg), "info") end,
        -- persisted only once every file has downloaded and validated
        beforeInstall = function()
            Settings.updateInProgress[0] = true
            setBuffer(Settings.lastVersion, scriptVersion)
            Settings()
        end,
    }, function(ok, message, count)
        if not ok then
            Settings.updateInProgress[0] = false
            logToFile("Update aborted: " .. tostring(message), "error")
            formattedAddChatMessage("Update failed - nothing was changed: " .. tostring(message))
            return
        end
        if autoReboot_Script[0] then
            script.load(workingDir .. "\\AutoReboot.lua")
        end
        formattedAddChatMessage(string.format("Update has been validated (%d files)! Please type '/%s reload' to finish the update.", count or 0, shortName))
    end)
    return true
end

local function updateScript(force)
    if not M.hasRelease() then
        formattedAddChatMessage("No release information yet - check for updates first.")
        return
    end
    local manifest = currentContent or {}
    if type(manifest.modules) == "table" and updateWithManifest(manifest.modules, force) then
        return
    end
    -- A release without a manifest: the path below already re-downloads every
    -- listed file, so an update and a reinstall are the same thing here.

    Settings.updateInProgress[0] = true
    setBuffer(Settings.lastVersion, scriptVersion)

    local fileList = type(manifest.files) == "table" and manifest.files or updateFiles

    local downloadList = {}
    for _, relPath in ipairs(fileList) do
        -- manifest data is remote input: allow only plain lib-relative paths
        if type(relPath) == "string" and not relPath:find("%.%.") and not relPath:find("^[\\/]") then
            local target = Paths.libraries .. relPath:gsub("/", "\\")
            local folder = target:match("^(.*)[\\/].+$")
            if folder then createDirectory(folder) end
            table.insert(downloadList, {url = Urls.libraries .. relPath, path = target .. ".new", replace = true, target = target})
        end
    end
    -- entry last: its swap is the commit point of the whole update
    table.insert(downloadList, {url = Urls.script, path = Files.script, replace = true, target = scriptPath})

    local function discardStaging()
        for _, entry in ipairs(downloadList) do
            os.remove(entry.path)
        end
    end

    downloadFilesFromURL(downloadList, true, function(success)
        if not success then
            discardStaging()
            formattedAddChatMessage("Update download failed! Please try again later.")
            Settings.updateInProgress[0] = false
            return
        end

        safeThread("thread:core:1", function()
            formattedAddChatMessage(string.format("Update downloaded (%d files). Validating before install...", #downloadList))

            wait(1000)

            -- Phase 1: validate the ENTIRE set before touching the install
            for _, entry in ipairs(downloadList) do
                local okFile, why = true, nil
                if validateFile then
                    okFile, why = validateFile(entry.path)
                end
                if okFile and entry.target == scriptPath then
                    -- the new entry must also carry the advertised version
                    local file = io.open(entry.path, "r")
                    local content = file and file:read("*a")
                    if file then file:close() end
                    if not (content and manifest.version and content:find(manifest.version, 1, true)) then
                        okFile, why = false, "version mismatch"
                    end
                end
                if not okFile then
                    discardStaging()
                    logToFile(string.format("Update aborted: %s failed validation (%s)", entry.target, tostring(why)), "error")
                    formattedAddChatMessage("Update failed validation - nothing was changed. Please try again later.")
                    Settings.updateInProgress[0] = false
                    return
                end
            end

            -- Phase 2: install libs/modules first, entry last (commit point)
            for _, entry in ipairs(downloadList) do
                local okMove
                if installFile then
                    okMove = installFile(entry.path, entry.target)
                else
                    os.remove(entry.target)
                    okMove = os.rename(entry.path, entry.target)
                end
                if not okMove then
                    -- installFile already fell back to a byte copy; if even
                    -- that failed, stop before the entry swap so the running
                    -- version stays the installed one, and log the point
                    discardStaging()
                    logToFile(string.format("Update aborted mid-install: could not install %s - entry NOT swapped, rerun the update", entry.target), "error")
                    formattedAddChatMessage("Update could not be installed completely! Please run the update again.")
                    Settings.updateInProgress[0] = false
                    return
                end
            end

            if autoReboot_Script[0] then
                script.load(workingDir .. "\\AutoReboot.lua")
            end

            formattedAddChatMessage(string.format("Update has been validated! Please type '/%s reload' to finish the update.", shortName))
        end)
    end)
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
M.updateCheck = updateCheck
M.updateScript = updateScript
--- Reinstall the release in hand: the entry plus this mod's own files that the
--- release still ships compatibly (see deps.plan `force`).
M.reinstallScript = function() return updateScript(true) end

return M
