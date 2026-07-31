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

local M = { _VERSION = '0.3.1' }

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

local function clearConfigs()
    if doesFileExist(Files.autovest) then
        AutoVest.skins = {}
        AutoVest.names = {}
    end
    
    if doesFileExist(Files.lockers) then
        for key in pairs(Lockers) do
            if type(Lockers[key]) == "table" then
                for i = 1, 3 do
                    Lockers[key]["Kit" .. i] = {}
                end
                Lockers[key].Locations = {}
            end
        end
    end
    
    if doesFileExist(Files.wanted) then
        Wanted.List = {}
    end
    
    if doesFileExist(Files.charges) then
        Charges.List = {}
    end
    
    if doesFileExist(Files.keybinds) then
        for key in pairs(Keybinds) do
            if type(Keybinds[key]) == "table" then
                Keybinds[key].Keys = {}
                Keybinds[key].Types = {}
            end
        end
    end
end

local function loadAllConfigs()
    cjc.load(Files.settings, Settings)
    cjc.load(Files.family, Family)
    cjc.load(Files.faction, Faction)
    cjc.load(Files.autovest, AutoVest)
    cjc.load(Files.elements, Elements)
    cjc.load(Files.currentplayerinfo, CurrentPlayerInfo)
    cjc.load(Files.windows, Windows)
    cjc.load(Files.lockers, Lockers)
    cjc.load(Files.vehiclestorage, VehicleStorage)
    cjc.load(Files.timeandweather, TimeAndWeather)
    cjc.load(Files.wanted, Wanted)
    cjc.load(Files.charges, Charges)
    cjc.load(Files.fastmap, FastMap)
    cjc.load(Files.keybinds, Keybinds)
    cjc.load(Files.camera, Camera)
end

local function saveAllConfigs()
    Settings()
    Family()
    Faction()
    AutoVest()
    Elements()
    CurrentPlayerInfo()
    Windows()
    Lockers()
    VehicleStorage()
    TimeAndWeather()
    Wanted()
    Charges()
    FastMap()
    Keybinds()
    Camera()
end

local function resetAllConfigs()
    Settings("reset")
    Family("reset")
    Faction("reset")
    AutoVest("reset")
    Elements("reset")
    CurrentPlayerInfo("reset")
    Windows("reset")
    Lockers("reset")
    VehicleStorage("reset")
    TimeAndWeather("reset")
    Wanted("reset")
    Charges("reset")
    FastMap("reset")
    Keybinds("reset")
    Camera("reset")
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
local imageSets = {
    { name = "Skins",     flag = "skins",    dds = "skinsDds",    png = "skins" },
    { name = "Map",       flag = "map",      dds = "mapDds",      png = "map" },
    { name = "Map HD",    flag = "mapHD",    dds = "mapHDDds",    png = "mapHD" },
    { name = "Map Icons", flag = "mapIcons", dds = "mapIconsDds", png = "mapIcons" }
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
        {name = "Map", url = Urls.mapImageDds, path = Files.mapDds, fallbackUrl = Urls.mapImage, fallbackPath = Files.map, replace = false},
        {name = "Map HD", url = Urls.mapHDImageDds, path = Files.mapHDDds, fallbackUrl = Urls.mapHDImage, fallbackPath = Files.mapHD, replace = false},
        {name = "Map Icons", url = Urls.mapIconsDds, path = Files.mapIconsDds, fallbackUrl = Urls.mapIcons, fallbackPath = Files.mapIcons, replace = false}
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
