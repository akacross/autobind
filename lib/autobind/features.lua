--[[
    autobind.features - feature loops and dialog/event glue split out of
    autobind.lua: autofind, sprunk spam, AFK check, dialog responses, the
    functionsToRun schedule + listenToFunctions, vehicle-storage dialog, and
    the sampev onSendCommand/onTogglePlayerSpectating/onCreate3DText
    handlers (single slot each - this module owns them; do not redefine).

    Self-sufficient at load time: gkeys is required directly (same cached
    instance the dependency loop later injects as _G.gkeys).

    De-globalized: everything is module-local; consumers go through the M
    table. The entry binds `featuresM`; chat top-requires this module (it
    loads later); commands/lockers load EARLIER in the entry sequence, so
    they resolve it lazily on first use instead of top-requiring it.
    dialogIds is exported as M.dialogIds for those consumers.
]]

local sampev = require('samp.events')
local gkeys = require('game.keys')
local lockersM = require('autobind.lockers') -- cached (entry loads it earlier); NOT `lockers` - that's the entry's state table
local captureM = require('autobind.capture') -- cached (entry loads it earlier); loop bodies for functionsToRun
local vestM = require('autobind.vest') -- cached (entry loads it earlier); vest send/accept loop bodies
local keybindsM = require('autobind.keybinds') -- cached (entry loads it earlier); createKeybinds loop body

local M = { _VERSION = '0.2.5' }

local dialogIds = {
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

local function createAutoFind()
    if not Automation.autoFind[0] then
        goto skipAutoFind
    end

    if not autofind.enable[0] or checkTimer(timers.Muted) or isPlayerAFK[0] then
        goto skipAutoFind
    end

    if not isPlayerControlOn(h) then
        goto skipAutoFind
    end

    if not sampIsPlayerConnected(autofind.playerId[0]) then
        formattedAddChatMessage("The player you were finding has disconnected, you are no longer finding anyone.")
        autofind.enable[0] = false
        goto skipAutoFind
    end

    local currentTime = os.clock()
    if autofind.received[0] then
        if currentTime - timers.Find.sentTime > timers.Find.timeOut then
            autofind.received[0] = false
        end
    end

    if not autofind.received[0] then
        if currentTime - timers.Find.last >= timers.Find.timer then
            sampSendChat(string.format("/find %d", autofind.playerId[0]))
            timers.Find.sentTime = currentTime
            autofind.received[0] = true
        end
    end

    ::skipAutoFind::
end

local function createSprunkSpam()
    if not usingSprunk[0] then
        goto skipSprunkSpam
    end

    if isButtonPressed(h, 15) then
        usingSprunk[0] = false
        goto skipSprunkSpam
    end

    local health = getCharHealth(ped) - hzrpHealth[0]
    if health == 100 then
        safeThread("thread:features:1", function()
            setGameKeyState(gkeys.player.ENTERVEHICLE, 255)
            wait(0)
            setGameKeyState(gkeys.player.ENTERVEHICLE, 0)
            return
        end)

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
        safeThread("thread:features:2", function()
            setGameKeyState(gkeys.player.FIREWEAPON, 255)
            wait(0)
            setGameKeyState(gkeys.player.FIREWEAPON, 0)
            return
        end)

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

local function createAFKCheck()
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
                lockersM.createFarmerDialog()
            end
        end,
        onButton0 = function()
            formattedAddChatMessage("You have disabled auto farming.")
            Automation.autoFarm[0] = false
            farmer.farming[0] = false
            farmer.harvesting[0] = false
            farmer.harvestingCount[0] = 0
        end
    },
    {
        id = dialogIds.farmer.id2,
        onButton1 = function()
            farmer.farming[0] = false
            farmer.harvesting[0] = false
            farmer.harvestingCount[0] = 0
        end,
        onButton0 = function()
            farmer.farming[0] = true
            Automation.autoFarm[0] = true
            formattedAddChatMessage("You have enabled auto farming.")
        end
    },
    {
        id = dialogIds.radio.id,
        onButton1 = function(list)
            if list ~= 12 then
                formattedAddChatMessage(("You have selected radio station %d: %s - %s."):format(list, getRadioStationName(list), getRadioStationDesc(list)))
                safeThread("thread:features:3", function()
                    if not Radio.noRadio[0] then
                        Radio.noRadio[0] = true
                        toggleRadio(true)
                        wait(500)
                    end

                    if list == 11 then 
                        list = 24
                    end

                    setRadioChannel(list)
                    return
                end)
            else
                formattedAddChatMessage("You have selected radio station 12: Radio Off.")
                safeThread("thread:features:4", function()
                    if Radio.noRadio[0] then
                        Radio.noRadio[0] = false
                        setRadioChannel(list)
                        wait(500)
                        toggleRadio(false)
                    end
                    return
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

-- SF.lua doesn't implement sampHasDialogRespond (upstream TODO), and its
-- client-side dialogs never emit a response RPC, so dialog responses are
-- unobservable there. Emulation for OUR dialogs: markDialogForResponse()
-- (called right after sampShowDialog at the four response-needing sites)
-- flips the freshly-shown dialog to serverside, so the stock client sends
-- the DialogResponse RPC on close; the entry's sampev.onSendDialogResponse
-- passes it to handleLocalDialogResponse, which records it and returns true
-- so the entry blocks the RPC (the server never showed these ids). The
-- hasDialogRespond shim below then feeds createDialogResponses unchanged.
-- Under real SAMPFUNCS none of this activates and hasDialogRespond is the
-- real API function (captured at load; nothing else read the old global
-- shim, so it is module-local now).
local dialogShimActive = (sampHasDialogRespond == nil)
local hasDialogRespond = sampHasDialogRespond
local markedDialogs = {}
local pendingDialogResponses = {}

local function markDialogForResponse()
    if dialogShimActive and sampSetDialogClientside then
        sampSetDialogClientside(false) -- serverside: client sends the response RPC on close
        local ok, id = pcall(sampGetCurrentDialogId)
        if ok and id then markedDialogs[id] = true end
    end
end

local function handleLocalDialogResponse(dialogId, button, listboxId, input)
    if not (dialogShimActive and markedDialogs[dialogId]) then return false end
    markedDialogs[dialogId] = nil
    pendingDialogResponses[dialogId] = { button = button, list = listboxId, input = input or "" }
    return true
end

if dialogShimActive then
    function hasDialogRespond(id) -- assigns the local declared above
        local response = pendingDialogResponses[id]
        if response then
            pendingDialogResponses[id] = nil
            return true, response.button, response.list, response.input
        end
        return false, -1, -1, ""
    end
end

local function createDialogResponses()
    if not hasDialogRespond then return end -- neither SAMPFUNCS nor the shim (shouldn't happen)
    for _, config in ipairs(dialogConfigs) do
        local result, button, list, _ = hasDialogRespond(config.id)
        if result then
            if button == 1 and config.onButton1 then
                config.onButton1(list)
            elseif button == 0 and config.onButton0 then
                config.onButton0(list)
            end
        end
    end
end

local functionsToRun = {
    {
        id = 1,
        name = "DownloadManager",
        func = function()
            if not downloads then return end
            -- A downloads object without the pump methods (a mismatched
            -- akacross.downloads) threw from here every 100ms. Pump what is
            -- there; core.lua reports the missing half once, where it is used.
            if downloads.isDownloading and type(downloads.updateDownloads) == 'function' then
                downloads:updateDownloads()
            end
            if type(downloads.updateFetches) == 'function' then
                downloads:updateFetches()
            end
        end,
        interval = 100 / 1000,
        lastRun = 0,
        enabled = true,
        serverOnly = false,
        didFirstRun = false
    },
    {
        id = 2,
        name = "AutoVest",
        func = function()
            vestM.checkAndSendVest(false)
        end,
        interval = 250 / 1000,
        lastRun = 0,
        enabled = true,
        serverOnly = true,
        didFirstRun = false
    },
    {
        id = 3,
        name = "AutoAccept",
        func = function() 
            local success, message = vestM.checkAndAcceptVest(accepter.enable[0])
            if success and message then
                formattedAddChatMessage(message)
            end
        end,
        interval = 250 / 1000,
        lastRun = 0,
        enabled = true,
        serverOnly = true,
        didFirstRun = false
    },
    {
        id = 4,
        name = "Keybinds",
        func = keybindsM.createKeybinds,
        interval = 0,
        lastRun = 0,
        enabled = true,
        serverOnly = false,
        didFirstRun = false
    },
    {
        id = 5,
        name = "AutoCapture",
        func = captureM.createAutoCapture,
        interval = 200 / 1000,
        lastRun = 0,
        enabled = true,
        serverOnly = true,
        didFirstRun = false
    },
    {
        id = 6,
        name = "GangZoneBounds",
        func = captureM.createGangZoneBounds,
        interval = 500 / 1000,
        lastRun = 0,
        enabled = true,
        serverOnly = true,
        didFirstRun = false
    },
    {
        id = 7,
        name = "AutoFind",
        func = createAutoFind,
        interval = 500 / 1000,
        lastRun = 0,
        enabled = true,
        serverOnly = true,
        didFirstRun = false
    },
    {
        id = 8,
        name = "SprunkSpam",
        func = createSprunkSpam,
        interval = 250 / 1000,
        lastRun = 0,
        enabled = true,
        serverOnly = true,
        didFirstRun = false
    },
    {
        id = 9,
        name = "AFKCheck",
        func = createAFKCheck,
        interval = 250 / 1000,
        lastRun = 0,
        enabled = true,
        serverOnly = true,
        didFirstRun = false
    },
    {
        id = 10,
        name = "DialogResponses",
        func = createDialogResponses,
        interval = 500 / 1000,
        lastRun = 0,
        enabled = true,
        -- NOT serverOnly: our dialogs (weather/radio lists, farmer prompts)
        -- can be shown while disconnected (gamestate ~= 3), and with serverOnly
        -- the poller never consumed their responses there - every button
        -- appeared dead. Polling sampHasDialogRespond offline is harmless.
        serverOnly = false,
        didFirstRun = false
    },
    {
        id = 12,
        --[[
            All this entry used to do was decide whether the vehicle-storage
            window should show itself while the chat box was open. That moved
            to the `vstorage` mod, which polls it per frame rather than at
            20 Hz - half a second is visible when the thing being tracked is a
            chat box opening.

            The entry SURVIVES because of its first line: `chatInputActive` is
            read by the AFK check above, which has nothing to do with vehicles.
            Deleting the whole thing would have left that flag frozen at
            whatever it held when the feature was removed, and a player typing
            in chat would have been marked AFK.
        ]]
        name = "ChatInput",
        func = function()
            chatInputActive[0] = sampIsChatInputActive()
        end,
        interval = 50 / 1000,
        lastRun = 0,
        enabled = true,
        serverOnly = true,
        didFirstRun = false
    },
    {
        id = 13,
        name = "LockerProcessing",
        func = function()
            for name, _ in pairs(lockers) do
                lockersM.resetLockerProcessing(name, Lockers[name].Locations)
            end
        end,
        interval = 500 / 1000,
        lastRun = 0,
        enabled = true,
        serverOnly = true,
        didFirstRun = false
    },
    {
        id = 14,
        name = "Radio",
        func = function()
            if isCharInAnyCar(ped) and Radio.noRadio[0] then
                currentRadio[0] = getRadioChannel()
            end
        end,
        interval = 1000 / 1000,
        lastRun = 0,
        enabled = true,
        serverOnly = true,
        didFirstRun = false
    },
}

for _, item in ipairs(functionsToRun) do
    item.label = "loop:" .. item.name -- precomputed: this loop runs every frame
end

local function listenToFunctions()
    local currentTime = os.clock()
    local onServer = sampGetGamestate() == 3
    for _, item in ipairs(functionsToRun) do
        if item.enabled and (onServer or not item.serverOnly) and (currentTime - item.lastRun >= item.interval) then
            local ok = safeCall(item.label, item.func)
            if not ok then
                item.errorCount = (item.errorCount or 0) + 1
                if item.errorCount >= 5 then
                    logToFile(string.format("%s function disabled after repeated errors.", item.name), "error")
                    item.enabled = false
                end
            else
                item.errorCount = 0
            end

            if not item.didFirstRun then
                item.didFirstRun = true
                debugMessage("'" .. item.name .. "' function started.", true, true)
            end
            item.lastRun = currentTime
        end
    end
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
		if family.preventHealTimer[0] then
			if currentTime - timers.Point.last >= timers.Point.timer then
				family.preventHealTimer[0] = false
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
    debugMessage("onSendCommand: " .. command, false, true)
    if checkTimer(timers.Muted) then
        debugMessage(string.format("Muted, skipping command: %s", command), true, true)
        return false
    end

    if isLoadingObjects[0] then
        debugMessage(string.format("Objects are loading, skipping command: %s", command), true, true)
        if command == "/stats" then
            safeThread("thread:features:5", function()
                wait(50)
                if statsCmdSent[0] then
                    statsCmdSent[0] = false
                    debugMessage("statsCmdSent false", true, true)
                    wait(2000)
                    sampSendChat("/stats")
                    statsCmdSent[0] = true
                    debugMessage("statsCmdSent sent", true, true)
                end
                return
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

    if command == "/time" then
        clearThisPrintBigNow(2)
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

-- Wiring points for the entry (listenToFunctions, handleLocalDialogResponse)
-- and for commands/lockers/chat (dialogIds, markDialogForResponse). The
-- create* loop bodies are functionsToRun-only and stay module-private, as do
-- dialogConfigs/afkKeys.
--
-- DialogVehicleStorage went to the `vstorage` mod; see lib/vstorage/driver.lua
-- for the intent machine that replaced it.
M.dialogIds = dialogIds
M.markDialogForResponse = markDialogForResponse
M.handleLocalDialogResponse = handleLocalDialogResponse
M.listenToFunctions = listenToFunctions

return M
