local extra_funcs = {}
extra_funcs._VERSION = '0.0.2'
extra_funcs.__index = extra_funcs

setmetatable(extra_funcs, { __index = _G })
setfenv(1, extra_funcs)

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

function checkChatDialogScoreboardConsolePause(chat, dialog, scoreboard, console, pause)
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

function getDownKeys(usingImgui)
    local keyslist = nil
    local bool = false
    for k, v in pairs(vk) do
        if wasKeyPressed(v) then
            keyslist = v
            bool = true
            break
        end
    end

    if usingImgui then
        local mouseButtons = {
            [0] = VK_LBUTTON,
            [1] = VK_RBUTTON,
            [2] = VK_MBUTTON,
            [3] = VK_XBUTTON1,
            [4] = VK_XBUTTON2
        }
        for id, button in pairs(mouseButtons) do
            if imgui.IsMouseClicked(id, false) then
                keyslist = button
                bool = true
                break
            end
        end
    end

    return keyslist, bool
end

PressTypes = {
    KeyDown = isKeyDown,
    KeyJustPressed = isKeyJustPressed,
    KeyPressed = wasKeyPressed,
    KeyReleased = wasKeyReleased
}
function keycheck(bind)
    if not bind.Types or not bind.Keys or #bind.Keys == 0 then
        return false
    end

    -- runs every frame: bail on the first miss, and never index PressTypes
    -- with a missing/unknown type (a bind edited to more keys than types
    -- would otherwise crash the keybind loop every frame)
    for i = 1, #bind.Keys do
        local press = PressTypes[bind.Types[i]]
        if not press or not press(bind.Keys[i]) then
            return false
        end
    end
    return true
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
    local radioAddr = 0x4EB9A0
    local disableAddr = 0x8BE98B55
    local enableAddr = 0x8B0004C2
	mem.write(radioAddr, bool and disableAddr or enableAddr, 4, false)
end

function toggleSun(bool)
    local sunAddress = 0x53C136
    if bool then
        local oldProtect = mem.unprotect(sunAddress, 5)
        mem.hex2bin("E865041C00", sunAddress, 5)
        mem.protect(sunAddress, 5, oldProtect)
    else
        mem.fill(sunAddress, 0x90, 5, true)
    end
end

function reloadWeapon()
	if not sampIsCursorActive() and isPlayerPlaying(h) and isCharOnFoot(ped) then
        local charPointer = getCharPointer(ped)
        local weaponSlot = mem.read(charPointer + 1816, 1, false)
        local weaponAddress = charPointer + 1440 + weaponSlot * 28 + 4
        mem.write(weaponAddress, 2, 4, true)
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
	local okId, myid = sampGetPlayerIdByCharHandle(ped)
	if okId and nick == sampGetPlayerNickname(myid) then return myid end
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
    if timeString == "" then
        timeString = ("%d sec%s"):format(seconds, seconds == 1 and "" or "s") -- was "" for anything under a minute
    end

    return timeString
end

function parseDateString(dateStr)
    local month, day, year, hour, min = tostring(dateStr):match("(%d+)/(%d+)/(%d+)%s*(%d*):?(%d*)")
    if not year then
        return nil -- caller must guard: malformed date crashed here before
    end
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

threadstatus = function(thread, statusList)
    if thread and table.contains(statusList, thread:status()) then
        return true
    end
    return false
end

local reconnectThread = nil
local retrys = 0
local maxRetrys = 3
function reconnectToServer()
    if reconnectThread and threadstatus(reconnectThread, {"running", "suspended"}) then
        print(reconnectThread:status() or "unknown")
        return
    end

    reconnectThread = lua_thread.create(function()
        if sampGetGamestate() == 3 then
            gameModeRestart()
        end
        --[[wait(100)
        sampSetGamestate(1)
        wait(1000)]]
        if sampGetGamestate() ~= 3 and sampGetGamestate() ~= 1 then
            local ip, port = sampGetCurrentServerAddress()
            sampConnectToServer(ip, port)
            retrys = retrys + 1
            if retrys >= maxRetrys then
                formattedAddChatMessage(("Failed to reconnect after %d attempts, retrying in 5 seconds."):format(maxRetrys))
                retrys = 0
                wait(5000)
                -- clear the handle first: the running-thread check used to
                -- see THIS thread as still running and bail, so the promised
                -- retry never actually happened
                reconnectThread = nil
                reconnectToServer()
                return
            end
        end
    end)
end

function extra_funcs.install_globals(t)
    t = t or _G
    for k, v in pairs(extra_funcs) do
        if type(v) == 'function' and not tostring(k):match('^_') then
            t[k] = v
        end
    end
    return t
end

return extra_funcs