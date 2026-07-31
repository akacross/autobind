--[[
    autobind.utils — pure helpers split out of autobind.lua.
    Loaded with require() into the same Lua state as the main script.

    Transitional layout: functions are still defined as globals so every
    existing call site keeps working; they are mirrored onto the returned
    module table for new code. Entry-script locals used by these functions
    are injected once via M.init(core).
]]

local M = { _VERSION = '0.2.1' }

-- SA-MP player pool is [0, MAX_PLAYERS). Feeding a native player-lookup
-- (sampGetPlayerColor, sampGetPlayerNickname, ...) an out-of-range id —
-- most often -1, which sampGetPlayerIdByNickname returns for an
-- unstreamed player and which is TRUTHY in Lua — makes SF.lua index the
-- pool at [-1], read a garbage pointer, and __thiscall it: the HQ/dispatch
-- null-pointer client crash (see docs/CRASH_ANALYSIS.md). These helpers
-- are the single validated chokepoint. The `id >= 0` test MUST run before
-- sampIsPlayerConnected so the out-of-bounds read never happens.
local MAX_PLAYERS = 1004

function isValidPlayerId(id)
    return type(id) == "number" and id >= 0 and id < MAX_PLAYERS and sampIsPlayerConnected(id)
end

-- Resolve a nickname to a player id, or nil when not streamed/found.
-- Normalizes sampGetPlayerIdByNickname's -1 sentinel to nil so plain
-- `if id then` guards behave correctly at the call sites.
function resolvePlayerId(nick)
    local id = sampGetPlayerIdByNickname(nick)
    if type(id) == "number" and id >= 0 and id < MAX_PLAYERS then
        return id
    end
    return nil
end

-- Player color for a valid, connected id; `default` (or white) otherwise.
-- Never passes an out-of-range id to the native.
function safeGetPlayerColor(id, default)
    if isValidPlayerId(id) then
        return sampGetPlayerColor(id)
    end
    return default or 0xFFFFFFFF
end

-- injected from autobind.lua via M.init (values come from core.setup)
local Paths      -- used by logToFile
local scriptPath -- used by removeScriptPath

function M.init(core)
    Paths = core.Paths
    scriptPath = core.scriptPath
end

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
            local readable = ({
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

function _str(string)
    return u8(str(string))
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
    --sampfuncsLog(string.format("[%s] {%06x}[%s] {FFFFFF}%s", timestamp, clr_GREY, shortName:upper(), message))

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
    local station = radioStations[stationId]
    return station and station.name or "Unknown"
end

function getRadioStationDesc(stationId)
    local station = radioStations[stationId]
    return station and station.desc or "Unknown"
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

local keyNameAbbreviations = {
    ["Left Button"] = "LButton",
    ["Right Button"] = "RButton",
    ["Middle Button"] = "MButton",
    ["X Button 1"] = "XButton1",
    ["X Button 2"] = "XButton2",
    ["Left Shift"] = "LShift",
    ["Right Shift"] = "RShift",
    ["Left Ctrl"] = "LCtrl",
    ["Right Ctrl"] = "RCtrl",
    ["Left Alt"] = "LAlt",
    ["Right Alt"] = "RAlt",
    ["Page Up"] = "PgUp",
    ["Page Down"] = "PgDn",
    ["Caps Lock"] = "CapsLock",
    ["Print Screen"] = "PrtSc",
    ["Num Lock"] = "NumLock",
    ["Scroll Lock"] = "ScrollLock",
    ["Context Menu"] = "Menu",
}

function shortenKeyName(name)
    if type(name) ~= "string" then
        return name
    end

    return keyNameAbbreviations[name] or name
end

function lerp(a, b, t)
    return a + (b - a) * t
end

function removeScriptPath(msg)
    return tostring(msg):gsub(scriptPath .. ":", "")
end

recentMessages = {}
recentLimit = 3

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

function checkTimer(timer)
	if os.clock() - timer.last < timer.timer then
		return true
	end
	return false
end

function setTimer(additionalTime, timer)
	timer.last = os.clock() - (timer.timer - 0.2) + (additionalTime or 0)
end

function toggleBind(name, bool)
    bool = not bool
    local color = bool and clr_REALGREEN or clr_RED
    formattedAddChatMessage(("%s: {%06x}%s"):format(name, color, bool and 'on' or 'off'))
    return bool
end

function getSampVersion()
    local version = "unknown"
    local versions = {[0xFDB60] = "DLR1",  [0x31DF13] = "R1", [0x3195DD] = "R2", [0xCC4D0] = "R3",  [0xCBCB0] = "R4", [0xCBC90] = "R5"}
    local sampHandle = getModuleHandle("samp.dll")
    if sampHandle then
        local e_lfanew = ffi.cast("long*", (sampHandle + 60))
        local ntHeader = (sampHandle + e_lfanew[0])
        local pEntryPoint = ffi.cast("uintptr_t*", (ntHeader + 40))
        if versions[pEntryPoint[0]] then version = versions[pEntryPoint[0]] end
    end
    return version
end

function updateCurrentPlayer(force)
    if force or (_str(CurrentPlayerInfo.name) == "" or CurrentPlayerInfo.id[0] == -1) then
        local result, playerId = sampGetPlayerIdByCharHandle(ped)
        if not result then
            return nil, nil
        end
        local nickname = sampGetPlayerNickname(playerId)
        if nickname == "" then
            return nil, nil
        end
        copy(CurrentPlayerInfo.name, nickname)
        CurrentPlayerInfo.id[0] = playerId
        debugMessage(string.format("Current player updated: %s (%d)", nickname, playerId), true, true)
        return _str(CurrentPlayerInfo.name), CurrentPlayerInfo.id[0]
    else
        return _str(CurrentPlayerInfo.name), CurrentPlayerInfo.id[0]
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
        --[[if not playerName:find("_") then
            goto continue
        end]]
        
        if (type == "armor" and sampGetPlayerArmor(playerId) >= 49) or
           (type == "car" and (isCharInAnyCar(ped) or not isCharInAnyCar(peds))) or
           (type ~= "all" and type ~= "armor" and type ~= "car") then
            goto continue
        end

        local playerInfo = {
            playerId = playerId,
            playerName = playerName,
            playerColor = safeGetPlayerColor(playerId),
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

-- Transitional module-table mirrors of the globals defined above.
M.writeTableStructure = writeTableStructure
M.compareVersions = compareVersions
M.parseVersionString = parseVersionString
M._str = _str
M.formattedAddChatMessage = formattedAddChatMessage
M.debugMessage = debugMessage
M.logToFile = logToFile
M.getRadioStationName = getRadioStationName
M.getRadioStationDesc = getRadioStationDesc
M.getTimeName = getTimeName
M.getWeatherName = getWeatherName
M.lerp = lerp
M.removeScriptPath = removeScriptPath
M.getRandomMessage = getRandomMessage
M.checkTimer = checkTimer
M.setTimer = setTimer
M.toggleBind = toggleBind
M.getSampVersion = getSampVersion
M.updateCurrentPlayer = updateCurrentPlayer
M.getVisiblePlayers = getVisiblePlayers
M.isValidPlayerId = isValidPlayerId
M.resolvePlayerId = resolvePlayerId
M.safeGetPlayerColor = safeGetPlayerColor
M.shortenKeyName = shortenKeyName

return M
