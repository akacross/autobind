--[[
    autobind.vest - bodyguard/vest send-and-accept core split out of
    autobind.lua. Loaded with require() into the same Lua state.

    De-globalized: all functions are module-local, the four entry-facing
    ones exported on M (features' loops call checkAndSendVest/
    checkAndAcceptVest, chat/menus/commands call setDonorGuardTime, the
    entry calls resetAccepterAndBodyguard). Shared state (bodyguard,
    accepter, AutoVest config, timers) still lives in autobind.lua -
    resetAccepterAndBodyguard deliberately REASSIGNS those entry globals;
    that is its job until the entry itself is ever converted.
]]

local M = { _VERSION = '0.2.2' }

local logM = require('akacross.log')
local logVest = logM.scope('vest')

-- Family/Civilian skin lists are per-username profiles now (pure module, safe
-- to top-require whatever the entry's require order).
local skinsM = require('autobind.skins')
local namesM = require('autobind.names')

local function resetAccepterAndBodyguard()
    accepter = deepCopyCdata(accepterDefaults)
    bodyguard = deepCopyCdata(bodyguardDefaults)
end

local function checkAnimationCondition(playerId)
    local okId, myId = sampGetPlayerIdByCharHandle(ped)
    if not okId then
        return false
    end
    local pAnimId = sampGetPlayerAnimationId(myId)
    local pAnimId2 = sampGetPlayerAnimationId(playerId)
    return not (invalidAnimsSet[pAnimId] or pAnimId2 == 746 or isButtonPressed(h, gkeys.player.LOCKTARGET))
end

local modeTypes = {
    Civilian = function(playerData)
        return skinsM.hasSkin(playerData.skinId) -- Family skins are used for civilian mode
    end,
    Faction = function(playerData)
        return factions.colors[colors.stripAlpha(playerData.playerColor)] and (not AutoVest.useSkins[0] or factions.skins[playerData.skinId]) ~= nil
    end,
    Family = function(playerData)
        return skinsM.hasSkin(playerData.skinId)
    end
}

local function vestModeConditions(playerData)
    if (AutoVest.everyone[0]) or (AutoVest.useNames[0] and namesM.has(playerData.playerName)) or (modeTypes[_str(Settings.mode)](playerData)) then
        return true
    end
    return false
end

local function checkAndSendVest(skipArmorCheck)
    if not AutoVest.guardFeatures[0] then
        return false, "Guard features are disabled."
    end

    if not AutoVest.autoGuard[0] and not skipArmorCheck then
        return false, nil
    end

    if isPlayerAFK[0] then
        return false, "You cannot send a vest while AFK, move your character."
    end

    if not isPlayerControlOn(h) then
        return false, "You cannot send a vest while frozen, please wait."
    end

    if not (bodyguard.enable[0] or AutoVest.donor[0]) then
        return false, "You cannot send a vest while not a bodyguard."
    end

    if checkTimer(timers.Muted) then
        return false, "You cannot send a vest while muted, please wait."
    end

    local currentTime = os.clock()
    if bodyguard.received[0] then
        if currentTime - timers.Vest.sentTime > timers.Vest.timeOut then
            bodyguard.received[0] = false
        else
            return false, "Vest has been sent, please wait."
        end
    end

    if currentTime - timers.Vest.last < timers.Vest.timer then
        local timeLeft = math.ceil(timers.Vest.timer - (currentTime - timers.Vest.last))
        return false, string.format("You must wait %d seconds before sending vest.", timeLeft > 1 and timeLeft or 1)
    end

    if not bodyguard.received[0] then
        for _, player in ipairs(getVisiblePlayers(7, skipArmorCheck and "all" or "armor")) do
            if checkAnimationCondition(player.playerId) and vestModeConditions(player) then
                logVest.debug("offering to %s (%d) - color 0x%X, skin %d", player.playerName, player.playerId, player.playerColor, player.skinId)
                sampSendChat(AutoVest.donor[0] and '/guardnear' or string.format("/guard %d %d", player.playerId, AutoVest.price[0]))
                bodyguard.received[0] = true
                timers.Vest.sentTime = currentTime
                return true, nil
            end
        end
        return false, "No suitable players found to vest, please try again."
    end
end

local function checkAndAcceptVest(allowAutoAccept)
    if not AutoVest.acceptFeatures[0] then
        return false, "Accept features are disabled."
    end

	local currentTime = os.clock()
	if currentTime - timers.Accept.last < timers.Accept.timer then
		return false, nil
	end

    if isPlayerAFK[0] then
        return false, "You cannot accept a vest while AFK, move your character."
    end

	if checkTimer(timers.Muted) then
		return false, "You cannot accept a vest while muted, please wait."
	end

	if checkTimer(timers.Heal) then
		local timeLeft = math.ceil(timers.Heal.timer - (currentTime - timers.Heal.last))
		return false, string.format("You must wait %d seconds before accepting a vest.", timeLeft > 1 and timeLeft or 1)
	end

	-- sampGetPlayerAnimationId takes a PLAYER ID, not the char handle `ped`
	-- (the old call queried whatever player happened to have id == handle)
	local okMyId, myId = sampGetPlayerIdByCharHandle(ped)
	if getCharArmour(ped) < 49 and (not okMyId or sampGetPlayerAnimationId(myId) ~= 746) then
		for _, player in ipairs(getVisiblePlayers(5, "all")) do
			if allowAutoAccept and accepter.received[0] then
				if player.playerName == _str(accepter.playerName) then
					sampSendChat("/accept bodyguard")
					timers.Accept.last = currentTime
					return true
				end
			end
		end

        local message = "No one has offered you bodyguard."
        local sameZone = false
        if accepter.received[0] and _str(accepter.playerName) and accepter.playerId[0] then
            for _, player in ipairs(getVisiblePlayers(40.0, "all")) do
                if player.playerName == _str(accepter.playerName) then
                    accepter.distance[0] = player.distance
                    sameZone = true
                    break
                end
            end
            local zoneMessage = sameZone and string.format(" - Dist: %d.", accepter.distance[0]) or ""
            message = string.format("You are not close enough to %s (%d).%s", _str(accepter.playerName):gsub("_", " "), accepter.playerId[0], zoneMessage)
        end

        return false, message
	else
		return false, "You are already have a vest."
	end
end

local function setDonorGuardTime(bool)
    return bool and 6.0 or 12.0
end

-- Wiring points: entry (resetAccepterAndBodyguard), features
-- (checkAndSendVest/checkAndAcceptVest), chat/menus/commands
-- (setDonorGuardTime). checkAnimationCondition/vestModeConditions/
-- modeTypes are internal-only.
M.resetAccepterAndBodyguard = resetAccepterAndBodyguard
M.checkAndSendVest = checkAndSendVest
M.checkAndAcceptVest = checkAndAcceptVest
M.setDonorGuardTime = setDonorGuardTime

return M
