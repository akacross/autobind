--[[
    autobind.core — shared context and the config load/save/reset layer.
    Loaded with require() into the same Lua state as the main script.

    The entry script owns Paths/Files/Urls (its dependency bootstrap needs
    them before any module can load); it hands them to this module once via
    M.setup. Other modules read them from here (core.Paths, core.Files, ...).

    Transitional layout: the config functions are still defined as globals
    so existing call sites keep working; mirrored on the module table.
]]

local M = { _VERSION = '0.1.0' }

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

function clearConfigs()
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

function loadAllConfigs()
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
end

function saveAllConfigs()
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
end

function resetAllConfigs()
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
end

function downloadFilesFromURL(urls, progress, callback)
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

function fetchJsonDataDirectlyFromURL(url, callback)
    local function onComplete(decodedData)
        callback(decodedData)
    end

    downloads:queueFetch(url, onComplete)
end

-- A texture is usable when EITHER its DDS variant or its PNG exists (the
-- loader prefers the DDS; mapIcons is PNG-only).
local imageSets = {
    { name = "Skins",     flag = "skins",    dds = "skinsDds", png = "skins" },
    { name = "Map",       flag = "map",      dds = "mapDds",   png = "map" },
    { name = "Map HD",    flag = "mapHD",    dds = "mapHDDds", png = "mapHD" },
    { name = "Map Icons", flag = "mapIcons",                   png = "mapIcons" }
}

function checkImageFiles()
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

function downloadImageFiles()
    -- DDS preferred (replace=false: only missing files download, so this
    -- also backfills DDS on installs that already have the PNGs); icons
    -- stay PNG. On a DDS failure the PNG is fetched as a fallback.
    local downloadList = {
        {name = "Skins", url = Urls.skinImageDds, path = Files.skinsDds, fallbackUrl = Urls.skinImage, fallbackPath = Files.skins, replace = false},
        {name = "Map", url = Urls.mapImageDds, path = Files.mapDds, fallbackUrl = Urls.mapImage, fallbackPath = Files.map, replace = false},
        {name = "Map HD", url = Urls.mapHDImageDds, path = Files.mapHDDds, fallbackUrl = Urls.mapHDImage, fallbackPath = Files.mapHD, replace = false},
        {name = "Map Icons", url = Urls.mapIcons, path = Files.mapIcons, replace = false}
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

function checkAutoFetches()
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
-- main — so beta users automatically come back to main once main catches
-- up, and a stale branch file can never strand anyone. On a transient
-- fetch failure the current channel is kept (no switching on guesses).
-- alpha/dev users are power users: their own manifest only, never switched.
function updateCheck(callback)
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

function updateScript()
    Settings.updateInProgress[0] = true
    copy(Settings.lastVersion, scriptVersion)

    downloadFilesFromURL({{url = Urls.script, path = Files.script, replace = true}}, true, function(success)
        if success then
            safeThread("thread:core:1", function()
                formattedAddChatMessage("Update downloaded successfully! Validating correct version before you can reload.")

                wait(1000)

                local okRemove, resultRemove = pcall(os.remove, scriptPath)
                if not okRemove then
                    logToFile("Error removing file: " .. resultRemove, "error")
                    return
                end

                local okMove, resultMove = os.rename(Files.script, scriptPath)
                if not okMove then
                    logToFile("Error moving file: " .. resultMove, "error")
                    return
                end

                wait(1000)

                -- io.open returns (file, err), not (ok, result): the old code
                -- indexed nil on SUCCESS and crashed the update thread here
                local file, openErr = io.open(scriptPath, "r")
                if not file then
                    logToFile("Error opening file: " .. tostring(openErr), "error")
                    return
                end

                local content = file:read("*a")
                file:close()

                if content then
                    if autoReboot_Script[0] then
                        script.load(workingDir .. "\\AutoReboot.lua")
                    end

                    if currentContent and content:find(currentContent.version) then
                        formattedAddChatMessage(string.format("Update has been validated! Please type '/%s reload' to finish the update.", shortName))
                    else
                        formattedAddChatMessage("Update was not validated! Please try again later.")
                    end
                end
                return
            end)
        else
            formattedAddChatMessage("Update download failed! Please try again later.")
            Settings.updateInProgress[0] = false
        end
    end)
end

-- Transitional module-table mirrors of the globals defined above.
M.clearConfigs = clearConfigs
M.loadAllConfigs = loadAllConfigs
M.saveAllConfigs = saveAllConfigs
M.resetAllConfigs = resetAllConfigs
M.downloadFilesFromURL = downloadFilesFromURL
M.fetchJsonDataDirectlyFromURL = fetchJsonDataDirectlyFromURL
M.checkImageFiles = checkImageFiles
M.downloadImageFiles = downloadImageFiles
M.checkAutoFetches = checkAutoFetches
M.updateCheck = updateCheck
M.updateScript = updateScript

return M
