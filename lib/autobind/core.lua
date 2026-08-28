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

local M = { _VERSION = '0.3.5' }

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
local currentContent = {
    version = "N/A",
    lastversion = "N/A",
    updatedBy = "N/A",
    date = string.format("%02d/%02d/%02d", os.date("%m"), os.date("%d"), os.date("%Y")),
    time = string.format("%02d:%02d", os.date("%H"), os.date("%M")),
    commitURL = "N/A"
}

function M.getUpdateStatus() return updateStatus end
function M.getCurrentContent() return currentContent end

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
        log = function(msg)
            if debugMessage then debugMessage(msg, true, true) else print(msg) end
        end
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
    configSet:register('keybinds', Keybinds, {clear = function(t, raw)
        for key in pairs(t) do
            if type(t[key]) == "table" and mentions(raw, key) then
                t[key].Keys = {}
                t[key].Types = {}
            end
        end
    end})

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

    Runs AFTER load, so cjc has already captured the pristine defaults for
    reset() - a factory reset should return the defaults, not the values
    inherited from the old schema.
]]
local CONFIG_VERSION = 1

local function migrateConfigs()
    if not Settings.configVersion then return false end
    if Settings.configVersion[0] >= CONFIG_VERSION then return false end

    local moved = {
        {Radio,      {'noRadio', 'favoriteRadio', 'AllowPlayerRadio', 'HZRadio', 'LoginMusic'}},
        {Automation, {'autoFind', 'autoFarm', 'autoPicklockOnFail', 'autoPicklockOnSuccess', 'autoRepair'}},
        {AutoVest,   {'mustTargetToFrisk', 'mustAimToFrisk', 'friskOnlyInjured'}},
        {Faction,    {'callSecondaryBackup'}},
    }

    local copied = 0
    for _, entry in ipairs(moved) do
        local dest, keys = entry[1], entry[2]
        for _, key in ipairs(keys) do
            if dest and dest[key] ~= nil and Settings[key] ~= nil then
                local okCopy = pcall(function() dest[key][0] = Settings[key][0] end)
                if okCopy then copied = copied + 1 end
            end
        end
    end

    Settings.configVersion[0] = CONFIG_VERSION
    ensureSet():save()

    if debugMessage then
        debugMessage(("config: migrated %d settings to their feature configs (schema v%d)")
            :format(copied, CONFIG_VERSION), true, true)
    end
    return true
end

local function loadAllConfigs()
    ensureSet():load()
    migrateConfigs()
end

local function saveAllConfigs()
    ensureSet():save()
end

local function resetAllConfigs()
    ensureSet():reset()
end

-- The registry itself, for callers that need one config rather than all of them
-- (M.configs():save('settings')).
local function configs()
    return ensureSet()
end

local function downloadFilesFromURL(urls, progress, callback)
    local function onComplete(downloadsFinished, fileData)
        callback(downloadsFinished, fileData)
    end

    local function onProgress(progressData, file)

        if progressData then
            print(string.format("ID: %s [File] Downloading '%s': %.2f%% - Total: %.2f - Downloaded: %.2f - Overall: %.2f", progressData.identifier, file.url, progressData.fileProgress, progressData.total, progressData.downloaded, progressData.overallProgress))
        end

        if file then
            print(file.url, file.index, file.path, file.replace)
        end

    end

    downloads:queueDownloads(urls, onComplete, progress and onProgress or nil)
end

local function fetchJsonDataDirectlyFromURL(url, callback)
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
local imageSets = {
    { name = "Skins", flag = "skins", dds = "skinsDds", png = "skins" }
}

local function checkImageFiles()
    local firstMissing = nil
    for _, set in ipairs(imageSets) do
        if (set.dds and doesFileExist(Files[set.dds])) or doesFileExist(Files[set.png]) then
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

local function downloadImageFiles()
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
                print("Failed to download " .. failed .. " file")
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
    if AutoVest.autoFetchSkins[0] then
        fetchJsonDataDirectlyFromURL(_str(AutoVest.skinsUrl), function(data)
            if type(data) ~= "table" then return end
            for _, skinId in ipairs(data) do
                AutoVest.skins[tostring(skinId)] = true
            end
        end)
    end

    if AutoVest.autoFetchNames[0] then
        fetchJsonDataDirectlyFromURL(_str(AutoVest.namesUrl), function(data)
            if type(data) ~= "table" then return end
            for _, name in ipairs(data) do
                AutoVest.names[tostring(name)] = true
            end
        end)
    end
end

local function isValidManifest(data)
    return type(data) == "table" and type(data.version) == "string" and type(data.lastversion) == "string"
end

local function applyUpdateStatus(data)
    local compareNew = compareVersions(data.version, scriptVersion)
    local compareOld = compareVersions(data.lastversion, scriptVersion)
    if compareNew == 0 or compareNew == -1 then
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

local function failedUpdateStatus()
    updateStatus = "failed"
    currentContent = {
        version = "N/A",
        lastversion = "N/A",
        updatedBy = "N/A",
        date = string.format("%02d/%02d/%02d", os.date("%m"), os.date("%d"), os.date("%Y")),
        time = string.format("%02d:%02d", os.date("%H"), os.date("%M")),
        commitURL = "N/A"
    }
end

-- Channel-aware update check. The main/beta choice is made HERE, from both
-- release manifests: beta is used only when the user opted in
-- (Settings.fetchBeta) AND beta actually advertises something newer than
-- main - so beta users automatically come back to main once main catches
-- up, and a stale branch file can never strand anyone. On a transient
-- fetch failure the current channel is kept (no switching on guesses).
-- alpha/dev users are power users: their own manifest only, never switched.
local function updateCheck(callback)
    local current = M.getBranchFile()
    updateStatus = "checking" -- immediate UI feedback while manifests fetch

    if current ~= "main" and current ~= "beta" then
        fetchJsonDataDirectlyFromURL(Urls.update, function(data)
            if isValidManifest(data) then
                applyUpdateStatus(data)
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
local function updateScript()
    Settings.updateInProgress[0] = true
    copy(Settings.lastVersion, scriptVersion)

    local manifest = currentContent or {}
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
M.downloadImageFiles = downloadImageFiles
M.checkAutoFetches = checkAutoFetches
M.updateCheck = updateCheck
M.updateScript = updateScript

return M
