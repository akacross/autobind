--[[
    autobind.capture - turf/point capture helpers split out of autobind.lua.
    Loaded with require() into the same Lua state as the main script.

    De-globalized: all functions are module-local and exported on M
    (features' functionsToRun captures captureM.createAutoCapture/
    createGangZoneBounds, chat calls captureM.handleCapture, the entry calls
    captureM.refreshGangZonePool). This module owns the gangzone pool cache;
    refreshGangZonePool returns it for the readers. The `fastmap` mod runs in
    its own Lua state and carries its own copy of that one reader
    (fastmap.capture) rather than depending on this feature.
    Shared config state (autoCapture, Faction/Family, timers) still lives
    in autobind.lua.
]]

local M = { _VERSION = '0.2.0' }

local function createAutoCapture()
    if not autoCapture[0] or checkTimer(timers.Muted) then
        goto skipAutoCapture
    end

	local currentTime = os.clock()
	if currentTime - timers.Capture.last >= timers.Capture.timer then
		sampSendChat("/capturf")
		timers.Capture.last = currentTime
	end

    ::skipAutoCapture::
end

-- The SA-MP gangzone pool is freed/reallocated across (re)connects, so a
-- pointer captured once dangles after a reconnect and reading it faults
-- (crash on reconnect/quit). Re-fetch under a live gamestate check before
-- every read; drop the cache whenever we are not fully connected.
-- Module-owned cache; returns (gangZoneData, gangZonePoolPtr) so readers
-- (fastmap's overlay, the entry's startup log) never touch the raw state.
local gangZonePoolPtr, gangZoneData

local function refreshGangZonePool()
    if sampGetGamestate() ~= 3 then
        gangZonePoolPtr, gangZoneData = nil, nil
        return nil, nil
    end
    local p = sampGetGangzonePoolPtr()
    if not p or p == 0 then
        gangZonePoolPtr, gangZoneData = nil, nil
    elseif p ~= gangZonePoolPtr then
        gangZonePoolPtr = p
        gangZoneData = ffi.cast('struct stGangzonePool*', p)
    end
    return gangZoneData, gangZonePoolPtr
end

local function createGangZoneBounds()
    refreshGangZonePool()

    if _str(Settings.mode) == "Civilian" then
        goto skipGangZoneBounds
    end

    if not gangZoneData then
        goto skipGangZoneBounds
    end

    local x, y, z = getCharCoordinates(ped)
    for i = 0, 1023 do
        if gangZoneData.iIsListed[i] ~= 0 and gangZoneData.pGangzone[i] ~= nil then
            local pos = gangZoneData.pGangzone[i].fPosition
            local color = gangZoneData.pGangzone[i].dwColor
            local coloralt = gangZoneData.pGangzone[i].dwAltColor


            local min1, max1 = math.min(pos[0], pos[2]), math.max(pos[0], pos[2])
            local min2, max2 = math.min(pos[1], pos[3]), math.max(pos[1], pos[3])
            
            if x >= min1 and x <= max1 and y >= min2 and y <= max2 then
                if color == family.pointColor[0] and coloralt == family.pointAltColor[0] then
                    if not family.enteredPoint[0] then
                        debugMessage("Entered point", true, true)
                        family.enteredPoint[0] = true
                        currentGangZone[0] = i
                        break
                    end
                else
                    if not factions.enteredTurf[0] then
                        if coloralt == turfAltColor[0] then
                            debugMessage(string.format("Entered fashing turf %d", i), true, true)
                        else
                            debugMessage(string.format("Entered turf %d", i), true, true)
                        end
                        factions.enteredTurf[0] = true
                        currentGangZone[0] = i
                        break
                    end
                end
            else
                if color == family.pointColor[0] and coloralt == family.pointAltColor[0] and currentGangZone[0] == i then
                    if family.enteredPoint[0] then
                        debugMessage("Left point starting timer", true, true)
                        family.enteredPoint[0] = false
                        currentGangZone[0] = -1
                        break
                    end
                else
                    if factions.enteredTurf[0] and currentGangZone[0] == i then
                        if coloralt == turfAltColor[0] then
                            debugMessage(string.format("Left fashing turf %d", i), true, true)
                        else
                            debugMessage(string.format("Left turf %d", i), true, true)
                        end
                        factions.enteredTurf[0] = false
                        currentGangZone[0] = -1
                        break
                    end
                end
            end
        end
    end

    ::skipGangZoneBounds::
end

local function handleCapture(mode)
    if mode ~= "Family" and mode ~= "Faction" then
        return
    end

    local currentTime = os.clock()
    if currentTime - timers.Capture.sentTime <= timers.Capture.timeOut then
        return
    end

    if checkTimer(timers.Muted) then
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

local function updateFaction(name, clear)
    if not factionData[name] then 
        print("Faction " .. name .. " not found")
        return 
    end

    if factions.active[name] then
        print("Faction " .. name .. " already exists")
        return 
    end

    factions.colors[factionData[name].color] = clear and nil or true

    for _, skinId in pairs(factionData[name].skins) do
        factions.skins[skinId] = clear and nil or true
    end

    factions.names[name] = clear and nil or name
    factions.active[name] = clear and nil or true
    factions.ranks[name] = clear and nil or factionData[name].ranks
    factions.badges[factionData[name].color] = clear and nil or name
end

-- Wiring points: features (createAutoCapture/createGangZoneBounds), chat
-- (handleCapture), entry (refreshGangZonePool, updateFaction).
M.createAutoCapture = createAutoCapture
M.createGangZoneBounds = createGangZoneBounds
M.refreshGangZonePool = refreshGangZonePool
M.handleCapture = handleCapture
M.updateFaction = updateFaction

return M
