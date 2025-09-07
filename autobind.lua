script_name("autobind")
script_version("1.8.32b2")
script_authors("akacross")
script_url("https://gitlab.com/akacross/autobind/")
local resourceURL = "https://akacross.com/resource/"
local scriptPath = thisScript().path
local scriptName = thisScript().name
local scriptVersion = thisScript().version
local scriptDesc = thisScript().description
local scriptUrl = thisScript().url
local defaultBranch = "main"
local shortName = "ab"
local workingDir = getWorkingDirectory()

function writeTableStructure(t, indent)
    indent = indent or ""

    for k,v in pairs(t) do
        if type(v) == "table" then
            print(indent .. tostring(k))
            writeTableStructure(v, indent .. "  ")
        else
            print(indent .. tostring(k) .. " = " .. tostring(v))
        end
    end
end

function compareVersions(version1, version2)
    local letterWeights = {
        A = 1, B = 2, C = 3, D = 4, E = 5,
        a = 1, b = 2, c = 3, d = 4, e = 5,
        alpha = 1, beta = 2, rc = 3, p = 4, h = 5
    }

    local function parseVersion(version)
        local parts = {}
        for numPart, letterPart in version:gmatch("(%d+)(%a*)") do
            table.insert(parts, {num = tonumber(numPart), letter = letterPart:lower()})
        end
        return parts
    end

    local function getLetterWeight(letter)
        return letterWeights[letter] or 0
    end

    local v1 = parseVersion(version1)
    local v2 = parseVersion(version2)

    local maxLength = math.max(#v1, #v2)
    for i = 1, maxLength do
        local part1 = v1[i] or {num = 0, letter = ""}
        local part2 = v2[i] or {num = 0, letter = ""}
        
        if part1.num ~= part2.num then
            return (part1.num > part2.num) and 1 or -1
        end
        
        local weight1 = getLetterWeight(part1.letter)
        local weight2 = getLetterWeight(part2.letter)
        if weight1 ~= weight2 then
            return (weight1 > weight2) and 1 or -1
        end
    end
    return 0
end

function parseVersionString(version)
    local result = {
        major = nil,
        minor = nil,
        revision = nil,
        prerelease = nil,
        prereleaseType = nil,
        prereleaseNumber = nil
    }

    local main, pre = version:match("^(%d+%.%d+%.%d+)(.-)$")
    if main then
        local major, minor, revision = main:match("^(%d+)%.(%d+)%.(%d+)$")
        result.major = tonumber(major)
        result.minor = tonumber(minor)
        result.revision = tonumber(revision)
    end

    if pre and pre ~= "" then
        local typ, num = pre:match("([a-zA-Z]+)(%d*)")
        if typ then
            typ = typ:lower()
            local read      able = ({
                a = "alpha",
                alpha = "alpha",
                b = "beta",
                beta = "beta",
                rc = "release candidate",
                p = "patch",
                h = "hotfix"
            })[typ] or typ
            result.prereleaseType = readable
            result.prerelease = pre
            result.prereleaseNumber = tonumber(num) or nil
        else
            result.prerelease = pre
        end
    end
    return result
end

local Paths = {
    libraries = workingDir .. '\\lib\\',
    config = workingDir .. '\\config\\',
    resource = workingDir .. '\\resource\\',
    logs = workingDir .. '\\logs\\',
    windowsFonts = getFolderPath(0x14) .. '\\'
}

Paths.logsDir = Paths.logs .. scriptName .. '\\'
Paths.settings = Paths.config .. scriptName .. '\\'
Paths.skins = Paths.resource .. 'skins\\'
Paths.fonts = Paths.resource .. 'fonts\\'
Paths.maps = Paths.resource .. 'sa_map\\'
Paths.mapIcons = Paths.maps .. 'mapicons\\'

for _, path in pairs({Paths.libraries, Paths.config, Paths.resource, Paths.logs, Paths.logsDir, Paths.settings, Paths.skins, Paths.fonts, Paths.maps, Paths.mapIcons}) do
    createDirectory(path)
end

local Files = {
    script = Paths.settings .. scriptName .. '.lua',
    branch = Paths.settings .. "branch.txt",
    fawesome5 = Paths.fonts .. 'fa-solid-900.ttf',
    trebucbd = Paths.windowsFonts .. 'trebucbd.ttf',
    samsungSans = Paths.fonts .. 'SamsungSans-Medium.ttf'
}

local configFilesNames = {
    "settings", "family", "faction", "autovest", "elements", "currentplayer", "windows", "lockers", "vehiclestorage", 
    "timeandweather", "wanted", "charges", "fastmap", "keybinds"
}
for _, configName in ipairs(configFilesNames) do
    Files[configName] = Paths.settings .. configName .. ".json"
end

local currentBranches = {
    main = "main",
    beta = "beta",
    alpha = "alpha",
    dev = "dev"
}

local function setBranchFile(branch)
    if not currentBranches[branch] then
        return
    end
    io.open(Files.branch, "w"):write(branch):close()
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
    setBranchFile(currentBranches.main)
end

local function getBranchUrl(branch)
    if currentBranches[branch] then
        return string.format("%s-/raw/%s/", scriptUrl, branch)
    end
    return nil
end

local branchPrefix = getBranchUrl(getBranchFile())

local function setBranch(branch)
    branchPrefix = getBranchUrl(branch)
    setBranchFile(branch)
end

local Urls = {
    libraries = function() return branchPrefix .. "lib/" end,
    resource = function() return branchPrefix .. "resource/" end,
    script = function() return branchPrefix .. scriptName .. ".lua" end,
    update = function() return branchPrefix .. "update.json" end,
    skins = function() return branchPrefix .. "skins.json" end,
    names = function() return branchPrefix .. "names.json" end,
    charges = function() return branchPrefix .. "charges.json" end,
    skinsPath = resourceURL .. "sa_skins/",
    mapsPath = resourceURL .. "sa_map/",
    mapIconsPath = resourceURL .. "sa_map/mapicons/",
    scriptGitHub = scriptUrl
}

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
    {required = true, name = 'memory', var = 'mem', localFile = "memory.lua"},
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
    {required = true, name = "akacross.downloads", var = "downloadManager", localFile = "akacross/downloads.lua", version = "1.0.3"},
    {required = true, name = "akacross.colors", var = "colors", localFile = "akacross/colors.lua", version = "0.1.3"},
    {required = true, name = "akacross.imgui_funcs", var = "imgui_funcs", localFile = "akacross/imgui_funcs.lua", version = "0.1.6"}
}

local function downloadFiles(table, onCompleteCallback)
    local downloadsInProgress = 0
    local downloadsStarted = false
    local callbackCalled = false

    for _, file in ipairs(table) do
        local folderPath = file.path:match("^(.*)[\\/].+$")
        if folderPath and #folderPath > 0 then
            createDirectory(folderPath)
        end

        downloadsInProgress = downloadsInProgress + 1
        downloadsStarted = true
        downloadUrlToFile(file.url, file.path, function(id, status, p1, p2)
            if status == 6 then
                downloadsInProgress = downloadsInProgress - 1
            end

            if downloadsInProgress == 0 and onCompleteCallback and not callbackCalled then
                callbackCalled = true
                onCompleteCallback(downloadsStarted)
            end
        end)
    end

    if not downloadsStarted and onCompleteCallback and not callbackCalled then
        callbackCalled = true
        onCompleteCallback(downloadsStarted)
    end
end

local missingFiles = {}

local function checkAndDownloadDependencies(callback)
    for _, dep in ipairs(dependencies) do
        local filesMissing = false

        if dep.localFiles then
            for _, file in ipairs(dep.localFiles) do
                local fullPath = Paths.libraries .. file:gsub("/", "\\")
                if not doesFileExist(fullPath) then
                    filesMissing = true
                    table.insert(missingFiles, {
                        url = Urls.libraries() .. file,
                        path = fullPath
                    })
                end
            end
        elseif dep.localFile then
            local fullPath = Paths.libraries .. dep.localFile:gsub("/", "\\")
            if not doesFileExist(fullPath) then
                filesMissing = true
                table.insert(missingFiles, {
                    url = Urls.libraries() .. dep.localFile,
                    path = fullPath
                })
            end
        end
        
        if dep.resourceFile then
            local fullPath = Paths.resource .. dep.resourceFile:gsub("/", "\\")
            if not doesFileExist(fullPath) then
                filesMissing = true
                table.insert(missingFiles, {
                    url = Urls.resource() .. dep.resourceFile,
                    path = fullPath
                })
            end
        end

        if not filesMissing then
            if dep.import == nil then
                if dep.required then
                    local ok, mod = safeRequire(dep.name)
                    if not ok then
                        print("Missing dependency and no download info provided: " .. dep.name .. " (" .. mod .. ")")
                    end

                    if dep.version then
                        if compareVersions(mod._VERSION, dep.version) == -1 then
                            if dep.localFiles then
                                for _, file in ipairs(dep.localFiles) do
                                    local fullPath = Paths.libraries .. file:gsub("/", "\\")
                                    filesMissing = true
                                    table.insert(missingFiles, {
                                        url = Urls.libraries() .. file,
                                        path = fullPath
                                    })
                                end
                            elseif dep.localFile then
                                local fullPath = Paths.libraries .. dep.localFile:gsub("/", "\\")
                                filesMissing = true
                                table.insert(missingFiles, {
                                    url = Urls.libraries() .. dep.localFile,
                                    path = fullPath
                                })
                            end
                        end
                    end
                end
            end
        end
    end

    if #missingFiles > 0 then
        downloadFiles(missingFiles, function(downloadResult)
            if downloadResult then
                lua_thread.create(function()
                    wait(1000)
                    thisScript():reload()
                end)
            else
                print("Download failed. Please check your internet connection and try again.")
            end
        end)
    else
        callback()
    end
end

function main()
    while not isSampAvailable() do wait(100) end

    if #missingFiles > 0 then
        local missingFileText = #missingFiles == 1 and "file" or "files"
        sampAddChatMessage(("[%s] {FFFFFF}Some dependencies are missing, downloading now... (Missing: %d %s)"):format(shortName:upper(), #missingFiles, missingFileText), 0xBA4747) -- #BA4747
        for _, file in ipairs(missingFiles) do
            print(file.url)
            print(file.path)
        end
    end

    wait(-1)
end

local okScript, resultScript = pcall(checkAndDownloadDependencies, function()
statusMessages = {success = {}, failed = {}}

for _, dep in ipairs(dependencies) do
    if dep.required then
        local ok, mod = safeRequire(dep.name)
        if ok and dep.callback then
            local okCallback, callback = pcall(dep.callback, mod)
            if okCallback then
                -- Do nothing
            end
        end

        if ok then
            local depName = dep.name:gsub("^.-%.", "")
            table.insert(statusMessages.success, depName)
            _G[dep.var] = mod

            if dep.extras then
                for extraVar, extraField in pairs(dep.extras) do
                    _G[extraVar] = mod[extraField]
                end
            end
        else
            table.insert(statusMessages.failed, ("%s (%s)"):format(dep.name, mod))
        end
    end
    
    if dep.import then
        local ok, result = pcall(import, Paths.libraries .. dep.localFile)
        if ok and result then
            table.insert(statusMessages.success, dep.name)
            _G[dep.var] = result
        else
            table.insert(statusMessages.failed, ("%s (%s)"):format(dep.name, result))
        end
    end
end

print("Loaded modules: " .. table.concat(statusMessages.success, ", "))
if #statusMessages.failed > 0 then
    print("Failed to load modules: " .. table.concat(statusMessages.failed, ", "))
end

script_dependencies(table.unpack(statusMessages.success))

encoding.default = 'CP1251'
u8 = encoding.UTF8

function deepCopy(original)
    local copy = {}
    for k, v in pairs(original) do
        if type(v) == "table" then
            copy[k] = deepCopy(v)
        else
            copy[k] = v
        end
    end
    setmetatable(copy, getmetatable(original))
    return copy
end

function deepCopyCdata(original)
    local function cloneCdata(v)
        local okType, ctype = pcall(ffi.typeof, v)
        if not okType then return v end
        local tstr = tostring(ctype)

        if tstr:find("ImVec2", 1, true) then
            local okFields = pcall(function() return v.x, v.y end)
            if okFields then
                return imgui.ImVec2(v.x, v.y)
            end
            local okIdx = pcall(function() return v[0].x, v[0].y end)
            if okIdx then
                return imgui.ImVec2(v[0].x, v[0].y)
            end
            return imgui.ImVec2(0, 0)

        elseif tstr:find("ImVec4", 1, true) then
            local okFields = pcall(function() return v.x, v.y, v.z, v.w end)
            if okFields then
                return imgui.ImVec4(v.x, v.y, v.z, v.w)
            end
            local okIdx = pcall(function() return v[0].x, v[0].y, v[0].z, v[0].w end)
            if okIdx then
                return imgui.ImVec4(v[0].x, v[0].y, v[0].z, v[0].w)
            end
            return imgui.ImVec4(0, 0, 0, 0)
        end

        local okGeneric, cloned = pcall(function()
            local ct = ctype
            local obj = ffi.new(ct)
            ffi.copy(obj, v, ffi.sizeof(ct))
            return obj
        end)
        if okGeneric then
            return cloned
        end

        print("Unknown type: " .. tstr, tostring(v))

        return v
    end

    local copy = {}
    for k, v in pairs(original) do
        if type(v) == "table" then
            copy[k] = deepCopyCdata(v)
        elseif type(v) == "cdata" then
            copy[k] = cloneCdata(v)
        else
            copy[k] = v
        end
    end
    setmetatable(copy, getmetatable(original))
    return copy
end

function activeCheck(chat, dialog, scoreboard, console, pause)
	return (not chat or not sampIsChatInputActive()) and 
	       (not dialog or not sampIsDialogActive()) and 
	       (not scoreboard or not sampIsScoreboardOpen()) and 
	       (not console or not isSampfuncsConsoleActive()) and 
	       (not pause or not isPauseMenuActive())
end

function formatNumber(num)
    local isNegative = num < 0
    num = tostring(math.abs(num))

    local formatted = num:reverse():gsub("...","%0,",math.floor((#num-1)/3)):reverse()

    return isNegative and "-" .. formatted or formatted
end

function getDownKeys()
    local keyslist = nil
    local bool = false
    for k, v in pairs(vk) do
        if isKeyDown(v) then
            keyslist = v
            bool = true
        end
    end
    return keyslist, bool
end

PressTypes = {KeyDown = isKeyDown, KeyPressed = wasKeyPressed}
function keycheck(bind)
    local r = true

    if not bind.type then
        return false
    end

    if not bind.keys then
        return false
    end
    
    for i = 1, #bind.keys do
        r = r and PressTypes[bind.type[i]](bind.keys[i])
    end
    return r
end

function table.contains(tbl, value)
    for _, v in ipairs(tbl) do
        if v == value then
            return true
        end
    end
    return false
end

function toggleRadio(bool)
	mem.write(0x4EB9A0, bool and 0x8BE98B55 or 0x8B0004C2, 4, false)
end

function toggleSun(bool)
    if bool then
        local oldProtect = mem.unprotect(0x53C136, 5)
        mem.hex2bin("E865041C00", 0x53C136, 5)
        mem.protect(0x53C136, 5, oldProtect)
    else
        mem.fill(0x53C136, 0x90, 5, true)
    end
end

function reloadWeapon()
	if not sampIsCursorActive() and isPlayerPlaying(h) then
		writeMemory(getCharPointer(ped) + 1440 + readMemory(getCharPointer(ped) + 1816, 1, false) * 28 + 4, 4, 2, true)
	end
end

function findPlayer(target, includeLocalPlayer)
    if not target then return false end

    local result, playerId = sampGetPlayerIdByCharHandle(ped)
    if not result then
        return false
    end

    local targetId = tonumber(target)
    if targetId and (sampIsPlayerConnected(targetId) or (includeLocalPlayer and playerId == targetId)) then
        return true, targetId, sampGetPlayerNickname(targetId)
    end

    local escapedTarget = target:gsub("([^%w])", "%%%1")
    for i = 0, sampGetMaxPlayerId(false) do
        if sampIsPlayerConnected(i) or (includeLocalPlayer and playerId == i) then
            local name = sampGetPlayerNickname(i)
            if name:lower():find("^" .. escapedTarget:lower()) then
                return true, i, name
            end
        end
    end

    return false
end

function sampGetPlayerIdByNickname(nick)
	nick = tostring(nick)
	local _, myid = sampGetPlayerIdByCharHandle(ped)
	if nick == sampGetPlayerNickname(myid) then return myid end
	for i = 0, sampGetMaxPlayerId(false) do
		if sampIsPlayerConnected(i) and sampGetPlayerNickname(i) == nick then
			return i
		end
	end
    return -1
end

local subZones = {
    GAN1 = 'Grove Street', GAN2 = "Apartments", IWD1 = 'Freeway', IWD2 = 'Drug Den', IWD3A = 'Gas Station', IWD3B = 'Maximus Club',
    IWD4 = 'Ghetto Area', IWD5 = 'Pizza', LMEX1A = "South", LMEX1B = "North", ELS1A = "Crack Lab", ELS1B = "Pig Pen", ELS2 = "Apartments", 
    ELS3A = "The Court", ELS3C = "Alleyway", ELS4 = "Carwash", ELCO1 = "Unity Station", ELCO2 = "Apartments", LIND1A = "West", LIND2A = "South", LIND2B = "South", LIND3 = "East"
}

function getZoneName(x, y, z)
	return getGxtText(getNameOfZone(x, y, z))
end

function getSubZoneName(x, y, z)
    return subZones[getNameOfInfoZone(x, y, z)] or nil
end

function getVehicleName(modelId)
    return getGxtText(getNameOfVehicleModel(modelId))
end

function removeHexBrackets(text)
    return text:gsub("{%x+}", "")
end

function string:upperFirst()
    return (self:gsub("^%l", string.upper))
end

function string:trim()
    return self:match("^%s*(.-)%s*$")
end

function formatTimeSeconds(seconds)
    local hours = math.floor(seconds / 3600)
    seconds = seconds % 3600
    local minutes = math.floor(seconds / 60)
    seconds = seconds % 60

    local timeString = ""
    if hours > 0 then
        timeString = timeString .. ("%d hr%s, "):format(hours, hours > 1 and "s" or "")
    end
    if minutes > 0 then
        timeString = timeString .. ("%d min%s"):format(minutes, minutes > 1 and "s" or "")
    end

    return timeString
end

function setTime(hour, minute)
    local bs = raknetNewBitStream()
    raknetBitStreamWriteInt8(bs, hour)
    raknetBitStreamWriteInt8(bs, minute)
    raknetEmulRpcReceiveBitStream(29, bs)
    raknetDeleteBitStream(bs)
end

function setWeather(weatherId)
    local bs = raknetNewBitStream()
    raknetBitStreamWriteInt8(bs, weatherId)
    raknetEmulRpcReceiveBitStream(152, bs)
    raknetDeleteBitStream(bs)
end

function gameModeRestart()
    local bs = raknetNewBitStream()
    raknetEmulRpcReceiveBitStream(40, bs)
    raknetDeleteBitStream(bs)
end

function reconnectToServer()
    if sampGetGamestate() == 3 then
        gameModeRestart()
    end
    sampSetGamestate(1)
end

downloads = downloadManager:initialize({
    maxConcurrentDownloads = 25,
    timeout = 15,
    userAgent = "MyApp/1.0",
    maxRetries = 3
})

function downloadFilesFromURL(urls, progress, callback)
    local function onComplete(downloadsFinished)
        callback(downloadsFinished)
    end

    local function onProgress(progressData, file)

        if progressData then
            debugMessage(string.format("ID: %s [File] Downloading '%s': %.2f%% - Total: %.2f - Downloaded: %.2f - Overall: %.2f", progressData.identifier, file.url, progressData.fileProgress, progressData.total, progressData.downloaded, progressData.overallProgress), true, true)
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

skinsUrls = {}
for i = 0, 311 do
    table.insert(skinsUrls, {
        url = string.format("%sSkin_%d.png", Urls.skinsPath, i),
        path = string.format("%sSkin_%d.png", Paths.skins, i),
        replace = false,
        index = i
    })
end

mapUrls = {}
for i = 0, 143 do
    table.insert(mapUrls, {
        url = string.format("%smap_%d.png", Urls.mapsPath, i),
        path = string.format("%smap_%d.png", Paths.maps, i),
        replace = false,
        index = i
    })
end

mapIconUrls = {}
for i = 2, 63 do
    table.insert(mapIconUrls, {
        url = string.format("%sradar_%d.png", Urls.mapIconsPath, i),
        path = string.format("%sradar_%d.png", Paths.mapIcons, i),
        replace = false,
        index = i
    })
end

table.sort(skinsUrls, function(a, b) return tonumber(a.index) < tonumber(b.index) end)
table.sort(mapUrls, function(a, b) return tonumber(a.index) < tonumber(b.index) end)
table.sort(mapIconUrls, function(a, b) return tonumber(a.index) < tonumber(b.index) end)

function getImGuiFontIcon(icon)
    return fa and fa["ICON_FA_" .. icon] or "?"
end

pivotTypes = {
    {name = "Top-Left", value = imgui.ImVec2(0.0, 0.0), icon = getImGuiFontIcon("ARROW_LEFT")},
    {name = "Top-Center", value = imgui.ImVec2(0.5, 0.0), icon = getImGuiFontIcon("ARROW_UP")},
    {name = "Top-Right", value = imgui.ImVec2(1.0, 0.0), icon = getImGuiFontIcon("ARROW_RIGHT")},
    {name = "Center-Left", value = imgui.ImVec2(0.0, 0.5), icon = getImGuiFontIcon("ARROW_LEFT")},
    {name = "Center", value = imgui.ImVec2(0.5, 0.5), icon = getImGuiFontIcon("SQUARE")},
    {name = "Center-Right", value = imgui.ImVec2(1.0, 0.5), icon = getImGuiFontIcon("ARROW_RIGHT")},
    {name = "Bottom-Left", value = imgui.ImVec2(0.0, 1.0), icon = getImGuiFontIcon("ARROW_LEFT")},
    {name = "Bottom-Center", value = imgui.ImVec2(0.5, 1.0), icon = getImGuiFontIcon("ARROW_DOWN")},
    {name = "Bottom-Right", value = imgui.ImVec2(1.0, 1.0), icon = getImGuiFontIcon("ARROW_RIGHT")}
}

clrRGBA = {} -- onServerMessage color table
for name, color in pairs(colors.list()) do
    local clrs = colors.convertColor(color, false, true, false)

    if name == "WHITE" or 
       name == "GREY" or 
       name == "PURPLE" or 
       name == "YELLOW" or 
       name == "LIGHTBLUE" or 
       name == "TEAM_MED_COLOR" or
       name == "NEWS" or
       name == "BLACK" or
       name == "LIGHTGREY2" or
       name == "FORSTATS" then
        clrs.a = 170
    elseif name == "DEPTRADIO" then
        clrs.a = 74
    else
        if name ~= "TEAM_BLUE_COLOR" then
            clrs.a = 255
        end
    end

    if name == "TEAM_BLUE_COLOR" then
        clrRGBA["ARRESTED"] = colors.joinARGB(clrs.r, clrs.g, clrs.b, 170, false)
    end

    clrRGBA[name] = colors.joinARGB(clrs.r, clrs.g, clrs.b, clrs.a, false)
end

imguiRGBA = {}
for name, color in pairs(colors.list()) do
    local clrs = colors.convertColor(color, true, true, false)

    if name == "REALRED" or 
       name == "REALGREEN" or
       name == "RED" or
       name == "GREEN" or
       name == "FADE5" or
       name == "DARKGREY" or
       name == "YELLOW" or
       name == "ORANGE" or
       name == "ARES" or
       name == "TWPURPLE" then
        clrs.a = 0.8
    else
        clrs.a = 1.0
    end

    if name == "GREEN" then
        imguiRGBA["GREEN2"] = imgui.ImVec4(clrs.r, clrs.g, clrs.b, 0.5)
    end

    if name == "TWPURPLE" then
        imguiRGBA["TWPURPLEALT"] = imgui.ImVec4(clrs.r, clrs.g, clrs.b, 0.6)
        imguiRGBA["TWPURPLEALT2"] = imgui.ImVec4(clrs.r, clrs.g, clrs.b, 0.5)
        imguiRGBA["TWPURPLEALT3"] = imgui.ImVec4(clrs.r, clrs.g, clrs.b, 0.4)
    end

    if name == "REALGREEN" then
        imguiRGBA["REALGREEN2"] = imgui.ImVec4(clrs.r, clrs.g, clrs.b, 0.5)
        imguiRGBA["REALGREEN3"] = imgui.ImVec4(clrs.r, clrs.g, clrs.b, 0.4)
    end

    imguiRGBA[name] = imgui.ImVec4(clrs.r, clrs.g, clrs.b, clrs.a)
end

new, str, sizeof, copy = imgui.new, ffi.string, ffi.sizeof, ffi.copy
ped, h = playerPed, playerHandle

function _str(string)
    return u8(str(string))
end

hzrpHealth = new.int(5000000)
isLoadingObjects = new.bool(false)
cursorActive = new.bool(false)
chatInputActive = new.bool(false)
isGameFocused = new.bool(true)
isPlayerAFK = new.bool(false)
isPlayerStoned = new.bool(false)
isPlayerSpectating = new.bool(false)
functionListeners_Callback = new.bool(false)
autoReboot_Script = new.bool(false)
PausedLength = new.int(0)
statsCmdSent = new.bool(false)
ATMObjectId = new.int(19324)

resX, resY = getScreenResolution()
curX, curY = getCursorPos()
screenRes = imgui.ImVec2(resX, resY)
mousePos = imgui.ImVec2(curX, curY)

resX = nil
resY = nil
curX = nil
curY = nil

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
    skinsUrl = new.char[256](Urls.skins()),
    namesUrl = new.char[256](Urls.names())
}

Elements = {
    offeredTo = {
        enable = new.bool(true),
        pos = imgui.ImVec2(screenRes.x / 6.0, screenRes.y / 2 + 25),
        font = new.char[32]("Arial"),
        size = new.int(9),
        flags = {BOLD = new.bool(true), ITALICS = new.bool(false), BORDER = new.bool(true), SHADOW = new.bool(true), UNDERLINE = new.bool(false), STRIKEOUT = new.bool(false)},
        align = new.char[32]("left"),
        colors = {text = clr_WHITE, value = clr_LIGHTBLUE}
    },
    offeredFrom = {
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

CurrentPlayer = {
    name = new.char[32](""),
    id = new.int(-1),
    welcomeMessage = new.bool(false)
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
        ATM = imgui.ImVec2(screenRes.x / 2, screenRes.y / 2)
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
    Enabled = new.bool(true),
    List = {},
    Pos = imgui.ImVec2(500, 500),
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
    Enable = new.bool(false)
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
    SprintBind = {Toggle = new.bool(true), Keys = {VK_F11}, Types = {'KeyPressed'}},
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
    cjc.load(Files.currentplayer, CurrentPlayer)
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
    CurrentPlayer()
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
    CurrentPlayer("reset")
    Windows("reset")
    Lockers("reset")
    VehicleStorage("reset")
    TimeAndWeather("reset")
    Wanted("reset")
    Charges("reset")
    FastMap("reset")
    Keybinds("reset")
end

-- Default Configs
DefaultSettings = deepCopyCdata(Settings)
DefaultFamily = deepCopyCdata(Family)
DefaultFaction = deepCopyCdata(Faction)
DefaultAutoVest = deepCopyCdata(AutoVest)
DefaultElements = deepCopyCdata(Elements)
DefaultCurrentPlayer = deepCopyCdata(CurrentPlayer)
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

function formattedAddChatMessage(message, color)
    color = color or clr_WHITE
    chatMessageTemp(message, color, clr_GREY)
end

function debugMessage(message, showChat, showPrint)
    if Settings.enableDebugMessages[0] then
        if showChat then
            chatMessageTemp(message, clr_WHITE, clr_GREEN)
        end

        if showPrint then
            print(message)
        end
    end
end

function logToFile(message, filename)
    local timestamp = os.date("%Y-%m-%d %H:%M:%S")
    local fileDate = os.date("%Y-%m-%d")
    sampfuncsLog(string.format("[%s] {%06x}[%s] {FFFFFF}%s", timestamp, clr_GREY, shortName:upper(), message))

    filename = Paths.logsDir .. (filename or "default.log")
    filename = filename:gsub("%.log$", "") .. "-" .. fileDate .. ".log"

    local file = io.open(filename, "a")
    if not file then
        print("Error: Unable to open log file " .. filename)
        return
    end

    file:write(string.format("[%s] %s\n", timestamp, removeHexBrackets(message)))
    file:close()
end

function calculateTotalKitPrice(kit, items)
    local totalPrice = 0
    for _, index in ipairs(kit) do
        local item = items[index]
        if item and item.price then
            totalPrice = totalPrice + item.price
        end
    end
    return totalPrice
end

radioStations = {
    [0] = {name = "Playback FM", desc = "Classic East Coast Hip Hop"},
    [1] = {name = "K-Rose", desc = "Classic Country"},
    [2] = {name = "K-DST", desc = "Classic Rock"},
    [3] = {name = "Bounce FM", desc = "Funk, Disco"},
    [4] = {name = "SF-UR", desc = "House"},
    [5] = {name = "Radio Los Santos", desc = "West Coast Hip Hop, Gangsta Rap"},
    [6] = {name = "Radio X", desc = "Alternative Rock, Grunge"},
    [7] = {name = "CSR 103.9", desc = "New Jack Swing, Contemporary Soul"},
    [8] = {name = "K-JAH West", desc = "Reggae, Dancehall"},
    [9] = {name = "Master Sounds 98.3", desc = "Rare Groove, Classic Funk"},
    [10] = {name = "WCTR", desc = "Talk Radio"},
    [11] = {name = "User Track", desc = "Personal Audio Files"},
    [12] = {name = "Radio Off", desc = "Turns off the radio"},
    [24] = {name = "User Track", desc = "Personal Audio Files"},
}

function getRadioStationName(stationId)
    return radioStations[stationId].name or "Unknown"
end

function getRadioStationDesc(stationId)
    return radioStations[stationId].desc or "Unknown"
end

timeNames = {
    [0] = "Midnight",
    [1] = "Early Morning",
    [2] = "Early Morning",
    [3] = "Early Morning",
    [4] = "Early Morning",
    [5] = "Early Morning",
    [6] = "Dawn",
    [7] = "Morning",
    [8] = "Morning",
    [9] = "Morning",
    [10] = "Late Morning",
    [11] = "Late Morning",
    [12] = "Noon",
    [13] = "Afternoon",
    [14] = "Afternoon",
    [15] = "Afternoon",
    [16] = "Late Afternoon",
    [17] = "Evening",
    [18] = "Evening",
    [19] = "Evening",
    [20] = "Dusk",
    [21] = "Night",
    [22] = "Night",
    [23] = "Late Night"
}

function getTimeName(hour)
    return timeNames[hour] or "Invalid hour"
end

weatherNames = {
    [0] = "Extra Sunny",
    [1] = "Sunny",
    [2] = "Extra Sunny Smog",
    [3] = "Sunny Smog",
    [4] = "Cloudy",
    [5] = "Sunny",
    [6] = "Extra Sunny",
    [7] = "Cloudy",
    [8] = "Rainy",
    [9] = "Foggy",
    [10] = "Sunny",
    [11] = "Extra Sunny",
    [12] = "Cloudy",
    [13] = "Extra Sunny",
    [14] = "Sunny",
    [15] = "Cloudy",
    [16] = "Rainy",
    [17] = "Extra Sunny",
    [18] = "Sunny",
    [19] = "Sandstorm",
    [20] = "Underwater",
    [21] = "Extracolours 1",
    [22] = "Extracolours 2"
}

function getWeatherName(weatherId)
    return weatherNames[weatherId] or "Unknown"
end

bikeIds = {[481] = true, [509] = true, [510] = true}
motoIds = {
	[448] = true, [461] = true, [462] = true, [463] = true, [468] = true, [471] = true, 
	[521] = true, [522] = true, [523] = true, [581] = true, [586] = true
}

invalidAnimsSet = {
    [1158] = true, [1159] = true, [1160] = true, [1161] = true, [1162] = true,
    [1163] = true, [1164] = true, [1165] = true, [1166] = true, [1167] = true,
    [1069] = true, [1070] = true, [746] = true
}

dialogIds = {
    abCommand = {
        help = 22122,
        cmds = 22123,
        showkeys = 22124
    },
    farmer = {
        id = 22272,
        id2 = 22273
    },
    radio = {
        id = 22274
    },
    weather = {
        id = 22275
    },
    time = {
        id = 22276
    }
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
        enabled = Faction.activeFactions.LSPD[0],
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
        enabled = Faction.activeFactions.ARES[0],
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
        enabled = Faction.activeFactions.FBI[0],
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
        enabled = Faction.activeFactions.GOV[0],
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
        enabled = Faction.activeFactions.SASD[0],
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
    enteredTurf = false
}

for name, faction in pairs(factionData) do
    if faction.enabled then
        factions.colors[faction.color] = true

        for _, skinId in pairs(faction.skins) do
            factions.skins[skinId] = true
        end

        table.insert(factions.names, name)
        factions.active[name] = true

        factions.ranks[name] = faction.ranks
        factions.badges[faction.color] = name
    end
end

gangZoneCount = #turfNames + 1 + #pointNames + 1
gangZoneData = nil
gangZonePoolPtr = nil
currentGangZone = -1
radarTrace = nil
centerPlayerOnMap = new.bool(false)
turfAltColor = 0xAA3333AA

autoCapture = new.bool(false)
usingSprunk = new.bool(false)
currentRadio = new.int(0)
factionChargeReporter = nil
factionArrestReporter = nil

function setDonorGuardTime(bool)
    return bool and 6.0 or 12.0
end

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
timersDefaults = deepCopy(timers)

accepter = {
	enable = new.bool(false),
	received = false,
	playerName = "",
	playerId = -1,
    distance = 0,
    price = 0,
    thread = nil
}
accepterDefaults = deepCopy(accepter)

bodyguard = {
    enable = true,
	received = false,
	playerName = "",
	playerId = -1,
    price = 0,
    namesList = {}
}
bodyguardDefaults = deepCopy(bodyguard)

autofind ={
	enable = false,
    received = false,
	playerName = "",
	playerId = -1,
    counter = 0,
    location = ""
}
autofindDefaults = deepCopy(autofind)

backup = {
    enable = false,
    playerName = "",
    playerId = -1,
    location = ""
}
backupDefaults = deepCopy(backup)

farmer = {
    farming = false,
    harvesting = false,
    harvestingCount = 0
}
farmerDefaults = deepCopy(farmer)

wanted = {
    wantedTypes = {"disconnected", "lawyerd", "processed", "cleared"},
    lawyer = true,
    listReceived = false,
    lastUpdate = 0,
    lastKeybindTime = 0,
    keyBindDelay = 1.5
}
wantedDefaults = deepCopy(wanted)

vehicles = {
    populating = false,
    spawning = false,
    currentIndex = -1,
    initialFetch = false
}
vehiclesDefaults = deepCopy(vehicles)

family = {
    pointColor = 0x8C0000FF,
    pointAltColor = 0x8C000080,
    skins = {},
    enteredPoint = false,
    enteredTurf = false,
    preventHealTimer = false
}
familyDefaults = deepCopy(family)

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
            {2, 3, 4},
            {5, 6},
            {7, 8, 9},
            {10, 11},
            {12, 13}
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
lockersDefaults = deepCopy(lockers)

myFonts = {}
dragState = {}
flagValues = {
    BOLD = 0x1, 
    ITALICS = 0x2,
    BORDER = 0x4, 
    SHADOW = 0x8,
    UNDERLINE = 0x10,
    STRIKEOUT = 0x20
}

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
    end
}

updateTypeStyles = {
    up_to_date = "success",
    new_version = "info",
    outdated = "warn",
    failed = "error",
    beta_version = "info"
}

titleBar = function(message)
    return ("{%06x}%s{%06x} %s - %s"):format(clr_GREEN, getImGuiFontIcon("CANNABIS"), clr_WHITE, shortName:upper(), message)
end

menuDefaultFlags = imgui.WindowFlags.NoTitleBar + imgui.WindowFlags.NoResize + imgui.WindowFlags.NoMove + imgui.WindowFlags.NoCollapse
menuDefaultOverlayFlags = imgui.WindowFlags.NoMove + imgui.WindowFlags.NoDecoration
menuInitialized = new.bool(false)
menu = {
    Confirm = {
        flags = menuDefaultFlags,
        title = function() return titleBar("Update Script") end,
        window = new.bool(false),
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
        title = function() 
            if _str(CurrentPlayer.name) ~= "" then
                local vehicles = VehicleStorage.Vehicles[_str(CurrentPlayer.name)]
                local spawnedVehicles = 0
                for _, vehicle in pairs(vehicles) do
                    if vehicle.status == "Spawned" or vehicle.status == "Occupied" or vehicle.status == "Damaged" then
                        spawnedVehicles = spawnedVehicles + 1
                    end
                end

                local freeSlots = 20 - #vehicles
                return ("%s - Vehicle Storage [%s/4] - (Slots Available: %s)"):format(shortName:upper(), spawnedVehicles, 20 - #vehicles) 
            else
                return ("%s - Vehicle Storage"):format(shortName:upper()) 
            end
        end,
        flags = menuDefaultOverlayFlags,
		window = new.bool(false),
        size = imgui.ImVec2(338, 165),
        dragging = new.bool(false),
        titlebarHeight = new.int(-1),
        borderSize = new.float(1),
        overlay = new.bool(true),
        allowCursor = new.bool(true)
    },
    Wanted = {
        flags = menuDefaultOverlayFlags,
        title = "Wanted List",
        window = new.bool(true),
        size = imgui.ImVec2(0, 0),
        titlebarHeight = new.int(-1),
        borderSize = new.float(1),
        overlay = new.bool(true),
        allowCursor = new.bool(false)
    },
    FastMap = {
        flags = menuDefaultOverlayFlags,
        title = function() 
            return titleBar("Fast Map")
        end,
		window = new.bool(false),
        size = imgui.ImVec2(screenRes.x - 380, screenRes.y - 380),
        pivot = imgui.ImVec2(0.5, 0.5),
        dragging = new.bool(true),
        titlebarHeight = new.int(-1),
        borderSize = new.float(1),
        overlay = new.bool(true),
        allowCursor = new.bool(true)
	}
}

function lerp(a, b, t)
    return a + (b - a) * t
end
raceCheckpoints = {}
mapMarkers = {}
mapIcons = {}

changeKey = {}
keyEditors = {
    {label = "Accept", key = "Accept", description = "Accepts a vest from someone. (Options are in Bodyguard Tab)"},
    {label = "Offer", key = "Offer", description = "Offers a vest to someone. (Options are in Bodyguard Tab)"},
    {label = "Request Backup", key = "RequestBackup", description = "Types the backup command depending on what mode is detected"},
    {label = "Use Crack", key = "UseCrack", description = "Types /usecrack."},
    {label = "Use Pot", key = "UsePot", description = "Types /usepot."},
    {label = "Accept-Death", key = "AcceptDeath", description = "Types /acceptdeath."},
    {label = "Bike-Bind", key = "BikeBind", description = "Makes bikes/motorcycles/quads faster by holding the bind key while riding."},
    {label = "Sprint-Bind", key = "SprintBind", description = "Makes you sprint faster by holding the bind key while sprinting. (This is only the toggle)"},
    {label = "Frisk", key = "Frisk", description = "Frisks a player. (Options are in Autobind Tab)"},
    {label = "Take-Pills", key = "TakePills", description = "Types /takepills."},
    {label = "Reload Weapon", key = "ReloadWeapon", description = "Reloads your weapon."},
    {label = "First Aid", key = "FirstAid", description = "Types /faid."},
    {label = "Reconnect", key = "Reconnect", description = "Reconnects to the server."},
    {label = "Fast Map", key = "FastMap", description = "Opens the fast map."}
}

skinTextureIndex = 0
mapTextureIndex = 0
mapIconTextureIndex = 2 
loadingInProgress = new.bool(false)
textureLoadDelay = 0.01
lastTextureLoadTime = os.clock()

fontData = {
    x2large = {
        size = 18.0,
        font = nil
    },
    xlarge = {
        size = 16.0,
        font = nil
    },
    large = {
        size = 14.0,
        font = nil
    },
    medium = {
        size = 12.0,
        font = nil
    },
    small = {
        size = 10.0,
        font = nil
    },
    xsmall = {
        size = 8.0,
        font = nil
    }
}

escapePressed = false
skinTextures = {}
mapTextures = {}
mapIconTextures = {}
isMapRotating = false
isDragging = false
lastMouseX = 0
lastMouseY = 0
baseSize = 256
mapZoom = 2.0
targetZoom = mapZoom
minZoom = 0.525
maxZoom = 3.0

zooming = false
zoomAnchorWorldX, zoomAnchorWorldY = nil, nil
zoomAnchorCursorX, zoomAnchorCursorY = nil, nil

ffi.cdef[[
    typedef struct { float x, y, z; } CVector;

    struct tRadarTrace {
        unsigned int   color;
        unsigned int   handle;
        CVector        pos;
        unsigned short counter;
        float          radius;
        unsigned short size;
        struct CEntryExit* m_pEntryExit;
        unsigned char  spriteId;
        unsigned char  m_bBright : 1;
        unsigned char  m_bInUse : 1;
        unsigned char  m_bShortRange : 1;
        unsigned char  m_bFriendly : 1;
        unsigned char  m_bBlipRemain : 1;
        unsigned char  m_bBlipFade : 1;
        unsigned char  m_nCoordBlipAppearance : 2;
        unsigned char  m_nBlipDisplay : 2;
        unsigned char  m_nBlipType : 4;
    };

    struct stGangzone {
		float fPosition[4];
		uint32_t dwColor;
		uint32_t dwAltColor;
	};

	struct stGangzonePool {
		struct stGangzone *pGangzone[1024];
		int iIsListed[1024];
	};

    struct stCheckpoint {
        unsigned short nType;
        bool           bIsUsed;
        bool           bMustBeRenderedThisFrame;
        int            nIdentifier;
        int            colour; // CRGBA
        short          nPulsePeriod;
        short          nRotateRate;
        CVector        vecPosition;
        CVector        vecDirection;
        float          fPulseFraction;
        float          fSize;
        float          fDistanceToPlayer;
        float          multiSize;
    };
]]

function downloadSkinFiles()
    downloadFilesFromURL(skinsUrls, true, function(result)
        if result then
            formattedAddChatMessage("All skins files were downloaded successfully!")
            Settings.notifySkins[0] = false

            skinTextureIndex = 0
            loadingInProgress[0] = true
        else
            if not Settings.notifySkins[0] then
                formattedAddChatMessage("No skins files were needed to be downloaded.")
                Settings.notifySkins[0] = true
            end
        end
    end)
end

function downloadMapFiles()
    downloadFilesFromURL(mapUrls, true, function(result)
        if result then
            formattedAddChatMessage("All map tiles were downloaded successfully!")
            Settings.notifyMaps[0] = false

            mapTextureIndex = 0
            loadingInProgress[0] = true
        else
            if not Settings.notifyMaps[0] then
                formattedAddChatMessage("No maps tiles were needed to be downloaded.")
                Settings.notifyMaps[0] = true
            end
        end
    end)

    downloadFilesFromURL(mapIconUrls, true, function(result)
        if result then
            formattedAddChatMessage("All map icons were downloaded successfully!")
            Settings.notifyMapIcons[0] = false

            mapIconTextureIndex = 2
            loadingInProgress[0] = true
        else
            if not Settings.notifyMapIcons[0] then
                formattedAddChatMessage("No map icons were needed to be downloaded.")
                Settings.notifyMapIcons[0] = true
            end
        end
    end)
end

function checkAutoFetches()
    if AutoVest.autoFetchSkins[0] then
        fetchJsonDataDirectlyFromURL(_str(AutoVest.skinsUrl), function(data)
            for _, skinId in ipairs(data) do
                AutoVest.skins[tostring(skinId)] = true
            end
        end)
    end

    if AutoVest.autoFetchNames[0] then
        fetchJsonDataDirectlyFromURL(_str(AutoVest.namesUrl), function(data)
            for _, name in ipairs(data) do
                AutoVest.names[tostring(name)] = true
            end
        end)
    end
end

function updateCheck(callback)
    fetchJsonDataDirectlyFromURL(Urls.update(), function(data)
        if data and data.version and data.lastversion then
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
            if callback then
                callback()
            end
        else
            updateStatus = "failed"
            currentContent = {
                version = "N/A",
                lastversion = "N/A",
                updatedBy = "N/A",
                date = string.format("%02d/%02d/%02d", os.date("%m"), os.date("%d"), os.date("%Y")),
                time = string.format("%02d:%02d", os.date("%H"), os.date("%M")),
                commitURL = "N/A"
            }
            if callback then
                callback()
            end
        end
    end)
end

function updateScript()
    Settings.updateInProgress[0] = true
    copy(Settings.lastVersion, scriptVersion)

    downloadFilesFromURL({{url = Urls.script(), path = Files.script, replace = true}}, true, function(success)
        if success then
            lua_thread.create(function()
                formattedAddChatMessage("Update downloaded successfully! Validating correct version before you can reload.")

                wait(1000)

                local remove, error = pcall(os.remove, scriptPath)
                if not remove then
                    logToFile("Error removing file: " .. error, "error")
                    return
                end

                local move, error = os.rename(Files.script, scriptPath)
                if not move then
                    logToFile("Error moving file: " .. error, "error")
                    return
                end

                wait(1000)

                local file = io.open(scriptPath, "r")
                if file then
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
                end
            end)
        else
            formattedAddChatMessage("Update download failed! Please try again later.")
            Settings.updateInProgress[0] = false
        end
    end)
end

initFunctions = {
    function()
        downloadSkinFiles()
        debugMessage("Checking Skins finished", true, true)
    end,
    function()
        downloadMapFiles()
        debugMessage("Checking Maps finished", true, true)
    end,
    function()
        checkAutoFetches()
        debugMessage("Auto Fetch finished", true, true)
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
    end,
    function()
        menuInitialized[0] = true
        debugMessage("menuInitialized set to true", true, true)

        createFonts()
        debugMessage("Fonts initialized", true, true)
    end,
    function()
        registerClientCommands()
        debugMessage("registerClientCommands initialized", true, true)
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
        setupLockerKeyFunctions()
        debugMessage("Locker Key Functions initialized", true, true)
    end
}

initThread = nil
function initializeFunctions()
    initThread = lua_thread.create(function()
        for index, func in ipairs(initFunctions) do
            local ok, result = pcall(func)
            if not ok then
                formattedAddChatMessage(string.format("Error initializing function: %s, ID: %d", result:gsub(scriptPath .. ":", "at line "), index), clr_YELLOW)
            end
            wait(150)
        end

        formattedAddChatMessage(("%s has initialized! {%06x}Type /%s or /ab help."):format(scriptVersion, clr_GREY, shortName))
        notification.Notification(scriptName:upperFirst(), ("%s has initialized!"):format(scriptVersion), "success", 8.0)

        if CurrentPlayer.welcomeMessage[0] and sampGetGamestate() == 3 then
            formattedAddChatMessage("You can use '/ab detectmode' to resync the script.")
        end
        initThread:terminate()
        initThread = nil
    end)
end

colorEditor = new.bool(false)

function main()
	if not isSampLoaded() or not isSampfuncsLoaded() then return end

    while not isSampAvailable() do wait(500) end

    registerAutobindCommands()

    -- Disable F1 Key and Dialog
    local pointer = getModuleHandle("samp.dll")
    mem.fill(pointer + 0x713D6, 0x90, 28, true) -- F1KeyHandler = {['R1'] = 0x713D6, ['R3'] = 0x752C6}
    mem.fill(pointer + 0x713F2, 0x90, 5, true) -- ShowHelpDialog = {['R1'] = 0x713F2, ['R3'] = 0x752E2}

    sampRegisterChatCommand("editcolors", function()
        colorEditor[0] = not colorEditor[0]
    end)

    sampRegisterChatCommand("test2", function()
        for name in pairs(menu) do
            menu[name].window[0] = true
        end
    end)

    sampRegisterChatCommand("enablewanted", function()
        wanted.listReceived = not wanted.listReceived
    end)

    lua_thread.create(function()
        if isCharInAnyCar(ped) and not Settings.noRadio[0] then
            setRadioChannel(12)
            wait(1000)
        end

        toggleRadio(Settings.noRadio[0])

        if Settings.noRadio[0] then
            wait(1000)
            setRadioChannel(Settings.favoriteRadio[0] or 0)
        end 
    end)

    lua_thread.create(function()
        while sampGetGamestate() ~= 3 do wait(500) end

        debugMessage("Gamestate: " .. sampGetGamestate(), true, true)

        gangZonePoolPtr = sampGetGangzonePoolPtr()
        debugMessage(string.format("Gangzone Pool Pointer: 0x%X", gangZonePoolPtr), true, true)

        if gangZonePoolPtr then
            gangZoneData = ffi.cast('struct stGangzonePool*', gangZonePoolPtr)
        end

        radarTrace = ffi.cast("struct tRadarTrace*", 0xBA86F0)

        centerPlayerOnMap[0] = false

        debugMessage("Fast Map has initialized!", true, true)
    end)

    while true do wait(0)
        --[[for _, vehicle in pairs(getAllVehicles()) do
            local positionX, positionY, positionZ = getCarCoordinates(vehicle)
            local positionX2, positionY2, positionZ2 = getCharCoordinates(ped)
            if getDistanceBetweenCoords3d(positionX, positionY, positionZ, positionX2, positionY2, positionZ2) < 10.0 then
                local doorStatus = getCarDoorLockStatus(vehicle)
                local model = getCarModel(vehicle)
                if doorStatus == 0 then
                    --print(getVehicleName(model) .. " - Unlocked")
                else
                    --print(getVehicleName(model) .. " - Locked")
                end
            end
        end]]

        local ok, result = pcall(functionListeners, function(success)
            initializeFunctions()
        end)
        if not ok then
            debugMessage("functionListeners error: " .. result, true, true)
        end
    end
end

function getVisiblePlayers(maxDist, type)
    local visiblePlayers = {}
    local myX, myY, myZ = getCharCoordinates(ped)

    for _, peds in pairs(getAllChars()) do
        if peds == ped then
            goto continue
        end

        local playerX, playerY, playerZ = getCharCoordinates(peds)
        local distance = getDistanceBetweenCoords3d(playerX, playerY, playerZ, myX, myY, myZ)

        if maxDist ~= -1 and distance >= maxDist then
            goto continue
        end

        local result, playerId = sampGetPlayerIdByCharHandle(peds)
        if not result or sampIsPlayerPaused(playerId) then
            goto continue
        end

        local playerName = sampGetPlayerNickname(playerId)
        if not playerName:find("_") then
            goto continue
        end
        
        if (type == "armor" and sampGetPlayerArmor(playerId) >= 49) or
           (type == "car" and (isCharInAnyCar(ped) or not isCharInAnyCar(peds))) or
           (type ~= "all" and type ~= "armor" and type ~= "car") then
            goto continue
        end

        local playerInfo = {
            playerId = playerId,
            playerName = playerName,
            playerColor = sampGetPlayerColor(playerId),
            skinId = getCharModel(peds),
            distance = distance,
            pos = {
                x = playerX,
                y = playerY,
                z = playerZ
            }
        }
        table.insert(visiblePlayers, playerInfo)

        ::continue::
    end

    table.sort(visiblePlayers, function(a, b) return a.distance < b.distance end)
    return visiblePlayers
end

function checkMuted()
	if os.clock() - timers.Muted.last < timers.Muted.timer then
		return true
	end
	return false
end

function checkHeal()
	if os.clock() - timers.Heal.last < timers.Heal.timer then
		return true
	end
	return false
end

function setTimer(additionalTime, timer)
	timer.last = os.clock() - (timer.timer - 0.2) + (additionalTime or 0)
end

function checkAdminDuty()
    local _, aduty = getSampfuncsGlobalVar("aduty")
    return aduty == 1
end

function formatWantedString(entry, usePing, useStars)
    if entry.charges > 0 then
        local pingInfo = usePing and string.format(" (Ping: %d):", (entry.demo and entry.ping or sampGetPlayerPing(entry.id))) or ""
        local chargeColor = entry.charges == 6 and Wanted.MostWantedColor or clr_LIGHTGREY
        local chargeInfo = useStars and 
            string.rep(getImGuiFontIcon("STAR"), entry.charges) or 
            string.format("%d outstanding %s.", entry.charges, entry.charges == 1 and "charge" or "charges")
    
        return string.format("%s (%d):%s {%06x}%s", 
            entry.name, 
            entry.id, 
            pingInfo,
            chargeColor, 
            chargeInfo
        )
    else
        local currentTime = entry.demo and 0 or os.clock()
        local timeRemaining = entry.timestamp + getEntryExpiryTime(entry) - currentTime

        local entryId = not entry.disconnected and string.format(" (%d)", entry.id or -1) or ""
        return string.format("%s%s - %s (%ds)", entry.name, entryId, getEntryRemovalTitle(entry), timeRemaining)
    end
end

function getEntryRemovalTitle(entry)
    for _, name in ipairs(wanted.wantedTypes) do
        if entry[name] then
            return name:upperFirst()
        end
    end
    return "Unknown"
end

function getEntryExpiryTime(entry)
    for name, expiry in pairs(Wanted.Expiry) do
        if entry[name] then
            return expiry[0]
        end
    end
    return 10.0
end

function clearWantedList()
    if Wanted.List and #Wanted.List > 0 then
        Wanted.List = {}
    end
end

function createWantedEntry(name, id, charges, currentTime)
    return {
        name = name,
        id = id,
        charges = charges or 0,
        timestamp = currentTime or os.clock(),
        active = true,
        lawyerd = false,
        disconnected = false,
        processed = false,
        cleared = false,
        markedDeactivated = false,
        updated = true,
        demo = false
    }
end

function updateEntry(entry, updates)
    for k, v in pairs(updates) do
        entry[k] = v
    end
    return entry
end

function resetEntry(entry, currentTime)
    return updateEntry(entry, {
        active = false,
        lawyerd = false,
        disconnected = false,
        processed = false,
        cleared = false,
        charges = 0,
        timestamp = currentTime or os.clock(),
        markedDeactivated = true,
        updated = false,
        demo = false
    })
end

function updateWantedList(updateId, updateType, playerName, playerId, playerCharges)
    local currentTime = os.clock()
    local found = false
    
    for _, entry in ipairs(Wanted.List) do
        if entry.name == playerName then
            entry.id = playerId
            
            if updateType == "add" and entry.charges < 6 then
                entry.charges = entry.charges + 1
            elseif updateType == "set" and entry.charges ~= playerCharges then
                entry.charges = playerCharges
            end
            
            updateEntry(entry, {
                timestamp = currentTime,
                active = true,
                lawyerd = false,
                disconnected = false,
                processed = false,
                cleared = false,
                markedDeactivated = false,
                updated = true,
                demo = false
            })
            
            found = true
            break
        end
    end
    
    if not found then
        local newEntry = createWantedEntry(playerName, playerId, playerCharges, currentTime)
        table.insert(Wanted.List, newEntry)
        
        table.sort(Wanted.List, function(a, b)
            return a.id > b.id
        end)
    end
end

function checkWantedList(updateType, playerName, playerId)
    local currentTime = os.clock()
    
    for _, entry in ipairs(Wanted.List) do
        if updateType == "cleared" or updateType == "processed" then
            if entry.name == playerName then
                resetEntry(entry, currentTime)
                entry.processed = (updateType == "processed")
                entry.cleared = (updateType == "cleared")
                break
            end
        elseif updateType == "update" then
            if not entry.updated then
                if entry.active and not entry.markedDeactivated then
                    entry = resetEntry(entry, currentTime)

                    local playerColor = sampGetPlayerColor(entry.id)
                    if playerColor == clr_ORANGE then
                        entry.processed = true
                    end

                    if not sampIsPlayerConnected(entry.id) then
                        entry.disconnected = true
                    end

                    entry.lawyerd = not (entry.processed or entry.cleared or entry.disconnected)
                elseif entry.active and entry.markedDeactivated then
                    entry.active = false
                end
            end
            if entry.active then
                entry.updated = false
            end
        end
    end
end

function fetchVehicleStorage()
    formattedAddChatMessage("Your vehicle storage has been reset, populating vehicles...")
    vehicles.initialFetch = false
    vehicles.populating = true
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

    if vehicles.currentIndex ~= -1 then
        if playerName and playerName ~= "" then
            local currentIndex = vehicles.currentIndex + 1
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

function createFarmerDialog()
    local dialogText = "You have arrived at your designated farming spot.\nAuto-Typing /harvest to harvest some crops.\n\nWarning: Pressing disable will turn off auto farming."
    sampShowDialog(dialogIds.farmer.id, ("{%06x}%s{%06x} - Auto Farming"):format(clr_GREY, shortName:upper(), clr_WHITE), dialogText, "Close", "Disable", 0)
end

function resetAccepterAndBodyguard()
    accepter = deepCopy(accepterDefaults)
    bodyguard = deepCopy(bodyguardDefaults)
end

function checkAnimationCondition(playerId)
    local pAnimId = sampGetPlayerAnimationId(select(2, sampGetPlayerIdByCharHandle(ped)))
    local pAnimId2 = sampGetPlayerAnimationId(playerId)
    return not (invalidAnimsSet[pAnimId] or pAnimId2 == 746 or isButtonPressed(h, gkeys.player.LOCKTARGET))
end

modeTypes = {
    Civilian = function(playerData)
        return AutoVest.skins[tostring(playerData.skinId)] ~= nil -- Family skins are used for civilian mode
    end,
    Faction = function(playerData)
        return factions.colors[colors.changeAlpha(playerData.playerColor, 0)] and (not AutoVest.useSkins[0] or factions.skins[playerData.skinId]) ~= nil
    end,
    Family = function(playerData)
        return AutoVest.skins[tostring(playerData.skinId)] ~= nil
    end
}

function vestModeConditions(playerData)
    if (AutoVest.everyone[0]) or (AutoVest.useNames[0] and bodyguard.namesList[playerData.playerName]) or (modeTypes[_str(Settings.mode)](playerData)) then
        return true
    end
    return false
end

function checkAndSendVest(skipArmorCheck)
    local currentTime = os.clock()
    if not AutoVest.autoGuard[0] and not AutoVest.guardFeatures[0] and not skipArmorCheck then
        return false, nil
    end

    if isPlayerAFK[0] then
        return false, "You cannot send a vest while AFK, move your character."
    end

    if checkAdminDuty() then
        return false, "You are on admin duty, you cannot send a vest."
    end

    if not isPlayerControlOn(h) then
        return false, "You cannot send a vest while frozen, please wait."
    end

    if not (bodyguard.enable or AutoVest.donor[0]) then
        return false, "You cannot send a vest while not a bodyguard."
    end

    if checkMuted() then
        return false, "You cannot send a vest while muted, please wait."
    end

    if bodyguard.received then
        if currentTime - timers.Vest.sentTime > timers.Vest.timeOut then
            bodyguard.received = false
        else
            return false, "Vest has been sent, please wait."
        end
    end

    if currentTime - timers.Vest.last < timers.Vest.timer then
        local timeLeft = math.ceil(timers.Vest.timer - (currentTime - timers.Vest.last))
        return false, string.format("You must wait %d seconds before sending vest.", timeLeft > 1 and timeLeft or 1)
    end

    if not bodyguard.received then
        for _, player in ipairs(getVisiblePlayers(7, skipArmorCheck and "all" or "armor")) do
            if checkAnimationCondition(player.playerId) and vestModeConditions(player) then
                debugMessage(string.format("Player: %s (ID: %d) - Color: 0x%X - Skin: %d", player.playerName, player.playerId, player.playerColor, player.skinId), true, true)
                sampSendChat(AutoVest.donor[0] and '/guardnear' or string.format("/guard %d %d", player.playerId, AutoVest.price[0]))
                bodyguard.received = true
                timers.Vest.sentTime = currentTime
                return true, nil
            end
        end
        return false, "No suitable players found to vest, please try again."
    end
end

function checkAndAcceptVest(allowAutoAccept)
	local currentTime = os.clock()
	if currentTime - timers.Accept.last < timers.Accept.timer then
		return false, nil
	end

    if not AutoVest.acceptFeatures[0] then
        return false, nil
    end

    if isPlayerAFK[0] then
        return false, "You cannot accept a vest while AFK, move your character."
    end

    if checkAdminDuty() then
        return false, "You are on admin duty, you cannot accept a vest."
    end

	if checkMuted() then
		return false, "You cannot accept a vest while muted, please wait."
	end

	if checkHeal() then
		local timeLeft = math.ceil(timers.Heal.timer - (currentTime - timers.Heal.last))
		return false, string.format("You must wait %d seconds before accepting a vest.", timeLeft > 1 and timeLeft or 1)
	end

	if getCharArmour(ped) < 49 and sampGetPlayerAnimationId(ped) ~= 746 then
		for _, player in ipairs(getVisiblePlayers(5, "all")) do
			if allowAutoAccept and accepter.received then
				if player.playerName == accepter.playerName then
					sampSendChat("/accept bodyguard")
					timers.Accept.last = currentTime
					return true
				end
			end
		end

        local message = "No one has offered you bodyguard."
        local sameZone = false
        if accepter.received and accepter.playerName and accepter.playerId then
            for _, player in ipairs(getVisiblePlayers(40.0, "all")) do
                if player.playerName == accepter.playerName then
                    accepter.distance = player.distance
                    sameZone = true
                    break
                end
            end
            local zoneMessage = sameZone and string.format(" - Dist: %d.", accepter.distance) or ""
            message = string.format("You are not close enough to %s (%d).%s", accepter.playerName:gsub("_", " "), accepter.playerId, zoneMessage)
        end

        return false, message
	else
		return false, "You are already have a vest."
	end
end

function isPlayerInLocation(locations)
    local zTopLimit = 0.7 
    local zBottomLimit = -0.7 
    local playerX, playerY, playerZ = getCharCoordinates(ped)

    for _, location in pairs(locations) do
        local distance = getDistanceBetweenCoords3d(playerX, playerY, playerZ, location.x, location.y, location.z)
        local zDifference = playerZ - location.z
        if distance <= location.radius and zDifference <= zTopLimit and zDifference >= zBottomLimit then
            return true
        end
    end
    return false
end

function playerHasItem(item)
    if item.weapon then
        return hasCharGotWeapon(ped, item.weapon)
    elseif item.label == 'Baton/Mace' then
        return hasCharGotWeapon(ped, 3) and hasCharGotWeapon(ped, 41)
    elseif item.label == 'Health' then
        return getCharHealth(ped) - hzrpHealth[0] == 100
    elseif item.label == 'Armor' then
        return getCharArmour(ped) == 100
    elseif item.label == 'Health/Armor' then
        local health = getCharHealth(ped) - hzrpHealth[0]
        local armor = getCharArmour(ped)
        return health == 100 and armor == 100
    end
    return false
end

function canObtainItem(item, items)
    -- Check if player already has item
    if playerHasItem(item) then
        return false
    end

    -- Check if item is a weapon and has a group and priority
    if item.weapon and item.group and item.priority then
        for _, value in pairs(items) do
            if item.group == value.group and item.priority <= value.priority then
                if hasCharGotWeapon(ped, value.weapon) then
                    return false
                end
            end
        end
    end

    return true
end

function resetLocker(name)
    lockers[name].getItemFrom = 0
    lockers[name].gettingItem = false
    lockers[name].currentKey = nil
    lockers[name].obtainedItems = {}
end

function resetLockerProcessing(name, locations)
    if lockers[name].isProcessing and not isPlayerInLocation(locations) then
        lockers[name].isProcessing = false
        lockers[name].isBindActive = false
        resetLocker(name)
        formattedAddChatMessage(string.format("You left the %s area while getting items. You can retrieve items again.", lockers[name].name:lower()))

        if lockers[name].thread then
            lockers[name].thread:terminate()
        end
    end
end

function handleLocker(kitNumber, name, label, command)
    if name == "FactionLocker" then
        if _str(Settings.mode) ~= "Faction" then
           return false
        end
    end

    if lockers[name].isBindActive then
        return false
    end

    lockers[name].isBindActive = true

    if lockers[name].isProcessing then
        formattedAddChatMessage(("You are already getting items from %s, please wait."):format(label), clr_YELLOW)
        lockers[name].isBindActive = false
        return false
    end

    if checkMuted() then
        formattedAddChatMessage("You have been muted for spamming, please wait.", clr_YELLOW)
        lockers[name].isBindActive = false
        return false
    end

    if not isPlayerInLocation(Lockers[name].Locations) then
        formattedAddChatMessage(("You are not at the %s!"):format(label), clr_GREY)
        lockers[name].isBindActive = false
        return false
    end

    if not isPlayerControlOn(h) then
        formattedAddChatMessage("You cannot get items while frozen, please wait.", clr_YELLOW)
        lockers[name].isBindActive = false
        return false
    end

    if checkHeal() then
        local timeLeft = math.ceil(timers.Heal.timer - (os.clock() - timers.Heal.last))
        formattedAddChatMessage(string.format("You must wait %d seconds before getting items.", timeLeft > 1 and timeLeft or 1))
        lockers[name].isBindActive = false
        return false
    end

    local kitItems = Lockers[name]["Kit" .. kitNumber]
    local money = getPlayerMoney()
    local totalPrice = calculateTotalKitPrice(kitItems, lockers[name].Items)
    if totalPrice and money < totalPrice and totalPrice ~= 0 then
        formattedAddChatMessage(("You do not have enough money to buy this kit, you need $%s more. Total price: $%s."):format(
            formatNumber(totalPrice - money), 
            formatNumber(totalPrice)), 
        clr_YELLOW)
        lockers[name].isBindActive = false
        return false
    end

    resetLocker(name)

    if lockers[name].thread then
        lockers[name].thread:terminate()
    end

    lockers[name].isProcessing = true
    lockers[name].getItemFrom = kitNumber

    lockers[name].thread = lua_thread.create(function()
        local neededItems = {}
        local skippedItems = {}
        for _, itemIndex in ipairs(kitItems) do
            local item = lockers[name].Items[itemIndex]
            if item then
                if canObtainItem(item, lockers[name].Items) then
                    table.insert(neededItems, item)
                else
                    table.insert(skippedItems, item.label)
                end
            end
        end

        for i, item in ipairs(neededItems) do
            if not lockers[name].isProcessing then
                return false
            end

            if i == 1 then
                formattedAddChatMessage(string.format(
                    "Getting items from %s (Kit #%d). {%06x}Please stop moving and do not use any other commands.",
                    label,
                    kitNumber,
                    clr_YELLOW
                ), clr_WHITE)
            end

            lockers[name].currentKey = item.index
            lockers[name].gettingItem = true
            sampSendChat(command)
            
            repeat wait(0) until not lockers[name].gettingItem
            
            table.insert(lockers[name].obtainedItems, item.label)

            if (i % 3 == 0) and (i < #neededItems) then
                local waitTime = math.random(1500, 1750)
                
                local stillNeeded = {}
                for j = i + 1, #neededItems do
                    table.insert(stillNeeded, neededItems[j].label)
                end

                formattedAddChatMessage(string.format(
                    "You are still getting %d items from %s, please wait %0.1f seconds.",
                    (#neededItems - i),
                    label:lower(),
                    waitTime / 1000
                ), clr_YELLOW)

                formattedAddChatMessage(string.format("Items left: {%06x}%s", clr_WHITE, table.concat(stillNeeded, ", ")), clr_YELLOW)
                
                wait(waitTime)
            end
            wait(200)
        end

        if #lockers[name].obtainedItems > 0 then
            formattedAddChatMessage(string.format("Obtained items: {%06x}%s.", clr_WHITE, table.concat(lockers[name].obtainedItems, ", ")), clr_YELLOW)
        end
        
        if #skippedItems > 0 then
            if #lockers[name].obtainedItems == 0 then
                formattedAddChatMessage("You have skipped all items in kit #" .. kitNumber .. ".", clr_YELLOW)
            else
                formattedAddChatMessage(string.format("Skipped items: {%06x}%s.", clr_WHITE, table.concat(skippedItems, ", ")), clr_REALRED)
            end
        end

        wait(200)

        lockers[name].isProcessing = false
        lockers[name].isBindActive = false
        resetLocker(name)

        local notObtained = {}
        for _, item in ipairs(neededItems) do
            if canObtainItem(item, lockers[name].Items) then
                table.insert(notObtained, item.label)
            end
        end

        if #notObtained > 0 then
            formattedAddChatMessage(("The following items were not successfully fetched (due to lag or other issues): {%06x}%s"):format(
                clr_REALRED,
                table.concat(notObtained, ", ")
            ), clr_YELLOW)
        end
    end)
end

function toggleBind(name, bool)
    bool = not bool
    local color = bool and clr_REALGREEN or clr_RED
    formattedAddChatMessage(("%s: {%06x}%s"):format(name, color, bool and 'on' or 'off'))
    return bool
end

local keyFunctions = {
    Accept = function()
        local success, message = checkAndAcceptVest(true)
        if message then
            formattedAddChatMessage(message)
        end
    end,
    Offer = function()
        local success, message = checkAndSendVest(true)
        if message then
            formattedAddChatMessage(message)
        end
    end,
    BikeBind = function()
        if not isCharOnAnyBike(ped) or not Keybinds.BikeBind.Toggle[0] then
            goto skipBikeBind
        end

        local veh = storeCarCharIsInNoSave(ped)
        if isCarInAirProper(veh) or getCarSpeed(veh) < 0.1 then
            goto skipBikeBind
        end

        local model = getCarModel(veh)
        if bikeIds[model] then
            local vehKey = gkeys.vehicle.ACCELERATE
            setGameKeyState(vehKey, 255)
            wait(0)
            setGameKeyState(vehKey, 0)
        elseif motoIds[model] then
            local vehKey = gkeys.vehicle.STEERUP_STEERDOWN
            setGameKeyState(vehKey, -128)
            wait(0)
            setGameKeyState(vehKey, 0)
        end

        ::skipBikeBind::
    end,
    SprintBind = function()
        Keybinds.SprintBind.Toggle[0] = toggleBind("SprintBind", Keybinds.SprintBind.Toggle[0])
    end,
    Frisk = function()
        if checkAdminDuty() or checkMuted() then
            goto skipFrisk
        end
        
        local targeting = getCharPlayerIsTargeting(h)
        for _, player in ipairs(getVisiblePlayers(5, "all")) do
            if (isButtonPressed(h, gkeys.player.LOCKTARGET) and Settings.mustAimToFrisk[0]) or not Settings.mustAimToFrisk[0] then
                if (targeting and Settings.mustTargetToFrisk[0]) or not Settings.mustTargetToFrisk[0] then
                    local animId = sampGetPlayerAnimationId(player.playerId)
                    if (animId == 746 and Settings.friskOnlyInjured[0]) or not Settings.friskOnlyInjured[0] then
                        sampSendChat(string.format("/frisk %d", player.playerId))
                        break
                    end
                end
            end
        end

        ::skipFrisk::
    end,
    TakePills = function()
        if checkAdminDuty() or checkMuted() then
            goto skipTakePills
        end

        if checkHeal() then
            formattedAddChatMessage("You can't heal after being attacked recently. You cannot take pills.")
            goto skipTakePills
        end

        sampSendChat("/takepills")

        ::skipTakePills::
    end,
    AcceptDeath = function()
        sampSendChat("/accept death")
    end,
    RequestBackup = function()
        if checkAdminDuty() or checkMuted() then
            goto skipRequestBackup
        end

        if backup.enable then
            sampSendChat("/nobackup")
            goto skipRequestBackup
        end

        local mode = _str(Settings.mode)
        local backupPrimary = mode == "Faction" and "backup" or "fbackup"
        sampSendChat(string.format("/%s", backupPrimary))

        if Settings.callSecondaryBackup[0] then
            local x, y, z = getCharCoordinates(ped)
            local zoneName = getZoneName(x, y, z)
            local subZoneName = getSubZoneName(x, y, z)

            local backupSecondary = mode == "Faction" and "d" or "pr"
            local checkForSubZone = subZoneName == nil and zoneName or string.format("%s in %s", subZoneName, zoneName)
            sampSendChat(string.format("/%s I need urgent backup! Currently at %s.", backupSecondary, checkForSubZone))
        end

        ::skipRequestBackup::
    end,
    Reconnect = function()
        reconnectToServer()
    end,
    UsePot = function()
        if checkHeal() then
            formattedAddChatMessage("You can't heal after being attacked recently. You cannot smoke pot yet.")
            goto skipUsePot
        end

        local health = getCharHealth(ped) - hzrpHealth[0]
        if health == 100 then
            sampAddChatMessage("You already have full health.", clr_GREY)
            goto skipUsePot
        end

        if isPlayerStoned[0] then
            sampAddChatMessage("You are already stoned, don't kill yourself.", clr_GREY)
            goto skipUsePot
        end

        local currentTime = os.clock()
        if currentTime - timers.Pot.last <= timers.Pot.timer then
            sampAddChatMessage("Hey pothead slow down!", clr_GREY)
            goto skipUsePot
        end

        sampSendChat("/usepot")

        ::skipUsePot::
    end,
    UseCrack = function()
        if checkHeal() then
            formattedAddChatMessage("You can't heal after being attacked recently. You cannot smoke crack yet.")
            goto skipUseCrack
        end

        if getCharArmour(ped) == 100 then
            sampAddChatMessage("You already have full armor.", clr_GREY)
            goto skipUseCrack
        end

        if isPlayerStoned[0] then
            sampAddChatMessage("You are already stoned, don't kill yourself.", clr_GREY)
            goto skipUseCrack
        end

        local currentTime = os.clock()
        if currentTime - timers.Crack.last <= timers.Crack.timer then
            sampAddChatMessage("Hey crackhead slow down!", clr_GREY)
            goto skipUseCrack
        end

        sampSendChat("/usecrack")

        ::skipUseCrack::
    end,
    ReloadWeapon = function()
        reloadWeapon()
    end,
    FirstAid = function()
        sampSendChat("/faid")
    end,
    FastMap = function()
        if FastMap.Enable[0] then
            menu.FastMap.window[0] = not menu.FastMap.window[0]
        end
    end
}

function setupLockerKeyFunctions()
    for name, _ in pairs(lockers) do
        setLockerKeyFunctions(name, lockers[name].name, lockers[name].command, Lockers[name].maxKits[0])
    end
end

function setLockerKeyFunctions(name, label, command, maxKits)
    for kitId = maxKits, 1, -1 do
        if keyFunctions[name .. kitId] == nil then
            keyFunctions[name .. kitId] = function()
                handleLocker(kitId, name, label, command)
            end
        end
    end
end

function resetLockerKeyFunctions()
    for name, _ in pairs(lockers) do
        for kitId = 1, maxLockerKits do
            keyFunctions[name .. kitId] = nil
        end

        Lockers[name].maxKits[0] = 3
    end
end

function createKeybinds()
    local currentTime = os.clock()
    
    local sortedKeybinds = {}
    for key, value in pairs(Keybinds) do
        if value.Keys and value.Types then
            table.insert(sortedKeybinds, {key = key, value = value})
        end
    end
    
    table.sort(sortedKeybinds, function(a, b)
        return #a.value.Keys > #b.value.Keys
    end)

    for _, entry in ipairs(sortedKeybinds) do
        local key = entry.key
        local value = entry.value
        local bind = {
            keys = value.Keys,
            type = value.Types
        }

        if (key:find("FactionLocker") and (lockers.FactionLocker.isProcessing)) or 
           (key:find("BlackMarket") and (lockers.BlackMarket.isProcessing)) then
            goto skipKeybinds
        end

        if keycheck(bind) and #bind.keys > 0 and #bind.type > 0 then
            if activeCheck(true, true, true, true, true) then
                if key == "BikeBind" or not timers.Binds.last[key] or (currentTime - timers.Binds.last[key]) >= timers.Binds.timer then
                    if not value.Toggle[0] and key ~= "SprintBind" then
                        goto skipKeybinds
                    end

                    local ok, result = pcall(keyFunctions[key])
                    if not ok then
                        formattedAddChatMessage(string.format("Error in %s function: %s", key, result), clr_YELLOW)
                    end

                    timers.Binds.last[key] = currentTime
                    if key:find("FactionLocker") or key:find("BlackMarket") then
                        break
                    end
                end
            end
        end

        if key == "FastMap" then
            if wasKeyReleased(bind.keys[#bind.keys]) then
                menu.FastMap.window[0] = false
            end
        end

        ::skipKeybinds::
    end
end
 
function createAutoCapture()
    if not autoCapture[0] or checkMuted() or checkAdminDuty() then
        goto skipAutoCapture
    end

	local currentTime = os.clock()
	if currentTime - timers.Capture.last >= timers.Capture.timer then
		sampSendChat("/capturf")
		timers.Capture.last = currentTime
	end

    ::skipAutoCapture::
end

function createGangZoneBounds()
    if _str(Settings.mode) == "Civilian" then
        goto skipGangZoneBounds
    end

    if not gangZoneData then
        goto skipGangZoneBounds
    end

    for i = 0, gangZoneCount do
        if gangZoneData.iIsListed[i] ~= 0 and gangZoneData.pGangzone[i] ~= nil then
            local pos = gangZoneData.pGangzone[i].fPosition
            local color = gangZoneData.pGangzone[i].dwColor
            local coloralt = gangZoneData.pGangzone[i].dwAltColor
            local x, y, z = getCharCoordinates(ped)
            
            local min1, max1 = math.min(pos[0], pos[2]), math.max(pos[0], pos[2])
            local min2, max2 = math.min(pos[1], pos[3]), math.max(pos[1], pos[3])
            
            if x >= min1 and x <= max1 and y >= min2 and y <= max2 then
                if color == family.pointColor and coloralt == family.pointAltColor then
                    if not family.enteredPoint then
                        debugMessage("Entered point", true, true)
                        family.enteredPoint = true
                        currentGangZone = i
                        break
                    end
                else
                    if not factions.enteredTurf then
                        if coloralt == turfAltColor then
                            debugMessage(string.format("Entered fashing turf %d", i), true, true)
                        else
                            debugMessage(string.format("Entered turf %d", i), true, true)
                        end
                        factions.enteredTurf = true
                        currentGangZone = i
                        break
                    end
                end
            else
                if color == family.pointColor and coloralt == family.pointAltColor and currentGangZone == i then
                    if family.enteredPoint then
                        debugMessage("Left point starting timer", true, true)
                        family.enteredPoint = false
                        currentGangZone = -1
                        break
                    end
                else
                    if factions.enteredTurf and currentGangZone == i then
                        if coloralt == turfAltColor then
                            debugMessage(string.format("Left fashing turf %d", i), true, true)
                        else
                            debugMessage(string.format("Left turf %d", i), true, true)
                        end
                        factions.enteredTurf = false
                        currentGangZone = -1
                        break
                    end
                end
            end
        end
    end

    ::skipGangZoneBounds::
end

function createAutoFind()
    if not Settings.autoFind[0] then
        goto skipAutoFind
    end

    if not autofind.enable or checkMuted() or isPlayerAFK[0] then
        goto skipAutoFind
    end

    if not isPlayerControlOn(h) then
        goto skipAutoFind
    end

    if not sampIsPlayerConnected(autofind.playerId) then
        formattedAddChatMessage("The player you were finding has disconnected, you are no longer finding anyone.")
        autofind.enable = false

        raceCheckpoints = {}
        goto skipAutoFind
    end

    local currentTime = os.clock()
    if autofind.received then
        if currentTime - timers.Find.sentTime > timers.Find.timeOut then
            autofind.received = false
        end
    end

    if not autofind.received then
        if currentTime - timers.Find.last >= timers.Find.timer then
            sampSendChat(string.format("/find %d", autofind.playerId))
            timers.Find.sentTime = currentTime
            autofind.received = true
        end
    end

    ::skipAutoFind::
end

function createSprunkSpam()
    if not usingSprunk[0] then
        goto skipSprunkSpam
    end

    if isButtonPressed(h, 15) then
        usingSprunk[0] = false
        goto skipSprunkSpam
    end

    local health = getCharHealth(ped) - hzrpHealth[0]
    if health == 100 then
        local key = gkeys.player.ENTERVEHICLE
        setGameKeyState(key, 255)
        wait(0)
        setGameKeyState(key, 0)
        usingSprunk[0] = false
        goto skipSprunkSpam
    end
    
    local result, playerId = sampGetPlayerIdByCharHandle(ped)
    if not result then
        goto skipSprunkSpam
    end

    local currentTime = os.clock()
    if currentTime - timers.Sprunk.last < timers.Sprunk.timer then
        goto skipSprunkSpam
    end

    if sampGetPlayerSpecialAction(playerId) == 23 then
        local key = gkeys.player.FIREWEAPON
        setGameKeyState(key, 255)
        wait(0)
        setGameKeyState(key, 0)
        timers.Sprunk.last = currentTime
    end

    ::skipSprunkSpam::
end

local afkKeys = {
    gkeys.player.GOLEFT_GORIGHT,
    gkeys.player.GOFORWARD_GOBACK,
    gkeys.player.ENTERVEHICLE,
    gkeys.player.SPRINT,
    gkeys.player.FIREWEAPON,
    gkeys.player.CROUCH,
    gkeys.player.LOOKBEHIND,
    gkeys.player.WALK,
    gkeys.player.JUMP
}

local initialAFKStart = true

local function setAFKInactive(time)
    isPlayerAFK[0] = false
    timers.AFK.last = time
    timers.AFK.sentTime = time
end

function createAFKCheck()
    local currentTime = os.clock()

    if initialAFKStart then
        setTimer(timers.AFK.timer, timers.AFK)
        initialAFKStart = false
        isPlayerAFK[0] = false
        goto skipAFKCheck
    end

    if currentTime - timers.AFK.last >= timers.AFK.timer then
        timers.AFK.last = currentTime
        isPlayerAFK[0] = true
        goto skipAFKCheck
    end
    
    if currentTime - timers.AFK.sentTime <= timers.AFK.timeOut then
        goto skipAFKCheck
    end

    if chatInputActive[0] then
        if currentTime - timers.AFK.sentTime >= timers.AFK.timeOut then
            setAFKInactive(currentTime)
            goto skipAFKCheck
        end
    end

    if isCharInAnyCar(ped) then
        local vehid = storeCarCharIsInNoSave(ped)
        if getCarSpeed(vehid) > 1.0 then
            if currentTime - timers.AFK.sentTime >= timers.AFK.timeOut then
                setAFKInactive(currentTime)
                goto skipAFKCheck
            end
        end
    end

    for _, key in ipairs(afkKeys) do
        if isButtonPressed(h, key) then
            if currentTime - timers.AFK.sentTime >= timers.AFK.timeOut then
                setAFKInactive(currentTime)
                goto skipAFKCheck
            end
        end
    end

    ::skipAFKCheck::
end

local dialogConfigs = {
    {
        id = dialogIds.farmer.id,
        onButton1 = function()
            if isCharInAnyCar(ped) or isCharSittingInAnyCar(ped) then
                formattedAddChatMessage("You cannot close this dialog while in a vehicle.")
                createFarmerDialog()
            end
        end,
        onButton0 = function()
            formattedAddChatMessage("You have disabled auto farming.")
            Settings.autoFarm[0] = false
            farmer.farming = false
            farmer.harvesting = false
            farmer.harvestingCount = 0
        end
    },
    {
        id = dialogIds.farmer.id2,
        onButton1 = function()
            farmer.farming = false
            farmer.harvesting = false
            farmer.harvestingCount = 0
        end,
        onButton0 = function()
            farmer.farming = true
            Settings.autoFarm[0] = true
            formattedAddChatMessage("You have enabled auto farming.")
        end
    },
    {
        id = dialogIds.radio.id,
        onButton1 = function(list)
            if list ~= 12 then
                formattedAddChatMessage(("You have selected radio station %d: %s - %s."):format(list, getRadioStationName(list), getRadioStationDesc(list)))
                lua_thread.create(function()
                    if not Settings.noRadio[0] then
                        Settings.noRadio[0] = true
                        toggleRadio(true)
                        wait(500)
                    end

                    if list == 11 then 
                        list = 24
                    end

                    setRadioChannel(list)
                end)
            else
                formattedAddChatMessage("You have selected radio station 12: Radio Off.")
                lua_thread.create(function()
                    if Settings.noRadio[0] then
                        Settings.noRadio[0] = false
                        setRadioChannel(list)
                        wait(500)
                        toggleRadio(false)
                    end
                end)
            end
        end
    },
    {
        id = dialogIds.weather.id,
        onButton1 = function(list)
            TimeAndWeather.weather[0] = list
            if list >= 22 then
                formattedAddChatMessage("You have selected weather: N/A.")
            else
                formattedAddChatMessage(("You have selected weather: %s (%d)."):format(getWeatherName(list), list))
            end
            setWeather(list)
        end
    }
}

function createDialogResponses()
    for _, config in ipairs(dialogConfigs) do
        local result, button, list, _ = sampHasDialogRespond(config.id)
        if result then
            if button == 1 and config.onButton1 then
                config.onButton1(list)
            elseif button == 0 and config.onButton0 then
                config.onButton0(list)
            end
        end
    end
end

function createWantedCommand()
    local currentTime = os.clock()

    for entryId = #Wanted.List, 1, -1 do
        local entry = Wanted.List[entryId]
        if entry then
            if not entry.updated then
                if not entry.active and entry.markedDeactivated then
                    if (currentTime - entry.timestamp >= getEntryExpiryTime(entry)) then
                        table.remove(Wanted.List, entryId)
                    elseif (currentTime - entry.timestamp <= -20) then
                        entry.timestamp = currentTime
                    end
                end
            end
        
            if (currentTime - entry.timestamp >= (getEntryExpiryTime(entry) + 15)) then
                entry.timestamp = currentTime
            end
        end
    end

    if PausedLength[0] >= 600 and PausedLength[0] ~= 0 then
        if PausedLength[0] >= currentTime - (timers.Pause.last + timers.Pause.timer) then
            notification.Notification("Wanted list cleared", string.format("You were paused for %s", formatTimeSeconds(PausedLength[0])), "success", 8.0)
            PausedLength[0] = 0
            clearWantedList()
            wanted.lastUpdate = currentTime - Wanted.Timer[0] + 1
        end
    end

    if isLoadingObjects[0] then
        goto skipWantedCommand
    end

    if Wanted.Enabled[0] and Wanted.Timer[0] <= currentTime - wanted.lastUpdate then
        if sampGetGamestate() ~= 3 then
            goto skipWantedTimer
        end

        if autoCapture[0] then
            goto skipWantedTimer
        end

        if (isPlayerAFK[0] or not isGameFocused[0]) and not isPlayerSpectating[0] then
            goto skipWantedTimer
        end

        if not wanted.lawyer then
            goto skipWantedTimer
        end

        if checkMuted() then
            goto skipWantedTimer
        end

        if (lockers.FactionLocker.isProcessing or lockers.FactionLocker.isBindActive) or 
           (lockers.BlackMarket.isProcessing or lockers.BlackMarket.isBindActive) then
            goto skipWantedTimer
        end

        sampSendChat("/wanted")
        wanted.lastUpdate = currentTime

        ::skipWantedTimer::
    end

    ::skipWantedCommand::
end

-- Functions Table
local functionsToRun = {
    {
        id = 1,
        name = "DownloadManager",
        func = function()
            if downloads then
                if downloads.isDownloading then
                    downloads:updateDownloads()
                end
                downloads:updateFetches()
            end
        end,
        interval = 100 / 1000,
        lastRun = 0,
        enabled = true,
        serverOnly = false
    },
    {
        id = 2,
        name = "AutoVest",
        func = function()
            checkAndSendVest(false)
        end,
        interval = 250 / 1000,
        lastRun = 0,
        enabled = true,
        serverOnly = true
    },
    {
        id = 3,
        name = "AutoAccept",
        func = function() 
            local success, message = checkAndAcceptVest(accepter.enable[0])
            if success and message then
                formattedAddChatMessage(message)
            end
        end,
        interval = 250 / 1000,
        lastRun = 0,
        enabled = true,
        serverOnly = true
    },
    {
        id = 4,
        name = "Keybinds",
        func = createKeybinds,
        interval = 0,
        lastRun = 0,
        enabled = true,
        serverOnly = false
    },
    {
        id = 5,
        name = "AutoCapture",
        func = createAutoCapture,
        interval = 200 / 1000,
        lastRun = 0,
        enabled = true,
        serverOnly = true
    },
    {
        id = 6,
        name = "GangZoneBounds",
        func = createGangZoneBounds,
        interval = 500 / 1000,
        lastRun = 0,
        enabled = true,
        serverOnly = true
    },
    {
        id = 7,
        name = "AutoFind",
        func = createAutoFind,
        interval = 500 / 1000,
        lastRun = 0,
        enabled = true,
        serverOnly = true
    },
    {
        id = 8,
        name = "SprunkSpam",
        func = createSprunkSpam,
        interval = 250 / 1000,
        lastRun = 0,
        enabled = true,
        serverOnly = true
    },
    {
        id = 9,
        name = "AFKCheck",
        func = createAFKCheck,
        interval = 250 / 1000,
        lastRun = 0,
        enabled = true,
        serverOnly = true
    },
    {
        id = 10,
        name = "DialogResponses",
        func = createDialogResponses,
        interval = 500 / 1000,
        lastRun = 0,
        enabled = true,
        serverOnly = true
    },
    {
        id = 11,
        name = "WantedCommand",
        func = createWantedCommand,
        interval = 500 / 1000,
        lastRun = 0,
        enabled = true,
        serverOnly = true
    },
    {
        id = 12,
        name = "VehicleStorage",
        func = function() 
            cursorActive[0] = sampIsCursorActive()
            chatInputActive[0] = sampIsChatInputActive()
            
            if VehicleStorage.enable[0] and VehicleStorage.menu[0] and (VehicleStorage.chatInputText[0] or VehicleStorage.chatInput[0]) then
                local showVehicleStorage = false
                
                if (VehicleStorage.chatInputText[0] and chatInputActive[0]) and sampGetChatInputText():find("/[vV]") or (VehicleStorage.chatInput[0] and chatInputActive[0]) then
                    showVehicleStorage = true
                end
                
                menu.VehicleStorage.window[0] = showVehicleStorage
            end
        end,
        interval = 50 / 1000,
        lastRun = 0,
        enabled = true,
        serverOnly = true
    },
    {
        id = 13,
        name = "LockerProcessing",
        func = function()
            for name, _ in pairs(lockers) do
                resetLockerProcessing(name, Lockers[name].Locations)
            end
        end,
        interval = 500 / 1000,
        lastRun = 0,
        enabled = true,
        serverOnly = true
    },
    {
        id = 14,
        name = "Radio",
        func = function()
            if isCharInAnyCar(ped) and Settings.noRadio[0] then
                currentRadio[0] = getRadioChannel()
            end
        end,
        interval = 1000 / 1000,
        lastRun = 0,
        enabled = true,
        serverOnly = true
    }
}

function functionListeners(onFunctionsStatus)
    local currentTime = os.clock()
    for _, item in ipairs(functionsToRun) do
        if item.enabled and (item.serverOnly and sampGetGamestate() == 3 or not item.serverOnly) and (currentTime - item.lastRun >= item.interval) then
            local ok, result = pcall(item.func)
            if not ok then
                logToFile(string.format("Error in %s function: %s", item.name, result), "error")
                item.errorCount = (item.errorCount or 0) + 1
                if item.errorCount >= 5 then
                    logToFile(string.format("%s function disabled after repeated errors.", item.name), "error")
                    item.enabled = false
                end
            else
                item.errorCount = 0
            end
            item.lastRun = currentTime
        end
    end

    if onFunctionsStatus and not functionListeners_Callback[0] then
        onFunctionsStatus()
        functionListeners_Callback[0] = true
    end
end

function updateCurrentPlayer(force)
    if force or (_str(CurrentPlayer.name) == "" or CurrentPlayer.id[0] == -1) then
        local result, playerId = sampGetPlayerIdByCharHandle(ped)
        if not result then
            return nil, nil
        end
        local nickname = sampGetPlayerNickname(playerId)
        if nickname == "" then
            return nil, nil
        end
        copy(CurrentPlayer.name, nickname)
        CurrentPlayer.id[0] = playerId
        debugMessage(string.format("Current player updated: %s (%d)", nickname, playerId), true, true)
        return _str(CurrentPlayer.name), CurrentPlayer.id[0]
    else
        return _str(CurrentPlayer.name), CurrentPlayer.id[0]
    end
end

local clientCommands = {
	vestnear = {
        cmd = "vestnear",
        desc = "Sends a vest offer to the nearest player",
        id = 1,
        func = function(cmd)
            local message = checkAndSendVest(true)
		    if message then
                formattedAddChatMessage(message)
            end
        end
    },
	repairnear = {
        cmd = "repairnear",
        desc = "Sends a repair request to the nearest player that is in a vehicle",
        id = 2,
        func = function(cmd)
            local found = false
            for _, player in ipairs(getVisiblePlayers(5, "car")) do
                sampSendChat(string.format("/repair %d 1", player.playerId))
                found = true
                break
            end
            if not found then
                formattedAddChatMessage("No suitable vehicle found to repair.")
            end
        end
    },
	sprintbind = {
        cmd = "sprintbind", 
        desc = "Automatic sprinting, will run faster when you press the sprint key",
        id = 3,
        func = function(cmd)
            Keybinds.SprintBind.Toggle[0] = toggleBind("SprintBind", Keybinds.SprintBind.Toggle[0])
        end
    },
	bikebind = {
        cmd = "bikebind", 
        desc = "Automatic pedalling for bikecycles, motorcycles will go faster",
        id = 4,
        func = function(cmd)
            Keybinds.BikeBind.Toggle[0] = toggleBind("BikeBind", Keybinds.BikeBind.Toggle[0])
        end
    },
	autofind = {
        cmd = "autofind",
        alt = {"af"},
        desc = "Repeativly finds a player every 20 seconds",
        id = 5,
        func = function(cmd, params)
            if not Settings.autoFind[0] then
                sampSendChat("/find " .. params)
                return
            end

            if checkMuted() then
                formattedAddChatMessage(string.format("You are muted, you cannot use the /%s command.", cmd))
                return
            end
    
            if string.len(params) < 1 then
                if autofind.enable then
                    formattedAddChatMessage("You are no longer finding anyone.")
                    autofind.enable = false
                    autofind.playerName = ""
                    autofind.playerId = -1

                    raceCheckpoints = {}
                else
                    formattedAddChatMessage(string.format("USAGE: /%s [playerid/partofname]", cmd))
                end
                return
            end

            if params == "inf" then
                formattedAddChatMessage(string.format("USAGE: /%s [playerid/partofname]", cmd))
                return
            end
    
            local result, playerid, name = findPlayer(params, false)
            if not result then
                formattedAddChatMessage("Invalid player specified.")
                return
            end
    
            if playerid == autofind.playerId then
                formattedAddChatMessage("You are already finding this player.")
                return
            end
    
            autofind.playerId = playerid
            autofind.playerName = name
            if autofind.enable then
                local displayName = name and name:gsub("_", " ") or "N/A"
                formattedAddChatMessage(string.format("Now finding: {%06x}%s (ID %d).", clr_REALGREEN, displayName, playerid))
                autofind.location = ""
                return
            end
    
            autofind.enable = true
            formattedAddChatMessage(string.format("Finding: {%06x}%s (ID %d). {%06x}Type /%s again to toggle off.", clr_REALGREEN, autofind.playerName:gsub("_", " "), autofind.playerId, clr_WHITE, cmd))
        end
    },
	autocap = {
        cmd = "autocap",
        alt = {"tcap", "ac"},
        desc = "Automatically types /capturf every 1.5 seconds",
        id = 6,
        func = function(cmd)
            autoCapture[0] = not autoCapture[0]
            formattedAddChatMessage(autoCapture[0] and  ("Starting capture attempt... {%06x}(type /%s to toggle)"):format(clr_YELLOW, cmd) or "Auto Capture ended.")
        end
    },
    capcheck = {
        cmd = "capcheck", 
        desc = "Automatically types /capturf at signcheck time",
        id = 7,
        func = function(cmd)
            local mode = _str(Settings.mode)
            if mode ~= "Family" and mode ~= "Faction" then
                formattedAddChatMessage("You are not in a family or faction.")
                return
            end

            if mode == "Family" then
                Family.turf[0] = toggleBind("Capture at Signcheck", Family.turf[0])
            elseif mode == "Faction" then
                Faction.turf[0] = toggleBind("Capture at Signcheck", Faction.turf[0])
            end
        end
    },
	autoguard = {
        cmd = "autoguard", 
        alt = {"autog", "ag"},
        desc = "Toggles auto guarding to vest automatically",
        id = 8,
        func = function(cmd)
            AutoVest.autoGuard[0] = toggleBind("Auto Send Guard", AutoVest.autoGuard[0])
        end
    },
	autovest = {
        cmd = "autovest",
        alt = {"avest", "av"},
        desc = "Automatically accepts vest offers from other players",
        id = 9,
        func = function(cmd)
            accepter.enable[0] = toggleBind("Auto Accept Vest", accepter.enable[0])
        end
    },
	ddmode = {
        cmd = "ddmode", 
        desc = "Toggles between DD and non-DD vesting",
        id = 10,
        func = function(cmd)
            AutoVest.donor[0] = toggleBind("DD Mode", AutoVest.donor[0])
            timers.Vest.timer = setDonorGuardTime(AutoVest.donor[0])
        end
    },
    vestall = {
        cmd = "vestall", 
        desc = "Allows you to offer vests to all players, bypasses any skin/color restrictions",
        id = 11,
        func = function(cmd)
            AutoVest.everyone[0] = toggleBind("Allow Everyone", AutoVest.everyone[0])
        end
    },
    sprunkspam = {
        cmd = "sprunkspam", 
        desc = "Opens a can of sprunk and heals you until full health",
        id = 12,
        func = function(cmd)
            if checkMuted() then
                formattedAddChatMessage(string.format("You are muted, you cannot use the /%s command.", cmd))
                return
            end
    
            if checkHeal() then
                formattedAddChatMessage(string.format("You have been attacked recently, you cannot use the /%s command.", cmd))
                return
            end
    
            local health = getCharHealth(ped) - hzrpHealth[0]
            if health == 100 then
                formattedAddChatMessage("You already have full health.")
                return
            end
    
            local result, playerId = sampGetPlayerIdByCharHandle(ped)
            if not result then
                return
            end
    
            if sampGetPlayerSpecialAction(playerId) == 23 then
                formattedAddChatMessage("You are already using a can of sprunk.")
                return
            end
    
            sampSendChat("/usesprunk")
        end
    },
    vstorage = {
        cmd = "v",
        alt = {"vstorage", "vst"},
        desc = "Opens or spawns from vehicle storage via slot ID or partial vehicle name",
        id = 13,
        func = function(cmd, params)
            if not VehicleStorage.enable[0] then
                sampSendChat("/vst")
                return
            end

            if not params or params == "" then
                if VehicleStorage.menu[0] and (not VehicleStorage.chatInputText[0] and not VehicleStorage.chatInput[0]) then
                    menu.VehicleStorage.window[0] = not menu.VehicleStorage.window[0]
                else
                    sampSendChat("/vst")
                end
                formattedAddChatMessage(string.format("USAGE: /%s [slot id/partial vehicle name]", cmd))
                return
            end

            local playerName, playerId = updateCurrentPlayer(false)
            if not playerName or not playerId then
                formattedAddChatMessage("Current playing player not found!")
                return
            end
    
            VehicleStorage.Vehicles[playerName] = VehicleStorage.Vehicles[playerName] or {}
            local vehsForPlayer = VehicleStorage.Vehicles[playerName]
    
            if #vehsForPlayer == 0 then
                formattedAddChatMessage("Your vehicles are not yet populated! Spawning selected vehicle if valid...")
                vehicles.spawning = true

                local possibleIndex = tonumber(params)
                vehicles.currentIndex = (possibleIndex and possibleIndex > 0) and (possibleIndex - 1) or -1
                sampSendChat("/vst")
                return
            end

            if params ~= "inf" then
                local parsedIndex = tonumber(params)
                if parsedIndex then
                    if parsedIndex < 1 or parsedIndex > 20 then
                        formattedAddChatMessage("Please pick a number between 1 and 20!")
                        return
                    end
        
                    local serverIndex = parsedIndex - 1
        
                    local foundNumeric = false
                    for _, vehicleData in ipairs(vehsForPlayer) do
                        if vehicleData.id == serverIndex then
                            foundNumeric = true
                            vehicles.spawning = true
                            vehicles.currentIndex = serverIndex
                            sampSendChat("/vst")
                            break
                        end
                    end
        
                    if not foundNumeric then
                        formattedAddChatMessage("No vehicle found at that slot or invalid slot used!")
                    end
                    return
                end
            end

            local nameMatches = findVehiclesByName(vehsForPlayer, params)
            local matchCount = #nameMatches
    
            if matchCount == 0 then
                formattedAddChatMessage(("No vehicles found matching '%s'!"):format(params))
                return
            elseif matchCount == 1 then
                local matchedVehicle = nameMatches[1]
                vehicles.spawning = true
                vehicles.currentIndex = matchedVehicle.id
                sampSendChat("/vst")
            else
                formattedAddChatMessage(("Multiple matches for '%s' found:"):format(params))
                for _, vData in ipairs(nameMatches) do
                    local userSlot = (vData.id or 0) + 1
                    formattedAddChatMessage(
                        ("[Slot %d] Vehicle: %s, Status: %s, Location: %s"):format(
                            userSlot,
                            vData.vehicle,
                            vData.status or "N/A",
                            vData.location or "N/A"
                        )
                    )
                end
                formattedAddChatMessage(string.format("Use /%s [Slot ID] for the specific vehicle you want.", cmd))
            end
        end
    },
    resetvst = {
        cmd = "resetvst", 
        alt = {"rvst"},
        desc = "Resets your vehicle storage, will populate vehicles again for the menu",
        id = 14,
        func = function(cmd)
            resetVehicleStorage()
        end
    },
    autofarm = {
        cmd = "autofarm",
        desc = "Auto farm job, just type /farm while in harvest truck and drive!",
        id = 15,
        func = function(cmd)
            Settings.autoFarm[0] = toggleBind("Auto Farm", Settings.autoFarm[0])
        end
    },
    autopicklock = {
        cmd = "autopicklock",
        desc = "Auto picklock on failure or success [Good for leveling up]",
        id = 16,
        func = function(cmd, params)
            if #params < 1 then
                formattedAddChatMessage(string.format("USAGE: /%s [success|fail]", cmd))
                formattedAddChatMessage(string.format("Success: {%06x}Locks personal vehicle and picks the lock again. (Good for leveling up)", clr_GREY))
                formattedAddChatMessage(string.format("Fail: {%06x}Keeps trying to pick the lock on failure.", clr_GREY))
            elseif params:match("^success$") then
                formattedAddChatMessage(string.format("Success: {%06x}Locks personal vehicle and picks the lock again. (Good for leveling up)", clr_GREY))
                Settings.autoPicklockOnSuccess[0] = toggleBind("Auto Picklock On Success", Settings.autoPicklockOnSuccess[0])
            elseif params:match("^fail$") then
                formattedAddChatMessage(string.format("Fail: {%06x}Keeps trying to pick the lock on failure.", clr_GREY))
                Settings.autoPicklockOnFail[0] = toggleBind("Auto Picklock On Fail", Settings.autoPicklockOnFail[0])
            else
                formattedAddChatMessage(string.format("USAGE: /%s [success|fail]", cmd))
            end
        end
    },
    autobadge = {
        cmd = "autobadge",
        desc = "Automatically types /badge upon spawning",
        id = 17,
        func = function(cmd)
            Faction.autoBadge[0] = toggleBind("Auto Badge", Faction.autoBadge[0])
        end
    },
    reconnect = {
        cmd = "recon",
        desc = "Reconnects you to the server",
        id = 18,
        func = function(cmd)
            reconnectToServer()
        end
    },
    autoreconnect = {
        cmd = "autorecon",
        desc = "Auto reconnect (rejection, closure, ban, or disconnection)",
        id = 19,
        func = function(cmd)
            Settings.autoReconnect[0] = toggleBind("Auto Reconnect", Settings.autoReconnect[0])
        end
    },
    name = {
        cmd = "name",
        desc = "Change your name and reconnect to the server",
        id = 20,
        func = function(cmd, params)
            if #params < 1 then
                formattedAddChatMessage(string.format("USAGE: /%s [newname]", cmd))
                return
            end

            if not params:match("_") then
                formattedAddChatMessage("Your name must contain an underscore (_).")
                return
            end

            sampSetLocalPlayerName(params)
            formattedAddChatMessage(string.format("Your name has been changed to {%06x}%s.", clr_GREY, params))
            reconnectToServer()
        end
    },
    changemode = {
        cmd = "changemode",
        alt = {"cm", "switchmode"},
        desc = "Switch between modes (faction, family)",
        id = 21,
        func = function(cmd, params)
            if #params < 1 then
                formattedAddChatMessage(string.format("Current Mode: {%06x}%s.", clr_GREY, _str(Settings.mode) or "N/A"))
                formattedAddChatMessage(string.format("USAGE: /%s [civ|fac|fam]", cmd))
            elseif params:match("^[Cc][Ii][Vv]$") then
                local modeName = "Civilian"
                formattedAddChatMessage(string.format("You have changed your mode to {%06x}%s.", clr_GREY, modeName))

                copy(Settings.mode, modeName)
            elseif params:match("^[Ff][Aa][Cc]$") then
                local modeName = "Faction"
                formattedAddChatMessage(string.format("You have changed your mode to {%06x}%s.", clr_ARES, modeName))

                copy(Settings.mode, modeName)
            elseif params:match("^[Ff][Aa][Mm]$") then
                local modeName = "Family"
                formattedAddChatMessage(string.format("You have changed your mode to {%06x}%s.", clr_YELLOW, modeName))

                copy(Settings.mode, modeName)
            else
                formattedAddChatMessage(string.format("USAGE: /%s [civ|fac|fam]", cmd))
            end
        end
    },
    changeweather = {
        cmd = "changeweather",
        alt = {"cw"},
        desc = "Weather settings (ID, toggle, list)",
        id = 22,
        func = function(cmd, params)
            if #params < 1 then
                formattedAddChatMessage(string.format(
                    "Status: {%06x}%s{%06x}, Weather: {%06x}%s (%d).",
                    TimeAndWeather.modifyWeather[0] and clr_REALGREEN or clr_REALRED, 
                    TimeAndWeather.modifyWeather[0] and "On" or "Off",
                    clr_WHITE,
                    clr_LIGHTBLUE, 
                    getWeatherName(TimeAndWeather.weather[0]),
                    TimeAndWeather.weather[0]
                ))
                formattedAddChatMessage(string.format("Server: {%06x}%s (%d).", clr_LIGHTBLUE, getWeatherName(TimeAndWeather.serverWeather[0]), TimeAndWeather.serverWeather[0]))
                formattedAddChatMessage(string.format("USAGE: /%s [weatherId|tgl|list]", cmd))
                return
            end

            if params:match("^tgl$") then
                TimeAndWeather.modifyWeather[0] = toggleBind("Weather", TimeAndWeather.modifyWeather[0])

                if TimeAndWeather.modifyWeather[0] then
                    setWeather(TimeAndWeather.weather[0])
                else
                    setWeather(TimeAndWeather.serverWeather or 2)
                end
            elseif params:match("^list$") then
                local messages = ""
                for i = 0, 22 do
                    messages = messages .. string.format("Weather ID: {%06x}%d{%06x} (%s)\n", clr_LIGHTBLUE, i, clr_WHITE, getWeatherName(i))
                end

                local title = string.format("{%06x}%s{%06x} - Weather List", clr_GREY, shortName:upper(), clr_WHITE)
                sampShowDialog(dialogIds.weather.id, title, messages, "Select", "Close", 2)
            else
                local weatherId = tonumber(params)
                if weatherId and weatherId >= 0 and weatherId <= 50 then
                    TimeAndWeather.weather[0] = weatherId
                    formattedAddChatMessage(string.format("Weather has been set to {%06x}%s (%d).", clr_LIGHTBLUE, getWeatherName(weatherId), weatherId))

                    if TimeAndWeather.modifyWeather[0] then
                        setWeather(weatherId)
                    end
                else
                    formattedAddChatMessage(string.format("USAGE: /%s [weatherId|tgl|list]", cmd))
                end
            end
        end
    },
    changetime = {
        cmd = "changetime",
        alt = {"ct"},
        desc = "Time settings (hour:minute, toggle, list)",
        id = 23,
        func = function(cmd, params)
            if #params < 1 then
                formattedAddChatMessage(string.format("Status: {%06x}%s{%06x}, Time: {%06x}%s (%02d:%02d).", TimeAndWeather.modifyTime[0] and clr_REALGREEN or clr_REALRED, TimeAndWeather.modifyTime[0] and "On" or "Off", clr_WHITE, clr_LIGHTBLUE, getTimeName(TimeAndWeather.hour[0]), TimeAndWeather.hour[0], TimeAndWeather.minute[0]))
                formattedAddChatMessage(string.format("Server: {%06x}%s (%02d:%02d).", clr_LIGHTBLUE, getTimeName(TimeAndWeather.serverHour[0]), TimeAndWeather.serverHour[0], TimeAndWeather.serverMinute[0]))
                formattedAddChatMessage(string.format("USAGE: /%s [hour(:minute)|tgl] e.g., '/%s 12:30'", cmd, cmd))
                return
            end
    
            if params:match("^tgl$") then
                TimeAndWeather.modifyTime[0] = toggleBind("Time", TimeAndWeather.modifyTime[0])
                if TimeAndWeather.modifyTime[0] then
                    setTime(TimeAndWeather.hour[0], TimeAndWeather.minute[0])
                else
                    setTime(TimeAndWeather.serverHour[0], TimeAndWeather.serverMinute[0])
                end
            else
                local hour, minute = params:match("^(%d+):?(%d*)$")
                hour = tonumber(hour)
                minute = tonumber(minute) or 0
    
                if hour and hour >= 0 and hour <= 23 and minute >= 0 and minute <= 59 then
                    TimeAndWeather.hour[0] = hour
                    TimeAndWeather.minute[0] = minute
                    formattedAddChatMessage(string.format("Time has been set to {%06x}%s (%02d:%02d).", clr_LIGHTBLUE, getTimeName(hour), hour, minute))
    
                    if TimeAndWeather.modifyTime[0] then
                        setTime(hour, minute)
                    end
                else
                    formattedAddChatMessage(string.format("USAGE: /%s [hour(:minute)|tgl] e.g., '/%s 12:30'", cmd, cmd))
                end
            end
        end
    },
    radio = {
        cmd = "radio",
        desc = "Radio settings (channel, toggle, favorite, list)",
        id = 24,
        func = function(cmd, params)
            if not isCharInAnyCar(ped) then
                formattedAddChatMessage("You must be in a vehicle to use this command.")
                return
            end

            if isCharInAnyPoliceVehicle(ped) then
                formattedAddChatMessage("You cannot use this command while in a police vehicle.")
                return
            end

            if #params < 1 then
                formattedAddChatMessage(string.format(
                    "Status: {%06x}%s{%06x}, Current Radio: {%06x}%s.", 
                    Settings.noRadio[0] and clr_GREEN or clr_RED, 
                    Settings.noRadio[0] and "On" or "Off",
                    clr_WHITE,
                    clr_LIGHTBLUE, 
                    Settings.noRadio[0] and getRadioStationName(currentRadio[0]) or "Radio Off"
                ))
                formattedAddChatMessage(string.format("USAGE: /%s [channel|tgl|fav|list]", cmd))
                return
            end

            if params:match("^tgl$") then
                Settings.noRadio[0] = toggleBind("Radio", Settings.noRadio[0])

                lua_thread.create(function()
                    if isCharInAnyCar(ped) and not Settings.noRadio[0] then
                        setRadioChannel(12)
                        wait(500)
                    end
    
                    toggleRadio(Settings.noRadio[0])

                    if Settings.noRadio[0] then
                        wait(500)
                        setRadioChannel(Settings.favoriteRadio[0])
                        formattedAddChatMessage(string.format("Radio has been turned on, favorite channel set to {%06x}%s.", clr_LIGHTBLUE, getRadioStationName(Settings.favoriteRadio[0])))
                        return
                    end
                end)
            elseif params:match("^fav%s*(%d*)") then
                local newParams = params:match("^fav%s*(%d*)")
                if #newParams < 1 then
                    setRadioChannel(Settings.favoriteRadio[0])
                    formattedAddChatMessage(string.format("Favorite radio channel has been set to {%06x}%s.", clr_LIGHTBLUE, getRadioStationName(Settings.favoriteRadio[0])))
                else
                    local channel = tonumber(newParams)
                    if channel and channel >= 0 and channel <= 11 then
                        formattedAddChatMessage(string.format("Favorite radio channel has been set to {%06x}%s.", clr_LIGHTBLUE, getRadioStationName(channel)))

                        -- Fix user tracks
                        if channel == 11 then channel = 24 end

                        Settings.favoriteRadio[0] = channel

                        setRadioChannel(channel)
                    else
                        formattedAddChatMessage(string.format("USAGE: /%s [channel|tgl|fav|list]", cmd))
                    end
                end
            elseif params:match("^list$") then
                local messages = ""
                for i = 0, 12 do
                    messages = messages .. string.format("%d: {%06x}%s{%06x} - {%06x}%s\n", i, clr_LIGHTBLUE, getRadioStationName(i), clr_WHITE, clr_GREY, getRadioStationDesc(i))
                end

                local title = string.format("{%06x}%s{%06x} - Radio List", clr_GREY, shortName:upper(), clr_WHITE)
                sampShowDialog(dialogIds.radio.id, title, messages, "Select", "Close", 2)
            else
                local channel = tonumber(params)
                if channel and channel >= 0 and channel <= 11 then
                    formattedAddChatMessage(string.format("Radio channel has been set to {%06x}%s.", clr_LIGHTBLUE, getRadioStationName(channel)))
                    lua_thread.create(function()
                        if not Settings.noRadio[0] then
                            Settings.noRadio[0] = true
                            toggleRadio(true)
                            wait(500)
                        end

                        -- Fix user tracks
                        if channel == 11 then channel = 24 end

                        setRadioChannel(channel)
                    end)
                else
                    formattedAddChatMessage(string.format("USAGE: /%s [channel|tgl|fav|list]", cmd))
                end
            end
        end
    },
    secondarybackup = {
        cmd = "secondarybackup",
        alt = {"sb"},
        desc = "Calls secondary backup over department radio or portable radio",
        id = 25,
        func = function(cmd)
            Settings.callSecondaryBackup[0] = toggleBind("Secondary Backup", Settings.callSecondaryBackup[0])
        end
    },
    playerradio = {
        cmd = "playerradio",
        desc = "Allows player set radio stations to be played",
        id = 26,
        func = function(cmd)
            Settings.AllowPlayerRadio[0] = toggleBind("Player Radio", Settings.AllowPlayerRadio[0])
        end
    },
    hzradio = {
        cmd = "hzradio",
        alt = {"hzr"},
        desc = "Disable the horizon radio from being played",
        id = 26,
        func = function(cmd)
            Settings.HZRadio[0] = toggleBind("Horizon Radio", Settings.HZRadio[0])
        end
    },
    loginmusic = {
        cmd = "loginmusic",
        alt = {"lm"},
        desc = "Disables the horizon login music",
        id = 27,
        func = function(cmd)
            Settings.LoginMusic[0] = toggleBind("Login Music", Settings.LoginMusic[0])
        end
    },
    hidechargereporter = {
        cmd = "hidechargereporter",
        alt = {"hcr"},
        desc = "Hides the first part of the charge reporter",
        id = 28,
        func = function(cmd)
            Settings.Faction.hideChargeReporter[0] = toggleBind("Combined Charge Reporter", Settings.Faction.hideChargeReporter[0])
        end
    },
    hidearrestreporter = {
        cmd = "hidearrestreporter",
        alt = {"har"},
        desc = "Hides the first part of the arrest reporter",
        id = 29,
        func = function(cmd)
            Settings.Faction.hideArrestReporter[0] = toggleBind("Combined Arrest Reporter", Settings.Faction.hideArrestReporter[0])
        end
    },
    wanted = {
        cmd = "wanted",
        desc = "Displays the wanted list in the chat",
        id = 30,
        func = function(cmd)
            if not Wanted.Enabled[0] or not wanted.lawyer then
                sampSendChat("/wanted")
                return
            end

            sampAddChatMessage("__________WANTED LIST__________", clr_ORANGE)
            if Wanted.List and #Wanted.List > 0 then
                for _, entry in ipairs(Wanted.List) do
                    local wantedString = formatWantedString(entry, false, false)

                    sampAddChatMessage(wantedString, clr_WHITE)
                end
            else
                sampAddChatMessage("No current wanted suspects.", clr_WHITE)
            end
            sampAddChatMessage("________________________________", clr_ORANGE)
        end
    },
    blankmessages = {
        cmd = "blankmessages",
        desc = "Removes the blank messages in the chat after you login",
        id = 31,
        func = function(cmd)
            Settings.blankMessagesAtConnection[0] = toggleBind("Remove Blank Messages", Settings.blankMessagesAtConnection[0])
            formattedAddChatMessage("This only removes the blank messages after you have signed in to the server.", clr_YELLOW)
        end
    },
    atm = {
        cmd = "atm",
        desc = "Displays the ATM menu",
        id = 32,
        func = function(cmd)
            local result = false
            local x, y, z = getCharCoordinates(ped)
            for _, object in pairs(getAllObjects()) do
                local modelId = getObjectModel(object)
                local _, positionX, positionY, positionZ = getObjectCoordinates(object)
                if modelId == ATMObjectId[0] and getDistanceBetweenCoords3d(x, y, z, positionX, positionY, positionZ) < 3.0 then
                    result = true
                end
            end

            if result then
                menu.ATM.handBalance[0] = getPlayerMoney()
                menu.ATM.window[0] = not menu.ATM.window[0]
                sampSendChat("/abalance")
            else
                formattedAddChatMessage("You are not close enough to an ATM.", clr_YELLOW)
            end
        end
    },
    sun = {
        cmd = "sun",
        desc = "Toggles the sun",
        id = 33,
        func = function(cmd)
            TimeAndWeather.enableSun[0] = toggleBind("Sun", TimeAndWeather.enableSun[0])
            toggleSun(TimeAndWeather.enableSun[0])
        end
    },
    fastmap = {
        cmd = "fastmap",
        desc = "Toggles the fast map",
        id = 34,
        func = function(cmd)
            FastMap.Enable[0] = toggleBind("Fast Map", FastMap.Enable[0])
        end
    }
}

local autobindCommands = {
    [""] = function()
        menu.Settings.window[0] = not menu.Settings.window[0]
    end,
    ["help"] = function(newParams, cmd, alias)
        if #newParams < 1 then
            formattedAddChatMessage(string.format("%s | Type '/%s %s desc' to display the description of all commands.", cmd:upperFirst(), alias, cmd), clr_GREY)
            formattedAddChatMessage(string.format("/%s {%06x}cmds, detectmode, getskin, getanim, reload, debug, saveall, loadall", alias, clr_GREY))
            formattedAddChatMessage(string.format("/%s {%06x}skins, names, bms, locker, charges", alias, clr_GREY))
        elseif newParams:match("^desc$") then
            local commandDescriptions = {
                {cmd = "", desc = "Opens the autobind main menu"},
                {cmd = "version", desc = "Displays the version of the script"},
                {cmd = "cmds", desc = "Lists all available commands"},
                {cmd = "getskin", desc = "Gets the skin ID of a player"},
                {cmd = "getanim", desc = "Gets the anim ID of a player"},
                {cmd = "reload", desc = "Reloads the script"},  
                {cmd = "debug", desc = "Displays debug messages"},
                {cmd = "skins", desc = "Opens the skins menu"},
                {cmd = "names", desc = "Opens the names menu"},
                {cmd = "bms", desc = "Opens the black market menu"},
                {cmd = "locker", desc = "Opens the faction locker menu"},
                {cmd = "charges", desc = "Opens the charges menu"},
                {cmd = "detectmode", desc = "Delects the mode"},
                {cmd = "saveall", desc = "Saves all configs"},
                {cmd = "loadall", desc = "Loads all configs"}
            }
            
            local dialogContent = ""
            for index, command in ipairs(commandDescriptions) do
                local cmdText = command.cmd ~= "" and string.format("%s '%s'", alias, command.cmd) or alias
                dialogContent = dialogContent .. string.format("{%06x}/%s{%06x} - {%06x}%s.%s", clr_YELLOW, cmdText, clr_WHITE, clr_GREY, command.desc, index == #commandDescriptions and "" or "\n")
            end

            sampShowDialog(
                dialogIds.abCommand.help, 
                string.format("{%06x}%s{%06x} - Command Descriptions", clr_GREY, shortName:upper(), clr_WHITE),
                dialogContent,
                "Close", 
                "", 
                0
            )
        else
            formattedAddChatMessage(string.format("USAGE: '/%s %s desc' for more information.", alias, cmd))
        end
    end,
    ["version"] = function(newParams, cmd, alias)
        formattedAddChatMessage(string.format("%s{%06x} v%s", scriptName:upperFirst(), clr_YELLOW, scriptVersion), clr_WHITE)
        formattedAddChatMessage(string.format("Beta: %s (Repository: %s)", Settings.fetchBeta[0] and "Yes" or "No", getBranchFile()), clr_WHITE)
        local versionTable = parseVersionString(scriptVersion)
        if versionTable.prereleaseType and versionTable.prereleaseNumber and versionTable.prerelease then
            formattedAddChatMessage(string.format("Prerelease: %s%s%s", versionTable.prereleaseType, versionTable.prereleaseNumber and " " .. versionTable.prereleaseNumber or "", versionTable.prerelease and " (" .. versionTable.prerelease .. ")" or ""), clr_WHITE)
        end
    end,
    ["cmds"] = function(newParams, cmd, alias)
        if #newParams < 1 then
            formattedAddChatMessage(string.format("%s | Type '/%s %s [desc|alts]' to display the description of all commands.", cmd:upperFirst(), alias, cmd), clr_GREY)
            local commandsList = {}
            local commandCount = 0
            for _, command in pairs(clientCommands) do
                if command.cmd ~= "wanted" then
                    table.insert(commandsList, string.format("/%s", command.cmd))
                    commandCount = commandCount + 1
                end
            end
            table.sort(commandsList)

            local maxLineLength = 80

            local currentLine = {}
            local currentLength = 0

            for i, cmd in ipairs(commandsList) do
                local cmdLength = #cmd
                local sepLength = (#currentLine > 0) and 2 or 0

                if currentLength + sepLength + cmdLength > maxLineLength then
                    formattedAddChatMessage(table.concat(currentLine, ", "))
                    currentLine = { cmd }
                    currentLength = cmdLength
                else
                    table.insert(currentLine, cmd)
                    currentLength = currentLength + sepLength + cmdLength
                end
            end

            if #currentLine > 0 then
                formattedAddChatMessage(table.concat(currentLine, ", "))
            end

            formattedAddChatMessage(string.format("%d commands available.", commandCount), clr_GREY)
        elseif newParams:match("^desc$") then
            local sortedCommands = {}
            for _, command in pairs(clientCommands) do
                if command.cmd ~= "wanted" then
                    table.insert(sortedCommands, command)
                end
            end
            table.sort(sortedCommands, function(a, b) return a.id < b.id end)

            local commandList = ""
            for index, command in pairs(sortedCommands) do
                commandList = commandList .. string.format("{%06x}/%s {%06x}- %s.\n", clr_YELLOW, command.cmd, clr_GREY, command.desc)
            end

            sampShowDialog(
                dialogIds.abCommand.cmds, 
                string.format("{%06x}%s{%06x} - Command Descriptions", clr_GREY, shortName:upper(), clr_WHITE), 
                commandList, 
                "Close", 
                "", 
                0
            )
        elseif newParams:match("^alts$") then
            local sortedCommands = {}
            for _, command in pairs(clientCommands) do
                table.insert(sortedCommands, command)
            end
            table.sort(sortedCommands, function(a, b) return a.id < b.id end)

            for _, command in pairs(sortedCommands) do
                if command.alt then
                    local altList = {}
                    for _, alt in ipairs(command.alt) do
                        table.insert(altList, "/" .. alt)
                    end
                    formattedAddChatMessage(string.format("/%s {%06x}- %s.", command.cmd, clr_GREY, table.concat(altList, ", ")))
                end
            end
        else
            formattedAddChatMessage(string.format("USAGE: '/%s %s [desc|alts]' for more information.", alias, cmd))
        end
    end,
    ["saveall"] = function()
        saveAllConfigs()
        formattedAddChatMessage("All configs have been saved.")
    end,
    ["loadall"] = function()
        loadAllConfigs()
        formattedAddChatMessage("All configs have been loaded.")
    end,
    ["getskin"] = function(newParams, cmd, alias)
        if #newParams < 1 then
            formattedAddChatMessage(string.format("USAGE: /%s %s [playerid/partofname]", alias, cmd))
            return
        end

        local result, playerId, name = findPlayer(newParams, true)
        if not result then
            formattedAddChatMessage("Invalid player specified.")
            return
        end

        local result, peds = sampGetCharHandleBySampPlayerId(playerId)
        local _, sampPlayerId = sampGetPlayerIdByCharHandle(ped)
        if sampPlayerId == playerId then
            peds = ped
            result = true
        end

        formattedAddChatMessage(result and string.format("Skin ID: %d", getCharModel(peds)) or "Player is not in your view.")
    end,
    ["getanim"] = function(newParams, cmd, alias)
        if #newParams < 1 then
            formattedAddChatMessage(string.format("USAGE: /%s %s [playerid/partofname]", alias, cmd))
            return
        end

        local result, playerId, name = findPlayer(newParams, true)
        if not result then
            formattedAddChatMessage("Invalid player specified.")
            return
        end

        formattedAddChatMessage(result and string.format("Anim ID: %d", sampGetPlayerAnimationId(playerId)) or "Player is not in your view.")
    end,
    ["names"] = function()
        menu.Names.window[0] = not menu.Names.window[0]
    end,
    ["charges"] = function()
        menu.Charges.window[0] = not menu.Charges.window[0]
    end,
    ["skins"] = function()
        menu.Skins.window[0] = not menu.Skins.window[0]
    end,
    ["bms"] = function()

    end,
    ["locker"] = function()

    end,
    ["reload"] = function()
        formattedAddChatMessage("This script will be reloaded in 1 second, please wait.")
        lua_thread.create(function()
            wait(1000)
            thisScript():reload()
        end)
    end,
    ["debug"] = function()
        Settings.enableDebugMessages[0] = not Settings.enableDebugMessages[0]
        formattedAddChatMessage(string.format("Debug messages are now %s.", Settings.enableDebugMessages[0] and "enabled" or "disabled"))
    end,
    ["detectmode"] = function()
        formattedAddChatMessage("Detecting mode...")
        sampSendChat("/stats")
        statsCmdSent[0] = true
        CurrentPlayer.welcomeMessage[0] = true
    end
}

function registerAutobindCommands()
    local function handleChatCommand(alias, params)
        local command, newParams = params:match("^(%S*)%s*(.*)")
        if autobindCommands[command] then
            local ok, result = pcall(autobindCommands[command], newParams, command, alias)
            if not ok then
                formattedAddChatMessage(string.format("Error in command /%s: %s", command, result))
            end
        else
            formattedAddChatMessage(string.format("USAGE: '/%s help' for more information.", alias))
        end
    end

    for _, command in pairs({scriptName, shortName}) do
        if sampIsChatCommandDefined(command) then
            sampUnregisterChatCommand(command)
        end

        sampRegisterChatCommand(command, function(params)
            handleChatCommand(command, params)
        end)
    end
end

function registerClientCommands()
    for _, command in pairs(clientCommands) do
        if sampIsChatCommandDefined(command.cmd) then
            sampUnregisterChatCommand(command.cmd)
        end

        if command.alt then
            for _, alt in ipairs(command.alt) do
                if sampIsChatCommandDefined(alt) then
                    sampUnregisterChatCommand(alt)
                end

                sampRegisterChatCommand(alt, function(params)
                    local ok, result = pcall(command.func, alt, params)
                    if not ok then
                        logToFile(string.format("Error in alt command /%s: %s", alt, result), "error")
                    end
                end)
            end
        end

        sampRegisterChatCommand(command.cmd, function(params)
            local ok, result = pcall(command.func, command.cmd, params)
            if not ok then
                logToFile(string.format("Error in command /%s: %s", command.cmd, result), "error")
            end
        end)
    end
end

function onScriptTerminate(scr, quitGame)
	if scr == script.this then
		for _, command in pairs(clientCommands) do
			sampUnregisterChatCommand(command.cmd)
		end

        saveAllConfigs()
	end
end

function handleCapture(mode)
    if mode ~= "Family" and mode ~= "Faction" then
        return
    end

    local currentTime = os.clock()
    if currentTime - timers.Capture.sentTime <= timers.Capture.timeOut then
        return
    end

    if checkMuted() or checkAdminDuty() then
        return
    end

    if mode == "Family" then
        if Family.point[0] then
            sampSendChat("/capture")
            timers.Capture.sentTime = currentTime
            if Family.disableAfterCapturing[0] then
                Family.point[0] = false
            end
            return
        end

        if Family.turf[0] then
            sampSendChat("/capturf")
            timers.Capture.sentTime = currentTime
            if Family.disableAfterCapturing[0] then
                Family.turf[0] = false
            end
            return
        end
    elseif mode == "Faction" then
        if Faction.turf[0] then
            sampSendChat("/capturf")
            timers.Capture.sentTime = currentTime
            return
        end
    end
end

function correctKeyName(keyName)
	return keyName:gsub("Left ", ""):gsub("Right ", ""):gsub("Context ", ""):gsub("Numpad", "Num")
end

function getKeybindKeys(bind)
    local keybind = Keybinds[bind]
    if not keybind then
        return ""
    end

    if #keybind.Keys == 0 then
        return ""
    end

    local keys = {}
    for _, key in ipairs(keybind.Keys) do
        local keyName = vk.id_to_name(key)
        if keyName then
            local correctedKeyName = correctKeyName(keyName)
            table.insert(keys, correctedKeyName)
        else
            table.insert(keys, "Unknown Key")
        end
    end
    return table.concat(keys, " + ")
end

local messageHandlers = {
    {   -- Time Change (Auto Capture)
        pattern = "^The time is now (%d+):(%d+)%.$", -- The time is now 22:00.
        color = clrRGBA["WHITE"],
        action = function(hour, minute)
            lua_thread.create(function()
                wait(0)
                handleCapture(_str(Settings.mode))
            end)

            if hour and minute then
                return {clrRGBA["WHITE"], string.format("The time is now %s:%s.", hour, minute)}
            end
        end
    },
    {   -- Welcome to Horizon Roleplay, Firstname Lastname.
        pattern = "^Welcome to Horizon Roleplay, (.-)%.$",
        color = clrRGBA["NEWS"],
        action = function(name)
            if name then
                local playerName, playerId = updateCurrentPlayer(true)
                if not playerName or not playerId then
                    return
                end

                lua_thread.create(function()
                    wait(0)
                    sampSendChat("/stats")
                    statsCmdSent[0] = true
                    debugMessage("statsCmdSent set to true", true, true)

                    wait(500)
                    CurrentPlayer.welcomeMessage[0] = true
                    debugMessage("welcomeMessage set to true", true, true)
                end)

                return {clrRGBA["NEWS"], string.format("Welcome to Horizon Roleplay, {%06x}%s.", clr_GREY, name)}
            end
        end
    },
    {   -- MOTD
        pattern = "^([Family|" .. table.concat(factions.names, "|") .. "|LSFMD].+) MOTD: (.+)",
        color = clrRGBA["YELLOW"],
        action = function(type, motdMsg)
            debugMessage(string.format("%s %s", type, motdMsg), false, true)

            return {clrRGBA["DEPTRADIO"], string.format("%s MOTD: %s", type, motdMsg)}
        end
    },
    {   -- Set Frequency Message
        pattern = "You have set the frequency of your portable radio to (-?%d+) kHz.",
        color = clrRGBA["WHITE"],
        action = function(freq)
            
        end
    },
    {   -- Radio Message
        pattern = "%*%* Radio %((%-?%d+) kHz%) %*%* (.-): (.+)",
        color = clrRGBA["PUBLICRADIO_COLOR"],
        action = function(freq, playerName, message)
            local playerId = sampGetPlayerIdByNickname(playerName:gsub("%s+", "_"))
            if playerId then
                local playerColor = sampGetPlayerColor(playerId)
                return {clrRGBA["PUBLICRADIO_COLOR"], string.format("** %s Radio ** {%06x}%s (%d){%06x}: %s", _str(Settings.mode), colors.changeAlpha(playerColor, 0), playerName, playerId, clr_PUBLICRADIO_COLOR, message)}
            end
        end
    },
    {   -- Line 1 Stats
        pattern = "(.-)%s*-%s*%(Level%:%s*(.-)%)%s*-%s*%(Playing%s*hours%:%s*(.-)%)%s*-%s*%(Gender%:%s*(.-)%)%s*-%s*%(Age%:%s*(.-)%)%s*-%s*%(Phone%s*number%:%s*(.-)%)%s*-%s*%(Warnings%:%s*(.-)%)?$",
        color = clrRGBA["WHITE"],
        action = function(name, level, hours, gender, age, number, warnings)
            if statsCmdSent[0] then
                return false
            end
        end
    },
    {   -- Line 2 Stats
        pattern = "^%((.-)%)%s*-%s*%(Rank%:%s*(.-)%)%s*-%s*%((.-)%)%s*-%s*%(Job%:%s*(.-)%)%s*-%s*%(Job%s*2:%s*(.-)%)?$",
        color = clrRGBA["FORSTATS"],
        action = function(type, rank, division, job, job2)
            if statsCmdSent[0] then
                local detectPattern = "^Lawyer %[lvl%: (.-)%]$"
                local lawyerLevel = job:match(detectPattern) or job2:match(detectPattern)
                if lawyerLevel then
                    wanted.lawyer = true
                else
                    wanted.lawyer = false
                end

                local typeName = type:gsub("Faction: ", ""):gsub("Family: ", "")
                if type:match("^Faction%:%s*None$") then
                    copy(Settings.mode, "Civilian")
                    copy(Faction.type, typeName)
                elseif type:match("^Faction%:%s*(.-)$") and factions.active[typeName] then
                    copy(Settings.mode, "Faction")
                    copy(Faction.type, typeName)

                    wanted.lawyer = true

                    if typeName == "ARES" then
                        local aresPriceMapping = {
                            ["SPAS-12"] = 3200,
                            ["MP5"]    = 250,
                            ["M4"]     = 2100,
                            ["AK-47"]  = 2100,
                            ["Sniper"] = 5500
                        }

                        for i, item in ipairs(lockers.FactionLocker.Items) do
                            if aresPriceMapping[item.label] then
                                item.price = aresPriceMapping[item.label]
                            end
                        end
                    end

                    Faction()
                elseif type:match("^Family%:%s*(.-)$") then
                    copy(Settings.mode, "Family")
                    copy(Family.name, typeName)

                    Family()
                else
                    print("Other type:", typeName)
                end

                initializeVehicleStorage()
                debugMessage("initializeVehicleStorage", true, true)


                Settings()
                CurrentPlayer()
                VehicleStorage()
                debugMessage("Saved configs", true, true)

                lua_thread.create(function()
                    wait(500)
                    statsCmdSent[0] = false
                end)

                return false
            end
        end
    },
    {   -- Line 3 Stats
        pattern = "^%(Total%s*wealth%:%s*(.-)%)%s*-%s*%(Cash%:%s*(.-)%)%s*-%s*%(Bank%s*balance%:%s*$(.-)%)%s*-%s*%(Insurance%:%s*(.-)%)%s*-%s*%(Married%s*to%:%s*(.-)%)?$",
        color = clrRGBA["WHITE"],
        action = function(total, cash, bank, insurance, spouse)

            if bank then
                local numeric = tonumber((bank:gsub(",", "")))
                menu.ATM.bankBalance[0] = numeric
            end

            if statsCmdSent[0] then
                return false
            end
        end
    },
    {   -- Line 4 Stats
        pattern = "^%(Respect%s*points%:%s*(.-)%)%s*-%s*%(Upgrades:%s*(.-)%)%s*-%s*%(Spawn%s*armor%:%s*(.-)%)%s*-%s*%(Health%:%s*(.-)%)%s*-%s*%(Armor%:%s*(.-)%)%s*-%s*%(Radio%:%s*(.-)%)?$",
        color = clrRGBA["FORSTATS"],
        action = function(points, upgrades, spawnarmor, health, armor, freq)
            if statsCmdSent[0] then
                return false
            end
        end
    },
    {   -- Line 5 Stats
        pattern = "^%(Crimes%:%s*(.-)%)%s*-%s*%(Arrests%:%s*(.-)%)%s*-%s*%(Wanted%s*Level%:%s*(.-)%)%s*-%s*%(Materials%:%s*(.-)%)%s*-%s*%(Pot%:%s*(.-)%)%s*-%s*%(Crack%:%s*(.-)%)%s*-%s*%(Packages%:%s*(.-)%)%s*-%s*%(Crates%:%s*(.-)%)?$",
        color = clrRGBA["WHITE"],
        action = function(crimes, arrests, wantedlevel, materials, pot, crack, packages, crates)
            if statsCmdSent[0] then
                return false
            end
        end
    },
    {   -- Line 6 Stats
        pattern = "^%(Rope%:%s*(.-)%)%s*-%s*%(Cigars%:%s*(.-)%)%s*-%s*%(Sprunk%:%s*(.-)%)%s*-%s*%(Spray%:%s*(.-)%)%s*-%s*%(Seeds%:%s*(.-)%)%s*-%s*%(Blindfolds%:%s*(.-)%)%s*-%s*%(Ref%s*Tokens%:%s*(.-)%)%s*-%s*%(Donator%:%s*(.-)%)?$",
        color = clrRGBA["FORSTATS"],
        action = function(rope, cigars, sprunk, spray, seeds, blindfolds, tokens, donator)
            if statsCmdSent[0] then
                return false
            end
        end
    },
    {   -- Stats Brackets
        pattern = "^___________________________________________________________________________________________________$",
        color = clrRGBA["NEWS"],
        action = function()
            if statsCmdSent[0] then
                return false
            end
        end
    },
    {   -- Muted Message
        pattern = "^You have been muted automatically for spamming%. Please wait 10 seconds and try again%.$",
        color = clrRGBA["YELLOW"],
        action = function()
            timers.Muted.last = os.clock()
        end
    },
    {   -- Admin On-Duty
        pattern = '^You are now on%-duty as admin and have access to all your commands, see /ah.$',
        color = clrRGBA["YELLOW"],
        action = function()
            setSampfuncsGlobalVar("aduty", 1)
        end
    },
    {   -- Admin Off-Duty
        pattern = '^You are now off%-duty as admin, and only have access to /admins /check /jail /ban /sban /kick /skick /showflags /reports /nrn$',
        color = clrRGBA["YELLOW"],
        action = function()
            setSampfuncsGlobalVar("aduty", 0)
        end
    },
    {   -- ARES Radio
        pattern = "^%*%*%s*(.-):%s*(.-)%s*%*%*$",
        color = clrRGBA["TEAM_FBI_COLOR"],
        action = function(header, message)
            -- Check if settings and faction modifications are enabled
            if not Faction.modifyRadioChat[0] then
                return
            end

            -- Check if faction type and ranks are valid
            local factionType = Faction.type
            local factionRanks = factions.ranks[factionType]
            if not (factionType and factionRanks) then
                return
            end

            -- Determine rank and player name from the header
            local rank, playerName, div
            local skipDiv = false

            for _, v in ipairs(factionRanks) do
                if header:match("^" .. v .. "%s*") then
                    rank = v
                    skipDiv = true
                    break
                elseif header:match("%s*" .. v .. "%s*") then
                    rank = v
                    break
                end
            end

            if not rank then
                return
            end

            -- Remove rank from header and extract player name and division
            local spaceOrStart = skipDiv and "^" or "%s*"
            local newHeader = header:gsub(spaceOrStart .. rank .. "%s*", " ")
            if skipDiv then
                playerName = newHeader:trim()
            else
                div, playerName = newHeader:match("^(.-)%s+(.-)$")
            end

            -- Format and return the modified radio chat message
            if playerName then
                local playerId = sampGetPlayerIdByNickname(playerName:gsub("%s+", "_"))
                local divOrRank = skipDiv and rank or string.format("%s %s", div, rank)
                return {
                    clrRGBA["TEAM_FBI_COLOR"],
                    string.format("** %s %s (%d): {%06x}%s", divOrRank, playerName, playerId, clr_GREY, message)
                }
            end
        end
    },
    {   -- Autocap Disabled
        pattern = "^Your gang is already attempting to capture this turf%.$",
        color = clrRGBA["GRAD1"],
        action = function()
            if autoCapture[0] then
                formattedAddChatMessage(string.format("Your %s is already attempting to capture this turf! Disabling Auto Capture.", _str(Settings.mode):lower()), clr_GRAD1)
                autoCapture[0] = false
                return false
            end
        end
    },
    {   -- Turf Not Ready
        pattern = "^This turf is not ready for takeover yet%.$",
        color = clrRGBA["GRAD1"],
        action = function()
            -- Nothing for now.
        end
    },
    {   -- You are not high rank enough to capture!
        pattern = "^You are not high rank enough to capture!$",
        color = clrRGBA["GRAD1"],
        action = function()
            local toggle = false
            if autoCapture[0] then
                autoCapture[0] = false
                formattedAddChatMessage("You are not high rank enough to capture! Disabling Auto Capture.", clr_GRAD1)
                toggle = true
            end

            if Faction.turf[0] and _str(Settings.mode) == "Faction" then
                formattedAddChatMessage("You have capture at signcheck enabled, disabling that now.", clr_GRAD1)
                Faction.turf[0] = false
                toggle = true
            end

            if toggle then
                return false
            end
        end
    },
    {   -- Bodyguard Not Near (Same as other commands not sure what i wanna do yet)
        pattern = "That player isn't near you%.$",
        color = clrRGBA["GREY"],
        action = function()
            if AutoVest.guardFeatures[0] then
                if bodyguard.received then
                    bodyguard.received = false
                    setTimer(1.0, timers.Vest)
                end

                return {clrRGBA["GREY"], "That player isn't near you."}
            end
        end
    },
    {   -- Can't Guard While Aiming
        pattern = "You can't /guard while aiming%.$",
        color = clrRGBA["GREY"],
        action = function()
            if AutoVest.guardFeatures[0] then
                if bodyguard.received then
                    bodyguard.received = false
                    setTimer(1.0, timers.Vest)

                    return {clrRGBA["GREY"], "You can't /guard while aiming."}
                end
            end
        end
    },
    {   -- Must Wait Before Selling Vest
        pattern = "You must wait (%d+) seconds? before selling another vest%.?",
        color = clrRGBA["GREY"],
        action = function(cooldown)
            if AutoVest.guardFeatures[0] then
                cooldown = tonumber(cooldown)
                bodyguard.received = false
                setTimer(cooldown + 0.5, timers.Vest)

                if cooldown > 1 then
                    return {clrRGBA["GREY"], string.format("You must wait %s seconds before selling another vest.", cooldown)}
                end
                return false
            end
        end
    },
    {   -- Offered Protection
        pattern = "%* You offered protection to (.+) for %$([%d,]+)%.$",
        color = clrRGBA["LIGHTBLUE"],
        action = function(nickname, price)
            if AutoVest.guardFeatures[0] then
                bodyguard.playerName = nickname:gsub("%s+", "_")
                bodyguard.playerId = sampGetPlayerIdByNickname(bodyguard.playerName)

                -- Remove commas from the price string
                local cleanPrice = price:gsub(",", "")
                bodyguard.price = tonumber(cleanPrice)

                if bodyguard.received then
                    bodyguard.received = false
                    timers.Vest.last = os.clock()
                end

                if bodyguard.playerName ~= "" and bodyguard.playerId ~= -1 then
                    return {clrRGBA["LIGHTBLUE"], string.format("* You offered protection to %s (%d) for $%s.", nickname, bodyguard.playerId, price)}
                end
            end
        end
    },
    {   -- Not a Bodyguard
        pattern = "You are not a bodyguard%.$",
        color = clrRGBA["GREY"],
        action = function()
            if AutoVest.guardFeatures[0] and bodyguard.enable then
                bodyguard.enable = false
                bodyguard.playerName = ""
                bodyguard.playerId = -1
                bodyguard.received = false

                return {clrRGBA["GREY"], "You are not a bodyguard, temporarily disabling autovest until you are a bodyguard again."}
            end
        end
    },
    {   -- Now a Bodyguard
        pattern = "%* You are now a Bodyguard, type %/help to see your new commands%.$",
        color = clrRGBA["LIGHTBLUE"],
        action = function()
            if AutoVest.guardFeatures[0] and not bodyguard.enable then
                bodyguard.enable = true
                bodyguard.received = false

                return {clrRGBA["LIGHTBLUE"], "You are now a bodyguard, enabling autovest."}
            end
        end
    },
    {   -- Accept Vest
        pattern = "You are not near the person offering you guard!",
        color = clrRGBA["GRAD2"],
        action = function()
            if AutoVest.acceptFeatures[0] then
                if accepter.received and accepter.playerName ~= "" and accepter.playerId ~= -1 then
                    if accepter.enable[0] then
                        accepter.received = false
                    end

                    return {clrRGBA["GRAD2"], string.format("You are not close enough to %s (%d).", accepter.playerName:gsub("_", " "), accepter.playerId)}
                end
            end
        end
    },
    {   -- Protection Offer
        pattern = "^%* Bodyguard (.+) wants to protect you for %$([%d,]+)%, type %/accept bodyguard to accept%.$",
        color = clrRGBA["LIGHTBLUE"],
        action = function(nickname, price)
            if AutoVest.acceptFeatures[0] then
                accepter.playerName = nickname:gsub("%s+", "_")
                accepter.playerId = sampGetPlayerIdByNickname(accepter.playerName)
                
                -- Remove commas from the price string
                local cleanPrice = price:gsub(",", "")
                accepter.price = tonumber(cleanPrice)

                accepter.thread = lua_thread.create(function()
                    wait(0)
                    if accepter.price ~= 200 then
                        accepter.received = true
                        accepter.thread = nil
                        return
                    end

                    if getCharArmour(ped) < 49 and sampGetPlayerAnimationId(ped) ~= 746 and ((accepter.enable[0] and not checkHeal()) or (accepter.enable[0] and enteredPoint)) and not checkMuted() then
                        sampSendChat("/accept bodyguard")
                        wait(1000)
                    end

                    accepter.received = true
                    accepter.thread = nil
                end)

                if accepter.playerName ~= "" and accepter.playerId ~= -1 then
                    local accept = Keybinds.Accept
                    local acceptType = accept.Toggle[0] and string.format("press %s to accept", getKeybindKeys("Accept")) or "type /accept bodyguard to accept"
                    return {clrRGBA["LIGHTBLUE"], string.format("* %s (%d) wants to protect you for $%s, %s.", nickname, accepter.playerId, price, acceptType)}
                end
            end
        end
    },
    {   -- You Accepted Protection
        pattern = "^%* You accepted the protection for %$(%d+) from (.+)%.$",
        color = clrRGBA["LIGHTBLUE"],
        action = function(price, nickname)
            if AutoVest.acceptFeatures[0] then
                local playerId = accepter.playerId

                if accepter.thread and accepter.enable then
                    accepter.thread:terminate()
                    accepter.thread = nil
                end

                accepter.playerName = ""
                accepter.playerId = -1
                accepter.received = false
                accepter.price = 0
                return {clrRGBA["LIGHTBLUE"], string.format("* You accepted the protection for $%d from %s (%d).", price, nickname, playerId)}
            end
        end
    },
    {   -- They Accepted Protection
        pattern = "%* (.+) accepted your protection, and the %$(%d+) was added to your money.$",
        color = clrRGBA["LIGHTBLUE"],
        action = function(nickname, price)
            if AutoVest.acceptFeatures[0] then
                local playerId = bodyguard.playerId
                    
                bodyguard.playerName = ""
                bodyguard.playerId = -1
                bodyguard.received = false
                return {clrRGBA["LIGHTBLUE"], string.format("* %s (%d) accepted your protection, and the $%d was added to your money.", nickname, playerId, price)}
            end
        end
    },
    {   -- Can't Afford Protection
        pattern = "You can't afford the Protection!",
        color = clrRGBA["GREY"],
        action = function()
            if AutoVest.acceptFeatures[0] then
                accepter.received = false

                return {clrRGBA["GREY"], "You can't afford the protection!"}
            end
        end
    },
    {   -- Can't Use Locker Recently Shot
        pattern = "You can't use your lockers if you were recently shot.",
        color = clrRGBA["WHITE"],
        action = function()
            formattedAddChatMessage("You can't use your lockers if you were recently shot. Timer extended by 5 seconds.")
            setTimer(5, timers.Heal)

            if lockers["FactionLocker"].thread then
                lockers["FactionLocker"].thread:terminate()
            end

            lockers["FactionLocker"].isBindActive = false
            lockers["FactionLocker"].isProcessing = false

            return false
        end
    },
    {   -- Heal Timer Extended
        pattern = "^You can't heal if you were recently shot, except within points, events, minigames, and paintball%.$",
        color = clrRGBA["WHITE"],
        action = function()
            formattedAddChatMessage("You can't heal after being attacked recently. Timer extended by 5 seconds.")
            setTimer(5, timers.Heal)
            return false
        end
    },
    {   -- Not Diamond Donator
        pattern = "^You are not a Diamond Donator%!",
        color = clrRGBA["GREY"],
        action = function()
            AutoVest.donor[0] = false
            timers.Vest.timer = setDonorGuardTime(AutoVest.donor[0])
        end
    },
    {   -- Not Sapphire or Diamond Donator
        pattern = "^You are not a Sapphire or Diamond Donator%!",
        color = clrRGBA["GREY"],
        action = function()
            if lockers.BlackMarket.getItemFrom > 0 then
                lockers.BlackMarket.getItemFrom = 0
                lockers.BlackMarket.gettingItem = false
            end
        end
    },
    {   -- Not at Black Market
        pattern = "^%s*You are not at the black market%!",
        color = clrRGBA["GRAD2"],
        action = function()
            if lockers.BlackMarket.getItemFrom > 0 then
                lockers.BlackMarket.getItemFrom = 0
                lockers.BlackMarket.gettingItem = false
            end
        end
    },
    {   -- Already Searched for Someone
        pattern = "^You have already searched for someone %- wait a little%.$",
        color = clrRGBA["GREY"],
        action = function()
            if not Settings.autoFind[0] then
                return
            end

            if autofind.enable then
                autofind.received = false
                if autofind.counter > 0 then
                    autofind.counter = 0
                end
                setTimer(5.0, timers.Find)
            end
        end
    },
    {   -- Can't Find Person Hidden in Turf
        pattern = "^You can't find that person as they're hidden in one of their turfs%.$",
        color = clrRGBA["GREY"],
        action = function()
            if not Settings.autoFind[0] then
                return
            end

            if autofind.enable and autofind.playerName ~= "" and autofind.playerId ~= -1 then
                autofind.received = false
                if autofind.counter > 0 then
                    autofind.counter = 0
                end
                formattedAddChatMessage(string.format("%s (ID: %d) is hidden in a turf. Autofind will try again in 5 seconds.", autofind.playerName:gsub("_", " "), autofind.playerId))
                setTimer(5.0, timers.Find)
                return false
            end
        end
    },
    {   -- Not a Detective
        pattern = "^You are not a detective%.$",
        color = clrRGBA["GREY"],
        action = function()
            if not Settings.autoFind[0] then
                return
            end

            if autofind.enable then
                autofind.received = false
                if autofind.counter > 0 then
                    autofind.counter = 0
                end
                autofind.enable = false

                raceCheckpoints = {}
                formattedAddChatMessage("You are no longer finding anyone because you are not a detective.")
                return false
            end
        end
    },
    {   -- Now a Detective
        pattern = "^%* You are now a Detective, type %/help to see your new commands%.$",
        color = clrRGBA["LIGHTBLUE"],
        action = function()
            if not Settings.autoFind[0] then
                return
            end

            if autofind.playerName ~= "" and autofind.playerId ~= -1 then
                autofind.received = false
                if autofind.counter > 0 then
                    autofind.counter = 0
                end
                autofind.enable = true
                setTimer(0.1, timers.Find)
                formattedAddChatMessage(string.format("You are now a detective and re-enabling autofind on %s (ID: %d).", autofind.playerName:gsub("_", " "), autofind.playerId))
                return false
            end
        end
    },
    {   -- Unable to Find Person
        pattern = "^You are unable to find this person%.$",
        color = clrRGBA["GREY"],
        action = function()
            if not Settings.autoFind[0] then
                return
            end

            if autofind.enable then
                autofind.received = false
                autofind.counter = autofind.counter + 1
                if autofind.counter >= 5 then
                    autofind.enable = false
                    autofind.playerId = -1
                    autofind.playerName = ""
                    autofind.counter = 0

                    raceCheckpoints = {}
                    formattedAddChatMessage("You are no longer finding anyone because you are unable to find this person.")
                    return false
                end
                setTimer(5, timers.Find)
            end
        end
    },
    {   -- Cross Devil has been last seen at <optional location>.
        pattern = "^(.+) has been last seen at%s*(.-)%.$",
        color = clrRGBA["GRAD2"],
        action = function(nickname, location)
            if not Settings.autoFind[0] then
                return
            end

            local cleanLocation = location:match("^%s*(.-)%s*$") or ""

            if autofind.enable then
                timers.Find.last = os.clock()
                autofind.received = false
                if autofind.playerName:gsub("_", " "):match(nickname) then
                    autofind.location = cleanLocation
                end

                return {clrRGBA["GRAD2"], string.format("%s (%d) has been last seen %s.", nickname, autofind.playerId, (cleanLocation == "" and "out of the map or no location was provided" or string.format("at {%06x}%s", clr_YELLOW, cleanLocation)))}
            end
        end
    },
    {   -- SMS: I need the where-abouts of Player Name, Sender: Player Name (Phone Number)
        pattern = "^SMS: I need the where%-abouts of ([^,]+), Sender: ([^%(]+)%((%d+)%)$",
        color = clrRGBA["YELLOW"],
        action = function(nickname, sender, phonenumber)
            if not Settings.autoFind[0] then
                return
            end

            if autofind.enable then
                timers.Find.last = os.clock()
                autofind.received = false
            end
        end
    },
    {   -- Your backup request has been cleared.
        pattern = "^Your backup request has been cleared%.$",
        color = clrRGBA["GRAD2"],
        action = function()
            backup.enable = false
            return {clrRGBA["GRAD2"], "Your backup request has been cleared."}
        end
    },
    {   -- You already have an active backup request!
        pattern = "^You already have an active backup request!$",
        color = clrRGBA["GREY"],
        action = function()
            backup.enable = true
            return {clrRGBA["GRAD2"], "You already have an active backup request!"}
        end
    },
    {   -- You don't have an active backup request!
        pattern = "^You don't have an active backup request!$",
        color = clrRGBA["GRAD2"],
        action = function()
            backup.enable = false
            return {clrRGBA["GRAD2"], "You don't have an active backup request!"}
        end
    },
    {   -- Your backup request has been cleared automatically.
        pattern = "^Your backup request has been cleared automatically.$",
        color = clrRGBA["GRAD2"],
        action = function()
            backup.enable = false
            return {clrRGBA["GRAD2"], "Your backup request has been cleared automatically."}
        end
    },
    {   -- Requesting immediate backup
        pattern = "^(.+) is requesting immediate backup at%s*(.-)%.$",
        color = clrRGBA["TEAM_BLUE_COLOR"],
        action = function(nickname, location)
            local cleanLocation = location:match("^%s*(.-)%s*$") or ""
            local playerId = sampGetPlayerIdByNickname(nickname:gsub("%s+", "_"))
            local playerColor = sampGetPlayerColor(playerId)
            if playerId and cleanLocation then
                local _, localPlayerId = sampGetPlayerIdByCharHandle(ped)
                if localPlayerId == playerId then
                    backup.enable = true
                else
                    backup.playerName = nickname
                    backup.playerId = playerId
                    backup.location = location
                end
                return {clrRGBA["WHITE"], string.format("{%06x}%s (%d) {%06x}is requesting immediate backup %s.", colors.changeAlpha(playerColor, 0), nickname, playerId, clr_GREY, (cleanLocation == "" and "out of the map or no location was provided" or string.format("at {%06x}%s", clr_YELLOW, cleanLocation)))}
            end
        end
    },
    {   -- You have cleared your beacon.
        pattern = "^You have cleared your beacon.$",
        color = clrRGBA["GRAD2"],
        action = function()
            backup.enable = false
            return {clrRGBA["GRAD2"], "You have cleared your beacon."}
        end
    },
    {   -- Your beacon has been cleared automatically.
        pattern = "^Your beacon has been cleared automatically.$",
        color = clrRGBA["GRAD2"],
        action = function()
            backup.enable = false
            return {clrRGBA["GRAD2"], "Your beacon has been cleared automatically."}
        end
    },
    {   -- Requesting help
        pattern = "^(.+) is requesting help at (.+).$",
        color = clrRGBA["YELLOW"],
        action = function(nickname, location)
            local playerId = sampGetPlayerIdByNickname(nickname:gsub("%s+", "_"))
            if playerId and location then
                local _, localPlayerId = sampGetPlayerIdByCharHandle(ped)
                if localPlayerId == playerId then
                    backup.enable = true
                else
                    backup.playerName = nickname
                    backup.playerId = playerId
                    backup.location = location
                end
                return {clrRGBA["YELLOW"], string.format("%s (%d) is requesting help at %s.", nickname, playerId, location)}
            end
        end
    },
    {   -- Accept Repair
        pattern = "^%* Car Mechanic (.+) wants to repair your car for %$1, %(type %/accept repair%) to accept%.$",
        color = clrRGBA["LIGHTBLUE"],
        action = function()
            if Settings.autoRepair[0] and not checkMuted() and not checkAdminDuty() then
                lua_thread.create(function()
                    wait(0)
                    sampSendChat("/accept repair")
                end)
            end
        end
    },
    {   -- Auto Badge (ARES)
        pattern = "^Your hospital bill [comes to %%$%%d+%%%. Have a nice day%!$|was paid for by your faction insurance%.$]",
        color = clrRGBA["TEAM_MED_COLOR"],
        action = function()
            if backup.enable then
                backup.enable = false
            end

            if Faction.autoBadge[0] and not checkMuted() and not checkAdminDuty() then
                if _str(Settings.mode) == "Faction" then
                    lua_thread.create(function()
                        wait(0)
                        sampSendChat("/badge")
                    end)
                end
            end
        end
    },
    {   -- Help Command Additions
        pattern = "^%*%*%* OTHER %*%*%* /cellphonehelp /carhelp /househelp /toyhelp /renthelp /jobhelp /leaderhelp /animhelp /fishhelp /insurehelp /businesshelp /bankhelp",
        color = clrRGBA["WHITE"],
        action = function()
            lua_thread.create(function()
                wait(0)
                local cmds = clientCommands
                
                local allCommands = {}
                for cmdName, cmdData in pairs(cmds) do
                    if cmdData.cmd then
                        table.insert(allCommands, cmdData.cmd)
                    end
                end
                
                table.insert(allCommands, 1, shortName)
                table.insert(allCommands, 2, shortName .. " help")
                
                local maxMessageLength = 128
                local prefixFormat = "*** AUTOBIND *** "
                
                local messages = {}
                local currentMessage = {}
                local currentLength = 0
                
                for _, cmd in ipairs(allCommands) do
                    local cmdWithSlash = "/" .. cmd
                    local cmdLength = string.len(cmdWithSlash) + 1
                    if currentLength + cmdLength > maxMessageLength - string.len(prefixFormat) then
                        if #currentMessage > 0 then
                            table.insert(messages, currentMessage)
                            currentMessage = {}
                            currentLength = 0
                        end
                    end
                    
                    table.insert(currentMessage, cmdWithSlash)
                    currentLength = currentLength + cmdLength
                end
                
                if #currentMessage > 0 then
                    table.insert(messages, currentMessage)
                end
                
                local totalMessages = #messages
                for i, msgCommands in ipairs(messages) do
                    local message = prefixFormat .. table.concat(msgCommands, " ")
                    sampAddChatMessage(message, clr_WHITE)
                end
            end)
        end
    },
    {   -- * (.+) opens a can of sprunk.
        pattern = "^%* (.+) opens a can of sprunk.$",
        color = clrRGBA["PURPLE"],
        action = function(nickname)
            usingSprunk[0] = true
            return {clrRGBA["PURPLE"], string.format("%s opens a can of sprunk.", nickname)}
        end
    },
    {   -- Dropped Sprunk
        pattern = "^(.+) drops their sprunk onto the floor.$",
        color = clrRGBA["PURPLE"],
        action = function(nickname)
            usingSprunk[0] = false
            return {clrRGBA["PURPLE"], string.format("%s drops their sprunk onto the floor.", nickname)}
        end
    },
    {   -- You already have full health.
        pattern = "^You already have full health.$",
        color = clrRGBA["GREY"],
        action = function()
            if usingSprunk[0] then
                usingSprunk[0] = false
            end
        end
    },
    {   -- "You have stored your (.-)%. The vehicle has been (.-)%."
        pattern = "You have stored your (.-)%. The vehicle has been despawned%.",
        color = clrRGBA["WHITE"],
        action = function(vehName)
            updateVehicleStorage("Stored", vehName)
            return {clrRGBA["WHITE"], string.format("* You have stored your %s. The vehicle has been despawned.", vehName)}
        end
    },
    {   -- "You have taken your (.-) out of storage%. The vehicle has been (.-) at the last parking location%."
        pattern = "You have taken your (.-) out of storage%. The vehicle has been spawned at the last parking location%.",
        color = clrRGBA["WHITE"],
        action = function(vehName)
            updateVehicleStorage("Spawned", vehName)
            return {clrRGBA["WHITE"], string.format("* You have taken your %s out of storage. The vehicle has been spawned at the last parking location.", vehName)}
        end
    },
    {   -- Your (.-) has been sent to the location at which you last parked it.
        pattern = "Your (.-) has been sent to the location at which you last parked it%.$",
        color = clrRGBA["GRAD1"],
        action = function(vehName)
            updateVehicleStorage("Spawned", vehName)
            return {clrRGBA["GRAD1"], string.format("* Your %s has been sent to the location at which you last parked it.", vehName)}
        end
    },
    {   -- You cannot store this vehicle as someone is currently occupying it.
        pattern = "You can not store this vehicle as someone is currently occupying it%.$",
        color = clrRGBA["GREY"],
        action = function()
            updateVehicleStorage("Occupied", nil)
            return {clrRGBA["GREY"], "* You cannot store this vehicle as someone is currently occupying it."}
        end
    },
    {   -- This vehicle is too damaged to be stored.
        pattern = "This vehicle is too damaged to be stored%.$",
        color = clrRGBA["GREY"],
        action = function()
            updateVehicleStorage("Damaged", nil)
            return {clrRGBA["GREY"], "* This vehicle is too damaged to be stored."}
        end
    },
    {   -- You can't spawn a disabled vehicle. It is disabled due to your Donator level (vehicle restrictions).
        pattern = "^You can't spawn a disabled vehicle. It is disabled due to your Donator level %(vehicle restrictions%)%.$",
        color = clrRGBA["WHITE"],
        action = function()
            updateVehicleStorage("Disabled", nil)
            return {clrRGBA["WHITE"], "* You can't spawn a disabled vehicle. It is disabled due to your Donator level (vehicle restrictions)."}
        end
    },
    {   -- You can't spawn an impounded vehicle. If you wish to reclaim it, do so at the DMV in Dillimore.
        pattern = "^You can't spawn an impounded vehicle. If you wish to reclaim it, do so at the DMV in Dillimore%.$",
        color = clrRGBA["WHITE"],
        action = function()
            updateVehicleStorage("Impounded", nil)
            return {clrRGBA["WHITE"], "* You can't spawn an impounded vehicle. If you wish to reclaim it, do so at the DMV in Dillimore."}
        end
    },
    {   -- You have failed to pick the lock!
        pattern = "^You have failed to pick the lock%!$",
        color = clrRGBA["WHITE"],
        action = function()
            if Settings.autoPicklockOnFail[0] then
                lua_thread.create(function()
                    wait(0)
                    sampSendChat("/picklock")
                end)
            end
        end
    },
    {   -- You have successfully picked the lock of this vehicle.
        pattern = "^You have successfully picked the lock of this vehicle%.$",
        color = clrRGBA["WHITE"],
        action = function()
            if Settings.autoPicklockOnSuccess[0] then
                lua_thread.create(function()
                    wait(0)
                    sampSendChat("/pvl")
                    wait(1000)
                    sampSendChat("/picklock")
                end)
            end
        end
    },
    {   -- * You have now started farming. You must load up this vehicle with the harvest.
        pattern = "^%* You have now started farming%. You must load up this vehicle with the harvest%.$",
        color = clrRGBA["LIGHTBLUE"],
        action = function()
            if Settings.autoFarm[0] then
                farmer.farming = true
            else
                sampShowDialog(dialogIds.farmer.id2, string.format("{%06x}%s{%06x} - Auto Farming", clr_GREY, shortName:upper(), clr_WHITE), "Do you want to enable auto farming?\nThis will automatically type /farm and /harvest for you.", "Close", "Enable", 0)
            end
        end
    },
    {   -- * You received $225 for delivering the harvest.
        pattern = "^%* You received (.-) for delivering the harvest%.$",
        color = clrRGBA["LIGHTBLUE"],
        action = function(amount)
            if Settings.autoFarm[0] then
                lua_thread.create(function()
                    wait(0)

                    farmer.farming = false
                    sampSendChat("/farm")
                    farmer.harvestingCount = 0
                end)
            end
        end
    },
    {   -- * You harvested X out of the 8 needed crops. Type /harvest to harvest some more crops.
        pattern = "^%* You harvested (.-) out of the 8 needed crops%. Type /harvest to harvest some more crops%.$",
        color = clrRGBA["LIGHTBLUE"],
        action = function(cropsHarvested)
            if Settings.autoFarm[0] then
                lua_thread.create(function()
                    wait(0)
                    sampSendChat("/harvest")
                    farmer.harvestingCount = cropsHarvested
                end)
            end
        end
    },
    {   -- * You harvested 8 out of the 8 needed crops. Get inside your truck.
        pattern = "^%* You harvested 8 out of the 8 needed crops%. Get inside your truck%.$",
        color = clrRGBA["LIGHTBLUE"],
        action = function()
            if Settings.autoFarm[0] then
                lua_thread.create(function()
                    wait(0)
                    local key = gkeys.player.ENTERVEHICLE
                    setGameKeyState(key, 255)
                    wait(0)
                    setGameKeyState(key, 0)
                    farmer.harvesting = false
                    farmer.harvestingCount = 8
                    if sampGetCurrentDialogId() == dialogIds.farmer.id then
                        sampCloseCurrentDialogWithButton(1)
                    end
                end)
            end
        end
    },
    {   -- * You have arrived at your designated farming spot. Type /harvest to harvest some crops.
        pattern = "^%* You have arrived at your designated farming spot%. Type /harvest to harvest some crops%.$",
        color = clrRGBA["LIGHTBLUE"],
        action = function()
            if Settings.autoFarm[0] then
                lua_thread.create(function()
                    wait(0)

                    if not farmer.farming then
                        farmer.farming = true
                    end
                    createFarmerDialog()
                    while isCharInAnyCar(ped) do
                        local vehid = storeCarCharIsInNoSave(ped)
                        if getCarSpeed(vehid) > 0.1 then
                            setGameKeyState(gkeys.vehicle.HANDBRAKE, 255)
                            wait(0)
                            setGameKeyState(gkeys.vehicle.HANDBRAKE, 0)
                        else
                            setGameKeyState(gkeys.vehicle.EXITVEHICLE, 255)
                            wait(100)
                            setGameKeyState(gkeys.vehicle.EXITVEHICLE, 0)
                        end
                    end
                    farmer.harvesting = true
                    wait(500)
                    if isCharOnFoot(ped) then
                        sampSendChat("/harvest")
                    end
                end)
            end
        end
    },
    {   -- All current checkpoints, trackers and accepted fares have been reset.
        pattern = "^All current checkpoints, trackers and accepted fares have been reset%.$",
        color = clrRGBA["WHITE"],
        action = function()
            if farmer.farming then
                farmer.farming = false
                farmer.harvesting = false
                farmer.harvestingCount = 0
            end
        end
    },
    {   -- * You sold your (.+) to (.+) for %$([%d,]+)%.$
        pattern = "^%* You sold your (.+) to (.+) for %$([%d,]+)%.$",
        color = clrRGBA["WHITE"],
        action = function(vehicle, buyer, price)
            debugMessage(string.format("You sold your %s to %s for $%s.", vehicle, buyer, price), false, true)
        end
    },
    {   -- DIAMOND DONATOR: You have purchased an? (.-) for %$([%d,]+)%.
        pattern = "^DIAMOND DONATOR: You have purchased an? (.-) for %$([%d,]+)%.$",
        color = clrRGBA["BLUE"],
        action = function(item, price)
            if lockers.BlackMarket.isProcessing then
                return false
            end
        end
    },
    {   -- DIAMOND DONATOR: You have purchased full health and armor for %$350%.
        pattern = "^DIAMOND DONATOR: You have purchased full health and armor for %$350%.$",
        color = clrRGBA["BLUE"],
        action = function()
            if lockers.BlackMarket.isProcessing then
                return false
            end
        end
    },
    {   -- You have purchased an? (.+) for %$([%d,]+)%.$
        pattern = "^You have purchased an? (.-) for %$([%d,]+)%.$",
        color = clrRGBA["WHITE"],
        action = function(item, price)
            if lockers.FactionLocker.isProcessing then
                return false
            end
        end
    },
    {   -- HQ: All units APB - Reporter: Player Name
        pattern = "^HQ:%s*All%s*units%s*APB%s*-%s*Reporter:%s*%{%x+%}(.-)$",
        color = clrRGBA["TEAM_BLUE_COLOR"],
        action = function(reporter)
            factionChargeReporter = reporter
            if factionChargeReporter and Faction.hideChargeReporter[0] then
                return false
            end
        end
    },
    {   -- HQ: Suspect: Player Name - Crime: Crime
        pattern = "^HQ:%s*Suspect:%s*%{%x+%}(.-)%{%x+%}%s*-%s*Crime:%s*%{%x+%}(.-)$",
        color = clrRGBA["TEAM_BLUE_COLOR"],
        action = function(suspect, crime)
            local suspectId = sampGetPlayerIdByNickname(suspect:gsub(" ", "_"))
            updateWantedList("charged", "add", suspect, suspectId, 1)

            if factionChargeReporter then
                if Faction.hideChargeReporter[0] then
                    local reporter = factionChargeReporter
                    local reporterId = sampGetPlayerIdByNickname(reporter:gsub(" ", "_"))
                    factionChargeReporter = nil
                    return {
                        clrRGBA["TEAM_BLUE_COLOR"], 
                        string.format("HQ: %s (%d) has charged %s (%d) with {%06x}'%s'", reporter, reporterId, suspect, suspectId, clr_WHITE, crime)
                    }
                end
            end
        end
    },
    {   -- HQ: (.-) has returned to town and still has %d+ outstanding charge[s]?%.$
        pattern = "^HQ:%s*(.-)%s*has%s*returned%s*to%s*town%s*and%s*still%s*has%s*(%d+)%s*outstanding%s*charge[s]?%.$",
        color = clrRGBA["DEPTRADIO"],
        action = function(name, charges)
            charges = tonumber(charges)
            local id = sampGetPlayerIdByNickname(name:gsub(" ", "_"))
            updateWantedList("returned", "set", name, id, charges)
        end
    },
    {   -- HQ: (.-) has been reported for a robbery on a (.-) in (.-)%.$
        pattern = "^HQ:%s*(.-)%s*has been reported for a robbery on a%s*(.-)%s*in%s*(.-)%.$",
        color = clrRGBA["DEPTRADIO"],
        action = function(name, store, location)
            local id = sampGetPlayerIdByNickname(name:gsub(" ", "_"))
            updateWantedList("robbery", "add", name, id, 1)
        end
    },
    {   -- HQ: All units, officer Wajahat Bukhari has completed their assignment.
        pattern = "^HQ:%s*All%s*units,%s*officer%s*(.-)%s*has completed their assignment%.$",
        color = clrRGBA["ARRESTED"],
        action = function(name)
            factionArrestReporter = name
            if factionArrestReporter and Faction.hideArrestReporter[0] then
                return false
            end
        end
    },
    {   -- HQ: Greg Ross has been processed, was arrested.
        pattern = "^HQ:%s*(.-)%s*has been processed, was arrested%.$",
        color = clrRGBA["ARRESTED"],
        action = function(suspect)
            local suspectId = sampGetPlayerIdByNickname(suspect:gsub(" ", "_"))
            checkWantedList("processed", suspect, nil)

            if factionArrestReporter then
                if Faction.hideArrestReporter[0] then
                    local reporter = factionArrestReporter
                    local reporterId = sampGetPlayerIdByNickname(reporter:gsub(" ", "_"))
                    factionArrestReporter = nil
                    return {
                        clrRGBA["TEAM_BLUE_COLOR"], 
                        string.format("HQ: %s (%d) has arrested %s (%d).", reporter, reporterId, suspect, suspectId)
                    }
                end
            end
        end
    },
    {   -- * LEO (.-) has cleared (.+)'s records and outstanding charges%.$
        pattern = "^%*%s*LEO%s*(.+)%s*has%s*cleared%s*(.+)'s%s*records%s*and%s*outstanding%s*charges%.$",
        color = clrRGBA["TEAM_BLUE_COLOR"],
        action = function(name, suspect)
            checkWantedList("cleared", suspect, nil)
        end
    },
    {   -- Beginning of wanted list
        pattern = "^__________WANTED LIST__________$",
        color = clrRGBA["ORANGE"],
        action = function()
            if not wanted.listReceived then
                wanted.listReceived = true
            end

            checkWantedList("update", nil, nil)

            if not Wanted.Enabled[0] then
                return
            end
            return false
        end
    },
    {   -- No current wanted suspects.
        pattern = "^No current wanted suspects%.$",
        color = clrRGBA["WHITE"],
        action = function()
            if not Wanted.Enabled[0] then
                return
            end
            return false
        end
    },
    {   -- Charged Players
        pattern = "^(.+) %((%d+)%): %{%x+%}(%d+) outstanding charge[s]?%.$",
        color = clrRGBA["WHITE"],
        action = function(name, id, charges)
            updateWantedList("command", "set", name, tonumber(id), tonumber(charges))

            if not Wanted.Enabled[0] then
                return
            end
            return false
        end
    },
    {   -- End of wanted list
        pattern = "^________________________________$",
        color = clrRGBA["ORANGE"],
        action = function()
            if not Wanted.Enabled[0] then
                return
            end
            return false
        end
    },
    {   -- You are now a Lawyer, type /help to see your new commands.
        pattern = "^* You are now a Lawyer, type /help to see your new commands%.$",
        color = clrRGBA["LIGHTBLUE"],
        action = function()
            wanted.lawyer = true
            clearWantedList()
        end
    },
    {   -- You're not a Lawyer / Cop / FBI!
        pattern = "^%s*You're not a Lawyer / Cop / FBI!$",
        color = clrRGBA["GREY"],
        action = function()
            wanted.lawyer = false
            clearWantedList()
        end
    },
    {   -- Your first aid kit has been stopped, because you were damaged by another player.
        pattern = "^Your first aid kit has been stopped, because you were damaged by another player%.$",
        color = clrRGBA["WHITE"],
        action = function()
            setTimer(timers.Heal.timer, timers.Heal)
        end
    },
    {   -- HQ: A barricade has been deployed by Player Name at Location (Cade: X).
        pattern = "^HQ:%s*A barricade has been deployed by%s*(.-)%s*at%s*(.-)%s*%(Cade:%s*(%d+)%)%.$",
        color = clrRGBA["TEAM_BLUE_COLOR"],
        action = function(name, location, cade)
            local playerName, playerId = updateCurrentPlayer(false)
            if not playerName or not playerId then
                return
            end
            if playerName == name:gsub(" ", "_") then
                sampAddChatMessage(string.format("HQ: A cade has been deployed by %s at %s (Cade: %s)", name, location, cade), clr_TEAM_BLUE_COLOR)
                sampAddChatMessage("You can remove a cade by typing /destroycade.", clr_YELLOW)
                return false
            end

            if Faction.showCadesLocal[0] then
                for _, player in ipairs(getVisiblePlayers(150.0, "all")) do
                    if player.playerName == name:gsub(" ", "_") then
                        sampAddChatMessage(string.format("HQ: A cade has been deployed by %s at %s (Cade: %s)", name, location, cade), clr_TEAM_BLUE_COLOR)
                        sampAddChatMessage("You can remove a cade by typing /destroycade.", clr_YELLOW)
                        break
                    end
                end
                return false
            end

            if Faction.showCades[0] then
                return
            end
            return false
        end
    },
    {   -- HQ: A barricade has been destroyed by Player Name at Location.
        pattern = "^HQ:%s*A barricade has been destroyed by%s*(.-)%s*at%s*(.-)%.$",
        color = clrRGBA["TEAM_BLUE_COLOR"],
        action = function(name, location)
            local playerName, playerId = updateCurrentPlayer(false)
            if not playerName or not playerId then
                return
            end

            if playerName == name:gsub(" ", "_") then
                sampAddChatMessage(string.format("HQ: A cade has been destroyed by %s at %s", name, location), clr_TEAM_BLUE_COLOR)
                return false
            end

            if Faction.showCadesLocal[0] then
                for _, player in ipairs(getVisiblePlayers(150.0, "all")) do
                    if player.playerName == name:gsub(" ", "_") then
                        sampAddChatMessage(string.format("HQ: A cade has been destroyed by %s at %s", name, location), clr_TEAM_BLUE_COLOR)
                        break
                    end
                end
                return false
            end

            if Faction.showCades[0] then
                return
            end
            return false
        end
    },
    {   -- HQ: A spike has been (deployed, destroyed) by Player Name at Location.
        pattern = "^HQ:%s*A spike has been%s*(.-)%s*by%s*(.-)%s*at%s*(.-)%.$",
        color = clrRGBA["TEAM_BLUE_COLOR"],
        action = function(type, name, location)
            local playerName, playerId = updateCurrentPlayer(false)
            if not playerName or not playerId then
                return
            end

            if playerName == name:gsub(" ", "_") then
                sampAddChatMessage(string.format("HQ: A spike has been %s by %s at %s", type, name, location), clr_TEAM_BLUE_COLOR)
                if type == "deployed" then
                    sampAddChatMessage("You can remove a spike by typing /destroyspike.", clr_YELLOW)
                end
                return false
            end

            if Faction.showSpikesLocal[0] then
                for _, player in ipairs(getVisiblePlayers(150.0, "all")) do
                    if player.playerName == name:gsub(" ", "_") then
                        sampAddChatMessage(string.format("HQ: A spike has been %s by %s at %s", type, name, location), clr_TEAM_BLUE_COLOR)
                        if type == "deployed" then
                            sampAddChatMessage("You can remove a spike by typing /destroyspike.", clr_YELLOW)
                        end
                        break
                    end
                end
                return false
            end

            if Faction.showSpikes[0] then
                return
            end
            return false
        end
    },
    {   -- HQ: All (barricades, spikes, flares, cones, sirens) have been destroyed by Player Name.
        pattern = "^HQ:%s*All%s*(.-)%s*have been destroyed by%s*(.-)%.$",
        color = clrRGBA["DEPTRADIO"],
        altColor = clrRGBA["TEAM_BLUE_COLOR"],
        action = function(type, name)
            local playerName, playerId = updateCurrentPlayer(false)
            if not playerName or not playerId then
                return
            end

            if playerName == name:gsub(" ", "_") then
                return
            end

            if type == "barricades" then
                if Faction.showCades[0] then
                    return
                end
                return false
            end

            if type == "spikes" then
                if Faction.showSpikes[0] then
                    return
                end
                return false
            end

            if type == "flares" then
                if Faction.showFlares[0] then
                    return
                end
                return false
            end

            if type == "cones" then
                if Faction.showCones[0] then
                    return
                end
                return false
            end
        end
    },
    {   -- You can remove a (barricade, spike) by typing (/destroycade, /destroyspike).
        pattern = "^You can remove a%s*(.-)%s*by typing%s*(.-)%.$",
        color = clrRGBA["YELLOW"],
        action = function(type, command)
            if type == "barricade" then
                if Faction.showCades[0] or Faction.showCadesLocal[0] then
                    return false
                end
            end

            if type == "spike" then
                if Faction.showSpikes[0] or Faction.showSpikesLocal[0] then
                    return false
                end
            end
        end
    },
    {   -- Turf or Point Available
        pattern = "^(.-)%s*has become available for capture%.$",
        color = clrRGBA["YELLOW"],
        action = function(location)
            local locationType = locationTypes[location]
            if locationType then
                if locationType == "turf" then
                    debugMessage(string.format("A turf has become available for capture. [%s]", location), true, true)
                elseif locationType == "point" then
                    debugMessage(string.format("A point has become available for capture. [%s]", location), true, true)
                end
            end
        end
    },
    {   -- Point Start (Player Name, Location, Capture By)
        pattern = "^(.-)%s*is attempting to take over of the%s*(.-)%s*for%s*(.-)%, they'll own it in 10 minutes%.$",
        color = clrRGBA["YELLOW"],
        action = function(name, location, captureBy)
            debugMessage("Point Started", true, true)
        end
    },
    {   -- Turf Start (Player Name, Location, Capture By)
        pattern = "^(.-)%s*is attempting to take control of%s*(.-)%s*for%s*(.-)%s*%(15 minutes remaining%)%.$",
        color = clrRGBA["YELLOW"],
        action = function(name, location, captureBy)
            if captureBy:match("^Law Enforcement$") then
                debugMessage("Turf Started by LEO", true, true)
            else
                debugMessage("Turf Started by " .. captureBy, true, true)
            end
        end
    },
    {   -- Turf or Point Ended (Player Name, Location, Capture By)
        pattern = "^(.-)%s*has taken control of%s*(.-)%s*for%s*(.-)%.$",
        color = clrRGBA["YELLOW"],
        action = function(name, location, capturedBy)
            location = location:gsub("the ", "")
            local locationType = locationTypes[location]
            if locationType then
                if locationType == "turf" then
                    if capturedBy:match("^Law Enforcement$") then
                        debugMessage("Turf Ended by LEO", true, true)
                    else
                        debugMessage("Turf Ended by " .. capturedBy, true, true)
                    end
                    
                    if autoCapture[0] and _str(Settings.mode) == "Family" and 
                    Family.turf[0] and Family.disableAfterCapturing[0] then
                        autoCapture[0] = false
                        formattedAddChatMessage("Auto-capture has been disabled after failed turf capture.")
                    end
                elseif locationType == "point" then
                    debugMessage("Point Ended", true, true)
                    
                    if autoCapture[0] and _str(Settings.mode) == "Family" and 
                    Family.point[0] and Family.disableAfterCapturing[0] then
                        autoCapture[0] = false
                        formattedAddChatMessage("Auto-capture has been disabled after failed point capture.")
                    end
                end
            else
                debugMessage("Unknown location type: " .. location, true, true)
                return
            end
        end
    },
    {   -- Turf or Point Info (Location, Capper, Capture By, Time Left)
        pattern = "^%*%s*(.-)%s*%|%s*Capper:%s*(.-)%s*%|%s*([By:|Family:].-)%s*%|%s*Time left:%s*([Less than%s*].-)%s*minutes?$",
        color = clrRGBA["WHITE"],
        action = function(location, capper, capturedBy, time)
            capturedBy = capturedBy:gsub("By: ", ""):gsub("Family: ", "")
            time = time:gsub("Less than ", "")

            local locationType = locationTypes[location]
            if locationType then
                if locationType == "turf" then
                    if capturedBy:match("^Law Enforcement$") then
                        debugMessage("Turf is being captured by LEO", true, true)
                        debugMessage("Time left: " .. time .. " minutes", true, true)
                    else
                        debugMessage("Turf is being captured by " .. capturedBy, true, true)
                        debugMessage("Time left: " .. time .. " minutes", true, true)
                    end
                elseif locationType == "point" then
                    debugMessage("Point is being captured by " .. capturedBy, true, true)
                    debugMessage("Time left: " .. time .. " minutes", true, true)
                end
            end
        end
    },
    {   -- Turf Info:
        pattern = "^([Turf|Point].-) Info:%s*",
        color = clrRGBA["NEWS"],
        action = function(type)
            if type == "Turf" then
                debugMessage("Turf Info", true, true)
            elseif type == "Point" then
                debugMessage("Point Info", true, true)
            end
        end
    },
    {   -- Nobody is attempting to capture any turfs or no turfs are available for capture yet.
        pattern = "^Nobody is attempting to capture any turfs or no turfs are available for capture yet%.$",
        color = clrRGBA["GRAD2"],
        action = function()
            debugMessage("No turf info available", true, true)
        end
    },
    {   -- No family has capped the point or the point is not ready to be capped.
        pattern = "^No family has capped the point or the point is not ready to be capped%.$",
        color = clrRGBA["GRAD2"],
        action = function()
            debugMessage("No point info available", true, true)
        end
    },
    {   -- Disable Blank Messages
        pattern = "^%s*$",
        color = clrRGBA["BLACK"],
        action = function()
            if not CurrentPlayer.welcomeMessage[0] and Settings.blankMessagesAtConnection[0] then
                return false
            end
        end
    },
    {   -- /families or /gangs (Family)
        pattern = "^%*%s*(.-)%.%s*%{(.-)%}(.-){%x+}%s*|%s*Leader:%s*{%x+}(.-){%x+}%s*|%s*Members:%s*{%x+}(.-){%x+}%s*|%s*Online:%s*{%x+}(.-)$",
        color = clrRGBA["LIGHTGREY2"],
        action = function(id, color, family, leader, members, online)
            debugMessage(string.format("%s %s %s %s %s %s", id, color, family, leader, members, online), false, true)
        end 
    },
    {   -- Members Online:
        pattern = "^Members%s*Online%:$",
        color = clrRGBA["NEWS"],
        action = function()
            debugMessage("Members Online:", false, true)
        end
    },
    {   -- /members (Faction/Family)
        pattern = "^%*%s*(.-)%s*{%x+}(.-){%x+}%s*%((.-)%)%s*%(?(.-)%)?%s*{%x+}A?F?K?$",
        color = clrRGBA["WHITE"],
        action = function(begin, name, rank, crew)
            debugMessage(string.format("%s %s %s %s", begin, name, rank, crew), false, true)
        end 
    },
    {
        pattern = "^%s*You used 2 grams of pot%!$",
        color = clrRGBA["GREY"],
        action = function()
            timers.Pot.last = os.clock()
        end
    },
    {
        pattern = "^%s*You used 2 grams of crack%!$",
        color = clrRGBA["GREY"],
        action = function()
            timers.Crack.last = os.clock()
        end
    },
    {
        pattern = "^You are too stoned to use pot%.$",
        color = clrRGBA["GRAD1"],
        action = function()
            isPlayerStoned[0] = true
        end
    },
    {
        pattern = "^You are too stoned to use crack%.$",
        color = clrRGBA["GRAD1"],
        action = function()
            isPlayerStoned[0] = true
        end
    },
    {
        pattern = "^You are no longer stoned%!$",
        color = clrRGBA["GRAD1"],
        action = function()
            isPlayerStoned[0] = false
        end
    },
    {
        pattern = "^%s*You have %$([%d,]+) in your account%.$",
        color = clrRGBA["YELLOW"],
        action = function(balance)
            local numeric = tonumber((balance:gsub(",", "")))
            menu.ATM.bankBalance[0] = numeric

            if menu.ATM.window[0] then
                return false
            end
        end
    }
}

function sampev.onServerMessage(color, text)
    for _, handler in ipairs(messageHandlers) do
        if color == handler.color or (color == handler.altColor and handler.altColor) then
            local captures = {text:match(handler.pattern)}
            if #captures > 0 then
                local ok, result = pcall(handler.action, table.unpack(captures))
                if not ok then
                    debugMessage(string.format("onServerMessage handler error for pattern '%s': %s", handler.pattern, tostring(result):gsub(scriptPath..":", "")), true, true)
                    goto skipMessage
                end

                if result ~= nil then
                    return result
                end
            end
        end
    end
    ::skipMessage::
end

--[[function sampev.onSendTakeDamage(senderID, damage, weapon, Bodypart)
	if damage < 1 then
        debugMessage("damage less than 1 skipping timer", true, true)
		goto skipHealTimer
	end

    if (weapon >= 49 and weapon <= 54) or weapon == 255 then
        debugMessage("Skipping Weapon ID: " .. weapon, true, true)
        goto skipHealTimer
    end


    local currentTime = os.clock()
	if _str(Settings.mode) == "Family" then
		if family.preventHealTimer then
			if currentTime - timers.Point.last >= timers.Point.timer then
				family.preventHealTimer = false
			else
				debugMessage("Heal timer is prevented for 3 minutes after leaving the pointbounds.", true, true)
				goto skipHealTimer
			end
		end
	end

    timers.Heal.last = currentTime

    ::skipHealTimer::
    return {senderID, damage, weapon, Bodypart}
end]]

function sampev.onSendCommand(command)
    if checkMuted() then
        debugMessage(string.format("Muted, skipping command: %s", command), true, true)
        return false
    end

    if isLoadingObjects[0] then
        debugMessage(string.format("Objects are loading, skipping command: %s", command), true, true)
        if command == "/stats" then
            lua_thread.create(function()
                wait(50)
                if statsCmdSent[0] then
                    statsCmdSent[0] = false
                    debugMessage("statsCmdSent false", true, true)
                    wait(2000)
                    sampSendChat("/stats")
                    statsCmdSent[0] = true
                    debugMessage("statsCmdSent sent", true, true)
                end
            end)
        end
        return false
    else
        if command == "/stats" and statsCmdSent[0] then
            formattedAddChatMessage("You must wait to use /stats until data has been fetched.")
            return false
        end
    end

    if isPlayerAFK[0] and not isPlayerSpectating[0] then
        debugMessage(string.format("Skipping '%s' due to player being AFK", command), true, true)
        return false
    end
end

function sampev.onTogglePlayerSpectating(state)
    isPlayerSpectating[0] = state
end

function sampev.onCreate3DText(id, color, position, distance, testLOS, attachedPlayerId, attachedVehicleId, text)
    if text:match("Type /blackmarket to purchase items") or text:match("Type /dlocker to purchase items") then
        Lockers.BlackMarket.Locations = Lockers.BlackMarket.Locations or {}
        
        Lockers.BlackMarket.Locations[tostring(id)] = {
            x = position.x,
            y = position.y,
            z = position.z,
            radius = 13.0
        }
    end

    if text:match("/locker") and text:match("To open your locker.") then
        Lockers.FactionLocker.Locations = Lockers.FactionLocker.Locations or {}

        Lockers.FactionLocker.Locations[tostring(id)] = {
            x = position.x,
            y = position.y,
            z = position.z,
            radius = 3.5
        }
    end
end

function DialogVehicleStorage(id, style, title, button1, button2, text)
    if not vehicles.initialFetch then
        local playerName, playerId = updateCurrentPlayer(false)
        if not playerName or not playerId then
            formattedAddChatMessage("Current playing player not found!")
            return
        end

        VehicleStorage.Vehicles[playerName] = VehicleStorage.Vehicles[playerName] or {}

        local function updateOrAddVehicle(playerVehicles, indexId, newVehicle, newStatus, newLocation)
            for _, entry in ipairs(playerVehicles) do
                if entry.vehicle and entry.vehicle == newVehicle and entry.id and entry.id == indexId then
                    entry.status = newStatus
                    entry.location = newLocation
                    return
                end
            end
            table.insert(playerVehicles, {
                id = indexId,
                vehicle = newVehicle,
                status = newStatus,
                location = newLocation
            })
        end

        local currentId = 0
        for line in text:gmatch("[^\n]+") do
            local adjustedMessage = removeHexBrackets(line)
            local vehicle, status, location = adjustedMessage:match("Vehicle:%s*(.-)%s*|%s*Status:%s*(.-)%s*|%s*Location:%s*(.+)")
            if vehicle and status and location then
                location = location:gsub("^Los Santos International", "LS International")

                updateOrAddVehicle(VehicleStorage.Vehicles[playerName], currentId, vehicle, status, location)
                currentId = currentId + 1
            end
        end

        vehicles.initialFetch = true
    end

    if vehicles.populating then
        sampSendDialogResponse(id, 0, nil, nil)
        vehicles.populating = false
        return false
    end

    if vehicles.spawning and vehicles.currentIndex ~= -1 then
        sampSendDialogResponse(id, 1, vehicles.currentIndex, nil)
        vehicles.spawning = false
        return false
    end

    local indexId = 1
    local newText = ""
    for line in text:gmatch("[^\n]+") do
        newText = newText .. string.format("%d: %s\n", indexId, line)
        indexId = indexId + 1
    end

    return {id, style, title, button1, button2, newText}
end

function handleLockerDialog(id, title, locker, cfg)
    if locker.getItemFrom > 0 then
        if cfg.intermediateMenuPattern and title:find(cfg.intermediateMenuPattern) then
            sampSendDialogResponse(id, 1, cfg.intermediateMenuIndex or 1, nil)
            return false
        end

        if not title:find(cfg.mainPattern) then 
            locker.getItemFrom = 0 
            locker.gettingItem = false
            locker.currentKey = nil
            return false 
        end

        sampSendDialogResponse(id, 1, locker.currentKey, nil)
        locker.gettingItem = false
        return false
    end
end

function sampev.onShowDialog(id, style, title, button1, button2, text)
    if title:find("Horizon Roleplay Points") then
        debugMessage(text, false, true)
    end

    if title:find("Horizon Roleplay Turfs") then
        debugMessage(text, false, true)
    end

    if title:find("Vehicle storage") and style == 2 then
        local ok, newText = pcall(DialogVehicleStorage, id, style, title, button1, button2, text)
        if not ok then
            debugMessage(newText, false, true)
            goto skipDialog
        end

        if newText ~= nil then
            return newText
        end
    end
    
    local okBM, handledBM = pcall(handleLockerDialog, id, title, lockers.BlackMarket, { 
        mainPattern = "Black Market" 
    })
    if not okBM then
        debugMessage(string.format("onShowDialog locker error (Black Market): %s", tostring(handledBM):gsub(scriptPath..":", "")), true, true)
        goto skipDialog
    end
    if handledBM ~= nil then 
        return handledBM
    end

    local okFL, handledFL = pcall(handleLockerDialog, id, title, lockers.FactionLocker, {
        mainPattern = "[LSPD|FBI|ARES] [Equipment|Weapons]",
        intermediateMenuPattern = "[LSPD|FBI|ARES] Menu",
        intermediateMenuIndex = 1
    })
    if not okFL then
        debugMessage(string.format("onShowDialog locker error (Faction Locker): %s", tostring(handledFL):gsub(scriptPath..":", "")), true, true)
        goto skipDialog
    end
    if handledFL ~= nil then 
        return handledFL
    end

    ::skipDialog::
end

function sampev.onSendDialogResponse(dialogId, button, listboxId, input)
    local vehicle, status, location = input:match("Vehicle: ([^|]+) | Status: ([^|]+) | Location: (.+)")
    if vehicle and status and location and button == 1 then
        vehicles.currentIndex = listboxId
    end
end

function sampev.onDisplayGameText(style, time, text)
    if style == 3 and time == 5000 and text == "~w~You are ~b~stoned" then
        isPlayerStoned[0] = true
    end

    if style == 1 and time == 5000 and text:find("Jail Time Left") then
        local seconds = tonumber(text:match("Jail Time Left: (%d+)")) or 0
        local currentTime = string.match(text, "~n~~w~([0-9]+:[0-9]+)")
        
        if currentTime and seconds >= 1 then
            local hours = math.floor(seconds / 3600)
            local remainingSeconds = seconds % 3600
            local minutes = math.floor(remainingSeconds / 60)
            local secs = remainingSeconds % 60
            
            local timeStr = string.format(" %d sec", secs)
            if hours > 0 then
                timeStr = string.format("~n~~y~%d hour%s ~w~%d min", hours, hours ~= 1 and "s" or "", minutes)
            elseif minutes > 0 then
                timeStr = string.format(" %d min", minutes)
            end
            
            text = text:gsub("Jail Time Left: %d+ sec", "Jail Time Left:" .. timeStr)
            
            local currentHour, currentMin, currentSec = currentTime:match("(%d+):(%d+):?(%d*)")
            currentHour, currentMin = tonumber(currentHour), tonumber(currentMin)
            currentSec = tonumber(currentSec) or 0
            local totalSeconds = currentSec + secs + (currentMin * 60) + (hours * 3600) + (minutes * 60)
            
            local releaseTotalSec = totalSeconds % 60
            local totalMinutes = math.floor(totalSeconds / 60)
            local releaseMin = totalMinutes % 60
            local releaseHour = (math.floor(totalMinutes / 60) + currentHour) % 24
            
            local releaseTime = string.format("%02d:%02d", releaseHour, releaseMin)
            
            text = text .. "~n~~w~Released at: ~g~" .. releaseTime
            
            return {style, time + 1000, text}
        end
    end
end

function sampev.onSendClientJoin()
	setSampfuncsGlobalVar("aduty", 0)

    resetAccepterAndBodyguard()

    clearWantedList()

    CurrentPlayer.welcomeMessage[0] = false
    backup.enable = false
    statsCmdSent[0] = false
end

function sampev.onPlayerQuit(playerId, reason)
    if playerId == accepter.playerId then
        accepter.playerName = ""
        accepter.playerId = -1
    end

    if playerId == bodyguard.playerId then
        bodyguard.playerName = ""
        bodyguard.playerId = -1
    end

    if playerId == autofind.playerId and Settings.autoFind[0] then
        formattedAddChatMessage("The player you were finding has disconnected, you are no longer finding anyone.")
        autofind.enable = false
        autofind.playerName = ""
        autofind.playerId = -1

        raceCheckpoints = {}
    end

    if playerId == backup.playerId then
        backup.playerName = ""
        backup.playerId = -1
        backup.location = ""
    end
end

function reconnectMessage(type)
    if Settings.autoReconnect[0] then
        formattedAddChatMessage("Connection " .. type .. ", attempting to reconnect...")
        reconnectToServer()
        return false
    end
end

function sampev.onConnectionRejected(reason)
    reconnectMessage("rejected")
end

function sampev.onConnectionClosed()
    reconnectMessage("closed")
end

function sampev.onConnectionBanned()
    reconnectMessage("banned")
end

function sampev.onConnectionLost()
    reconnectMessage("lost")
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

function sampev.onSetMapIcon(iconId, position, type, color, style)
    table.insert(mapIcons, {
        iconId = iconId,
        position = position,
        type = type,
        color = color,
        style = style,
        time = os.time()
    })
end

function sampev.onRemoveMapIcon(iconId)
    for i, icon in ipairs(mapIcons) do
        if icon.iconId == iconId then
            table.remove(mapIcons, i)
            break
        end
    end
end

function sampev.onSendMapMarker(position)
    table.insert(mapMarkers, {
        position = position,
        time = os.time()
    })
end

function sampev.onSetCheckpoint(position, radius)
    --print(position.x, position.y, position.z, radius)
end

function sampev.onSetRaceCheckpoint(type, position, nextPosition, size)
    if autofind.enable then
        table.insert(raceCheckpoints, {
            type = type,
            position = position,
            nextPosition = nextPosition,
            size = size,
            time = os.time()
        })
    end
end

function sampev.onDisableRaceCheckpoint()
    raceCheckpoints = {}
end

local elements = {
    OfferedTo = {
        enable = function() return Elements.offeredTo.enable[0] end,
        pos = function() return Elements.offeredTo.pos end,
        colors = function() return Elements.offeredTo.colors end,
        align = function() return _str(Elements.offeredTo.align) end,
        fontName = function() return _str(Elements.offeredTo.font) end,
        fontSize = function() return Elements.offeredTo.size[0] end,
        flags = function() return Elements.offeredTo.flags end,
        textFunc = function(self)
            local offeredTo = string.format("%s (%d)", bodyguard.playerName:gsub("_", " "), bodyguard.playerId)
            local timeLeft = math.ceil(timers.Vest.timer - (os.clock() - timers.Vest.last))
            return string.format("{%06x}Offered To: {%06x}%s; $%s; (%02d)", self.colors().text, self.colors().value, menu.Settings.window[0] and "Player_Name (ID)" or offeredTo, formatNumber(bodyguard.price), (timeLeft > 0 and timeLeft or 0) or 0)
        end,
        isVisible = function()
            return (bodyguard.playerName and bodyguard.playerName ~= "" and bodyguard.playerId and bodyguard.playerId ~= -1) or menu.Settings.window[0]
        end
    },
    OfferedFrom = {
        enable = function() return Elements.offeredFrom.enable[0] end,
        pos = function() return Elements.offeredFrom.pos end,
        colors = function() return Elements.offeredFrom.colors end,
        align = function() return _str(Elements.offeredFrom.align) end,
        fontName = function() return _str(Elements.offeredFrom.font) end,
        fontSize = function() return Elements.offeredFrom.size[0] end,
        flags = function() return Elements.offeredFrom.flags end,
        textFunc = function(self)
            local offeredFrom = string.format("%s (%d)", accepter.playerName:gsub("_", " "), accepter.playerId)
            return string.format("{%06x}Offered From: {%06x}%s; $%s", self.colors().text, self.colors().value, menu.Settings.window[0] and "Player_Name (ID)" or offeredFrom, formatNumber(accepter.price))
        end,
        isVisible = function()
            return (accepter.playerName and accepter.playerName ~= "" and accepter.playerId and accepter.playerId ~= -1) or menu.Settings.window[0]
        end
    },
    PedsCount = {
        enable = function() return Elements.PedsCount.enable[0] end,
        pos = function() return Elements.PedsCount.pos end,
        colors = function() return Elements.PedsCount.colors end,
        align = function() return _str(Elements.PedsCount.align) end,
        fontName = function() return _str(Elements.PedsCount.font) end,
        fontSize = function() return Elements.PedsCount.size[0] end,
        flags = function() return Elements.PedsCount.flags end,
        textFunc = function(self)
            local pedCount = sampGetPlayerCount(true) - 1
            return string.format("{%06x}Peds: {%06x}%d", self.colors().text, self.colors().value, pedCount)
        end,
        isVisible = function()
            return true
        end
    },
    AutoFind = {
        enable = function() return Elements.AutoFind.enable[0] end,
        pos = function() return Elements.AutoFind.pos end,
        colors = function() return Elements.AutoFind.colors end,
        align = function() return _str(Elements.AutoFind.align) end,
        fontName = function() return _str(Elements.AutoFind.font) end,
        fontSize = function() return Elements.AutoFind.size[0] end,
        flags = function() return Elements.AutoFind.flags end,
        textFunc = function(self)
            local playerName = string.format("%s (%d)", autofind.playerName:gsub("_", " "), autofind.playerId)
            local timeLeft = math.ceil(timers.Find.timer - (os.clock() - timers.Find.last))
            local locationText = menu.Settings.window[0] and "; Location" or (autofind.location == "" and "" or ("; " .. autofind.location))
            return string.format("{%06x}Auto Find: {%06x}%s; (%02d)%s", self.colors().text, self.colors().value, menu.Settings.window[0] and "Player_Name (ID)" or playerName, timeLeft < 0 and 0 or timeLeft, locationText)
        end,
        isVisible = function()
            return (autofind.playerName and autofind.playerName ~= "" and autofind.playerId and autofind.playerId ~= -1 and Settings.autoFind[0]) or menu.Settings.window[0]
        end
    },
    LastBackup = {
        enable = function() return Elements.LastBackup.enable[0] end,
        pos = function() return Elements.LastBackup.pos end,
        colors = function() return Elements.LastBackup.colors end,
        align = function() return _str(Elements.LastBackup.align) end,
        fontName = function() return _str(Elements.LastBackup.font) end,
        fontSize = function() return Elements.LastBackup.size[0] end,
        flags = function() return Elements.LastBackup.flags end,
        textFunc = function(self)
            local lastBackup = string.format("%s (%d)", backup.playerName:gsub("_", " "), backup.playerId)
            return string.format("{%06x}Last Backup: {%06x}%s; %s", self.colors().text, self.colors().value, menu.Settings.window[0] and "Player_Name (ID)" or lastBackup, menu.Settings.window[0] and "Location" or backup.location)
        end,
        isVisible = function()
            return (backup.playerName and backup.playerName ~= "" and backup.playerId and backup.playerId ~= -1) or menu.Settings.window[0]
        end
    },
    FactionBadge = {
        enable = function() return Elements.FactionBadge.enable[0] end,
        pos = function() return Elements.FactionBadge.pos end,
        colors = function()
            local _, playerId = sampGetPlayerIdByCharHandle(ped)
            local playerColor = sampGetPlayerColor(playerId)
            return {text = colors.changeAlpha(playerColor, 0)}
        end,
        align = function() return _str(Elements.FactionBadge.align) end,
        fontName = function() return _str(Elements.FactionBadge.font) end,
        fontSize = function() return Elements.FactionBadge.size[0] end,
        flags = function() return Elements.FactionBadge.flags end,
        textFunc = function(self)
            local playerColor = self.colors().text
            local badges = factions.badges[playerColor] or extraBadges[playerColor]
            return badges and string.format("{%06x}%s", playerColor, badges) or ""
        end,
        isVisible = function()
            return (_str(Settings.mode) == "Faction" and true or false) or menu.Settings.window[0]
        end
    }
}

for name, element in pairs(elements) do
    dragState[name] = {dragging = false, offsetX = 0, offsetY = 0}
end

function createFonts()
    for name, element in pairs(elements) do
        local flags = element.flags() or {}
        local flag_sum = 0

        for flagName, flagValue in pairs(flagValues) do
            if flags[flagName][0] then
                flag_sum = flag_sum + flagValue
            end
        end

        myFonts[name] = renderCreateFont(element.fontName(), element.fontSize(), flag_sum)
    end
end

function createFont(name, element)
    local flag_sum = 0

    for flagName, flagValue in pairs(flagValues) do
        if element.flags[flagName][0] then
            flag_sum = flag_sum + flagValue
        end
    end

    myFonts[name] = renderCreateFont(_str(element.font), element.size[0], flag_sum)
end

function drawElements()
    for name, element in pairs(elements) do
        if element.enable() and element.isVisible() then
            local font = myFonts[name]
            if font then
                local text = element.textFunc(element)
                local processedText = removeHexBrackets(text)
                local width = renderGetFontDrawTextLength(font, processedText)

                local alignX = 0
                if element.align() == "center" then
                    alignX = width / 2
                elseif element.align() == "right" then
                    alignX = width
                end

                local pos = element.pos()
                renderFontDrawText(font, text, pos.x - alignX, pos.y, -1)
            end
        end
    end
end

elementDragged = new.bool(false)
function dragElements()
    if not isCursorActive() then return end

    for name, element in pairs(elements) do
        if element.enable() then
            local font = myFonts[name]
            if font then
                local text = element.textFunc(element)
                local processedText = removeHexBrackets(text)
                local width = renderGetFontDrawTextLength(font, processedText)
                local height = renderGetFontDrawHeight(font)

                local alignX = 0
                if element.align() == "center" then
                    alignX = width / 2
                elseif element.align() == "right" then
                    alignX = width
                end

                local pos = element.pos()

                if isKeyJustPressed(VK_LBUTTON) and not elementDragged[0] then
                    if mousePos.x >= pos.x - alignX and mousePos.x <= (pos.x - alignX + width) and
                       mousePos.y >= pos.y and mousePos.y <= (pos.y + height) then
                        dragState[name].dragging = true
                        dragState[name].offsetX = mousePos.x - (pos.x - alignX)
                        dragState[name].offsetY = mousePos.y - pos.y
                        elementDragged[0] = true
                    else
                        elementDragged[0] = false
                    end
                end

                if dragState[name].dragging then
                    local newX = mousePos.x - dragState[name].offsetX + alignX
                    local newY = mousePos.y - dragState[name].offsetY

                    local left = newX - alignX
                    local top = newY
                    local maxLeft = math.max(0, screenRes.x - width - 4)
                    local maxTop = math.max(0, screenRes.y - height - 3)

                    if left < 0 then left = 0 end
                    if top < 0 then top = 0 end
                    if left > maxLeft then left = maxLeft end
                    if top > maxTop then top = maxTop end

                    pos.x = left + alignX
                    pos.y = top
                end

                if wasKeyReleased(VK_LBUTTON) then
                    if dragState[name].dragging then
                        dragState[name].dragging = false
                        elementDragged[0] = false
                    end
                end
            end
        end
    end
end

function onD3DPresent()
    if not Keybinds.SprintBind.Toggle[0] then
        goto skipSprintBind
    end

	if isButtonPressed(h, gkeys.player.SPRINT) and (isCharOnFoot(ped) or isCharInWater(ped)) then
		setGameKeyState(gkeys.player.SPRINT, 0)
	end

    ::skipSprintBind::

    if isPauseMenuActive() or sampIsScoreboardOpen() or sampGetChatDisplayMode() == 0 or isKeyDown(VK_F10) then
        goto skipOnD3DPresent
    end

    local ok, result = pcall(drawElements)
    if not ok then
        debugMessage(string.format("onD3DPresent drawElements error: %s", tostring(result):gsub(scriptPath..":", "")), true, true)
        goto skipOnD3DPresent
    end
    
    if menu.Settings.window[0] then
        local ok, result = pcall(dragElements)
        if not ok then
            debugMessage(string.format("onD3DPresent dragElements error: %s", tostring(result):gsub(scriptPath..":", "")), true, true)
            goto skipOnD3DPresent
        end
    end

    ::skipOnD3DPresent::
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

    if fa then
        for _, font in pairs(fontData) do
            font.font = imgui.GetIO().Fonts:AddFontFromFileTTF(defaultFont, font.size)
            imgui_funcs.loadFontIcons(true, font.size, fa.min_range, fa.max_range, Files.fawesome5)
        end
    elseif not fa then
        for _, font in pairs(fontData) do
            font.font = imgui.GetIO().Fonts:AddFontFromFileTTF(defaultFont, font.size)
        end
        debugMessage("Font Awesome not found, using default font.", true, true)
    end

    loadingInProgress[0] = true

    apply_custom_style(Windows.colors.main)
end)

function loadTextures()
    local currentTime = os.clock()
    if currentTime - lastTextureLoadTime > textureLoadDelay then
        if skinTextureIndex <= 311 then
            if skinTextures[skinTextureIndex] == nil then
                local skinPath = string.format("%sSkin_%d.png", Paths.skins, skinTextureIndex)
                if doesFileExist(skinPath) then
                    skinTextures[skinTextureIndex] = imgui.CreateTextureFromFile(skinPath)
                end
            end
            skinTextureIndex = skinTextureIndex + 1
            lastTextureLoadTime = currentTime
            return true
        end

        if skinTextureIndex > 311 and mapTextureIndex <= 143 then
            if mapTextures[mapTextureIndex] == nil then
                local mapPath = string.format("%smap_%d.png", Paths.maps, mapTextureIndex)
                if doesFileExist(mapPath) then
                    mapTextures[mapTextureIndex] = imgui.CreateTextureFromFile(mapPath)
                end
            end
            mapTextureIndex = mapTextureIndex + 1
            lastTextureLoadTime = currentTime
            return true
        end

        if skinTextureIndex > 311 and mapTextureIndex > 143 and mapIconTextureIndex <= 63 then
            if mapIconTextures[mapIconTextureIndex] == nil then
                local mapIconPath = string.format("%sradar_%d.png", Paths.mapIcons, mapIconTextureIndex)
                if doesFileExist(mapIconPath) then
                    mapIconTextures[mapIconTextureIndex] = imgui.CreateTextureFromFile(mapIconPath)
                end
            end
            mapIconTextureIndex = mapIconTextureIndex + 1
            lastTextureLoadTime = currentTime
            return true
        end

        if skinTextureIndex > 311 and mapTextureIndex > 143 and mapIconTextureIndex > 63 then
            debugMessage("Loading done", true, true)
            loadingInProgress[0] = false
            return false
        end
    end
    return true
end

function apply_custom_style(color)
    imgui.SwitchContext()
    local ImVec4 = imgui.ImVec4
    local ImVec2 = imgui.ImVec2
    local style = imgui.GetStyle()
	style.WindowRounding = 0
    style.WindowBorderSize = 1
	style.WindowPadding = ImVec2(8, 8)
	style.WindowTitleAlign = ImVec2(0.5, 0.5)
	style.FrameRounding = 0
	style.ItemSpacing = ImVec2(8, 4)
	style.ScrollbarSize = 10
	style.ScrollbarRounding = 3
	style.GrabMinSize = 10
	style.GrabRounding = 0
	style.Alpha = 1
	style.FramePadding = ImVec2(4, 3)
	style.ItemInnerSpacing = ImVec2(4, 4)
	style.TouchExtraPadding = ImVec2(0, 0)
	style.IndentSpacing = 21
	style.ColumnsMinSpacing = 6
	style.ButtonTextAlign = ImVec2(0.5, 0.5)
	style.DisplayWindowPadding = ImVec2(22, 22)
	style.DisplaySafeAreaPadding = ImVec2(0, 0)
	style.AntiAliasedLines = true
	style.CurveTessellationTol = 1.25
    local colors = style.Colors
    local clr = imgui.Col
    colors[clr.FrameBg]                = ImVec4(color.x, color.y, color.z, 0.7)
	colors[clr.FrameBgHovered]         = ImVec4(color.x, color.y, color.z, 0.4)
	colors[clr.FrameBgActive]          = ImVec4(color.x, color.y, color.z, 0.9)
	colors[clr.TitleBg]                = ImVec4(color.x, color.y, color.z, 1.0)
	colors[clr.TitleBgActive]          = ImVec4(color.x, color.y, color.z, 1.0)
	colors[clr.TitleBgCollapsed]       = ImVec4(color.x, color.y, color.z, 0.79)
    colors[clr.CheckMark]              = ImVec4(color.x + 0.13, color.y + 0.13, color.z + 0.13, 1.00)
    colors[clr.SliderGrab]             = ImVec4(0.88, 0.26, 0.24, 1.00)
    colors[clr.SliderGrabActive]       = ImVec4(0.98, 0.26, 0.26, 1.00)
    colors[clr.Button]                 = ImVec4(color.x, color.y, color.z, 0.8)
	colors[clr.ButtonHovered]          = ImVec4(color.x, color.y, color.z, 0.63)
	colors[clr.ButtonActive]           = ImVec4(color.x, color.y, color.z, 1.0)
	colors[clr.Header]                 = ImVec4(color.x, color.y, color.z, 0.6)
	colors[clr.HeaderHovered]          = ImVec4(color.x, color.y, color.z, 0.43)
	colors[clr.HeaderActive]           = ImVec4(color.x, color.y, color.z, 0.8)
    colors[clr.Separator]              = colors[clr.Border]
    colors[clr.SeparatorHovered]       = ImVec4(0.75, 0.10, 0.10, 0.78)
    colors[clr.SeparatorActive]        = ImVec4(0.75, 0.10, 0.10, 1.00)
    colors[clr.ResizeGrip]             = ImVec4(color.x, color.y, color.z, 0.8)
	colors[clr.ResizeGripHovered]      = ImVec4(color.x, color.y, color.z, 0.63)
	colors[clr.ResizeGripActive]       = ImVec4(color.x, color.y, color.z, 1.0)
    colors[clr.TextSelectedBg]         = ImVec4(0.98, 0.26, 0.26, 0.35)
    colors[clr.Text]                   = ImVec4(1.00, 1.00, 1.00, 1.00)
    colors[clr.TextDisabled]           = ImVec4(0.50, 0.50, 0.50, 1.00)
    colors[clr.WindowBg]               = ImVec4(0.06, 0.06, 0.06, 0.98)
    colors[clr.PopupBg]                = ImVec4(0.08, 0.08, 0.08, 0.94)
    colors[clr.Border]                 = ImVec4(color.x, color.y, color.z, 0.5)
    colors[clr.BorderShadow]           = ImVec4(0.00, 0.00, 0.00, 0.00)
    colors[clr.MenuBarBg]              = ImVec4(0.14, 0.14, 0.14, 1.00)
    colors[clr.ScrollbarBg]            = ImVec4(0.02, 0.02, 0.02, 0.53)
    colors[clr.ScrollbarGrab]          = ImVec4(color.x, color.y, color.z, 0.8)
    colors[clr.ScrollbarGrabHovered]   = ImVec4(0.41, 0.41, 0.41, 1.00)
    colors[clr.ScrollbarGrabActive]    = ImVec4(0.51, 0.51, 0.51, 1.00)
    colors[clr.PlotLines]              = ImVec4(0.61, 0.61, 0.61, 1.00)
    colors[clr.PlotLinesHovered]       = ImVec4(1.00, 0.43, 0.35, 1.00)
    colors[clr.PlotHistogram]          = ImVec4(0.90, 0.70, 0.00, 1.00)
    colors[clr.PlotHistogramHovered]   = ImVec4(1.00, 0.60, 0.00, 1.00)
end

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
        timestamp = 0,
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

recentMessages = {}
recentLimit = 3

menuData = {states = {}, previous = {}}
for name, data in pairs(menu) do
    menuData.states[name] = data.window
    menuData.previous[name] = data.window
end

function getRandomMessage(messages)
    local availableMessages = {}
    for _, msg in ipairs(messages) do
        if not table.contains(recentMessages, msg) then
            table.insert(availableMessages, msg)
        end
    end

    if #availableMessages == 0 then
        recentMessages = {}
        availableMessages = messages
    end

    local randomMessage = availableMessages[math.random(#availableMessages)]
    table.insert(recentMessages, randomMessage)

    if #recentMessages > recentLimit then
        table.remove(recentMessages, 1)
    end

    return randomMessage
end

function updateButtonColor()
    return menu.Confirm.update[0] and Windows.colors.active or Windows.colors.mainAlt
end

dragBorderSize = new.float(1)
function setupWindowDraggingAndSize(label)
    local Pivot = menu[label].pivot
    local borderSize = menu[label].borderSize[0]
    if label == "VehicleStorage" then
        Pivot = VehicleStorage.Pivot
        borderSize = VehicleStorage.BorderSize[0]
    elseif label == "Wanted" then
        Pivot = Wanted.Pivot
        borderSize = Wanted.BorderSize[0]
    end
    local result, posX, posY = imgui_funcs.handleWindowDragging(label, Windows.positions[label], menu[label].size, Pivot, borderSize, mousePos, screenRes, menu[label].dragging[0], menu[label].titlebarHeight[0])
    if result then
        Windows.positions[label].x = posX
        Windows.positions[label].y = posY
        imgui.SetNextWindowPos(Windows.positions[label], imgui.Cond.Always, Pivot)
    else
        imgui.SetNextWindowPos(Windows.positions[label], imgui.Cond.Always, Pivot)
    end

    imgui.SetNextWindowSize(menu[label].size, imgui.Cond.Always)
end

function customTitleBar(key, title)
    imgui.SetCursorPos(titleMainPos)
    imgui.PushStyleColor(imgui.Col.ChildBg, Windows.colors.titleBar)
    imgui.BeginChild("##titlebar_"..key, imgui.ImVec2(menu[key].size.x - titleCloseBtnSize.x, 30), false)
    
    imgui.PushFont(fontData.medium.font)
    imgui.SetCursorPos(titleTextPos)
    imgui_funcs.TextColoredRGB(title)

    imgui.EndChild()
    imgui.PopStyleColor()

    imgui.SetCursorPosX(menu[key].size.x - titleCloseBtnSize.x)
    imgui.SetCursorPosY(0)
    local closeButton = string.format("%s", getImGuiFontIcon("WINDOW_CLOSE"))
    if imgui_funcs.CustomButton(closeButton, Windows.colors.titleBar, Windows.colors.hovered, Windows.colors.active, Windows.colors.text, titleCloseBtnSize) then
        menu[key].window[0] = false
    end
    imgui.PopFont()
    imgui.PushFont(fontData.small.font)
    imgui_funcs.CustomTooltip("Close (ESC)")
    imgui.PopFont()
end

function comparePivots(pivot1, pivot2)
    return pivot1.x == pivot2.x and pivot1.y == pivot2.y
end

function findPivotIndex(pivot)
    for i, p in ipairs(pivotTypes) do
        if comparePivots(p.value, pivot) then
            return p.name .. " " .. p.icon
        end
    end
    return "Unknown"
end

sideMenuButtons = {
    {   -- Logo Button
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
    {   -- Save Button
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
    {   -- Reload Button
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
    {   -- Reset Button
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

            vehicles.initialFetch = false
            vehicles.populating = true
            sampSendChat("/vst")

            checkAutoFetches()

            notification.Notification(scriptName:upperFirst(), "All configurations reset successfully!", "success", 8.0)
        end
    },
    {   -- Update Button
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

function createFontMenuElement(name, title, element, disableColor)
    if element.enable == nil then
        return
    end

    imgui.PushStyleVarVec2(imgui.StyleVar.WindowPadding, fontMenuPadding)

    imgui.Columns(7, title .. "_columns_row1", false)
    
    imgui.SetColumnWidth(0, fontMenuColumnWidths.toggle[0])
    imgui.SetColumnWidth(1, fontMenuColumnWidths.alignment[0])
    imgui.SetColumnWidth(2, fontMenuColumnWidths.flags[0])
    imgui.SetColumnWidth(3, fontMenuColumnWidths.fontName[0])
    imgui.SetColumnWidth(4, fontMenuColumnWidths.fontSize[0])
    imgui.SetColumnWidth(5, fontMenuColumnWidths.textColor[0])
    imgui.SetColumnWidth(6, fontMenuColumnWidths.valueColor[0])

    imgui.SetCursorPosX(imgui.GetCursorPosX() - 8)
    imgui.Checkbox(string.format("%s##%s_toggle", element.enable[0] and "On" or "Off", title), element.enable)
    imgui.NextColumn()

    imgui.PushItemWidth(68)
    local alignments = {"Left", "Center", "Right"}
    local currentAlignment = _str(element.align) == "left" and 1 or _str(element.align) == "center" and 2 or 3
    if imgui.BeginCombo("##align_" .. title, alignments[currentAlignment]) then
        for i = 1, #alignments do
            if imgui.Selectable(alignments[i], currentAlignment == i) then
                copy(element.align, alignments[i]:lower(), sizeof(element.align))
            end
        end
        imgui.EndCombo()
    end
    imgui.PopItemWidth()
    imgui.NextColumn()

    imgui.PushItemWidth(68)
    if imgui.BeginCombo("##flags_" .. title, "Flags") then
        local flagNames = {'Bold', 'Italics', 'Border', 'Shadow', 'Underline', 'Strikeout'}
        for _, flagName in ipairs(flagNames) do
            imgui.PushStyleVarVec2(imgui.StyleVar.ItemSpacing, fontMenuItemSpacing)
            if imgui.Checkbox(flagName, element.flags[flagName:upper()]) then
                createFont(name, element)
            end
            imgui.PopStyleVar()
        end
        imgui.EndCombo()
    end
    imgui.PopItemWidth()
    imgui.NextColumn()

    imgui.PushItemWidth(80)
    if imgui.InputText("##font_" .. title, element.font, sizeof(element.font), imgui.InputTextFlags.EnterReturnsTrue) then
        createFont(name, element)
    end
    imgui.PopItemWidth()
    imgui.NextColumn()

    imgui.PushItemWidth(40)
    if imgui.BeginCombo("##size_" .. title, tostring(element.size[0])) then
        imgui.PushItemWidth(imgui.GetWindowWidth() * 0.65)
        if imgui.InputInt("Size##custom_size_" .. title, element.size, 1) then
            if element.size[0] >= 4 and element.size[0] <= 72 then
                createFont(name, element)
            end
        end
        imgui.PopItemWidth()

        imgui.SetCursorPosY(imgui.GetCursorPosY() + 2)
        imgui.Separator()
        imgui.SetCursorPosY(imgui.GetCursorPosY() + 5)
        for _, size in ipairs(commonSizes) do
            if imgui.Selectable(tostring(size), element.size[0] == size) then
                element.size[0] = size
                createFont(name, element)
            end
        end
        
        imgui.EndCombo()
    end
    imgui.PopItemWidth()
    imgui.NextColumn()

    if not disableColor then
        imgui.BeginGroup()
        imgui.PushItemWidth(95)
        local clrText = colors.convertColor(element.colors.text, true, false, false)
        local clrEdit1 = new.float[3](clrText.r, clrText.g, clrText.b)
        if imgui.ColorEdit3("##text_color_" .. title, clrEdit1, imgui.ColorEditFlags.NoInputs + imgui.ColorEditFlags.NoLabel) then
            element.colors.text = colors.joinARGB(0, clrEdit1[0], clrEdit1[1], clrEdit1[2], true)
        end
        imgui.PopItemWidth()
        imgui.SameLine(25)
        imgui.Text("Text")
        imgui.EndGroup()
        imgui.NextColumn()

        imgui.BeginGroup()
        imgui.PushItemWidth(95)
        local clrValue = colors.convertColor(element.colors.value, true, false, false)
        local clrEdit2 = new.float[3](clrValue.r, clrValue.g, clrValue.b)
        if imgui.ColorEdit3("##value_color_" .. title, clrEdit2, imgui.ColorEditFlags.NoInputs + imgui.ColorEditFlags.NoLabel) then
            element.colors.value = colors.joinARGB(0, clrEdit2[0], clrEdit2[1], clrEdit2[2], true)
        end
        imgui.PopItemWidth()
        imgui.SameLine(25)
        imgui.Text("Value")
        imgui.EndGroup()

        imgui.Columns(1)
    end
    imgui.PopStyleVar()
end

function renderAutoBind()
    imgui.PushFont(fontData.medium.font)

    imgui.Text(string.format('%s:', scriptName:upperFirst()))
    imgui.Indent()
    imgui.Checkbox(string.format('Auto Repair (/%s)', clientCommands.repairnear.cmd), Settings.autoRepair)
    imgui_funcs.CustomTooltip('Auto Repair will automatically accept repair requests.')

    imgui.Unindent()

    imgui.Text("Frisk:")
    imgui.Indent()
    imgui.Checkbox('Target', Settings.mustTargetToFrisk)
    imgui_funcs.CustomTooltip('Must be targeting a player to frisk. (Green Blip above the player)')
    imgui.SameLine()
    imgui.Checkbox('Must Aim', Settings.mustAimToFrisk)
    imgui_funcs.CustomTooltip('Must be aiming to frisk.')
    imgui.SameLine()
    imgui.Checkbox('Frisk Only Injured', Settings.friskOnlyInjured)
    imgui_funcs.CustomTooltip('Only frisk players that are injured.')
    imgui.Unindent()

    imgui.Text("Peds:")
    imgui.Indent()
    createFontMenuElement("PedsCount", "Peds", Elements.PedsCount, false)
    imgui.Unindent()

    imgui.Text("Auto Find:")
    imgui.Indent()

    imgui.Checkbox(string.format("Autofind %s", Settings.autoFind[0] and "Enabled" or "Disabled"), Settings.autoFind)
    imgui_funcs.CustomTooltip("When this is disabled all features related to auto finding will be disabled.")

    createFontMenuElement("AutoFind", "Auto Find", Elements.AutoFind, false)
    imgui.Unindent()

    imgui.PopFont()
end

function renderGuard()
    local mode = _str(Settings.mode)
    if mode == "Family" or mode == "Civilian" then
        imgui.PushFont(fontData.medium.font)

        imgui.Checkbox(string.format("Guard %s", AutoVest.guardFeatures[0] and "Enabled" or "Disabled"), AutoVest.guardFeatures)
        imgui_funcs.CustomTooltip("When this is disabled all features related to sending guard requests will be disabled.")
        imgui.SameLine()
        imgui.Checkbox(string.format("Accept %s", AutoVest.acceptFeatures[0] and "Enabled" or "Disabled"), AutoVest.acceptFeatures)
        imgui_funcs.CustomTooltip("When this is disabled all features related to accepting vest requests will be disabled.")

        imgui.Text(string.format("Current Mode: %s", mode))
        imgui_funcs.CustomTooltip(string.format("Mode is automatically detected but you can use /%s to switch the current mode.", clientCommands.changemode.cmd))

        imgui.Indent()
        if imgui.Button("Skin List") then
            menu.Skins.window[0] = not menu.Skins.window[0]
        end
        imgui.SameLine() 
        if imgui.Button("Name List") then
            menu.Names.window[0] = not menu.Names.window[0]
        end
        imgui.SameLine()
        imgui.BeginGroup()
        imgui.Checkbox("Use Names", AutoVest.useNames)
        imgui_funcs.CustomTooltip("Checks if the player has the names listed below, otherwise it relies on skins.")
        imgui.SameLine()
        imgui.SetCursorPosX(imgui.GetCursorPosX() - 7)
        imgui.SetCursorPosY(imgui.GetCursorPosY() - 1)
        imgui.Text("(?)")
        imgui_funcs.CustomTooltip("Names are prioritized over colors and skins.")
        imgui.EndGroup()
        imgui.Checkbox(string.format("Auto Send Guard (/%s)", clientCommands.autoguard.cmd), AutoVest.autoGuard)
        imgui_funcs.CustomTooltip("Auto Send Guard will automatically send a guard request to the nearest player.")

        imgui.SameLine()
        
        imgui.Checkbox(string.format("Auto Accept Vest (/%s)", clientCommands.autovest.cmd), accepter.enable)
        imgui_funcs.CustomTooltip("Accept Vest will automatically accept vest requests.")

        if imgui.Checkbox(string.format("Diamond Donator (/%s)", clientCommands.ddmode.cmd), AutoVest.donor) then
            timers.Vest.timer = setDonorGuardTime(AutoVest.donor[0])
        end
        imgui_funcs.CustomTooltip("Enable for Diamond Donators. Uses /guardnear does not have armor/paused checks.")

        imgui.SameLine()

        imgui.Checkbox(string.format("Allow Everyone (/%s)", clientCommands.vestall.cmd), AutoVest.everyone)
        imgui_funcs.CustomTooltip("With this enabled, the vest will be applied to everyone on the server.")

        imgui.Unindent()

        imgui.NewLine()

        imgui.Text("Offered To:")
        imgui.Indent()
        createFontMenuElement("OfferedTo", "Vest To", Elements.offeredTo, false)
        imgui.Unindent()
        imgui.Text("Offered From:")
        imgui.Indent()
        createFontMenuElement("OfferedFrom", "Vest From", Elements.offeredFrom, false)
        imgui.Unindent()

        imgui.PopFont()
    elseif mode == "Faction" then
        imgui.PushFont(fontData.medium.font)

        imgui.Checkbox(string.format("Guard %s", AutoVest.guardFeatures and "Enabled" or "Disabled"), AutoVest.guardFeatures)
        imgui_funcs.CustomTooltip("When this is disabled all features related to sending guard requests will be disabled.")
        imgui.SameLine()
        imgui.Checkbox(string.format("Accept %s", AutoVest.acceptFeatures and "Enabled" or "Disabled"), AutoVest.acceptFeatures)
        imgui_funcs.CustomTooltip("When this is disabled all features related to accepting vest requests will be disabled.")

        imgui.Text(string.format("Current Mode: %s", mode))
        imgui_funcs.CustomTooltip(string.format("Mode is automatically detected but you can use /%s to switch the current mode.", clientCommands.changemode.cmd))
        imgui.SameLine()
           
        imgui.BeginGroup()
        local factionColors = {}
        for color, factionName in pairs(factions.badges) do
            table.insert(factionColors, string.format("{%06x}%s", color, factionName))
        end
        imgui_funcs.TextColoredRGB(string.format("(%s{FFFFFF})", table.concat(factionColors, "{FFFFFF}, ")))
        imgui.EndGroup()
        imgui_funcs.CustomTooltip("Colors you are currently guarding [Factions].")

        imgui.Indent()

        if imgui.Button("Skin List") then
            menu.Skins.window[0] = not menu.Skins.window[0]
        end
        imgui.SameLine()
        imgui.Checkbox("Use Skins", AutoVest.useSkins)
        imgui_funcs.CustomTooltip("Checks if the player has the skins listed below, otherwise it relies on color.")
        imgui.SameLine() 
        if imgui.Button("Name List") then
            menu.Names.window[0] = not menu.Names.window[0]
        end
        imgui.SameLine()
        imgui.BeginGroup()
        imgui.Checkbox("Use Names", AutoVest.useNames)
        imgui_funcs.CustomTooltip("Checks if the player has the names listed below, otherwise it relies on skins.")
        imgui.SameLine()
        imgui.SetCursorPosX(imgui.GetCursorPosX() - 7)
        imgui.SetCursorPosY(imgui.GetCursorPosY() - 1)
        imgui.Text("(?)")
        imgui_funcs.CustomTooltip("Names are prioritized over colors and skins.")
        imgui.EndGroup()
        imgui.Checkbox(string.format("Auto Send Guard (/%s)", clientCommands.autoguard.cmd), AutoVest.autoGuard)
        imgui_funcs.CustomTooltip("Auto Send Guard will automatically send a guard request to the nearest player.")

        imgui.SameLine()
        
        imgui.Checkbox(string.format("Auto Accept Vest (/%s)", clientCommands.autovest.cmd), accepter.enable)
        imgui_funcs.CustomTooltip("Accept Vest will automatically accept vest requests.")

        if imgui.Checkbox(string.format("Diamond Donator (/%s)", clientCommands.ddmode.cmd), AutoVest.donor) then
            timers.Vest.timer = setDonorGuardTime(AutoVest.donor[0])
        end
        imgui_funcs.CustomTooltip("Enable for Diamond Donators. Uses /guardnear does not have armor/paused checks.")

        imgui.SameLine()

        imgui.Checkbox(string.format("Allow Everyone (/%s)", clientCommands.vestall.cmd), AutoVest.everyone)
        imgui_funcs.CustomTooltip("With this enabled, the vest will be applied to everyone on the server.")

        imgui.Unindent()

        imgui.NewLine()

        imgui.Text("Offered To:")
        imgui.Indent()
        createFontMenuElement("OfferedTo", "Vest To", Elements.offeredTo, false)
        imgui.Unindent()
        imgui.Text("Offered From:")
        imgui.Indent()
        createFontMenuElement("OfferedFrom", "Vest From", Elements.offeredFrom, false)
        imgui.Unindent()

        imgui.PopFont()
    else
        imgui.Text("Mode not found.")
    end
end

currentLockerType = new.int(1)
function renderLockers()
    local lockerTypes = {"BlackMarket", "FactionLocker"}
    if imgui_funcs.CustomButton("Black Market", currentLockerType[0] == 1 and imguiRGBA["ALTRED"] or imguiRGBA["DARKGREY"], imguiRGBA["ALTRED"], imguiRGBA["RED"], imguiRGBA["WHITE"], imgui.ImVec2(100, 0)) then
        currentLockerType[0] = 1
    end
    imgui.SameLine()
    if imgui_funcs.CustomButton("Faction Locker", currentLockerType[0] == 2 and imguiRGBA["ALTRED"] or imguiRGBA["DARKGREY"], imguiRGBA["ALTRED"], imguiRGBA["RED"], imguiRGBA["WHITE"], imgui.ImVec2(100, 0)) then
        currentLockerType[0] = 2
    end

    local lockerType = lockerTypes[currentLockerType[0]]
    if lockerType then
        createLockerMenu(lockerType)
    end
end

function createLockerMenu(name)
    local pageId = lockers[name].currentKit
    local totalPrice = calculateTotalKitPrice(Lockers[name]["Kit" .. pageId], lockers[name].Items)
    local kits = {}
    for i = 1, Lockers[name].maxKits[0] do
        kits[i] = {key = name .. i, menu = Lockers[name]["Kit" .. i]}
    end

    for id, kit in pairs(kits) do
        if pageId == id then
            keyEditor("Keybind", kit.key, nil)

            imgui.SameLine()
            imgui.BeginGroup()
            imgui.PushItemWidth(82)
            if imgui.BeginCombo("##" .. name .. "_preview", getImGuiFontIcon("SHOPPING_CART") .. " Kit " .. id) then
                for i = 1, Lockers[name].maxKits[0] do
                    if imgui.Selectable(getImGuiFontIcon("SHOPPING_CART") .. " Kit " .. i .. (i == id and ' [x]' or ''), pageId == i) then
                        lockers[name].currentKit = i
                    end
                end
                imgui.EndCombo()
            end
            imgui.PopItemWidth()

            if imgui.Button("Add New Kit", lockerAddBtnSize) then
                if Lockers[name].maxKits[0] < maxLockerKits then
                    Lockers[name].maxKits[0] = Lockers[name].maxKits[0] + 1
                    Lockers[name]["Kit" .. Lockers[name].maxKits[0]] = {1, 2, 10, 11}

                    lockers[name].currentKit = Lockers[name].maxKits[0]

                    Keybinds[name .. Lockers[name].maxKits[0]] = {Toggle = new.bool(false), Keys = {VK_MENU, VK_V}, Types = {'KeyDown', 'KeyPressed'}}
                end
            end
            imgui.EndGroup()

            local selectionTitle = string.format("Selection: [%d/%d]", #Lockers[name]["Kit" .. pageId], lockers[name].maxSelections)
            createMenu(selectionTitle, lockers[name].Items, kit.menu, lockers[name].ExclusiveGroups, lockers[name].maxSelections, {combineGroups = lockers[name].combineGroups})
        end
    end
end


function showKeyTypeTooltip(keyType)
    local tooltips = {
        KeyDown = "Triggers when the key is held down. (Repeats until the key is released)",
        KeyPressed = "Triggers when the key is just pressed down. (Does not repeat until the key is released and pressed again)."
    }
    imgui_funcs.CustomTooltip(tooltips[keyType] or "Unknown key type.")
end

function keyEditor(title, index, description)
    local keyBinds = Keybinds[index]

    if not keyBinds then
        --Keybinds[index] = deepCopy(DefaultKeybinds[index])
    end

    if not keyBinds.Keys then
        --Keybinds[index].Keys = deepCopy(DefaultKeybinds[index].Keys)
    end

    if not keyBinds.Types then
        --Keybinds[index].Types = deepCopy(DefaultKeybinds[index].Types)
    end

    imgui.BeginGroup()

    local checkBoxColor = keyBinds.Toggle[0] and clr_REALGREEN or clr_RED
    local checkBoxText = keyBinds.Toggle[0] and "On" or "Off"
    imgui.Checkbox(checkBoxText .. "##" .. index, keyBinds.Toggle)
    imgui_funcs.CustomTooltip(string.format("Toggle this key binding. {%06x}(%s)", checkBoxColor, checkBoxText))

    imgui.SameLine(38)
    imgui.AlignTextToFramePadding()
    imgui.Text(string.format("[%s]", title))
    if description then
        imgui_funcs.CustomTooltip(description)
    end

    for i = 1, 3 do
        local isExistingKey = i <= #keyBinds.Keys
        
        if isExistingKey then
            local key = keyBinds.Keys[i]
            local buttonText = changeKey[index] and changeKey[index] == i and getImGuiFontIcon("KEYBOARD") or (key ~= 0 and correctKeyName(vk.id_to_name(key)) or getImGuiFontIcon("KEYBOARD"))
            local buttonSize = imgui_funcs.calcTextSize(buttonText) + keyEditorPadding

            imgui.AlignTextToFramePadding()
            if imgui.Button(buttonText .. '##' .. index .. i, buttonSize) then
                changeKey[index] = i
                lua_thread.create(function()
                    while changeKey[index] == i do 
                        wait(0)
                        local keydown, result = getDownKeys()
                        if result then
                            keyBinds.Keys[i] = keydown
                            changeKey[index] = false
                        end
                    end
                end)
            end
            imgui_funcs.CustomTooltip(("Press to change, Key: %d"):format(i))

            imgui.SameLine()
            local keyTypes = {"KeyDown", "KeyPressed"}
            
            local currentType = keyBinds.Types
            if type(currentType) == "table" then
                currentType = currentType[i] or "KeyDown"
            elseif type(currentType) ~= "string" then
                currentType = "KeyDown"
            end
            
            imgui.PushItemWidth(keyEditorComboWidth[0])
            if imgui.BeginCombo("##KeyType"..index..i, currentType:gsub("KeyPressed", "Tap"):gsub("KeyDown", "Hold")) then
                for _, keyType in ipairs(keyTypes) do
                    if imgui.Selectable(keyType:gsub("KeyPressed", "Tap"):gsub("KeyDown", "Hold"), currentType == keyType) then
                        if type(keyBinds.Types) ~= "table" then
                            keyBinds.Types = {keyBinds.Types or "KeyDown"}
                        end
                        keyBinds.Types[i] = keyType
                    end
                    showKeyTypeTooltip(keyType)
                end
                imgui.EndCombo()
            end
            imgui.PopItemWidth()
            showKeyTypeTooltip(currentType)

            imgui.SameLine()
            imgui.AlignTextToFramePadding()
            if imgui.Button("-##remove" .. index .. i, keyEditorRemoveBtnSize) then
                table.remove(keyBinds.Keys, i)
                if type(keyBinds.Types) == "table" then
                    table.remove(keyBinds.Types, i)
                end
            end
            imgui_funcs.CustomTooltip("Remove this key binding.")
        else
            imgui.AlignTextToFramePadding()
            local addButtonText = string.format("Add Key #%d", i)
            local addButtonSize = imgui_funcs.calcTextSize(addButtonText) + keyEditorPadding + keyEditorAddBtnSize
            if imgui.Button(addButtonText .. "##add" .. index .. i, addButtonSize) then
                table.insert(keyBinds.Keys, 0)
                if type(keyBinds.Types) ~= "table" then
                    keyBinds.Types = {keyBinds.Types or "KeyDown"}
                end
                table.insert(keyBinds.Types, "KeyDown")
            end
            imgui_funcs.CustomTooltip("Add a new key binding.")
        end
    end

    imgui.EndGroup()
end

function renderKeybinds()
    imgui.PushStyleVarVec2(imgui.StyleVar.ItemSpacing, keybindItemSpacing)
    imgui.PushStyleVarVec2(imgui.StyleVar.ItemInnerSpacing, keybindItemSpacing)

    local startPos = imgui.GetCursorPos()
    for index, editor in ipairs(keyEditors) do
        local column = (index - 1) % keybindColumns[0]
        local row = math.floor((index - 1) / keybindColumns[0])
        local posX = startPos.x + column * (keybindSize.x + keybindSpacing[0])
        local posY = startPos.y + row * (keybindSize.y + (keybindSpacing[0] / keybindColumns[0]) + 5)
        imgui.SetCursorPosX(posX)
        imgui.SetCursorPosY(posY)

        keyEditor(editor.label, editor.key, editor.description)
    end

    imgui.NewLine()
    
    imgui.PopStyleVar(2)
end

function renderGroups(mode)
    if mode == "Faction" then
        imgui.Text("Settings:")
        imgui.Indent()

        if imgui.Checkbox(string.format("Auto Capture (/%s)", clientCommands.autocap.cmd), autoCapture) then
            formattedAddChatMessage(autoCapture[0] and  ("Starting capture attempt... {%06x}(type /%s to toggle)"):format(clr_YELLOW, clientCommands.autocap.cmd) or "Auto Capture ended.")
        end
        imgui_funcs.CustomTooltip("Auto Capture will automatically type /capturf every 1.5 seconds.")
        imgui.SameLine()
        imgui.Checkbox(string.format('Capturf at Signcheck (/%s)', clientCommands.capcheck.cmd), Faction.turf)
        imgui_funcs.CustomTooltip("Capture (Turfs) will automatically type /capturf at signcheck time.")

        imgui.Checkbox(string.format('Auto Badge (/%s)', clientCommands.autobadge.cmd), Faction.autoBadge)
        imgui_funcs.CustomTooltip("Automatically types /badge after spawning from the hospital.")

        imgui.Checkbox("Show Cades", Faction.showCades)
        imgui_funcs.CustomTooltip("?")
        imgui.SameLine()
        imgui.Checkbox("Show Cades Locally", Faction.showCadesLocal)
        imgui_funcs.CustomTooltip("?")

        imgui.Checkbox("Show Spikes", Faction.showSpikes)
        imgui_funcs.CustomTooltip("?")
        imgui.SameLine()
        imgui.Checkbox("Show Spikes Locally", Faction.showSpikesLocal)
        imgui_funcs.CustomTooltip("?")

        imgui.Checkbox("Show Cones", Faction.showCones)
        imgui_funcs.CustomTooltip("?")
        imgui.SameLine()
        imgui.Checkbox("Show Flares", Faction.showFlares)
        imgui_funcs.CustomTooltip("?")

        imgui.Unindent()

        imgui.Text('Radio Chat:')
        imgui.Indent()
        imgui.Checkbox('Modify [WIP]', Faction.modifyRadioChat)
        imgui_funcs.CustomTooltip("Modify the radio chat to your liking.")
        imgui.Unindent()

        imgui.Text("Last Backup:")
        imgui.Indent()
        createFontMenuElement("LastBackup", "Last Backup", Elements.LastBackup, false)
        imgui.Unindent()

        imgui.Text("Badge:")
        imgui.Indent()
        createFontMenuElement("FactionBadge", "Badge", Elements.FactionBadge, true)
        imgui.Unindent()
    elseif mode == "Family" or mode == "Civilian" then
        imgui.Text("Families:")
        imgui.Indent()

        if imgui.Checkbox(string.format('Auto Cap (/%s)', clientCommands.autocap.cmd), autoCapture) then
            formattedAddChatMessage(autoCapture[0] and  ("Starting capture attempt... {%06x}(type /%s to toggle)"):format(clr_YELLOW, clientCommands.autocap.cmd) or "Auto Capture ended.")
        end
        imgui_funcs.CustomTooltip("Auto Capture will automatically type /capturf every 1.5 seconds.")

        if imgui.Checkbox(string.format('Capturf at Signcheck (/%s)', clientCommands.capcheck.cmd), Family.turf) then
            Family.point[0] = false
        end
        imgui_funcs.CustomTooltip("Capture (Turfs) will automatically type /capturf at signcheck time.")
        
        imgui.Checkbox('Disable capturing', Family.disableAfterCapturing)
        imgui_funcs.CustomTooltip("Disable capturing after capturing: turns off auto capturing after the point/turf has been secured.")

        if imgui.Checkbox('Capture (Points)', Family.point) then
            if Family.point[0] then
                Family.turf[0] = false
            end
        end
        imgui_funcs.CustomTooltip("Capture (Points) will automatically type /capturf at signcheck time.")
        
        imgui.Unindent()
    end
end

function renderWanted()
    imgui.Checkbox('Show Wanted List', Wanted.Enabled)
    imgui.SameLine()
    if imgui.Button("Reset Defaults") then
        Wanted("reset")

        wantedRefreshClrs = colors.convertColor(DefaultWanted.RefreshColor, true, false)
        wantedRefreshClr[0] = wantedRefreshClrs.r
        wantedRefreshClr[1] = wantedRefreshClrs.g
        wantedRefreshClr[2] = wantedRefreshClrs.b

        wantedAFKClrs = colors.convertColor(DefaultWanted.AFKTextColor, true, false)
        wantedAFKClr[0] = wantedAFKClrs.r
        wantedAFKClr[1] = wantedAFKClrs.g
        wantedAFKClr[2] = wantedAFKClrs.b

        paddingWanted[0] = DefaultWanted.Padding.x
        paddingWanted[1] = DefaultWanted.Padding.y

        wantedBgAlpha[0] = DefaultWanted.BackgroundColor.w * 100
        wantedBorderAlpha[0] = DefaultWanted.BorderColor.w * 100

        mostWantedClrs = colors.convertColor(DefaultWanted.MostWantedColor, true, false)
        mostWantedClr[0] = mostWantedClrs.r
        mostWantedClr[1] = mostWantedClrs.g
        mostWantedClr[2] = mostWantedClrs.b
    end

    imgui.Text("Refresh Settings")
    imgui.Indent()
    imgui.Checkbox('Show Refresh', Wanted.ShowRefresh)
    imgui.SameLine()
    if imgui.ColorEdit3('##Refresh Color Wanted', wantedRefreshClr, imgui.ColorEditFlags.NoInputs + imgui.ColorEditFlags.NoLabel) then
        Wanted.RefreshColor = colors.joinARGB(0, wantedRefreshClr[0], wantedRefreshClr[1], wantedRefreshClr[2], true)
    end
    imgui.SameLine()
    imgui.Text("Refresh Color")
    imgui.SameLine()
    imgui.PushItemWidth(25)
    imgui.DragFloat('Refresh Rate', Wanted.Timer, 1, 8, 15, "%.f")
    imgui.PopItemWidth()
    imgui.Unindent()

    imgui.Text("Expiry Times")
    imgui.SameLine(imgui.GetCursorPosX() + 55)
    imgui.PushFont(fontData.small.font)
    imgui.Text("(seconds)")
    imgui.PopFont()
    imgui.Indent()
    imgui.PushItemWidth(25)
    for name, expiry in pairs(Wanted.Expiry) do
        imgui.DragFloat(name:upperFirst() .. "##" .. name, expiry, 1, 5, 60, "%.f")
        imgui.SameLine()
    end
    imgui.PopItemWidth()
    imgui.NewLine()
    imgui.Unindent()

    imgui.PushItemWidth(20)
    imgui.Text("Appearance")
    imgui.Indent()
    imgui.DragFloat('Border Size', Wanted.BorderSize, 1, 1, 5, "%.f")
    imgui.PopItemWidth()

    imgui.SameLine()
    imgui.PushItemWidth(20)
    imgui.DragFloat('Rounding', Wanted.Rounding, 1, 0, 10, "%.f")
    imgui.PopItemWidth()

    imgui.SameLine()
    imgui.PushItemWidth(35)
    if imgui.DragFloat2('Padding', paddingWanted, 0.1, 1, 10, "%.1f") then
        Wanted.Padding.x = paddingWanted[0]
        Wanted.Padding.y = paddingWanted[1]
    end
    imgui.PopItemWidth()

    imgui.SameLine()
    imgui.PushItemWidth(125)
    if imgui.BeginCombo("Align", findPivotIndex(Wanted.Pivot)) then
        for i = 1, #pivotTypes do
            local pivot = pivotTypes[i]
            if imgui.Selectable(pivot.name .. " " .. pivot.icon, comparePivots(Wanted.Pivot, pivot.value)) then
                Wanted.Pivot.x = pivot.value.x
                Wanted.Pivot.y = pivot.value.y
            end
        end
        imgui.EndCombo()
    end
    imgui.PopItemWidth()

    imgui.Checkbox("Show Ping", Wanted.Ping)
    imgui.SameLine()
    imgui.Checkbox("Show Stars", Wanted.Stars)

    imgui.SameLine()
    
    imgui.Checkbox('Show AFK', Wanted.ShowAFK)
    imgui.SameLine()
    if imgui.ColorEdit3('##AFK Text Color Wanted', wantedAFKClr, imgui.ColorEditFlags.NoInputs + imgui.ColorEditFlags.NoLabel) then
        Wanted.AFKTextColor = colors.joinARGB(0, wantedAFKClr[0], wantedAFKClr[1], wantedAFKClr[2], true)
    end
    imgui.SameLine()
    imgui.Text("AFK Text Color")

    imgui.Unindent()

    imgui.Text("Colors")
    imgui.Indent()

    -- Background
    imgui.Checkbox(string.format('%s##WantedBackground', Wanted.ShowBackground[0] and "On" or "Off"), Wanted.ShowBackground)
    imgui.SameLine()
    if editColor('##Wanted Background Color Editor', wantedBgClr, Wanted.BackgroundColor, "Background", true) then
        wantedBgAlpha[0] = wantedBgClr[3] * 100
    end
    imgui.SameLine()
    imgui.PushItemWidth(70)
    if imgui.SliderFloat('##Background Alpha', wantedBgAlpha, 0, 100, "Alpha: %.0f%%") then
        wantedBgClr[3] = wantedBgAlpha[0] / 100
        Wanted.BackgroundColor.w = wantedBgClr[3]
    end
    imgui.PopItemWidth()

    -- Border
    imgui.Checkbox(string.format('%s##WantedBorder', Wanted.ShowBorder[0] and "On" or "Off"), Wanted.ShowBorder)
    imgui.SameLine()
    if editColor('##Wanted Border Color Editor', wantedBorderClr, Wanted.BorderColor, "Border", true) then
        wantedBorderAlpha[0] = wantedBorderClr[3] * 100
    end
    imgui.SameLine()
    imgui.PushItemWidth(70)
    if imgui.SliderFloat('##Border Alpha', wantedBorderAlpha, 0, 100, "Alpha: %.0f%%") then
        wantedBorderClr[3] = wantedBorderAlpha[0] / 100
        Wanted.BorderColor.w = wantedBorderClr[3]
    end
    imgui.PopItemWidth()

    -- Most Wanted Color
    if imgui.ColorEdit3('##Most Wanted Color Wanted', mostWantedClr, imgui.ColorEditFlags.NoInputs + imgui.ColorEditFlags.NoLabel) then
        Wanted.MostWantedColor = colors.joinARGB(0, mostWantedClr[0], mostWantedClr[1], mostWantedClr[2], true)
    end
    imgui.SameLine()
    imgui.Text("Most Wanted Color")

    imgui.Unindent()

    imgui.SetCursorPosX(wantedPreviewPos.x + wantedPreviewPos.y - 40)
    imgui.SetCursorPosY(wantedPreviewPos.y - 23)
    imgui.Checkbox(string.format('%s##WantedPreview', "Preview " .. (Wanted.ShowPreview[0] and "On" or "Off")), Wanted.ShowPreview)

    if Wanted.ShowPreview[0] then
        imgui.SameLine()
        imgui.PushFont(fontData.small.font)
        imgui.PushStyleColor(imgui.Col.ChildBg, Wanted.ShowBackground[0] and Wanted.BackgroundColor or noBackground)
        imgui.PushStyleColor(imgui.Col.Border, Wanted.ShowBorder[0] and Wanted.BorderColor or noBackground)
        imgui.PushStyleVarFloat(imgui.StyleVar.ChildBorderSize, Wanted.BorderSize[0])
        imgui.PushStyleVarFloat(imgui.StyleVar.ChildRounding, Wanted.Rounding[0])
        imgui.PushStyleVarVec2(imgui.StyleVar.WindowPadding, Wanted.Padding)

        imgui.SetCursorPos(wantedPreviewPos)
        if imgui.BeginChild("##prewviewwanted", wantedPreviewSize, true) then
            for _, wanted in pairs(displayWanted) do
                local formattedWanted = formatWantedString(wanted, Wanted.Ping[0], Wanted.Stars[0])
                imgui_funcs.TextColoredRGB(formattedWanted)
            end

            if Wanted.ShowRefresh[0] then
                imgui.PushFont(fontData.xsmall.font)
                local icon = string.format("{%06x}%s", Wanted.RefreshColor, getImGuiFontIcon("CHECK"))
                imgui.SetCursorPosX(imgui.GetWindowWidth() - imgui_funcs.calcTextSize(icon).x * 1.5 - Wanted.BorderSize[0] / 2)
                imgui.SetCursorPosY(imgui_funcs.calcTextSize(icon).y / 2 + Wanted.BorderSize[0] / 2)
                imgui_funcs.TextColoredRGB(icon)
                imgui.PopFont()
            end
        end
        imgui.EndChild()

        imgui.PopStyleVar(3)
        imgui.PopStyleColor(2)
        imgui.PopFont()
    end
end

function renderVehicleStorage()
    imgui.PushStyleVarVec2(imgui.StyleVar.WindowPadding, vehicleStorageWinPadding)

    if imgui.Checkbox('Show Vehicle Storage', VehicleStorage.enable) then
        if not VehicleStorage.enable[0] then
            menu.VehicleStorage.window[0] = false
        end
    end
    imgui.SameLine()
    if imgui.Button("Reset Defaults") then
        VehicleStorage("reset")

        vehicleStorageBgAlpha[0] = VehicleStorage.BackgroundColor.w * 100
        vehicleStorageBorderAlpha[0] = VehicleStorage.BorderColor.w * 100
    end
    imgui.SameLine()
    if imgui.Button("Reset Vehicle Storage") then
        resetVehicleStorage()
    end

    imgui.Text("Menu Settings")
    imgui.Indent()
    if imgui.Checkbox('Show Menu', VehicleStorage.menu) then
        if not VehicleStorage.menu[0] then
            menu.VehicleStorage.window[0] = false
        end
    end

    imgui.SameLine()
    imgui.Checkbox('Chat Open', VehicleStorage.chatInput)
    imgui.SameLine()
    imgui.Checkbox('Chat Text', VehicleStorage.chatInputText)
    imgui.Unindent()

    imgui.PushItemWidth(20)
    imgui.Text("Appearance")
    imgui.Indent()
    imgui.DragFloat('Border Size##Vstorage', VehicleStorage.BorderSize, 1, 1, 5, "%.f")
    imgui.PopItemWidth()
    imgui.SameLine()
    imgui.PushItemWidth(20)
    imgui.DragFloat('Rounding##Vstorage', VehicleStorage.Rounding, 1, 0, 10, "%.f")
    imgui.PopItemWidth()
    imgui.SameLine()
    imgui.PushItemWidth(125)
    if imgui.BeginCombo("Align##Vstorage", findPivotIndex(VehicleStorage.Pivot)) then
        for i = 1, #pivotTypes do
            local pivot = pivotTypes[i]
            if imgui.Selectable(pivot.name .. " " .. pivot.icon, comparePivots(VehicleStorage.Pivot, pivot.value)) then
                VehicleStorage.Pivot.x = pivot.value.x
                VehicleStorage.Pivot.y = pivot.value.y
            end
        end
        imgui.EndCombo()
    end
    imgui.PopItemWidth()
    imgui.Unindent()

    imgui.Text("Colors")
    imgui.Indent()

    -- Background
    imgui.Checkbox(string.format('%s##VehicleStorageBackground', VehicleStorage.ShowBackground[0] and "On" or "Off"), VehicleStorage.ShowBackground)
    imgui.SameLine()
    if editColor('##VehicleStorage Background Color Editor', vehicleStorageBgClr, VehicleStorage.BackgroundColor, "Background", true) then
        vehicleStorageBgAlpha[0] = vehicleStorageBgClr[3] * 100
    end
    imgui.SameLine()
    imgui.PushItemWidth(70)
    if imgui.SliderFloat('##Background Alpha', vehicleStorageBgAlpha, 0, 100, "Alpha: %.0f%%") then
        vehicleStorageBgClr[3] = vehicleStorageBgAlpha[0] / 100
        VehicleStorage.BackgroundColor.w = vehicleStorageBgClr[3]
    end
    imgui.PopItemWidth()

    -- Border
    imgui.Checkbox(string.format('%s##VehicleStorageBorder', VehicleStorage.ShowBorder[0] and "On" or "Off"), VehicleStorage.ShowBorder)
    imgui.SameLine()
    if editColor('##VehicleStorage Border Color Editor', vehicleStorageBorderClr, VehicleStorage.BorderColor, "Border", true) then
        vehicleStorageBorderAlpha[0] = vehicleStorageBorderClr[3] * 100
    end
    imgui.SameLine()
    imgui.PushItemWidth(70)
    if imgui.SliderFloat('##Border Alpha', vehicleStorageBorderAlpha, 0, 100, "Alpha: %.0f%%") then
        vehicleStorageBorderClr[3] = vehicleStorageBorderAlpha[0] / 100
        VehicleStorage.BorderColor.w = vehicleStorageBorderClr[3]
    end
    imgui.PopItemWidth()

    imgui.Unindent()
    imgui.PopStyleVar(1)
end

function renderFastMapSettings()
    imgui.Text("Fast Map")
end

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
        render = function() renderLockers() end,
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

function parseDateString(dateStr)
    local month, day, year, hour, min = dateStr:match("(%d+)/(%d+)/(%d+)%s*(%d*):?(%d*)")
    year = tonumber(year)
    if year < 100 then year = 2000 + year end
    return {
        year = year,
        month = tonumber(month),
        day = tonumber(day),
        hour = tonumber(hour) or 0,
        min = tonumber(min) or 0,
        sec = 0,
    }
end

function timeAgoString(pastTime)
    local now = os.time()
    local diff = os.difftime(now, pastTime)
    if diff < 60 then
        return string.format("%d secs ago", diff)
    elseif diff < 3600 then
        return string.format("%d mins ago", math.floor(diff / 60))
    elseif diff < 86400 then
        return string.format("%d hours ago", math.floor(diff / 3600))
    else
        return string.format("%d days ago", math.floor(diff / 86400))
    end
end

function renderConfirm()
    if menu.Confirm.update[0] then
        imgui.SetCursorPos(cursorMenuPos)
        if imgui.BeginChild("##confirm", confirmChildSize, false) then
            imgui.PushFont(fontData.medium.font)
            imgui_funcs.TextColoredRGB(string.format('{%06x}Installed: {%06x}%s', 
                clr_GREY,
                clr_WHITE,
                scriptVersion
            ))
            imgui_funcs.TextColoredRGB(string.format('{%06x}Latest: {%06x}%s', 
                clr_GREY, 
                clr_WHITE,
                currentContent.version
            ))
            imgui_funcs.TextColoredRGB(string.format('{%06x}Last: {%06x}%s', 
                clr_GREY, 
                clr_WHITE,
                currentContent.lastversion
            ))
            imgui_funcs.TextColoredRGB(string.format('{%06x}Updated by: {%06x}%s', 
                clr_GREY, 
                clr_WHITE,
                currentContent.updatedBy
            ))
            imgui.SameLine()
            imgui_funcs.TextColoredRGB(string.format('{%06x}Date: {%06x}%s', 
                clr_GREY, 
                clr_WHITE,
                currentContent.date
            ))
            imgui.SameLine()
            imgui_funcs.TextColoredRGB(string.format("(%s)", timeAgoString(os.time(parseDateString(currentContent.date .. " " .. currentContent.time)))))
            imgui.PopFont()

            imgui.PushFont(fontData.large.font)
            imgui_funcs.TextColoredRGB(string.format('{%06x}Are you sure you want to update %s?', clr_GREY, scriptName))

            local mainClr = (updateStatus == "new_version" or updateStatus == "beta_version" or updateStatus == "outdated") and imguiRGBA["GREEN"] or Windows.colors.mainAlt
            if imgui_funcs.CustomButton(getImGuiFontIcon("CHECK") .. '  Update', mainClr, Windows.colors.hovered, Windows.colors.active, Windows.colors.text, confirmBtnSize) then
                updateScript()
                menu.Confirm.update[0] = false
                menu.Confirm.window[0] = false
            end
            imgui.PushFont(fontData.medium.font)
            imgui_funcs.CustomTooltip(Urls.script())
            imgui.PopFont()
            imgui.SameLine()
            if imgui_funcs.CustomButton(getImGuiFontIcon("TIMES") .. '  Cancel', Windows.colors.mainAlt, Windows.colors.hovered, Windows.colors.active, Windows.colors.text, confirmBtnSize) then
                menu.Confirm.update[0] = false
                menu.Confirm.window[0] = false

                if autoReboot_Script[0] then
                    script.load(workingDir .. "\\AutoReboot.lua")
                end
            end
            imgui.PopFont()
            imgui.PushFont(fontData.medium.font)
            imgui_funcs.CustomTooltip("Close the update menu.")
            imgui.SameLine()
            if imgui_funcs.CustomButton(getImGuiFontIcon("QUESTION_CIRCLE") .. ' Changes', Windows.colors.main, Windows.colors.hovered, Windows.colors.active, Windows.colors.text, confirmChangesBtnSize) then
                if currentContent.commitURL then
                    os.execute('start ' .. currentContent.commitURL)
                else
                    notification.Notification(scriptName:upperFirst(), "Commit URL Not Found!", "error", 4.0)
                end
            end
            imgui_funcs.CustomTooltip(currentContent.commitURL or "Not fetched.")

            imgui.SetCursorPos(confirmGitLinkPos)
            if imgui_funcs.CustomButton(getImGuiFontIcon("SEARCH_LOCATION") .. ' GitLab', Windows.colors.main, Windows.colors.hovered, Windows.colors.active, Windows.colors.text, confirmGitLinkSize) then
                os.execute('start ' .. Urls.scriptGitHub)
            end
            imgui_funcs.CustomTooltip(Urls.scriptGitHub)
            
            imgui.SetCursorPos(confirmLinkCopyPos)
            if imgui.Button(getImGuiFontIcon("COPY"), confirmCopyBtnSize) then
                setClipboardText(Urls.scriptGitHub)
            end
            imgui_funcs.CustomTooltip("Copy the URL to the clipboard.")
            
            imgui.SetCursorPos(confirmBetaPos)
            local betaClr = Settings.fetchBeta[0] and imguiRGBA["GREEN"] or Windows.colors.mainAlt
            local activeClr = Settings.fetchBeta[0] and imguiRGBA["RED"] or imguiRGBA["GREEN"]
            if imgui_funcs.CustomButton(getImGuiFontIcon("SYNC") .. ' Beta', betaClr, imguiRGBA["GREEN2"], activeClr, Windows.colors.text, confirmBetaSize) then
                Settings.fetchBeta[0] = not Settings.fetchBeta[0]
                setBranch(Settings.fetchBeta[0] and "beta" or "main")
                updateCheck()
            end
            imgui_funcs.CustomTooltip("Turning this on will pull beta versions of autobind.")
            imgui.PopFont()
        end
        imgui.EndChild()
    else
        imgui.PushFont(fontData.medium.font)
        if imgui.Button("Update") then
            menu.Confirm.update[0] = true
        end
        imgui.PopFont()
    end
end

function renderMainSettings()
    imgui.SetCursorPosY(30)
    imgui.PushFont(fontData.medium.font)
    if imgui.BeginChild("##SideButtons", child_size1, false) then
        for i, button in ipairs(sideMenuButtons) do
            if button.font then
                imgui.SetCursorPosY(cursor_positions_y_buttons1[i])
                imgui.PushFont(fontData[button.font].font)
                local icon = button.icon
                if type(icon) == "function" then
                    icon = icon()
                end
                if imgui_funcs.CustomButton(icon, button.color, button.hoveredColor, button.activeColor, button.textColor, button_size_small) then
                    local ok, result = pcall(button.action)
                    if not ok then
                        logToFile("Error in side menu action function: " .. result, "error")
                    end
                end
                imgui.PopFont()
                imgui_funcs.CustomTooltip(button.tooltip)
            end
        end
    end
    imgui.EndChild()
    imgui.PopFont()

    imgui.SetCursorPos(mainPagesCursorPos)
    imgui.PushFont(fontData.medium.font)
    if imgui.BeginChild("##Pages", child_size2, false) then
        for i, button in ipairs(topMenuButtons) do
            if button.id == 1 then
                imgui.BeginGroup()
            elseif button.id == mainNumColumns[0] + 1 then
                imgui.SetCursorPosY(mainButtonSize.y + mainHeightSpacing[0])
                imgui.BeginGroup()
            elseif button.id == mainNumColumns[0] * 2 + 1 then
                imgui.SetCursorPosY(mainButtonSize.y * 2 + mainHeightSpacing[0] * 2)
                imgui.BeginGroup()
            end

            local isActive = menu.Settings.pageId == button.id
            local selectedColor = isActive and Windows.colors.main or Windows.colors.mainAlt
            
            local icon = type(button.icon) == "function" and button.icon(_str(Settings.mode)) or button.icon
            if imgui_funcs.CustomButton(icon, selectedColor, Windows.colors.hovered, Windows.colors.active, Windows.colors.text, mainButtonSize) then
                menu.Settings.pageId = button.id
            end
            
            if not isActive then
                if type(button.tooltip) == "function" then
                    imgui_funcs.CustomTooltip(button.tooltip(_str(Settings.mode)))
                else
                    imgui_funcs.CustomTooltip(button.tooltip)
                end
            end

            if (button.id == mainNumColumns[0] or button.id == mainNumColumns[0] * 2) or button.id == #topMenuButtons then
                imgui.EndGroup()
            end

            if (i % mainNumColumns[0]) ~= 0 then
                imgui.SameLine(nil, mainWidthSpacing[0])
            end
        end
    end
    imgui.EndChild()
    imgui.PopFont()

    imgui.SetCursorPos(mainPageRendersCursorPos)
    if imgui.BeginChild("##PageRenders", child_size_pages, false) then
        for _, button in ipairs(topMenuButtons) do
            if button.id == menu.Settings.pageId and button.render then
                imgui.SetCursorPos(button.padding)
                imgui.PushFont(fontData.medium.font)
                imgui.BeginGroup()
                local ok, result = pcall(button.render, _str(Settings.mode))
                if not ok then
                    logToFile("Error in render page function: " .. result, "error")
                end
                imgui.EndGroup()
                imgui.PopFont()
                break
            end
        end
    end
    imgui.EndChild()

    imgui.SetCursorPos(mainBottomCursorPos)
    if imgui.BeginChild("##BottomSettings", child_size_bottom, false) then
        local mode = _str(Settings.mode) or "N/A"

        imgui.PushFont(fontData.medium.font)
        if imgui.Button(mode) then
            if mode == "Civilian" then
                copy(Settings.mode, "Faction")
            elseif mode == "Faction" then
                copy(Settings.mode, "Family")
            elseif mode == "Family" then
                copy(Settings.mode, "Civilian")
            end
        end
        imgui_funcs.CustomTooltip("Changes the mode of autobind")

        if mode == "Faction" then
            imgui.SameLine()
            if imgui.Button(getImGuiFontIcon("KEYBOARD") .. " Charges [WIP]") then
                menu.Charges.window[0] = not menu.Charges.window[0]
            end
            imgui_funcs.CustomTooltip("Opens charges settings.")
            imgui_funcs.CustomTooltip(string.format("You can also use {%06x}'/%s charges'{%06x} to open this menu.", clr_GREY, shortName, clr_WHITE))
        end
        imgui.PopFont()
    end
    imgui.EndChild()
end

function isChargeConflicting(currentCharge)
    for _, otherCharge in ipairs(chargeList.Charges) do
        if otherCharge ~= currentCharge and otherCharge.active then
            for _, conflict in ipairs(otherCharge.stacks) do
                if conflict == currentCharge.name then
                    return true, otherCharge.name
                end
            end
            for _, conflict in ipairs(currentCharge.stacks) do
                if conflict == otherCharge.name then
                    return true, otherCharge.name
                end
            end
        end
    end
    return false
end

chargeData = {
    count = 0,
    fine = 0,
    time = 0
}

function renderChargeMenu()
    imgui.PushFont(fontData.medium.font)
    imgui.SetCursorPosY(30)
    if imgui.BeginChild("charges", chargeChildSize, false) then
        if #chargeList.Charges > 0 then
            imgui.Columns(chargeColumns[0], "ChargesColumns", false)
            for i = 0, chargeColumns[0] - 1 do
                imgui.SetColumnWidth(i, chargeColumnWidth[0])
            end

            for index, value in ipairs(chargeList.Charges) do
                local conflict, conflictName = isChargeConflicting(value)
                local disabled = conflict and (not value.active)

                local isActive = new.bool(value.active)
                if disabled then
                    imgui.PushStyleColor(imgui.Col.FrameBg, chargeFrameBgClr)
                    imgui.PushStyleColor(imgui.Col.FrameBgActive, chargeFrameBgActClr)
                    imgui.PushStyleColor(imgui.Col.FrameBgHovered, chargeFrameBgHoverClr)
                    imgui.PushStyleColor(imgui.Col.CheckMark, chargeFrameCheckMarkClr)
                    imgui.PushStyleColor(imgui.Col.Text, chargeFrameTextClr)
                    imgui.Checkbox(value.name, chargeDisabledCheckBox)
                    imgui.PopStyleColor(5)
                else
                    if imgui.Checkbox(value.name, isActive) then
                        if isActive[0] then
                            local conflictLater, conflictNameLater = isChargeConflicting(value)
                            if conflictLater then
                                isActive[0] = false
                            elseif chargeData.count < 6 then
                                chargeData.count = chargeData.count + 1
                                if value.fine then
                                    chargeData.fine = chargeData.fine + value.fine
                                end
                                if value.time then
                                    chargeData.time = chargeData.time + value.time
                                end
                                value.active = true
                            else
                                isActive[0] = false
                            end
                        else
                            chargeData.count = chargeData.count - 1
                            if value.fine then
                                chargeData.fine = chargeData.fine - value.fine
                            end
                            if value.time then
                                chargeData.time = chargeData.time - value.time
                            end
                            value.active = false
                        end
                    end
                end

                if imgui.IsItemHovered() and value.description then
                    local conflictForTooltip, conflictNameForTooltip = isChargeConflicting(value)
                    local tooltipText = string.format("%s\n\n$%d - %d minutes", value.description, value.fine, value.time)
                    if conflictForTooltip then
                        tooltipText = tooltipText .. string.format("\n\n[Conflict with: %s]", conflictNameForTooltip)
                    end
                    imgui.PushStyleVarVec2(imgui.StyleVar.WindowPadding, chargeWinPadding)
                    imgui.PushStyleVarFloat(imgui.StyleVar.WindowRounding, 5)
                    imgui.SetTooltip(tooltipText)
                    imgui.PopStyleVar(2)
                end

                imgui.NextColumn()
            end
        else
            imgui.Text("No charges found.")
        end

        imgui.Columns(1)
    end
    imgui.EndChild()
    imgui.PopFont()
end

function createCheckbox(label, index, tbl, exclusiveGroups, maxSelections)
    local isChecked = table.contains(tbl, index)
    if imgui.Checkbox(label, new.bool(isChecked)) then
        if isChecked then
            for i, v in ipairs(tbl) do
                if v == index then
                    table.remove(tbl, i)
                    break
                end
            end
        else
            if #tbl < maxSelections then
                if exclusiveGroups then
                    for _, group in pairs(exclusiveGroups) do
                        if table.contains(group, index) then
                            for i = #tbl, 1, -1 do
                                if table.contains(group, tbl[i]) and tbl[i] ~= index then
                                    table.remove(tbl, i)
                                end
                            end
                            break
                        end
                    end
                end
                table.insert(tbl, index)
            else
                notification.Notification("Lockers", "Maximum selection limit reached.", "error", 6.0)
            end
        end
    end
end

function createMenu(title, items, tbl, exclusiveGroups, maxSelections, options)
    options = options or {}
    local combineGroups = options.combineGroups or {}

    imgui.Text(title)
    local handledIndices = {}
    
    for _, group in ipairs(combineGroups) do
        for i, index in ipairs(group) do
            local item = items[index]
            if item then
                createCheckbox(item.label, index, tbl, exclusiveGroups, maxSelections)
                imgui_funcs.CustomTooltip(string.format("Price: %s", item.price and "$" .. formatNumber(item.price) or "Free"))
                if i < #group then
                    imgui.SameLine()
                end
                table.insert(handledIndices, index)
            end
        end
    end

    for index, item in ipairs(items) do
        if not table.contains(handledIndices, index) then
            createCheckbox(item.label, index, tbl, exclusiveGroups, maxSelections)
            imgui_funcs.CustomTooltip(string.format("Price: %s", item.price and "$" .. formatNumber(item.price) or "Free"))
        end
    end
end

function renderSkins()
    local mode = _str(Settings.mode)
    imgui.PushFont(fontData.medium.font)
    imgui.PushStyleVarFloat(imgui.StyleVar.ScrollbarSize, skinScrollSize[0])
    if mode == "Family" or mode == "Civilian" then
        if not menu.Skins.editingSkins[0] then
            imgui.SetCursorPos(cursorMenuPos)
            

            imgui.PushItemWidth(skinUrlWidth[0])
            imgui.InputText('##skins_url', AutoVest.skinsUrl, sizeof(AutoVest.skinsUrl))

            local skinsUrl = _str(AutoVest.skinsUrl)
            imgui_funcs.CustomTooltip(string.format('URL to fetch skins from, must be a JSON array of skin IDs,\n%s "%s"', skinLinkIcon, skinsUrl))
            imgui.PopItemWidth()

            imgui.SameLine()

            if imgui.Button("Fetch") then
                fetchJsonDataDirectlyFromURL(skinsUrl, function(data)
                    for _, skinId in ipairs(data) do
                        AutoVest.skins[tostring(skinId)] = true
                    end
                end)
            end
            imgui_funcs.CustomTooltip("Fetches skins from provided URL")
            imgui.SameLine()
            imgui.Checkbox("Auto", AutoVest.autoFetchSkins)
            imgui_funcs.CustomTooltip("Fetch skins at startup")
            imgui.SameLine()

            if imgui.Button("Clear") then
                AutoVest.skins = {}
            end

            local skinList = {}
            for skinId, _ in pairs(AutoVest.skins) do
                table.insert(skinList, tonumber(skinId))
            end
            table.sort(skinList, function(a, b) return a < b end)

            copy(skinSelectedText, table.concat(skinList, ","))
            table.insert(skinList, "__edit_button__")

            imgui.SetCursorPosX(8)
            imgui.PushItemWidth(skinSelectedWidth[0])
            imgui.InputText("##selected_skins", skinSelectedText, sizeof(skinSelectedText), imgui.InputTextFlags.ReadOnly)
            imgui.PopItemWidth()
            imgui_funcs.CustomTooltip("Selected skins used in family or civilian mode")

            imgui.SameLine()

            if imgui.Button(getImGuiFontIcon("COPY")) then
                setClipboardText(_str(skinSelectedText))
            end
            imgui_funcs.CustomTooltip("Copy selected skin IDs to clipboard")

            imgui.SetCursorPosX(8)
            skinChildSize.y = menu.Skins.size.y - imgui.GetCursorPos().y - 8
            if imgui.BeginChild("mainSkinList", skinChildSize, false) then
                local startPos = imgui.GetCursorPos()
                for index, skinId in ipairs(skinList) do
                    local column = (index - 1) % skinColumns[0]
                    local row = math.floor((index - 1) / skinColumns[0])
                    local posX = startPos.x + column * (skinImageSize.x + skinSpacing[0])
                    local posY = startPos.y + row * (skinImageSize.y + (skinSpacing[0] / 4) + 5)
                    imgui.SetCursorPosX(posX)
                    imgui.SetCursorPosY(posY)
                    
                    if skinId == "__edit_button__" then
                        if imgui.Button(" Edit\nSkins", skinBlankSize) then
                            menu.Skins.editingSkins[0] = not menu.Skins.editingSkins[0]
                        end
                        imgui_funcs.CustomTooltip("Edit the skin list")
                    else
                        if skinTextures[skinId] then
                            imgui.ImageButton(skinTextures[skinId], skinImageSize)
                        else
                            imgui.Button("No\nTexture", skinBlankSize)
                        end
                        imgui_funcs.CustomTooltip("Skin " .. skinId)
                    end
                end
            end
            imgui.EndChild()
        else
            imgui.SetCursorPos(cursorMenuPos)
            skinChildSize.y = menu.Skins.size.y - imgui.GetCursorPos().y - 8
            if imgui.BeginChild("SkinList", skinChildSize, false) then
                imgui.SetCursorPosY(imgui.GetScrollY())
                if imgui.BeginChild("ReturnButton", skinReturnButtonSize, false) then
                    if imgui.Button(skinReturnIcon) then
                        menu.Skins.editingSkins[0] = not menu.Skins.editingSkins[0]
                    end
                    imgui_funcs.CustomTooltip("Return to the main menu")
                end
                imgui.EndChild()

                imgui.SetCursorPosY(0)
                local startPos = imgui.GetCursorPos()
                for skinId = 0, 311 do
                    local column = skinId % skinColumns[0]
                    local row = math.floor(skinId / skinColumns[0])
                    local posX = startPos.x + column * (skinImageSize.x + skinSpacing[0])
                    local posY = startPos.y + row * (skinImageSize.y + (skinSpacing[0] / 4) + 5)
                    imgui.SetCursorPosX(posX)
                    imgui.SetCursorPosY(posY)

                    local isSelected = AutoVest.skins[tostring(skinId)] == true
                    if isSelected then
                        imgui.PushStyleColor(imgui.Col.Button, imguiRGBA["REALGREEN2"])
                        imgui.PushStyleColor(imgui.Col.ButtonHovered, imguiRGBA["REALGREEN3"])
                        imgui.PushStyleColor(imgui.Col.ButtonActive, imguiRGBA["REALGREEN"])
                    end

                    if imgui.ImageButton(skinTextures[skinId], skinImageSize) then
                        if isSelected then
                            AutoVest.skins[tostring(skinId)] = nil
                        else
                            AutoVest.skins[tostring(skinId)] = true
                        end
                    end

                    if isSelected then
                        imgui.PopStyleColor(3)
                    end

                    imgui_funcs.CustomTooltip("Skin " .. skinId)
                end
            end
            imgui.EndChild()
        end
    elseif mode == "Faction" then
        local skinList = {}
        for skinId, _ in pairs(factions.skins) do
            table.insert(skinList, skinId)
        end
        table.sort(skinList, function(a, b) return tonumber(a) < tonumber(b) end)

        imgui.SetCursorPos(cursorMenuPos)
        skinChildSize.y = menu.Skins.size.y - imgui.GetCursorPos().y - 8
        if imgui.BeginChild("SkinList", skinChildSize, false) then
            local startPos = imgui.GetCursorPos()
            for index, skinId in ipairs(skinList) do
                local isSelected = factions.skins[skinId] == true
                if isSelected then
                    local column = (index - 1) % skinColumns[0]
                    local row = math.floor((index - 1) / skinColumns[0])
                    local posX = startPos.x + column * (skinImageSize.x + skinSpacing[0])
                    local posY = startPos.y + row * (skinImageSize.y + (skinSpacing[0] / 4) + 5)
                    imgui.SetCursorPosX(posX)
                    imgui.SetCursorPosY(posY)

                    if skinTextures[skinId] then
                        imgui.ImageButton(skinTextures[skinId], skinImageSize)
                    else
                        imgui.Button("No\nTexture", skinBlankSize)
                    end
                    imgui_funcs.CustomTooltip("Skin " .. skinId)
                end
            end
        end
        imgui.EndChild()
    end
    imgui.PopFont()

    imgui.PopStyleVar()
end

function renderNames()
    imgui.PushFont(fontData.medium.font)

    imgui.SetCursorPos(cursorMenuPos)
    local url = _str(AutoVest.namesUrl)
    imgui.PushItemWidth(NameUrlWidth[0])
    imgui.InputText('##names_url', AutoVest.namesUrl, sizeof(AutoVest.namesUrl))
    imgui_funcs.CustomTooltip(string.format("%s '%s'", NameLinkIcon, url))
    imgui.SameLine()
    imgui.PopItemWidth()
    if imgui.Button("Fetch") then
        fetchJsonDataDirectlyFromURL(url, function(data)
            for _, name in ipairs(data) do
                AutoVest.names[tostring(name)] = true
            end
            NewNames = {}
        end)
    end
    imgui_funcs.CustomTooltip("URL to fetch names must be a JSON formatted array of names.")
    imgui.SameLine()
    imgui.Checkbox("Auto", AutoVest.autoFetchNames)
    imgui_funcs.CustomTooltip("Fetch names at startup")
    imgui.SameLine()

    if imgui.Button("Clear") then
        AutoVest.names = {}
    end

    imgui.SetCursorPosX(8)
    local getCursorPos = imgui.GetCursorPos()
    NameChildSize.y = menu.Names.size.y - getCursorPos.y - 8
    if imgui.BeginChild("##names", NameChildSize, false) then
        imgui.PushStyleVarVec2(imgui.StyleVar.ItemSpacing, NameItemSpacing)

        local index = 0
        for name, _ in pairs(AutoVest.names) do
            if not NewNames[name] then
                imgui.PushItemWidth(NameInputWidth[0])
                copy(NameBuffer, name, sizeof(NameBuffer))
                if imgui.InputText('##Nickname'..name, NameBuffer, sizeof(NameBuffer), imgui.InputTextFlags.EnterReturnsTrue) then
                    AutoVest.names[name] = nil
                    AutoVest.names[_str(NameBuffer)] = true
                end
                imgui.PopItemWidth()
                imgui.SameLine()
                imgui.SetCursorPosX(imgui.GetCursorPosX() - 4)
                if imgui.Button("x##"..name) then
                    AutoVest.names[name] = nil
                end
                index = index + 1
                if index % NameRowCount[0] ~= 0 then
                    imgui.SameLine()
                end
            end
        end

        for name, _ in pairs(NewNames) do
            imgui.PushItemWidth(NameInputWidth[0])
            copy(NameBuffer, name, sizeof(NameBuffer))
            if imgui.InputText('##Nickname'..name, NameBuffer, sizeof(NameBuffer), imgui.InputTextFlags.EnterReturnsTrue) then
                NewNames[name] = nil
                AutoVest.names[name] = nil
                AutoVest.names[_str(NameBuffer)] = true
            end
            imgui.PopItemWidth()
            imgui.SameLine()
            imgui.SetCursorPosX(imgui.GetCursorPosX() - 4)
            if imgui.Button("x##"..name) then
                NewNames[name] = nil
                AutoVest.names[name] = nil
            end
            index = index + 1
            if index % NameRowCount[0] ~= 0 then
                imgui.SameLine()
            end
        end
        imgui.PopStyleVar()

        if imgui.Button("Add Name", NameAddButtonSize) then
            local newName = "Name"
            AutoVest.names[newName] = true
            NewNames[newName] = true
        end
    end
    imgui.EndChild()

    imgui.PopFont()
end

function decodeKeyLParam(lparam)
    local repeatCount = bit.band(lparam, 0xFFFF)
    local scanCode    = bit.band(bit.rshift(lparam, 16), 0xFF)
    local extended    = bit.band(bit.rshift(lparam, 24), 0x1) ~= 0
    local altDown     = bit.band(bit.rshift(lparam, 29), 0x1) ~= 0
    local wasDown     = bit.band(bit.rshift(lparam, 30), 0x1) ~= 0
    local released    = bit.band(bit.rshift(lparam, 31), 0x1) ~= 0
    return repeatCount, scanCode, extended, altDown, wasDown, released
end

local function LOWORD(d) return bit.band(d, 0xFFFF) end
local function HIWORD(d) return bit.band(bit.rshift(d, 16), 0xFFFF) end

function onWindowMessage(msg, wparam, lparam)
    if msg == wm.WM_MOUSEMOVE then
        local x = LOWORD(lparam)
        local y = HIWORD(lparam)
        if mousePos.x ~= x or mousePos.y ~= y then
            mousePos.x = x
            mousePos.y = y
        end
    end

    if msg == wm.WM_SIZE then
        -- SIZE_MINIMIZED = 1; skip updating while minimized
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
                        escapePressed = true
                    end
                end
            end
        end
    end
end

 function editColor(label, color, colorVec, displayLabel, useAlpha)
    local result = false
    color[0] = colorVec.x
    color[1] = colorVec.y
    color[2] = colorVec.z
    if useAlpha then
        color[3] = colorVec.w
    end
    if imgui[useAlpha and "ColorEdit4" or "ColorEdit3"](label .. displayLabel, color, imgui.ColorEditFlags.NoInputs + imgui.ColorEditFlags.NoLabel + (useAlpha and imgui.ColorEditFlags.AlphaBar or 0)) then
        colorVec.x = color[0]
        colorVec.y = color[1]
        colorVec.z = color[2]
        if useAlpha then
            colorVec.w = color[3]
        end
        result = true
    end
    imgui.SameLine()
    imgui.Text(displayLabel)
    return result
end

function undoColor(colorVec, defaultColorVec, label, useAlpha)
    if colorVec.x ~= defaultColorVec.x or 
        colorVec.y ~= defaultColorVec.y or 
        colorVec.z ~= defaultColorVec.z or 
        (useAlpha and colorVec.w ~= defaultColorVec.w) then
        imgui.SameLine()
        if imgui.Button(getImGuiFontIcon("UNDO") .. "##" .. label) then
            colorVec.x = defaultColorVec.x
            colorVec.y = defaultColorVec.y
            colorVec.z = defaultColorVec.z
            if useAlpha then
                colorVec.w = defaultColorVec.w
            end
        end
    end
end

noBackground = imgui.ImVec4(0, 0, 0, 0)
imgui.OnFrame(function() return menuInitialized[0] end,
function(self)
    if not isSampLoaded() or not isSampAvailable() then return end

    local io = imgui.GetIO()
    if loadingInProgress[0] then
        local ok, result = pcall(loadTextures)
        if not ok then
            debugMessage(result, true, true)
        end
    end

    local anyMenuOpen = false
    for key, state in pairs(menuData.states) do
        if state[0] and menu[key].allowCursor[0] then
            anyMenuOpen = true
            break
        end
    end

    if not isPauseMenuActive() then
        self.HideCursor = not anyMenuOpen or cursorActive[0]
    end

    if escapePressed then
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
        escapePressed = false
    else
        for key, state in pairs(menuData.states) do
            if menuData.previous[key][0] and not state[0] then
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

            if not menuData.previous[key][0] and state[0] then
                if key == "Settings" then
                    paddingWanted[0] = Wanted.Padding.x
                    paddingWanted[1] = Wanted.Padding.y
                end
            end
            menuData.previous[key][0] = state[0]
        end
    end

    if colorEditor[0] then
        imgui.SetNextWindowPos(imgui.ImVec2(10, 10), imgui.Cond.FirstUseEver)
        imgui.SetNextWindowSize(imgui.ImVec2(200, 200), imgui.Cond.FirstUseEver)
        if imgui.Begin("Color Editor", colorEditor, imgui.WindowFlags.NoResize) then
            imgui.PushFont(fontData.medium.font)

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

            imgui.PopFont()
        end
        imgui.End()
    end

    if menu.Settings.window[0] then
        imgui.PushStyleVarVec2(imgui.StyleVar.WindowPadding, windowPadding)
        setupWindowDraggingAndSize("Settings")
        if imgui.Begin("Settings", menu.Settings.window, menu.Settings.flags) then
            customTitleBar("Settings", menu.Settings.title())

            local ok, result = pcall(renderMainSettings)
            if not ok then
                debugMessage(string.format("renderMainSettings error: %s", tostring(result):gsub(scriptPath..":", "")), true, true)
            end
        end
        imgui.End()
        imgui.PopStyleVar()
    end

    if menu.Charges.window[0] then
        imgui.PushStyleVarVec2(imgui.StyleVar.WindowPadding, windowPadding)
        setupWindowDraggingAndSize("Charges")
        if imgui.Begin("Charges", menu.Charges.window, menu.Charges.flags) then
            customTitleBar("Charges", menu.Charges.title())

            local ok, result = pcall(renderChargeMenu)
            if not ok then
                debugMessage(string.format("renderChargeMenu error: %s", tostring(result):gsub(scriptPath..":", "")), true, true)
            end
        end
        imgui.End()
        imgui.PopStyleVar()
    end

    if menu.Skins.window[0] then
        imgui.PushStyleVarVec2(imgui.StyleVar.WindowPadding, windowPadding)
        imgui.PushStyleVarFloat(imgui.StyleVar.ScrollbarSize, 10)
        setupWindowDraggingAndSize("Skins")

        if imgui.Begin("Skins", menu.Skins.window, menu.Skins.flags) then
            customTitleBar("Skins", menu.Skins.title())

            local ok, result = pcall(renderSkins)
            if not ok then
                debugMessage(string.format("renderSkins error: %s", tostring(result):gsub(scriptPath..":", "")), true, true)
            end
        end
        imgui.End()
        imgui.PopStyleVar(2)
    end

    if menu.Names.window[0] then
        imgui.PushStyleVarVec2(imgui.StyleVar.WindowPadding, windowPadding)
        setupWindowDraggingAndSize("Names")

        if imgui.Begin("Names", menu.Names.window, menu.Names.flags) then
            customTitleBar("Names", menu.Names.title())
            
            local ok, result = pcall(renderNames)
            if not ok then
                debugMessage(string.format("renderNames error: %s", tostring(result):gsub(scriptPath..":", "")), true, true)
            end
        end
        imgui.End()
        imgui.PopStyleVar()
    end

    if menu.Confirm.window[0] then
        imgui.PushStyleVarVec2(imgui.StyleVar.WindowPadding, windowPadding)
        setupWindowDraggingAndSize("Confirm")
        if imgui.Begin("Confirm", menu.Confirm.window, menu.Confirm.flags) then
            customTitleBar("Confirm", menu.Confirm.title())
            
            imgui.PushStyleVarFloat(imgui.StyleVar.FrameRounding, 5)
            local ok, result = pcall(renderConfirm)
            if not ok then
                debugMessage(string.format("renderConfirm error: %s", tostring(result):gsub(scriptPath..":", "")), true, true)
            end
            imgui.PopStyleVar()
        end

        imgui.End()
        imgui.PopStyleVar()
    end

    if menu.Wanted.window[0] and Wanted.Enabled[0] and wanted.lawyer and activeCheck(false, false, true, false, true) and sampGetChatDisplayMode() > 0 and not isKeyDown(VK_F10) and wanted.listReceived then
        imgui.PushFont(fontData.xlarge.font)

        local borderSize = Wanted.BorderSize[0]
        local rounding = Wanted.Rounding[0]
        local padding = Wanted.Padding

        imgui.PushStyleColor(imgui.Col.WindowBg, Wanted.ShowBackground[0] and Wanted.BackgroundColor or noBackground)
        imgui.PushStyleColor(imgui.Col.Border, Wanted.ShowBorder[0] and Wanted.BorderColor or (Wanted.ShowBackground[0] and Wanted.BackgroundColor or noBackground))
        imgui.PushStyleVarFloat(imgui.StyleVar.WindowBorderSize, borderSize)
        imgui.PushStyleVarFloat(imgui.StyleVar.WindowRounding, rounding)
        imgui.PushStyleVarVec2(imgui.StyleVar.WindowPadding, padding)
        imgui.PushStyleVarVec2(imgui.StyleVar.WindowMinSize, windowMinSize)

        local winSize = menu.Wanted.size
        local textLines = {}
        if Wanted.List and #Wanted.List > 0 then
            for i, entry in ipairs(Wanted.List) do
                table.insert(textLines, formatWantedString(entry, Wanted.Ping[0], Wanted.Stars[0]))
            end
        else
            textLines = {"No current wanted suspects."}
        end

        local sizeX, sizeY = imgui_funcs.calculateWindowSize(textLines, padding)
        if winSize.x ~= sizeX then
            winSize.x = lerp(winSize.x, sizeX, 0.2)
        end
        if winSize.y ~= sizeY then
            winSize.y = lerp(winSize.y, sizeY, 0.2)
        end

        local result, posX, posY = imgui_funcs.handleWindowDragging("WantedList", Wanted.Pos, winSize, Wanted.Pivot, borderSize, mousePos, screenRes, true, -1)
        if result and menu.Settings.window[0] then
            Wanted.Pos.x = posX
            Wanted.Pos.y = posY
        end
        imgui.SetNextWindowPos(Wanted.Pos, imgui.Cond.Always, Wanted.Pivot)
        imgui.SetNextWindowSize(winSize, imgui.Cond.Always)

        if imgui.Begin("Wanted", menu.Wanted.window, menu.Wanted.flags) then
            if (not isPlayerAFK[0] or not Wanted.ShowAFK[0]) or isPlayerSpectating[0] then
                local lineHeight = imgui.GetTextLineHeightWithSpacing()
                local totalTextHeight = #textLines * lineHeight
                local startY = (winSize.y - totalTextHeight) / 2
                for i, text in ipairs(textLines) do
                    local textSize = imgui_funcs.calcTextSize(text)
                    imgui.SetCursorPosX((winSize.x - textSize.x) / 2)
                    imgui.SetCursorPosY((startY + (i - 1) * lineHeight) + 1)
                    imgui_funcs.TextColoredRGB(text)
                end
            else
                local afkText = string.format("{%06x}You are AFK.", Wanted.AFKTextColor)
                local textSize = imgui_funcs.calcTextSize(afkText)
                imgui.SetCursorPosX((winSize.x - textSize.x) / 2)
                imgui.SetCursorPosY((winSize.y - textSize.y) / 2.2)
                imgui_funcs.TextColoredRGB(afkText)
            end

            if Wanted.ShowRefresh[0] then
                local timeRemaining = Wanted.Timer[0] - (os.clock() - wanted.lastUpdate)
                if timeRemaining >= (Wanted.Timer[0] - 1) and timeRemaining <= Wanted.Timer[0] + 1 then
                    local icon = string.format("{%06x}%s", Wanted.RefreshColor, getImGuiFontIcon("CHECK"))
                    local iconSize = imgui_funcs.calcTextSize(icon)
                    imgui.SetCursorPosX(winSize.x - iconSize.x - (borderSize * 0.25 - 2))
                    imgui.SetCursorPosY((iconSize.y - borderSize) / 2)
                    imgui.PushFont(fontData.xsmall.font)
                    imgui_funcs.TextColoredRGB(icon)
                    imgui.PopFont()
                end
            end
        end
        imgui.PopStyleVar(4)
        imgui.PopStyleColor(2)
        imgui.PopFont()
        imgui.End()
    end

    if menu.VehicleStorage.window[0] then
        local borderSize = VehicleStorage.BorderSize[0]
        local rounding = VehicleStorage.Rounding[0]

        imgui.PushStyleColor(imgui.Col.WindowBg, VehicleStorage.ShowBackground[0] and VehicleStorage.BackgroundColor or noBackground)
        imgui.PushStyleColor(imgui.Col.Border, VehicleStorage.ShowBorder[0] and VehicleStorage.BorderColor or noBackground)
        imgui.PushStyleVarVec2(imgui.StyleVar.WindowPadding, windowPadding)
        imgui.PushStyleVarFloat(imgui.StyleVar.WindowBorderSize, borderSize)
        imgui.PushStyleVarFloat(imgui.StyleVar.WindowRounding, rounding)
        imgui.PushStyleVarFloat(imgui.StyleVar.FrameRounding, rounding)
        imgui.PushStyleVarFloat(imgui.StyleVar.ScrollbarSize, 10)
        setupWindowDraggingAndSize("VehicleStorage")

        local vehText = {vehicle = {[0] = "Vehicle:"}, location = {[0] = "Location:"}, status = {[0] = "Status:"}, id = {[0] = "ID:"}}

        local playerName, playerId = updateCurrentPlayer(false)
        if not playerName or not playerId then
            formattedAddChatMessage("Current playing player not found!")
            menu.VehicleStorage.window[0] = false
        end

        VehicleStorage.Vehicles[playerName] = VehicleStorage.Vehicles[playerName] or {}

        for _, value in pairs(VehicleStorage.Vehicles[playerName]) do
            table.insert(vehText.id, value.id and tostring(value.id + 1) or "N/A")
            table.insert(vehText.status, value.status and value.status or "N/A")
            table.insert(vehText.vehicle, value.vehicle and value.vehicle or "N/A")
            table.insert(vehText.location, value.location and value.location or "N/A")
        end

        if imgui.Begin("VehicleStorage", menu.VehicleStorage.window, menu.VehicleStorage.flags) then
            imgui.SetCursorPosX(imgui.GetWindowWidth() - 20)
            imgui.SetCursorPosY(5)
            imgui.PushFont(fontData.xsmall.font)
            local textColor = menu.VehicleStorage.dragging[0] and imguiRGBA["REALGREEN"] or imguiRGBA["REALRED"]
            if imgui_funcs.CustomButton(getImGuiFontIcon("MAP_PIN"), imguiRGBA["DARKGREY"], imguiRGBA["ALTRED"], imguiRGBA["RED"], textColor, button_size_small2) then
                menu.VehicleStorage.dragging[0] = not menu.VehicleStorage.dragging[0]

                imgui_funcs.resetCurrentWindowDragging()
            end
            imgui.PopFont()
            if imgui.IsItemHovered() then
                local draggingTooltip = menu.VehicleStorage.dragging[0] and "Click the pin again to disable dragging." or "Click the pin to allow dragging of the window."
                imgui_funcs.CustomTooltip(draggingTooltip)
            end

            imgui.SetCursorPosX(imgui.GetWindowWidth() - 40)
            imgui.SetCursorPosY(5)
            imgui.PushFont(fontData.xsmall.font)
            if imgui_funcs.CustomButton(getImGuiFontIcon("LOCK"), imguiRGBA["DARKGREY"], imguiRGBA["ALTRED"], imguiRGBA["RED"], imguiRGBA["REALGREEN"], button_size_small2) then
                sampSendChat("/pvlock")
            end
            imgui.PopFont()

            local textSize = imgui_funcs.calcTextSize(menu.VehicleStorage.title())
            imgui.SetCursorPosX(imgui.GetWindowWidth() / 2 - textSize.x / 2)
            imgui.SetCursorPosY(5)
            imgui.PushFont(fontData.medium.font)
            imgui_funcs.TextColoredRGB(menu.VehicleStorage.title())

            imgui.SetCursorPosX(10)
            imgui.SetCursorPosY(25)
            if imgui.BeginChild("##vehicles", imgui.ImVec2(325, 133.5), false) then
                for i = 0, #vehText.id do
                    imgui_funcs.TextColoredRGB(vehText.id[i])

                    imgui.SameLine(30)
                    if vehText.status[i] == "Status:" then
                        imgui_funcs.TextColoredRGB(vehText.status[i])
                    else
                        imgui.PushStyleVarVec2(imgui.StyleVar.FramePadding, imgui.ImVec2(4, 1))
                        local vehStatus = removeHexBrackets(vehText.status[i])
                        if imgui_funcs.CustomButton(vehStatus .. "##" .. i, imguiRGBA["DARKGREY"], imguiRGBA["ALTRED"], imguiRGBA["RED"], statusVehicleColors[vehText.status[i]]) then
                            vehicles.spawning = true
                            vehicles.currentIndex = i - 1
                            sampSendChat("/vst")
                        end
                        imgui.PopStyleVar()
                    end

                    imgui.SameLine(95)
                    imgui_funcs.TextColoredRGB(vehText.vehicle[i])

                    imgui.SameLine(180)
                    imgui_funcs.TextColoredRGB(vehText.location[i])
                    imgui.SetCursorPosY(imgui.GetCursorPosY() - (i == 0 and 2.5 or 1))
                end
            end
            imgui.EndChild()
            imgui.PopFont()
        end
        imgui.PopStyleVar(5)
        imgui.PopStyleColor(2)
        imgui.End()
    end

    if menu.FastMap.window[0] and FastMap.Enable[0] then
        imgui.PushStyleVarVec2(imgui.StyleVar.WindowPadding, windowPadding)
        imgui.PushStyleVarVec2(imgui.StyleVar.ItemSpacing, windowSpacing)
        setupWindowDraggingAndSize("FastMap")
        if imgui.Begin("FastMap", menu.FastMap.window, menu.FastMap.flags) then
            local ok, result = pcall(renderFastMap)
            if not ok then
                debugMessage(string.format("renderFastMap error: %s", tostring(result):gsub(scriptPath..":", "")), true, true)
            end
        end
        imgui.End()
        imgui.PopStyleVar(2)
    end

    if menu.ATM.window[0] then
        imgui.PushStyleVarVec2(imgui.StyleVar.WindowPadding, imgui.ImVec2(0, 0))
        setupWindowDraggingAndSize("ATM")
        if imgui.Begin("ATM", menu.ATM.window, menu.ATM.flags) then
            customTitleBar("ATM", menu.ATM.title())

            local ok, result = pcall(renderATM)
            if not ok then
                debugMessage(string.format("renderATM error: %s", tostring(result):gsub(scriptPath..":", "")), true, true)
            end
        end
        imgui.End()
        imgui.PopStyleVar()
    end
end).HideCursor = true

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

function renderATM()
    imgui.PushFont(fontData.large.font)
    if imgui.BeginChild("##atm_content", imgui.ImVec2(menu.ATM.size.x, menu.ATM.size.y - 35), false) then
        imgui.SetCursorPos(imgui.ImVec2(0, 0))

        local cashText = string.format("{%06x}Cash:{STANDART} ${FFFFFF}%s", clr_REALGREEN, formatNumber(menu.ATM.handBalance[0]))
        imgui.SetCursorPosX((menu.ATM.size.x - imgui_funcs.calcTextSize(cashText).x) / 1.5)
        imgui_funcs.TextColoredRGB(cashText)

        local bankText = string.format("{%06x}Bank:{STANDART} ${FFFFFF}%s", clr_REALGREEN, formatNumber(menu.ATM.bankBalance[0]))
        imgui.SetCursorPosX((menu.ATM.size.x - imgui_funcs.calcTextSize(bankText).x) / 1.5)
        imgui_funcs.TextColoredRGB(bankText)

        imgui.PopFont()

        imgui.SetCursorPosY(60)
        imgui.PushFont(fontData.medium.font)

        imgui.SetCursorPosX(30)
        imgui.AlignTextToFramePadding()
        imgui.Text("Amount:")
        imgui.SameLine()
        imgui.PushItemWidth(160)
        imgui.InputText("##atm_amount", menu.ATM.inputAmount, sizeof(menu.ATM.inputAmount))
        imgui.PopItemWidth()

        imgui.SetCursorPosY(imgui.GetCursorPosY() + 15)
        imgui.SetCursorPosX(30)
        renderATMTargetInput()

        imgui.SetCursorPosY(imgui.GetCursorPosY() + 30)
        imgui.SetCursorPosX((menu.ATM.size.x - 300) / 2)
        if imgui_funcs.CustomButton("Deposit", atmDepositColor, atmDepositHoverClr, atmDepositActClr, imguiRGBA["WHITE"], atmBtnSize) then
            local ammount = tonumber(_str(menu.ATM.inputAmount))
            if ammount > 0 then
                sampSendChat("/adeposit " .. ammount)
            end
        end
        imgui.SameLine(nil, atmBtnSpacing[0])
        if imgui_funcs.CustomButton("Withdraw", atmWithdrawColor, atmWithdrawHoverClr, atmWithdrawActClr, imguiRGBA["WHITE"], atmBtnSize) then
            local ammount = tonumber(_str(menu.ATM.inputAmount))
            if ammount > 0 then
                sampSendChat("/awithdraw " .. ammount)
            end
        end
        imgui.SameLine(nil, atmBtnSpacing[0])
        if imgui_funcs.CustomButton("Transfer", atmTransferColor, atmTransferHoverClr, atmTransferActClr, imguiRGBA["WHITE"], atmBtnSize) then
            local ammount = tonumber(_str(menu.ATM.inputAmount))
            if ammount > 0 then
                sampSendChat("/atransfer " .. ammount)
            end
        end
        imgui.EndChild()
        imgui.PopFont()
    end
end

function renderATMTargetInput()
    imgui.PushItemWidth(160)
    local input_str = str(menu.ATM.inputTarget)
    if input_str == "" then
        imgui.PushStyleColor(imgui.Col.Text, imgui.ImVec4(0.5, 0.5, 0.5, 1.0))
        if imgui.InputText("##atm_target", menu.ATM._targetPlaceholder, 32) then
            if _str(menu.ATM._targetPlaceholder) == "" then
                copy(menu.ATM._targetPlaceholder, "ID or Username...", sizeof(menu.ATM._targetPlaceholder))
            else
                copy(menu.ATM.inputTarget, menu.ATM._targetPlaceholder, sizeof(menu.ATM._targetPlaceholder))
            end
        end
        if imgui.IsItemHovered() then
            copy(menu.ATM._targetPlaceholder, "", sizeof(menu.ATM._targetPlaceholder))
        else
            if _str(menu.ATM._targetPlaceholder) ~= "ID or Username..." then
                copy(menu.ATM._targetPlaceholder, "ID or Username...", sizeof(menu.ATM._targetPlaceholder))
            end
        end
        imgui.PopStyleColor()
    else
        if menu.ATM._targetFocus[0] then
            imgui.SetKeyboardFocusHere(0)
            menu.ATM._targetFocus[0] = false
        end
        imgui.SetMouseCursor(imgui.MouseCursor.TextInput)
        if imgui.InputText("##atm_target", menu.ATM.inputTarget, 32) then
        end
    end
    imgui.PopItemWidth()
    imgui.SameLine()
    if input_str == "" then
        imgui.TextColored(imgui.ImVec4(1, 1, 1, 1), "ID or Username...")
    else
        local id = tonumber(input_str)
        if id and id >= 0 and id <= 500 then
            if sampIsPlayerConnected(id) then
                local playerName = sampGetPlayerNickname(id):gsub("_", " ")
                imgui.TextColored(imgui.ImVec4(0, 1, 0, 1), string.format("%s.", playerName))
            else
                imgui.TextColored(imgui.ImVec4(1, 0, 0, 1), "Disconnected.")
            end
        else
            local found = false
            for i = 0, 500 do
                if sampIsPlayerConnected(i) then
                    local name = sampGetPlayerNickname(i)
                    if name and name:lower():gsub("_", " ") == input_str:lower():gsub("_", " ") then
                        imgui.TextColored(imgui.ImVec4(0, 1, 0, 1), string.format("ID %d: %s", i, name:gsub("_", " ")))
                        found = true
                        break
                    end
                end
            end
            if not found then
                imgui.TextColored(imgui.ImVec4(1, 0, 0, 1), "Invalid ID/Name.")
            end
        end
    end
end

function ImRotate(vec, cos_a, sin_a)
    return imgui.ImVec2(
        vec.x * cos_a - vec.y * sin_a,
        vec.x * sin_a + vec.y * cos_a
    )
end

function getGameRadarOrientation()
    local camCoordX, camCoordY, camCoordZ = getActiveCameraCoordinates()
    local targetCamX, targetCamY, targetCamZ = getActiveCameraPointAt()
    local angle = getHeadingFromVector2d(targetCamX - camCoordX, targetCamY - camCoordY)
    local rad = math.rad(angle)
    if rad < -math.pi then
        rad = rad + 2 * math.pi
    elseif rad > math.pi then
        rad = rad - 2 * math.pi
    end
    return rad
end

function convertGameCoordsToImGuiMapCoords(gameX, gameY)
    local totalMapWidth = baseSize * 12 * mapZoom
    local totalMapHeight = baseSize * 12 * mapZoom
    
    local adjustedX = (gameX + 3000) / 6000
    local adjustedY = (gameY + 3000) / 6000
    
    local mapX = adjustedX * totalMapWidth
    local mapY = (1 - adjustedY) * totalMapHeight

    return mapX, mapY
end

function convertGameCoordsToRotatedMapCoords(gameX, gameY, centerX, centerY)
    local totalMapWidth = baseSize * 12 * mapZoom
    local totalMapHeight = baseSize * 12 * mapZoom
    
    local normalizedX = (gameX + 3000) / 6000
    local normalizedY = (gameY + 3000) / 6000
    
    local mapX = normalizedX * totalMapWidth
    local mapY = (1 - normalizedY) * totalMapHeight
    
    if isMapRotating then
        local centerMapX, centerMapY = convertGameCoordsToImGuiMapCoords(centerX, centerY)
        
        local relX = mapX - centerMapX
        local relY = mapY - centerMapY
        
        local cos_a = math.cos(getGameRadarOrientation())
        local sin_a = math.sin(getGameRadarOrientation())
        local rotated = ImRotate(imgui.ImVec2(relX, relY), cos_a, sin_a)
        
        return centerMapX + rotated.x, centerMapY + rotated.y
    end
    
    return mapX, mapY
end

mapChildSize = imgui.ImVec2(menu.FastMap.size.x, menu.FastMap.size.y - 20)
function renderFastMap()
    if imgui.Button("Center on Player") then
        centerPlayerOnMap[0] = false
    end

    if imgui.BeginChild("MapScrollRegion", mapChildSize, true, imgui.WindowFlags.NoScrollbar + imgui.WindowFlags.NoScrollWithMouse) then
        if imgui.IsWindowHovered() then
            local wheel = imgui.GetIO().MouseWheel
            if wheel ~= 0 then
                local mousePos = imgui.GetMousePos()
                local windowPos = imgui.GetWindowPos()
                local scrollX = imgui.GetScrollX()
                local scrollY = imgui.GetScrollY()
            
                local cursorPosX = mousePos.x - windowPos.x + scrollX
                local cursorPosY = mousePos.y - windowPos.y + scrollY
            
                zoomAnchorWorldX = cursorPosX / (baseSize * 12 * mapZoom)
                zoomAnchorWorldY = cursorPosY / (baseSize * 12 * mapZoom)
                zoomAnchorCursorX = mousePos.x - windowPos.x
                zoomAnchorCursorY = mousePos.y - windowPos.y
                zooming = true
            
                local zoomDelta = wheel * 0.1
                targetZoom = math.max(minZoom, math.min(maxZoom, targetZoom + zoomDelta))
            end

            if zooming then
                mapZoom = lerp(mapZoom, targetZoom, 0.5)
                local newWidth = baseSize * 12 * mapZoom
                local newScrollX = (zoomAnchorWorldX * newWidth) - zoomAnchorCursorX
                local newScrollY = (zoomAnchorWorldY * newWidth) - zoomAnchorCursorY
                imgui.SetScrollX(newScrollX)
                imgui.SetScrollY(newScrollY)
                if math.abs(mapZoom - targetZoom) < 0.001 then
                    mapZoom = targetZoom
                    zooming = false
                end
            end
    
            if imgui.IsMouseDown(0) then
                menu.FastMap.dragging[0] = false
                local mousePos = imgui.GetMousePos()
                
                if not isDragging then
                    isDragging = true
                    lastMouseX = mousePos.x
                    lastMouseY = mousePos.y
                else
                    local deltaX = mousePos.x - lastMouseX
                    local deltaY = mousePos.y - lastMouseY
                    
                    imgui.SetScrollX(imgui.GetScrollX() - deltaX)
                    imgui.SetScrollY(imgui.GetScrollY() - deltaY)
                    
                    lastMouseX = mousePos.x
                    lastMouseY = mousePos.y
                end
            else
                isDragging = false
                imgui_funcs.resetCurrentWindowDragging()
                menu.FastMap.dragging[0] = true
            end
        end

        for i = 0, 143 do
            imgui.Image(mapTextures[i], imgui.ImVec2(baseSize * mapZoom, baseSize * mapZoom))
            if i % 12 ~= 11 then
                imgui.SameLine()
            end
        end

        local playerX, playerY, playerZ = getCharCoordinates(PLAYER_PED)
        local mapX, mapY
        if isMapRotating then
            mapX, mapY = convertGameCoordsToRotatedMapCoords(playerX, playerY, playerX, playerY)
        else
            mapX, mapY = convertGameCoordsToImGuiMapCoords(playerX, playerY)
        end

        if not centerPlayerOnMap[0] then
            local windowWidth = imgui.GetWindowWidth()
            local windowHeight = imgui.GetWindowHeight()
            
            local scrollX = mapX - (windowWidth / 2)
            local scrollY = mapY - (windowHeight / 2)
            
            imgui.SetScrollX(scrollX)
            imgui.SetScrollY(scrollY)
            
            centerPlayerOnMap[0] = true
        end

        local scrollX = imgui.GetScrollX()
        local scrollY = imgui.GetScrollY()
        
        local windowPos = imgui.GetWindowPos()

        local markerSizeSelf = 3.0 * mapZoom
        local markerSizeOther = 4.0 * mapZoom
        local mapIconSize = 5.0 * mapZoom
        local markerSizeCars = 2.5 * mapZoom

        local fastmapDrawList = imgui.GetWindowDrawList()
        
        if gangZoneData then
            local currentTime = os.clock()
            local flashFactor = (math.sin(currentTime * math.pi * 2) + 1) / 2
            
            for i = 0, gangZoneCount do
                if gangZoneData.iIsListed[i] ~= 0 and gangZoneData.pGangzone[i] ~= nil then
                    local pos = gangZoneData.pGangzone[i].fPosition
                    local mainColor = colors.convertColor(gangZoneData.pGangzone[i].dwColor, true, true)
                    local altColor = colors.convertColor(gangZoneData.pGangzone[i].dwAltColor or gangZoneData.pGangzone[i].dwColor, true, true)
                    
                    local currentColor = {
                        r = mainColor.r + (altColor.r - mainColor.r) * flashFactor,
                        g = mainColor.g + (altColor.g - mainColor.g) * flashFactor,
                        b = mainColor.b + (altColor.b - mainColor.b) * flashFactor,
                        a = mainColor.a or 0.6
                    }
                    
                    local minX, maxX = math.min(pos[0], pos[2]), math.max(pos[0], pos[2])
                    local minY, maxY = math.min(pos[1], pos[3]), math.max(pos[1], pos[3])
                    
                    local x1, y1 = convertGameCoordsToImGuiMapCoords(minX, minY)
                    local x2, y2 = convertGameCoordsToImGuiMapCoords(maxX, maxY)
                    
                    local screenX1 = x1 - scrollX + windowPos.x
                    local screenY1 = y1 - scrollY + windowPos.y
                    local screenX2 = x2 - scrollX + windowPos.x
                    local screenY2 = y2 - scrollY + windowPos.y
                    
                    fastmapDrawList:AddRectFilled(
                        imgui.ImVec2(screenX1, screenY1),
                        imgui.ImVec2(screenX2, screenY2),
                        imgui.GetColorU32Vec4(imgui.ImVec4(
                            currentColor.b,
                            currentColor.g,
                            currentColor.r,
                            currentColor.a
                        ))
                    )
                end
            end
        end

        local checkpoint = raceCheckpoints[#raceCheckpoints]
        if checkpoint then
            local checkpointX, checkpointY = convertGameCoordsToImGuiMapCoords(checkpoint.position.x, checkpoint.position.y)
            local checkpointScreenX = checkpointX - scrollX + windowPos.x
            local checkpointScreenY = checkpointY - scrollY + windowPos.y
            local checkpointColor = colors.convertColor(clr_FIND_COLOR, true, false)

            fastmapDrawList:AddCircleFilled(
                imgui.ImVec2(checkpointScreenX, checkpointScreenY),
                markerSizeOther,
                imgui.GetColorU32Vec4(imgui.ImVec4(checkpointColor.r, checkpointColor.g, checkpointColor.b, 1.0))
            )
        end

        local marker = mapMarkers[#mapMarkers]
        if marker then
            local markerX, markerY = convertGameCoordsToImGuiMapCoords(marker.position.x, marker.position.y)
            local markerScreenX = markerX - scrollX + windowPos.x
            local markerScreenY = markerY - scrollY + windowPos.y

            if mapIconTextures[41] then
                fastmapDrawList:AddImage(
                    mapIconTextures[41],
                    imgui.ImVec2(markerScreenX - mapIconSize, markerScreenY - mapIconSize),
                    imgui.ImVec2(markerScreenX + mapIconSize, markerScreenY + mapIconSize)
                )
            end
        end

        for _, icon in ipairs(mapIcons) do
            local iconX, iconY = convertGameCoordsToImGuiMapCoords(icon.position.x, icon.position.y)
            local iconScreenX = iconX - scrollX + windowPos.x
            local iconScreenY = iconY - scrollY + windowPos.y

            if mapIconTextures[icon.type] then
                fastmapDrawList:AddImage(
                    mapIconTextures[icon.type],
                    imgui.ImVec2(iconScreenX - mapIconSize, iconScreenY - mapIconSize),
                    imgui.ImVec2(iconScreenX + mapIconSize, iconScreenY + mapIconSize)
                )
            end
        end

        for _, vehicle in ipairs(getAllVehicles()) do
            if getDriverOfCar(vehicle) == -1 and doesVehicleExist(vehicle) then
                local vehicleX, vehicleY = convertGameCoordsToImGuiMapCoords(getCarCoordinates(vehicle))
                local vehicleScreenX = vehicleX - scrollX + windowPos.x
                local vehicleScreenY = vehicleY - scrollY + windowPos.y
                local vehicleColor = colors.convertColor(clr_DD, true, false)

                fastmapDrawList:AddCircleFilled(
                    imgui.ImVec2(vehicleScreenX, vehicleScreenY),
                    markerSizeCars,
                    imgui.GetColorU32Vec4(imgui.ImVec4(vehicleColor.r, vehicleColor.g, vehicleColor.b, 0.8))
                )
            end
        end

        for _, data in ipairs(getVisiblePlayers(300.0, "all")) do
            local playerX, playerY = convertGameCoordsToImGuiMapCoords(data.pos.x, data.pos.y)
            local playerScreenX = playerX - scrollX + windowPos.x
            local playerScreenY = playerY - scrollY + windowPos.y
            local playerColor = colors.convertColor(data.playerColor, true, true)

            if playerColor.a > 0 then
                fastmapDrawList:AddCircleFilled(
                    imgui.ImVec2(playerScreenX, playerScreenY),
                    markerSizeOther,
                    imgui.GetColorU32Vec4(imgui.ImVec4(playerColor.r, playerColor.g, playerColor.b, playerColor.a))
                )
            end
        end

        local screenX = mapX - scrollX + windowPos.x
        local screenY = mapY - scrollY + windowPos.y
        local selfColor = colors.convertColor(clr_RED, true, false)
        fastmapDrawList:AddCircleFilled(
            imgui.ImVec2(screenX, screenY),
            markerSizeSelf,
            imgui.GetColorU32Vec4(imgui.ImVec4(selfColor.r, selfColor.g, selfColor.b, 0.9))
        )
    end
    imgui.EndChild()
end

end) -- End of checkAndDownloadDependencies

if resultScript then
    print("resultScript:")
    print(resultScript)
end

if not okScript then
    sampAddChatMessage(("%s %s %s."):format(scriptName, scriptVersion, "failed to load"), 0xBA4747) -- #BA4747
end