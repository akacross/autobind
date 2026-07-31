--[[
    autobind.commands - chat-command definitions and registrars split out of
    autobind.lua. Loaded with require() into the same Lua state.

    De-globalized: clientCommands and the registrars are module-local and
    exported on M - the settings UI (ui/menus) binds M.clientCommands for
    its "/<cmd>" labels and the entry uses commandsM.* (registrars,
    onScriptTerminate unregister loop). autobindCommands stays
    module-private (only the registrar uses it). Entry-script locals used
    by the /version command are injected via M.init(core).
]]

local M = { _VERSION = '0.4.0' }

local wantedM = require('autobind.wanted') -- cached (entry loads it earlier); formatWantedString

-- autobind.vest loads after this module in the entry sequence, so it can't
-- be top-required here; resolved on first use (a cache hit - command
-- callbacks run long after all modules are loaded)
local vestM
local function vest()
    vestM = vestM or require('autobind.vest')
    return vestM
end

-- autobind.camera also loads after this module; same lazy resolve.
local cameraM
local function camera()
    cameraM = cameraM or require('autobind.camera')
    return cameraM
end

-- autobind.features loads after this module in the entry sequence, so it
-- can't be top-required here; resolved on first use (a cache hit - every
-- caller runs long after all modules are loaded)
local featuresM
local function features()
    featuresM = featuresM or require('autobind.features')
    return featuresM
end

-- injected from autobind.lua via M.init (values come from core.setup)
local coreM -- the core module table itself (config save/load, fetch helpers)
local scriptName, scriptVersion, shortName, getBranchFile, Urls

function M.init(core)
    coreM = core
    scriptName = core.scriptName
    scriptVersion = core.scriptVersion
    shortName = core.shortName
    getBranchFile = core.getBranchFile
    Urls = core.Urls -- same table the entry mutates on branch switch
end

local clientCommands = {
	vestnear = {
        cmd = "vestnear",
        desc = "Sends a vest offer to the nearest player",
        id = 1,
        func = function(cmd)
            local message = vest().checkAndSendVest(true)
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

            if checkTimer(timers.Muted) then
                formattedAddChatMessage(string.format("You are muted, you cannot use the /%s command.", cmd))
                return
            end
    
            if string.len(params) < 1 then
                if autofind.enable[0] then
                    formattedAddChatMessage("You are no longer finding anyone.")
                    autofind.enable[0] = false
                    copy(autofind.playerName, "", sizeof(autofind.playerName))
                    autofind.playerId[0] = -1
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
    
            if playerid == autofind.playerId[0] then
                formattedAddChatMessage("You are already finding this player.")
                return
            end
    
            autofind.playerId[0] = playerid
            copy(autofind.playerName, name, sizeof(autofind.playerName))
            if autofind.enable[0] then
                local displayName = name and name:gsub("_", " ") or "N/A"
                formattedAddChatMessage(string.format("Now finding: {%06x}%s (ID %d).", clr_REALGREEN, displayName, playerid))
                copy(autofind.location, "", sizeof(autofind.location))
                return
            end
    
            autofind.enable[0] = true
            formattedAddChatMessage(string.format("Finding: {%06x}%s (ID %d). {%06x}Type /%s again to toggle off.", clr_REALGREEN, _str(autofind.playerName):gsub("_", " "), autofind.playerId[0], clr_WHITE, cmd))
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
            timers.Vest.timer = vest().setDonorGuardTime(AutoVest.donor[0])
        end
    },
    camlock = {
        cmd = "camlock",
        desc = "Locks the camera view and blocks the Change Camera key",
        id = 35,
        func = function(cmd)
            local locked = camera().setLocked(not Camera.locked[0])
            formattedAddChatMessage(("Camera %s. (vehicle: %s, on foot: %s)"):format(
                locked and "locked" or "unlocked",
                camera().CAR_VIEWS[Camera.car[0]] or Camera.car[0],
                camera().PED_VIEWS[Camera.ped[0]] or Camera.ped[0]
            ), locked and clr_GREEN or clr_YELLOW)
        end
    },
    cam = {
        cmd = "cam",
        desc = "Sets the vehicle camera view (0=bumper 1=near 2=mid 3=far 5=cinematic)",
        id = 36,
        func = function(cmd, params)
            if not camera().setCarView(tonumber(params)) then
                formattedAddChatMessage(("USAGE: /%s [0=bumper 1=near 2=mid 3=far 5=cinematic]"):format(cmd))
                return
            end
            formattedAddChatMessage(("Vehicle camera set to %s."):format(camera().CAR_VIEWS[Camera.car[0]]), clr_GREEN)
        end
    },
    camped = {
        cmd = "camped",
        desc = "Sets the on-foot camera view (1=near 2=mid 3=far)",
        id = 37,
        func = function(cmd, params)
            if not camera().setPedView(tonumber(params)) then
                formattedAddChatMessage(("USAGE: /%s [1=near 2=mid 3=far]"):format(cmd))
                return
            end
            formattedAddChatMessage(("On-foot camera set to %s."):format(camera().PED_VIEWS[Camera.ped[0]]), clr_GREEN)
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
            if checkTimer(timers.Muted) then
                formattedAddChatMessage(string.format("You are muted, you cannot use the /%s command.", cmd))
                return
            end
    
            if checkTimer(timers.Heal) then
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
                vehicles.spawning[0] = true

                local possibleIndex = tonumber(params)
                vehicles.currentIndex[0] = (possibleIndex and possibleIndex > 0) and (possibleIndex - 1) or -1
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
                            vehicles.spawning[0] = true
                            vehicles.currentIndex[0] = serverIndex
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
                vehicles.spawning[0] = true
                vehicles.currentIndex[0] = matchedVehicle.id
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
        desc = "Reconnects you to the server (/recon stop to cancel)",
        id = 18,
        func = function(cmd, params)
            local arg = (params or ""):lower():trim()
            if arg == "stop" or arg == "cancel" or arg == "off" then
                if not cancelReconnect() then
                    formattedAddChatMessage("No reconnect is pending.")
                end
                return
            end

            if arg == "status" then
                local status = reconnectStatus()
                if status.active then
                    formattedAddChatMessage(("Reconnecting: %s (attempt %d, gamestate: %s)"):format(status.label, status.attempt, status.gamestate))
                else
                    formattedAddChatMessage(("Not reconnecting (gamestate: %s)"):format(status.gamestate))
                end
                return
            end

            reconnectToServer("manual")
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
                sampShowDialog(features().dialogIds.weather.id, title, messages, "Select", "Close", 2)
                features().markDialogForResponse()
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

                safeThread("thread:commands:1", function()
                    if isCharInAnyCar(ped) and not Settings.noRadio[0] then
                        setRadioChannel(12)
                        wait(500)
                    end
    
                    toggleRadio(Settings.noRadio[0])

                    if Settings.noRadio[0] then
                        wait(500)
                        setRadioChannel(Settings.favoriteRadio[0])
                        formattedAddChatMessage(string.format("Radio has been turned on, favorite channel set to {%06x}%s.", clr_LIGHTBLUE, getRadioStationName(Settings.favoriteRadio[0])))
                    end
                    return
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
                sampShowDialog(features().dialogIds.radio.id, title, messages, "Select", "Close", 2)
                features().markDialogForResponse()
            else
                local channel = tonumber(params)
                if channel and channel >= 0 and channel <= 11 then
                    formattedAddChatMessage(string.format("Radio channel has been set to {%06x}%s.", clr_LIGHTBLUE, getRadioStationName(channel)))
                    safeThread("thread:commands:2", function()
                        if not Settings.noRadio[0] then
                            Settings.noRadio[0] = true
                            toggleRadio(true)
                            wait(500)
                        end

                        -- Fix user tracks
                        if channel == 11 then channel = 24 end

                        setRadioChannel(channel)
                        return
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
        id = 26.5,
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
            if not Wanted.Enabled[0] or not wanted.lawyer[0] then
                sampSendChat("/wanted")
                return
            end

            sampAddChatMessage("__________WANTED LIST__________", clr_ORANGE)
            if Wanted.List and #Wanted.List > 0 then
                for _, entry in ipairs(Wanted.List) do
                    local wantedString = wantedM.formatWantedString(entry, false, false)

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

local function registerClientCommands()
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
                    safeCall("cmd:/" .. alt, command.func, alt, params)
                end)
            end
        end

        sampRegisterChatCommand(command.cmd, function(params)
            safeCall("cmd:/" .. command.cmd, command.func, command.cmd, params)
        end)
    end
end

local autobindCommands = {
    [""] = function()
        menu.Settings.window[0] = not menu.Settings.window[0]
    end,
    ["help"] = function(newParams, cmd, alias)
        if #newParams < 1 then
            formattedAddChatMessage(string.format("%s | Type '/%s %s desc' to display the description of all commands.", cmd:upperFirst(), alias, cmd), clr_GREY)
            formattedAddChatMessage(string.format("/%s {%06x}cmds, detectmode, getskin, getanim, reload, debug, saveall, loadall", alias, clr_GREY))
            formattedAddChatMessage(string.format("/%s {%06x}skins, names, bms, locker, charges, errors, changelog, perf", alias, clr_GREY))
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
                {cmd = "loadall", desc = "Loads all configs"},
                {cmd = "errors", desc = "Shows error stats; 'toggle' switches remote reporting"},
                {cmd = "changelog", desc = "Shows recent changes for your update branch"},
                {cmd = "perf", desc = "Toggles the UI performance overlay (frame ms, allocations, per-window cost)"},
                {cmd = "cursor", desc = "Shows cursor/input refcounts and which guard is suppressing the cursor"}
            }
            
            local dialogContent = ""
            for index, command in ipairs(commandDescriptions) do
                local cmdText = command.cmd ~= "" and string.format("%s '%s'", alias, command.cmd) or alias
                dialogContent = dialogContent .. string.format("{%06x}/%s{%06x} - {%06x}%s.%s", clr_YELLOW, cmdText, clr_WHITE, clr_GREY, command.desc, index == #commandDescriptions and "" or "\n")
            end

            sampShowDialog(
                features().dialogIds.abCommand.help,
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
                features().dialogIds.abCommand.cmds,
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
        coreM.saveAllConfigs()
        formattedAddChatMessage("All configs have been saved.")
    end,
    ["loadall"] = function()
        coreM.loadAllConfigs()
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
        -- open the Settings window on the Lockers tab, Black Market sub-tab
        menu.Settings.pageId = 3        -- topMenuButtons id 3 = Lockers
        currentLockerType[0] = 1        -- lockerTabs order: 1 = Black Market
        menu.Settings.window[0] = true
    end,
    ["locker"] = function()
        -- open the Settings window on the Lockers tab, Faction Locker sub-tab
        menu.Settings.pageId = 3        -- topMenuButtons id 3 = Lockers
        currentLockerType[0] = 2        -- lockerTabs order: 2 = Faction Locker
        menu.Settings.window[0] = true
    end,
    ["reload"] = function()
        formattedAddChatMessage("This script will be reloaded in 1 second, please wait.")
        safeThread("thread:commands:3", function()
            wait(1000)
            thisScript():reload()
            return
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
        CurrentPlayerInfo.welcomeMessage[0] = true
    end,
    ["getallcolors"] = function()
        for i = 0, sampGetMaxPlayerId(false) do
            if not sampIsPlayerConnected(i) then
                goto continue
            end

            local color = sampGetPlayerColor(i)
            if color then
                formattedAddChatMessage(string.format("Player ID: %d, Color: {%06X}%06X", i, color, color))
            end

            ::continue::
        end
    end,
    ["editcolors"] = function()
        colorEditor[0] = not colorEditor[0]
    end,
    ["changelog"] = function(newParams, cmd, alias)
        formattedAddChatMessage("Fetching changelog...")
        coreM.fetchJsonDataDirectlyFromURL(Urls.changelog, function(data)
            -- expected shape: { entries = { { version, date, changes = {...} }, ... } }, newest first.
            -- The file is branch-agnostic (main mirrors beta 1:1); the dialog
            -- title reports the LOCAL branch, which is where it was fetched from.
            if type(data) ~= "table" or type(data.entries) ~= "table" or #data.entries == 0 then
                formattedAddChatMessage("Failed to fetch the changelog, please try again later.")
                return
            end

            local text = ""
            local truncated = false
            for _, entry in ipairs(data.entries) do
                local block = string.format("{%06x}%s%s\n", clr_YELLOW, entry.version or "?", entry.date and string.format(" {%06x}- %s", clr_GREY, entry.date) or "")
                for _, change in ipairs(entry.changes or {}) do
                    block = block .. string.format("{%06x}* {%06x}%s\n", clr_GREY, clr_WHITE, change)
                end
                block = block .. "\n"

                -- SA-MP dialog text caps at ~4096 bytes; cut at entry boundaries
                if #text + #block > 3600 then
                    truncated = true
                    break
                end
                text = text .. block
            end
            if truncated then
                text = text .. string.format("{%06x}(older entries truncated - full history: %s)", clr_GREY, "CHANGELOG.md in the repository")
            end

            sampShowDialog(
                features().dialogIds.abCommand.changelog,
                string.format("{%06x}%s{%06x} - Changelog (%s branch)", clr_GREY, shortName:upper(), clr_WHITE, getBranchFile()),
                text,
                "Close",
                "",
                0
            )
        end)
    end,
    ["perf"] = function()
        perfStats.enabled = not perfStats.enabled
        if perfStats.enabled then
            perfStats.windows = {}
            perfStats.frameMs, perfStats.allocKB, perfStats.fps = 0, 0, 0
            perfStats.lastMem = collectgarbage("count")
            perfStats.lastFrame = os.clock()
        end
        formattedAddChatMessage(string.format("UI performance monitor %s.", perfStats.enabled and "enabled" or "disabled"))
    end,
    -- Cursor/input ownership diagnostics (akacross.cursor). "the cursor didn't
    -- come up" is otherwise invisible: this names the refcounts, which guard is
    -- firing, and which window is blocked by it.
    ["cursor"] = function()
        local snap = cursorM.snapshot()
        formattedAddChatMessage(string.format(
            "Cursor: %s (refcount %d) | input: %s (%d) | lock: %s (%d) | focused: %s",
            snap.effective.cursor and "on" or "off", snap.counts.cursor,
            snap.effective.input and "on" or "off", snap.counts.input,
            snap.effective.lock and "on" or "off", snap.counts.lock,
            tostring(snap.focused)
        ))
        formattedAddChatMessage(string.format(
            "Pointer drawn by: %s | imgui input forwarding: %s",
            snap.drawnBy, snap.inputHeld and "on" or "off"
        ), clr_GREY)

        local firing = {}
        for name, fired in pairs(snap.guards) do
            if fired then table.insert(firing, name) end
        end
        table.sort(firing)
        formattedAddChatMessage(#firing > 0
            and ("Guards firing: " .. table.concat(firing, ", "))
            or "Guards firing: none", #firing > 0 and clr_YELLOW or clr_GREY)

        local shown = 0
        if snap.consumers then
            for _, row in ipairs(snap.consumers) do
                if row.requested then
                    shown = shown + 1
                    local blocked = ""
                    if row.blockedBy and row.blockedInput then
                        blocked = (" BLOCKED by %s"):format(row.blockedBy)
                    elseif row.blockedBy then
                        -- cursor-only guard: something else owns a pointer, but the
                        -- window is still clickable
                        blocked = (" cursor off (%s), input still live"):format(row.blockedBy)
                    elseif row.blockedInput then
                        blocked = (" input off (%s)"):format(row.blockedInput)
                    end
                    formattedAddChatMessage(string.format(
                        "  %s: cursor=%s input=%s lock=%s%s",
                        row.name, tostring(row.cursor), tostring(row.input), tostring(row.lock),
                        blocked
                    ), row.blockedBy and clr_REALRED or clr_GREY)
                end
            end
        end
        if shown == 0 then
            formattedAddChatMessage("  no window is currently requesting a cursor.", clr_GREY)
        end
    end,
    ["errors"] = function(newParams, cmd, alias)
        local errors = require('autobind.errors')
        if newParams:match("^toggle$") then
            local stats = errors.getStats()
            errors.setEnabled(not stats.enabled)
            formattedAddChatMessage(string.format("Error reporting is now %s.", not stats.enabled and "enabled" or "disabled"))
        elseif newParams:match("^test$") then
            local ok, reason = errors.sendTest()
            formattedAddChatMessage(ok
                and "Test event queued - check '/" .. alias .. " " .. cmd .. "' in a few seconds for the delivery result."
                or "Cannot send test: " .. reason)
        elseif #newParams < 1 then
            local stats = errors.getStats()
            formattedAddChatMessage(string.format(
                "Errors this session: %d unique (%d total) | queued: %d, sent: %d | reporting: %s%s",
                stats.unique, stats.total, stats.queued, stats.sent,
                stats.enabled and "enabled" or "disabled",
                stats.remote and "" or " (no DSN configured)"
            ), clr_GREY)
            if stats.lastResult then
                local r = stats.lastResult
                formattedAddChatMessage(string.format("Last delivery (%s): %s", r.when,
                    r.code == -1 and ("FAILED - " .. tostring(r.err))
                    or (r.code >= 200 and r.code < 300) and ("HTTP " .. r.code .. " (accepted)")
                    or ("HTTP " .. r.code .. (r.err and (" - " .. r.err) or ""))
                ), clr_GREY)
            elseif stats.sent > 0 then
                formattedAddChatMessage("Last delivery: result not received yet (worker still posting).", clr_GREY)
            end
        else
            formattedAddChatMessage(string.format("USAGE: '/%s %s [toggle|test]'", alias, cmd))
        end
    end,
}

local function registerAutobindCommands()
    local function handleChatCommand(alias, params)
        local command, newParams = params:match("^(%S*)%s*(.*)")
        if autobindCommands[command] then
            local ok, result = safeCall("cmd:/" .. alias .. " " .. command, autobindCommands[command], newParams, command, alias)
            if not ok then
                formattedAddChatMessage(string.format("Error in command /%s: %s", command, removeScriptPath(result)))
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

-- Entry-facing wiring points.
M.clientCommands = clientCommands
M.registerClientCommands = registerClientCommands
M.registerAutobindCommands = registerAutobindCommands

return M
