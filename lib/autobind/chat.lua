--[[
    autobind.chat — server-message dispatch split out of autobind.lua.
    Loaded with require() into the same Lua state as the main script.

    Owns the per-server pattern/action tables (messageHandlersHRP/LRP), the
    setMessageHandlers selector, and the sampev.onServerMessage handler.
    samp.events allows ONE handler per event per Lua state — this module is
    now the single owner of onServerMessage; the entry must not define it.
    sampev is required directly here (same cached instance the dependency
    loop later injects as the _G.sampev global).

    Self-sufficient at load time: this module owns clrRGBA (built below from
    the colors lib) and requires its libs directly — the same cached
    instances the dependency loop later injects as globals.
]]

local sampev = require('samp.events')
local colors = require('akacross.colors')
local lockersM = require('autobind.lockers') -- cached (entry loads it earlier); NOT `lockers` — that's the entry's state table

local M = { _VERSION = '0.2.0' }

-- injected from autobind.lua via M.init (values come from core.setup)
local shortName

-- Faction APB dispatch state: the "reporter" of a charge/arrest, set by one
-- HQ handler and consumed by the next. Module-owned (the entry used to
-- declare these as globals purely to init them nil — no longer needed).
local factionChargeReporter, factionArrestReporter

function M.init(core)
    shortName = core.shortName
end

-- Chat-message color table. Module-local: only the handler tables below
-- (constructed at load) read it; nothing outside chat.lua uses it.
local clrRGBA = {} -- onServerMessage color table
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

local messageHandlersHRP = {
    {
        name = "Time Change",
        pattern = "^The time is now (%d+):(%d+)%.$",
        color = clrRGBA["WHITE"],
        action = function(hour, minute)
            safeThread("thread:chat:1", function()
                wait(0)
                handleCapture(_str(Settings.mode))
                return
            end)

            if hour and minute then
                return {clrRGBA["WHITE"], string.format("The time is now %s:%s.", hour, minute)}
            end
        end
    },
    {
        name = "Welcome Message",
        pattern = "^Welcome to Horizon Roleplay, (.-)%.$",
        color = clrRGBA["NEWS"],
        action = function(name)
            if name then
                local playerName, playerId = updateCurrentPlayer(true)
                if not playerName or not playerId then
                    return
                end

                safeThread("thread:chat:2", function()
                    wait(0)
                    sampSendChat("/stats")
                    statsCmdSent[0] = true
                    debugMessage("statsCmdSent set to true", true, true)

                    wait(500)
                    CurrentPlayerInfo.welcomeMessage[0] = true
                    debugMessage("welcomeMessage set to true", true, true)
                    return
                end)

                return {clrRGBA["NEWS"], string.format("Welcome to Horizon Roleplay, {%06x}%s.", clr_GREY, name)}
            end
        end
    },
    {
        name = "MOTD",
        -- NOTE: factions.names is a string-keyed map, so table.concat over it
        -- always yields "" (concat only reads the array part) — the old
        -- dynamic concat contributed nothing. Written as the equivalent
        -- literal so this table has no load-time dependency on entry state.
        -- ([...] is a character CLASS in Lua patterns, not alternation; if
        -- real faction-name matching is ever wanted, build the pattern inside
        -- setMessageHandlers instead.)
        pattern = "^([Family||LSFMD].+) MOTD: (.+)",
        color = clrRGBA["YELLOW"],
        action = function(type, motdMsg)
            debugMessage(string.format("%s %s", type, motdMsg), false, true)

            return {clrRGBA["DEPTRADIO"], string.format("%s MOTD: %s", type, motdMsg)}
        end
    },
    {
        name = "Set Freq Message",
        pattern = "You have set the frequency of your portable radio to (-?%d+) kHz.",
        color = clrRGBA["WHITE"],
        action = function(freq)
            
        end
    },
    {
        name = "Radio Message",
        pattern = "%*%* Radio %((%-?%d+) kHz%) %*%* (.-): (.+)",
        color = clrRGBA["PUBLICRADIO_COLOR"],
        action = function(freq, playerName, message)
            local playerId = resolvePlayerId(playerName:gsub("%s+", "_"))
            if playerId then
                local playerColor = safeGetPlayerColor(playerId)
                return {clrRGBA["PUBLICRADIO_COLOR"], string.format("** %s Radio ** {%06x}%s (%d){%06x}: %s", _str(Settings.mode), colors.changeAlpha(playerColor, 0), playerName, playerId, clr_PUBLICRADIO_COLOR, message)}
            end
        end
    },
    {
        name = "Line 1 Stats",
        pattern = "(.-)%s*-%s*%(Level%:%s*(.-)%)%s*-%s*%(Playing%s*hours%:%s*(.-)%)%s*-%s*%(Gender%:%s*(.-)%)%s*-%s*%(Age%:%s*(.-)%)%s*-%s*%(Phone%s*number%:%s*(.-)%)%s*-%s*%(Warnings%:%s*(.-)%)?$",
        color = clrRGBA["WHITE"],
        action = function(name, level, hours, gender, age, number, warnings)
            if statsCmdSent[0] then
                return false
            end
        end
    },
    {
        name = "Line 2 Stats",
        pattern = "^%((.-)%)%s*-%s*%(Rank%:%s*(.-)%)%s*-%s*%((.-)%)%s*-%s*%(Job%:%s*(.-)%)%s*-%s*%(Job%s*2:%s*(.-)%)?$",
        color = clrRGBA["FORSTATS"],
        action = function(type, rank, division, job, job2)
            if statsCmdSent[0] then
                local detectPattern = "^Lawyer %[lvl%: (.-)%]$"
                local lawyerLevel = job:match(detectPattern) or job2:match(detectPattern)
                if lawyerLevel then
                    wanted.lawyer[0] = true
                else
                    wanted.lawyer[0] = false
                end

                local typeName = type:gsub("Faction: ", ""):gsub("Family: ", "")
                if type:match("^Faction%:%s*None$") then
                    copy(Settings.mode, "Civilian")
                    copy(Faction.type, typeName)
                elseif type:match("^Faction%:%s*(.-)$") and factions.active[typeName] then
                    copy(Settings.mode, "Faction")
                    copy(Faction.type, typeName)

                    wanted.lawyer[0] = true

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
                CurrentPlayerInfo()
                VehicleStorage()
                debugMessage("Saved configs", true, true)

                safeThread("thread:chat:3", function()
                    wait(500)
                    statsCmdSent[0] = false
                    return
                end)

                return false
            end
        end
    },
    {
        name = "Line 3 Stats",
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
    {
        name = "Line 4 Stats",
        pattern = "^%(Respect%s*points%:%s*(.-)%)%s*-%s*%(Upgrades:%s*(.-)%)%s*-%s*%(Spawn%s*armor%:%s*(.-)%)%s*-%s*%(Health%:%s*(.-)%)%s*-%s*%(Armor%:%s*(.-)%)%s*-%s*%(Radio%:%s*(.-)%)?$",
        color = clrRGBA["FORSTATS"],
        action = function(points, upgrades, spawnarmor, health, armor, freq)
            if statsCmdSent[0] then
                return false
            end
        end
    },
    {
        name = "Line 5 Stats",
        pattern = "^%(Crimes%:%s*(.-)%)%s*-%s*%(Arrests%:%s*(.-)%)%s*-%s*%(Wanted%s*Level%:%s*(.-)%)%s*-%s*%(Materials%:%s*(.-)%)%s*-%s*%(Pot%:%s*(.-)%)%s*-%s*%(Crack%:%s*(.-)%)%s*-%s*%(Packages%:%s*(.-)%)%s*-%s*%(Crates%:%s*(.-)%)?$",
        color = clrRGBA["WHITE"],
        action = function(crimes, arrests, wantedlevel, materials, pot, crack, packages, crates)
            if statsCmdSent[0] then
                return false
            end
        end
    },
    {
        name = "Line 6 Stats",
        pattern = "^%(Rope%:%s*(.-)%)%s*-%s*%(Cigars%:%s*(.-)%)%s*-%s*%(Sprunk%:%s*(.-)%)%s*-%s*%(Spray%:%s*(.-)%)%s*-%s*%(Seeds%:%s*(.-)%)%s*-%s*%(Blindfolds%:%s*(.-)%)%s*-%s*%(Ref%s*Tokens%:%s*(.-)%)%s*-%s*%(Donator%:%s*(.-)%)?$",
        color = clrRGBA["FORSTATS"],
        action = function(rope, cigars, sprunk, spray, seeds, blindfolds, tokens, donator)
            if statsCmdSent[0] then
                return false
            end
        end
    },
    {
        name = "Stats Brackets",
        pattern = "^___________________________________________________________________________________________________$",
        color = clrRGBA["NEWS"],
        action = function()
            if statsCmdSent[0] then
                return false
            end
        end
    },
    {
        name = "Muted Message",
        pattern = "^You have been muted automatically for spamming%. Please wait 10 seconds and try again%.$",
        color = clrRGBA["YELLOW"],
        action = function()
            timers.Muted.last = os.clock()
        end
    },
    {
        name = "Faction Radio",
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
                -- id is only formatted (%d), never passed to a native here;
                -- -1 fallback preserves the prior display for unstreamed
                local playerId = resolvePlayerId(playerName:gsub("%s+", "_")) or -1
                local divOrRank = skipDiv and rank or string.format("%s %s", div, rank)
                return {
                    clrRGBA["TEAM_FBI_COLOR"],
                    string.format("** %s %s (%d): {%06x}%s", divOrRank, playerName, playerId, clr_GREY, message)
                }
            end
        end
    },
    {
        name = "Already Attempting Capture",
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
    {
        name = "Turf Not Ready",
        pattern = "^This turf is not ready for takeover yet%.$",
        color = clrRGBA["GRAD1"],
        action = function()
            -- Nothing for now.
        end
    },
    {
        name = "Not High Rank Enough",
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
    {
        name = "Bodyguard Not Near",
        pattern = "That player isn't near you%.$",
        color = clrRGBA["GREY"],
        action = function()
            if AutoVest.guardFeatures[0] then
                if bodyguard.received[0] then
                    bodyguard.received[0] = false
                    setTimer(1.0, timers.Vest)
                end

                return {clrRGBA["GREY"], "That player isn't near you."}
            end
        end
    },
    {
        name = "Can't Guard While Aiming",
        pattern = "You can't /guard while aiming%.$",
        color = clrRGBA["GREY"],
        action = function()
            if AutoVest.guardFeatures[0] then
                if bodyguard.received[0] then
                    bodyguard.received[0] = false
                    setTimer(1.0, timers.Vest)

                    return {clrRGBA["GREY"], "You can't /guard while aiming."}
                end
            end
        end
    },
    {
        name = "Must Wait Before Selling Vest",
        pattern = "You must wait (%d+) seconds? before selling another vest%.?",
        color = clrRGBA["GREY"],
        action = function(cooldown)
            if AutoVest.guardFeatures[0] then
                cooldown = tonumber(cooldown)
                bodyguard.received[0] = false
                setTimer(cooldown + 0.5, timers.Vest)

                if cooldown > 1 then
                    return {clrRGBA["GREY"], string.format("You must wait %s seconds before selling another vest.", cooldown)}
                end
                return false
            end
        end
    },
    {
        name = "Offered Protection",
        pattern = "%* You offered protection to (.+) for %$([%d,]+)%.$",
        color = clrRGBA["LIGHTBLUE"],
        action = function(nickname, price)
            if AutoVest.guardFeatures[0] then
                copy(bodyguard.playerName, nickname:gsub("%s+", "_"), sizeof(bodyguard.playerName))
                bodyguard.playerId[0] = sampGetPlayerIdByNickname(_str(bodyguard.playerName))

                local cleanPrice = price:gsub(",", "")
                bodyguard.price[0] = tonumber(cleanPrice)

                if bodyguard.received[0] then
                    bodyguard.received[0] = false
                    timers.Vest.last = os.clock()
                end

                if _str(bodyguard.playerName) ~= "" and bodyguard.playerId[0] ~= -1 then
                    return {clrRGBA["LIGHTBLUE"], string.format("* You offered protection to %s (%d) for $%s.", nickname, bodyguard.playerId[0], price)}
                end
            end
        end
    },
    {
        name = "Not a Bodyguard",
        pattern = "You are not a bodyguard%.$",
        color = clrRGBA["GREY"],
        action = function()
            if AutoVest.guardFeatures[0] and bodyguard.enable[0] then
                bodyguard.enable[0] = false
                copy(bodyguard.playerName, "", sizeof(bodyguard.playerName))
                bodyguard.playerId[0] = -1
                bodyguard.received[0] = false

                return {clrRGBA["GREY"], "You are not a bodyguard, temporarily disabling autovest until you are a bodyguard again."}
            end
        end
    },
    {
        name = "Now a Bodyguard",
        pattern = "%* You are now a Bodyguard, type %/help to see your new commands%.$",
        color = clrRGBA["LIGHTBLUE"],
        action = function()
            if AutoVest.guardFeatures[0] and not bodyguard.enable[0] then
                bodyguard.enable[0] = true
                bodyguard.received[0] = false

                return {clrRGBA["LIGHTBLUE"], "You are now a bodyguard, enabling autovest."}
            end
        end
    },
    {
        name = "Not near accepter",
        pattern = "You are not near the person offering you guard!",
        color = clrRGBA["GRAD2"],
        action = function()
            if AutoVest.acceptFeatures[0] then
                if accepter.received[0] and _str(accepter.playerName) ~= "" and accepter.playerId[0] ~= -1 then
                    if accepter.enable[0] then
                        accepter.received[0] = false
                    end

                    return {clrRGBA["GRAD2"], string.format("You are not close enough to %s (%d).", _str(accepter.playerName):gsub("_", " "), accepter.playerId[0])}
                end
            end
        end
    },
    {
        name = "Protection Offer",
        pattern = "^%* Bodyguard (.+) wants to protect you for %$([%d,]+)%, type %/accept bodyguard to accept%.$",
        color = clrRGBA["LIGHTBLUE"],
        action = function(nickname, price)
            if AutoVest.acceptFeatures[0] then
                copy(accepter.playerName, nickname:gsub("%s+", "_"), sizeof(accepter.playerName))
                accepter.playerId[0] = sampGetPlayerIdByNickname(_str(accepter.playerName))
                
                local cleanPrice = price:gsub(",", "")
                accepter.price[0] = tonumber(cleanPrice)

                accepter.thread = safeThread("thread:chat:4", function()
                    wait(0)
                    if accepter.price[0] ~= 200 then
                        accepter.received[0] = true
                        accepter.thread = nil
                        return
                    end

                    if getCharArmour(ped) < 49 and sampGetPlayerAnimationId(ped) ~= 746 and ((accepter.enable[0] and not checkTimer(timers.Heal)) or (accepter.enable[0] and enteredPoint)) and not checkTimer(timers.Muted) then
                        sampSendChat("/accept bodyguard")
                        wait(1000)
                    end

                    accepter.received[0] = true
                    accepter.thread:terminate()
                    accepter.thread = nil
                    return
                end)

                if _str(accepter.playerName) ~= "" and accepter.playerId[0] ~= -1 then
                    local accept = Keybinds.Accept
                    local acceptType = accept.Toggle[0] and string.format("press %s to accept", getKeybindKeys("Accept")) or "type /accept bodyguard to accept"
                    return {clrRGBA["LIGHTBLUE"], string.format("* %s (%d) wants to protect you for $%s, %s.", nickname, accepter.playerId[0], price, acceptType)}
                end
            end
        end
    },
    {
        name = "You Accepted Protection",
        pattern = "^%* You accepted the protection for %$(%d+) from (.+)%.$",
        color = clrRGBA["LIGHTBLUE"],
        action = function(price, nickname)
            if AutoVest.acceptFeatures[0] then
                local playerId = accepter.playerId[0]

                if accepter.thread and accepter.enable[0] then
                    accepter.thread:terminate()
                    accepter.thread = nil
                end

                copy(accepter.playerName, "", sizeof(accepter.playerName))
                accepter.playerId[0] = -1
                accepter.received[0] = false
                accepter.price[0] = 0
                return {clrRGBA["LIGHTBLUE"], string.format("* You accepted the protection for $%d from %s (%d).", price, nickname, playerId)}
            end
        end
    },
    {
        name = "They Accepted Protection",
        pattern = "%* (.+) accepted your protection, and the %$(%d+) was added to your money.$",
        color = clrRGBA["LIGHTBLUE"],
        action = function(nickname, price)
            if AutoVest.acceptFeatures[0] then
                local playerId = bodyguard.playerId[0]
                    
                copy(bodyguard.playerName, "", sizeof(bodyguard.playerName))
                bodyguard.playerId[0] = -1
                bodyguard.received[0] = false
                return {clrRGBA["LIGHTBLUE"], string.format("* %s (%d) accepted your protection, and the $%d was added to your money.", nickname, playerId, price)}
            end
        end
    },
    {
        name = "Can't Afford Protection",
        pattern = "You can't afford the Protection!",
        color = clrRGBA["GREY"],
        action = function()
            if AutoVest.acceptFeatures[0] then
                accepter.received[0] = false

                return {clrRGBA["GREY"], "You can't afford the protection!"}
            end
        end
    },
    {
        name = "Can't Use Locker Recently Shot",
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
    {
        name = "Heal Timer Extended",
        pattern = "^You can't heal if you were recently shot, except within points, events, minigames, and paintball%.$",
        color = clrRGBA["WHITE"],
        action = function()
            formattedAddChatMessage("You can't heal after being attacked recently. Timer extended by 5 seconds.")
            setTimer(5, timers.Heal)
            return false
        end
    },
    {
        name = "Not Diamond Donator",
        pattern = "^You are not a Diamond Donator%!",
        color = clrRGBA["GREY"],
        action = function()
            AutoVest.donor[0] = false
            timers.Vest.timer = setDonorGuardTime(AutoVest.donor[0])
        end
    },
    {
        name = "Not Sapphire or Diamond Donator",
        pattern = "^You are not a Sapphire or Diamond Donator%!",
        color = clrRGBA["GREY"],
        action = function()
            if lockers.BlackMarket.getItemFrom > 0 then
                lockers.BlackMarket.getItemFrom = 0
                lockers.BlackMarket.gettingItem = false
            end
        end
    },
    {
        name = "Not at Black Market",
        pattern = "^%s*You are not at the black market%!",
        color = clrRGBA["GRAD2"],
        action = function()
            if lockers.BlackMarket.getItemFrom > 0 then
                lockers.BlackMarket.getItemFrom = 0
                lockers.BlackMarket.gettingItem = false
            end
        end
    },
    {
        name = "Already Searched for Someone",
        pattern = "^You have already searched for someone %- wait a little%.$",
        color = clrRGBA["GREY"],
        action = function()
            if not Settings.autoFind[0] then
                return
            end

            if autofind.enable[0] then
                autofind.received[0] = false
                if autofind.counter[0] > 0 then
                    autofind.counter[0] = 0
                end
                setTimer(5.0, timers.Find)
            end
        end
    },
    {
        name = "Can't Find Person Hidden in Turf",
        pattern = "^You can't find that person as they're hidden in one of their turfs%.$",
        color = clrRGBA["GREY"],
        action = function()
            if not Settings.autoFind[0] then
                return
            end

            if autofind.enable[0] and _str(autofind.playerName) ~= "" and autofind.playerId[0] ~= -1 then
                autofind.received[0] = false
                if autofind.counter[0] > 0 then
                    autofind.counter[0] = 0
                end
                formattedAddChatMessage(string.format("%s (ID: %d) is hidden in a turf. Autofind will try again in 5 seconds.", _str(autofind.playerName):gsub("_", " "), autofind.playerId[0]))
                setTimer(5.0, timers.Find)
                return false
            end
        end
    },
    {
        name = "Not a Detective",
        pattern = "^You are not a detective%.$",
        color = clrRGBA["GREY"],
        action = function()
            if not Settings.autoFind[0] then
                return
            end

            if autofind.enable[0] then
                autofind.received[0] = false
                if autofind.counter[0] > 0 then
                    autofind.counter[0] = 0
                end
                autofind.enable[0] = false
                formattedAddChatMessage("You are no longer finding anyone because you are not a detective.")
                return false
            end
        end
    },
    {
        name = "Now a Detective",
        pattern = "^%* You are now a Detective, type %/help to see your new commands%.$",
        color = clrRGBA["LIGHTBLUE"],
        action = function()
            if not Settings.autoFind[0] then
                return
            end

            if _str(autofind.playerName) ~= "" and autofind.playerId[0] ~= -1 then
                autofind.received[0] = false
                if autofind.counter[0] > 0 then
                    autofind.counter[0] = 0
                end
                autofind.enable[0] = true
                setTimer(0.1, timers.Find)
                formattedAddChatMessage(string.format("You are now a detective and re-enabling autofind on %s (ID: %d).", _str(autofind.playerName):gsub("_", " "), autofind.playerId[0]))
                return false
            end
        end
    },
    {
        name = "Unable to Find Person",
        pattern = "^You are unable to find this person%.$",
        color = clrRGBA["GREY"],
        action = function()
            if not Settings.autoFind[0] then
                return
            end

            if autofind.enable[0] then
                autofind.received[0] = false
                autofind.counter[0] = autofind.counter[0] + 1
                if autofind.counter[0] >= 5 then
                    autofind.enable[0] = false
                    autofind.playerId[0] = -1
                    copy(autofind.playerName, "", sizeof(autofind.playerName))
                    autofind.counter[0] = 0
                    formattedAddChatMessage("You are no longer finding anyone because you are unable to find this person.")
                    return false
                end
                setTimer(5, timers.Find)
            end
        end
    },
    {
        name = "Last Seen Location",
        pattern = "^(.+) has been last seen at%s*(.-)%.$",
        color = clrRGBA["GRAD2"],
        action = function(nickname, location)
            if not Settings.autoFind[0] then
                return
            end

            local cleanLocation = location:match("^%s*(.-)%s*$") or ""

            if autofind.enable[0] then
                timers.Find.last = os.clock()
                autofind.received[0] = false
                if _str(autofind.playerName):gsub("_", " "):match(nickname) then
                    copy(autofind.location, cleanLocation, sizeof(autofind.location))
                end

                return {clrRGBA["GRAD2"], string.format("%s (%d) has been last seen %s.", nickname, autofind.playerId[0], (cleanLocation == "" and "out of the map or no location was provided" or string.format("at {%06x}%s", clr_YELLOW, cleanLocation)))}
            end
        end
    },
    {
        name = "Need whereabouts",
        pattern = "^SMS: I need the where%-abouts of ([^,]+), Sender: ([^%(]+)%((%d+)%)$",
        color = clrRGBA["YELLOW"],
        action = function(nickname, sender, phonenumber)
            if not Settings.autoFind[0] then
                return
            end

            if autofind.enable[0] then
                timers.Find.last = os.clock()
                autofind.received[0] = false
            end
        end
    },
    {
        name = "Backup request cleared",
        pattern = "^Your backup request has been cleared%.$",
        color = clrRGBA["GRAD2"],
        action = function()
            backup.enable[0] = false
            return {clrRGBA["GRAD2"], "Your backup request has been cleared."}
        end
    },
    {
        name = "Backup request already active",
        pattern = "^You already have an active backup request!$",
        color = clrRGBA["GREY"],
        action = function()
            backup.enable[0] = true
            return {clrRGBA["GRAD2"], "You already have an active backup request!"}
        end
    },
    {
        name = "Backup request not active",
        pattern = "^You don't have an active backup request!$",
        color = clrRGBA["GRAD2"],
        action = function()
            backup.enable[0] = false
            return {clrRGBA["GRAD2"], "You don't have an active backup request!"}
        end
    },
    {
        name = "Backup request cleared automatically",
        pattern = "^Your backup request has been cleared automatically.$",
        color = clrRGBA["GRAD2"],
        action = function()
            backup.enable[0] = false
            return {clrRGBA["GRAD2"], "Your backup request has been cleared automatically."}
        end
    },
    {
        name = "Requesting immediate backup",
        pattern = "^(.+) is requesting immediate backup at%s*(.-)%.$",
        color = clrRGBA["TEAM_BLUE_COLOR"],
        action = function(nickname, location)
            local cleanLocation = location:match("^%s*(.-)%s*$") or ""
            -- resolvePlayerId → nil when the requester isn't streamed (the
            -- HQ-dispatch case); safeGetPlayerColor never touches a bad id
            local playerId = resolvePlayerId(nickname:gsub("%s+", "_"))
            local playerColor = safeGetPlayerColor(playerId)
            if playerId then
                local _, localPlayerId = sampGetPlayerIdByCharHandle(ped)
                if localPlayerId == playerId then
                    backup.enable[0] = true
                else
                    copy(backup.playerName, nickname, sizeof(backup.playerName))
                    backup.playerId[0] = playerId
                    copy(backup.location, location, sizeof(backup.location))
                end
            end
            -- always render the line (streamed or not); only show the id
            -- when known
            local idText = playerId and string.format(" (%d)", playerId) or ""
            return {clrRGBA["WHITE"], string.format("{%06x}%s%s {%06x}is requesting immediate backup %s.", colors.changeAlpha(playerColor, 0), nickname, idText, clr_GREY, (cleanLocation == "" and "out of the map or no location was provided" or string.format("at {%06x}%s", clr_YELLOW, cleanLocation)))}
        end
    },
    {
        name = "You have cleared your beacon",
        pattern = "^You have cleared your beacon.$",
        color = clrRGBA["GRAD2"],
        action = function()
            backup.enable[0] = false
            return {clrRGBA["GRAD2"], "You have cleared your beacon."}
        end
    },
    {
        name = "Beacon cleared automatically",
        pattern = "^Your beacon has been cleared automatically.$",
        color = clrRGBA["GRAD2"],
        action = function()
            backup.enable[0] = false
            return {clrRGBA["GRAD2"], "Your beacon has been cleared automatically."}
        end
    },
    {
        name = "Requesting help",
        pattern = "^(.+) is requesting help at (.+).$",
        color = clrRGBA["YELLOW"],
        action = function(nickname, location)
            local playerId = resolvePlayerId(nickname:gsub("%s+", "_"))
            if playerId and location then
                local _, localPlayerId = sampGetPlayerIdByCharHandle(ped)
                if localPlayerId == playerId then
                    backup.enable[0] = true
                else
                    copy(backup.playerName, nickname, sizeof(backup.playerName))
                    backup.playerId[0] = playerId
                    copy(backup.location, location, sizeof(backup.location))
                end
                return {clrRGBA["YELLOW"], string.format("%s (%d) is requesting help at %s.", nickname, playerId, location)}
            end
        end
    },
    {
        name = "Offered Repair",
        pattern = "^%* Car Mechanic (.+) wants to repair your car for %$1, %(type %/accept repair%) to accept%.$",
        color = clrRGBA["LIGHTBLUE"],
        action = function()
            if Settings.autoRepair[0] and not checkTimer(timers.Muted) then
                safeThread("thread:chat:5", function()
                    wait(0)
                    sampSendChat("/accept repair")
                    return
                end)
            end
        end
    },
    {
        name = "Insurance Bill",
        pattern = "^Your hospital bill [comes to %%$%%d+%%%. Have a nice day%!$|was paid for by your faction insurance%.$]",
        color = clrRGBA["TEAM_MED_COLOR"],
        action = function()
            if backup.enable[0] then
                backup.enable[0] = false
            end

            if Faction.autoBadge[0] and not checkTimer(timers.Muted) then
                if _str(Settings.mode) == "Faction" then
                    safeThread("thread:chat:6", function()
                        wait(0)
                        sampSendChat("/badge")
                        return
                    end)
                end
            end
        end
    },
    {
        name = "Sprunk Opened",
        pattern = "^%* (.+) opens a can of sprunk.$",
        color = clrRGBA["PURPLE"],
        action = function(nickname)
            usingSprunk[0] = true
            return {clrRGBA["PURPLE"], string.format("%s opens a can of sprunk.", nickname)}
        end
    },
    {
        name = "Dropped Sprunk",
        pattern = "^(.+) drops their sprunk onto the floor.$",
        color = clrRGBA["PURPLE"],
        action = function(nickname)
            usingSprunk[0] = false
            return {clrRGBA["PURPLE"], string.format("%s drops their sprunk onto the floor.", nickname)}
        end
    },
    {
        name = "Full Health",
        pattern = "^You already have full health.$",
        color = clrRGBA["GREY"],
        action = function()
            if usingSprunk[0] then
                usingSprunk[0] = false
            end
        end
    },
    {
        name = "Vehicle Stored",
        pattern = "You have stored your (.-)%. The vehicle has been despawned%.",
        color = clrRGBA["WHITE"],
        action = function(vehName)
            updateVehicleStorage("Stored", vehName)
            return {clrRGBA["WHITE"], string.format("* You have stored your %s. The vehicle has been despawned.", vehName)}
        end
    },
    {
        name = "Vehicle Spawned",
        pattern = "You have taken your (.-) out of storage%. The vehicle has been spawned at the last parking location%.",
        color = clrRGBA["WHITE"],
        action = function(vehName)
            updateVehicleStorage("Spawned", vehName)
            return {clrRGBA["WHITE"], string.format("* You have taken your %s out of storage. The vehicle has been spawned at the last parking location.", vehName)}
        end
    },
    {
        name = "Vehicle Respawned",
        pattern = "Your (.-) has been sent to the location at which you last parked it%.$",
        color = clrRGBA["GRAD1"],
        action = function(vehName)
            updateVehicleStorage("Spawned", vehName)
            return {clrRGBA["GRAD1"], string.format("* Your %s has been sent to the location at which you last parked it.", vehName)}
        end
    },
    {
        name = "Vehicle Occupied",
        pattern = "You can not store this vehicle as someone is currently occupying it%.$",
        color = clrRGBA["GREY"],
        action = function()
            updateVehicleStorage("Occupied", nil)
            return {clrRGBA["GREY"], "* You cannot store this vehicle as someone is currently occupying it."}
        end
    },
    {
        name = "Vehicle Damaged",
        pattern = "This vehicle is too damaged to be stored%.$",
        color = clrRGBA["GREY"],
        action = function()
            updateVehicleStorage("Damaged", nil)
            return {clrRGBA["GREY"], "* This vehicle is too damaged to be stored."}
        end
    },
    {
        name = "Vehicle Disabled",
        pattern = "^You can't spawn a disabled vehicle. It is disabled due to your Donator level %(vehicle restrictions%)%.$",
        color = clrRGBA["WHITE"],
        action = function()
            updateVehicleStorage("Disabled", nil)
            return {clrRGBA["WHITE"], "* You can't spawn a disabled vehicle. It is disabled due to your Donator level (vehicle restrictions)."}
        end
    },
    {
        name = "Vehicle Impounded",
        pattern = "^You can't spawn an impounded vehicle. If you wish to reclaim it, do so at the DMV in Dillimore%.$",
        color = clrRGBA["WHITE"],
        action = function()
            updateVehicleStorage("Impounded", nil)
            return {clrRGBA["WHITE"], "* You can't spawn an impounded vehicle. If you wish to reclaim it, do so at the DMV in Dillimore."}
        end
    },
    {
        name = "Picklock Failed",
        pattern = "^You have failed to pick the lock%!$",
        color = clrRGBA["WHITE"],
        action = function()
            if Settings.autoPicklockOnFail[0] then
                safeThread("thread:chat:7", function()
                    wait(0)
                    sampSendChat("/picklock")
                    return
                end)
            end
        end
    },
    {
        name = "Picklock Success",
        pattern = "^You have successfully picked the lock of this vehicle%.$",
        color = clrRGBA["WHITE"],
        action = function()
            if Settings.autoPicklockOnSuccess[0] then
                safeThread("thread:chat:8", function()
                    wait(0)
                    sampSendChat("/pvl")
                    wait(1000)
                    sampSendChat("/picklock")
                    return
                end)
            end
        end
    },
    {
        name = "Farm Started",
        pattern = "^%* You have now started farming%. You must load up this vehicle with the harvest%.$",
        color = clrRGBA["LIGHTBLUE"],
        action = function()
            if Settings.autoFarm[0] then
                farmer.farming[0] = true
            else
                sampShowDialog(dialogIds.farmer.id2, string.format("{%06x}%s{%06x} - Auto Farming", clr_GREY, shortName:upper(), clr_WHITE), "Do you want to enable auto farming?\nThis will automatically type /farm and /harvest for you.", "Close", "Enable", 0)
                markDialogForResponse()
            end
        end
    },
    {
        name = "Farm Harvested",
        pattern = "^%* You received (.-) for delivering the harvest%.$",
        color = clrRGBA["LIGHTBLUE"],
        action = function(amount)
            if Settings.autoFarm[0] then
                safeThread("thread:chat:9", function()
                    wait(0)
                    farmer.farming[0] = false
                    sampSendChat("/farm")
                    farmer.harvestingCount[0] = 0
                    return
                end)
            end
        end
    },
    {
        name = "Farm Harvested",
        pattern = "^%* You harvested (.-) out of the 8 needed crops%. Type /harvest to harvest some more crops%.$",
        color = clrRGBA["LIGHTBLUE"],
        action = function(cropsHarvested)
            if Settings.autoFarm[0] then
                safeThread("thread:chat:10", function()
                    wait(0)
                    sampSendChat("/harvest")
                    farmer.harvestingCount[0] = cropsHarvested
                    return
                end)
            end
        end
    },
    {
        name = "Farm Harvested Full",
        pattern = "^%* You harvested 8 out of the 8 needed crops%. Get inside your truck%.$",
        color = clrRGBA["LIGHTBLUE"],
        action = function()
            if Settings.autoFarm[0] then
                safeThread("thread:chat:11", function()
                    wait(0)
                    local key = gkeys.player.ENTERVEHICLE
                    setGameKeyState(key, 255)
                    wait(0)
                    setGameKeyState(key, 0)
                    farmer.harvesting[0] = false
                    farmer.harvestingCount[0] = 8
                    if sampGetCurrentDialogId() == dialogIds.farmer.id then
                        sampCloseCurrentDialogWithButton(1)
                    end
                    return
                end)
            end
        end
    },
    {
        name = "Farm Arrived",
        pattern = "^%* You have arrived at your designated farming spot%. Type /harvest to harvest some crops%.$",
        color = clrRGBA["LIGHTBLUE"],
        action = function()
            if Settings.autoFarm[0] then
                safeThread("thread:chat:12", function()
                    wait(0)

                    if not farmer.farming[0] then
                        farmer.farming[0] = true
                    end
                    lockersM.createFarmerDialog()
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
                    farmer.harvesting[0] = true
                    wait(500)
                    if isCharOnFoot(ped) then
                        sampSendChat("/harvest")
                    end
                    return
                end)
            end
        end
    },
    {
        name = "Checkpoints Reset",
        pattern = "^All current checkpoints, trackers and accepted fares have been reset%.$",
        color = clrRGBA["WHITE"],
        action = function()
            if farmer.farming[0] then
                farmer.farming[0] = false
                farmer.harvesting[0] = false
                farmer.harvestingCount[0] = 0
            end
        end
    },
    {
        name = "Vehicle Sold",
        pattern = "^%* You sold your (.+) to (.+) for %$([%d,]+)%.$",
        color = clrRGBA["WHITE"],
        action = function(vehicle, buyer, price)
            debugMessage(string.format("You sold your %s to %s for $%s.", vehicle, buyer, price), false, true)
        end
    },
    {
        name = "Donator Purchase",
        pattern = "^DIAMOND DONATOR: You have purchased an? (.-) for %$([%d,]+)%.$",
        color = clrRGBA["BLUE"],
        action = function(item, price)
            if lockers.BlackMarket.isProcessing then
                return false
            end
        end
    },
    {
        name = "Donator Purchase (HP/Armor)",
        pattern = "^DIAMOND DONATOR: You have purchased full health and armor for %$350%.$",
        color = clrRGBA["BLUE"],
        action = function()
            if lockers.BlackMarket.isProcessing then
                return false
            end
        end
    },
    {
        name = "Faction Purchase",
        pattern = "^You have purchased an? (.-) for %$([%d,]+)%.$",
        color = clrRGBA["WHITE"],
        action = function(item, price)
            if lockers.FactionLocker.isProcessing then
                return false
            end
        end
    },
    {
        name = "Faction APB",
        pattern = "^HQ:%s*All%s*units%s*APB%s*-%s*Reporter:%s*%{%x+%}(.-)$",
        color = clrRGBA["TEAM_BLUE_COLOR"],
        action = function(reporter)
            factionChargeReporter = reporter
            if factionChargeReporter and Faction.hideChargeReporter[0] then
                return false
            end
        end
    },
    {
        name = "Faction APB (Suspect)",
        pattern = "^HQ:%s*Suspect:%s*%{%x+%}(.-)%{%x+%}%s*-%s*Crime:%s*%{%x+%}(.-)$",
        color = clrRGBA["TEAM_BLUE_COLOR"],
        action = function(suspect, crime)
            -- nil (not -1) for unstreamed APB subjects: the id is stored as
            -- entry.id and later read by sampGetPlayerColor in wanted.lua —
            -- feeding -1 there is report 3's crash. -1 kept only for display.
            local suspectId = resolvePlayerId(suspect:gsub(" ", "_"))
            updateWantedList("charged", "add", suspect, suspectId, 1)

            if factionChargeReporter then
                if Faction.hideChargeReporter[0] then
                    local reporter = factionChargeReporter
                    local reporterId = resolvePlayerId(reporter:gsub(" ", "_"))
                    factionChargeReporter = nil
                    return {
                        clrRGBA["TEAM_BLUE_COLOR"],
                        string.format("HQ: %s (%d) has charged %s (%d) with {%06x}'%s'", reporter, reporterId or -1, suspect, suspectId or -1, clr_WHITE, crime)
                    }
                end
            end
        end
    },
    {
        name = "Faction APB (Return)",
        pattern = "^HQ:%s*(.-)%s*has%s*returned%s*to%s*town%s*and%s*still%s*has%s*(%d+)%s*outstanding%s*charge[s]?%.$",
        color = clrRGBA["DEPTRADIO"],
        action = function(name, charges)
            charges = tonumber(charges)
            local id = resolvePlayerId(name:gsub(" ", "_"))
            updateWantedList("returned", "set", name, id, charges)
        end
    },
    {
        name = "Faction APB (Robbery)",
        pattern = "^HQ:%s*(.-)%s*has been reported for a robbery on a%s*(.-)%s*in%s*(.-)%.$",
        color = clrRGBA["DEPTRADIO"],
        action = function(name, store, location)
            local id = resolvePlayerId(name:gsub(" ", "_"))
            updateWantedList("robbery", "add", name, id, 1)
        end
    },
    {
        name = "Completed Assignment",
        pattern = "^HQ:%s*All%s*units,%s*officer%s*(.-)%s*has completed their assignment%.$",
        color = clrRGBA["ARRESTED"],
        action = function(name)
            factionArrestReporter = name
            if factionArrestReporter and Faction.hideArrestReporter[0] then
                return false
            end
        end
    },
    {
        name = "Arrested",
        pattern = "^HQ:%s*(.-)%s*has been processed, was arrested%.$",
        color = clrRGBA["ARRESTED"],
        action = function(suspect)
            local suspectId = resolvePlayerId(suspect:gsub(" ", "_"))
            checkWantedList("processed", suspect, nil)

            if factionArrestReporter then
                if Faction.hideArrestReporter[0] then
                    local reporter = factionArrestReporter
                    local reporterId = resolvePlayerId(reporter:gsub(" ", "_"))
                    factionArrestReporter = nil
                    return {
                        clrRGBA["TEAM_BLUE_COLOR"],
                        string.format("HQ: %s (%d) has arrested %s (%d).", reporter, reporterId or -1, suspect, suspectId or -1)
                    }
                end
            end
        end
    },
    {
        name = "Cleared Records",
        pattern = "^%*%s*LEO%s*(.+)%s*has%s*cleared%s*(.+)'s%s*records%s*and%s*outstanding%s*charges%.$",
        color = clrRGBA["TEAM_BLUE_COLOR"],
        action = function(name, suspect)
            checkWantedList("cleared", suspect, nil)
        end
    },
    {
        name = "Wanted List",
        pattern = "^__________WANTED LIST__________$",
        color = clrRGBA["ORANGE"],
        action = function()
            if not wanted.listReceived[0] then
                wanted.listReceived[0] = true
            end

            checkWantedList("update", nil, nil)

            if not Wanted.Enabled[0] then
                return
            end
            return false
        end
    },
    {
        name = "No Current Suspects",
        pattern = "^No current wanted suspects%.$",
        color = clrRGBA["WHITE"],
        action = function()
            if not Wanted.Enabled[0] then
                return
            end
            return false
        end
    },
    {
        name = "Charged Players",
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
    {
        name = "End of List",
        pattern = "^________________________________$",
        color = clrRGBA["ORANGE"],
        action = function()
            if not Wanted.Enabled[0] then
                return
            end
            return false
        end
    },
    {
        name = "Lawyer",
        pattern = "^* You are now a Lawyer, type /help to see your new commands%.$",
        color = clrRGBA["LIGHTBLUE"],
        action = function()
            wanted.lawyer[0] = true
            clearWantedList()
        end
    },
    {
        name = "Not Lawyer",
        pattern = "^%s*You're not a Lawyer / Cop / FBI!$",
        color = clrRGBA["GREY"],
        action = function()
            wanted.lawyer[0] = false
            clearWantedList()
        end
    },
    {
        name = "Firstaid Stopped",
        pattern = "^Your first aid kit has been stopped, because you were damaged by another player%.$",
        color = clrRGBA["WHITE"],
        action = function()
            setTimer(timers.Heal.timer, timers.Heal)
        end
    },
    {
        name = "Barricade Deployed",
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
    {
        name = "Barricade Destroyed",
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
    {
        name = "Spike Deployed",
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
    {
        name = "All Destroyed",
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
    {
        name = "Remove (Barricade, Spike)",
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
    {
        name = "Turf or Point Available",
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
    {
        name = "Point Start",
        pattern = "^(.-)%s*is attempting to take over of the%s*(.-)%s*for%s*(.-)%, they'll own it in 10 minutes%.$",
        color = clrRGBA["YELLOW"],
        action = function(name, location, captureBy)
            debugMessage("Point Started", true, true)
        end
    },
    {
        name = "Turf Start",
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
    {
        name = "Turf or Point Ended",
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
    {
        name = "Turf or Point Info",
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
    {
        name = "Turf Info",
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
    {
        name = "No Turf Info",
        pattern = "^Nobody is attempting to capture any turfs or no turfs are available for capture yet%.$",
        color = clrRGBA["GRAD2"],
        action = function()
            debugMessage("No turf info available", true, true)
        end
    },
    {
        name = "No Point Info",
        pattern = "^No family has capped the point or the point is not ready to be capped%.$",
        color = clrRGBA["GRAD2"],
        action = function()
            debugMessage("No point info available", true, true)
        end
    },
    {
        name = "Disable Blank Messages",
        pattern = "^%s*$",
        color = clrRGBA["BLACK"],
        action = function()
            if not CurrentPlayerInfo.welcomeMessage[0] and Settings.blankMessagesAtConnection[0] then
                return false
            end
        end
    },
    {
        name = "/families or /gangs (Family)",
        pattern = "^%*%s*(.-)%.%s*%{(.-)%}(.-){%x+}%s*|%s*Leader:%s*{%x+}(.-){%x+}%s*|%s*Members:%s*{%x+}(.-){%x+}%s*|%s*Online:%s*{%x+}(.-)$",
        color = clrRGBA["LIGHTGREY2"],
        action = function(id, color, family, leader, members, online)
            debugMessage(string.format("%s %s %s %s %s %s", id, color, family, leader, members, online), false, true)
        end 
    },
    {
        name = "Members Online",
        pattern = "^Members%s*Online%:$",
        color = clrRGBA["NEWS"],
        action = function()
            debugMessage("Members Online:", false, true)
        end
    },
    {
        name = "/members (Faction/Family)",
        pattern = "^%*%s*(.-)%s*{%x+}(.-){%x+}%s*%((.-)%)%s*%(?(.-)%)?%s*{%x+}A?F?K?$",
        color = clrRGBA["WHITE"],
        action = function(begin, name, rank, crew)
            debugMessage(string.format("%s %s %s %s", begin, name, rank, crew), false, true)
        end 
    },
    {
        name = "You used 2 grams of pot",
        pattern = "^%s*You used 2 grams of pot%!$",
        color = clrRGBA["GREY"],
        action = function()
            timers.Pot.last = os.clock()
        end
    },
    {
        name = "You used 2 grams of crack",
        pattern = "^%s*You used 2 grams of crack%!$",
        color = clrRGBA["GREY"],
        action = function()
            timers.Crack.last = os.clock()
        end
    },
    {
        name = "You are too stoned to use pot",
        pattern = "^You are too stoned to use pot%.$",
        color = clrRGBA["GRAD1"],
        action = function()
            isPlayerStoned[0] = true
        end
    },
    {
        name = "You are too stoned to use crack",
        pattern = "^You are too stoned to use crack%.$",
        color = clrRGBA["GRAD1"],
        action = function()
            isPlayerStoned[0] = true
        end
    },
    {
        name = "You are no longer stoned",
        pattern = "^You are no longer stoned%!$",
        color = clrRGBA["GRAD1"],
        action = function()
            isPlayerStoned[0] = false
        end
    },
    {
        name = "You have $X in your account",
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

local messageHandlersLRP = {

}

local messageHandlers = {}
-- Handlers bucketed by exact message color (altColor entries appear in both
-- buckets). onServerMessage fires for every chat line, so this avoids
-- scanning all ~120 handlers per message; order within a bucket matches the
-- original table order, preserving first-match semantics.
local handlersByColor = {}

local function indexMessageHandlers()
    handlersByColor = {}
    for _, handler in ipairs(messageHandlers) do
        handler.label = "chat:" .. (handler.name or "unnamed")
        local bucket = handlersByColor[handler.color]
        if not bucket then
            bucket = {}
            handlersByColor[handler.color] = bucket
        end
        bucket[#bucket + 1] = handler

        if handler.altColor and handler.altColor ~= handler.color then
            local altBucket = handlersByColor[handler.altColor]
            if not altBucket then
                altBucket = {}
                handlersByColor[handler.altColor] = altBucket
            end
            altBucket[#altBucket + 1] = handler
        end
    end
end

local function setMessageHandlers()
    local servers = {
        {name = "Horizon Roleplay", handlers = messageHandlersHRP},
        {name = "Lawless Roleplay", handlers = messageHandlersLRP}
    }
    for _, server in ipairs(servers) do
        if _str(CurrentPlayerInfo.currentServerName):find(server.name) then
            messageHandlers = deepCopy(server.handlers)
            indexMessageHandlers()
            print("Set message handlers for " .. server.name)
            return
        end
    end
end

function sampev.onServerMessage(color, text)
    local bucket = handlersByColor[color]
    if not bucket then return end

    for _, handler in ipairs(bucket) do
        local captures = {text:match(handler.pattern)}
        if #captures > 0 then
            local ok, result = safeCall(handler.label, handler.action, table.unpack(captures))
            if not ok then
                -- matches the old behavior: a failing handler ends processing
                debugMessage(string.format("onServerMessage handler error for pattern '%s': %s", handler.name, removeScriptPath(result)), true, true)
                return
            end

            if result ~= nil then
                return result
            end
        end
    end
end

-- Entry-facing wiring points; the handler tables stay module-private.
M.setMessageHandlers = setMessageHandlers

return M
