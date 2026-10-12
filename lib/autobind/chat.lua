--[[
    autobind.chat - server-message dispatch split out of autobind.lua.
    Loaded with require() into the same Lua state as the main script.

    Owns the per-server pattern/action tables (messageHandlersHRP/URP/LRP), the
    setMessageHandlers selector, and the sampev.onServerMessage handler.
    samp.events allows ONE handler per event per Lua state - this module is
    now the single owner of onServerMessage; the entry must not define it.
    sampev is required directly here (same cached instance the dependency
    loop later injects as the _G.sampev global).

    Self-sufficient at load time: this module owns clrRGBA (built below from
    the colors lib) and requires its libs directly - the same cached
    instances the dependency loop later injects as globals.
]]

local sampev = require('samp.events')
local colors = require('akacross.colors')
local lockersM = require('autobind.lockers') -- cached (entry loads it earlier); NOT `lockers` - that's the entry's state table
local featuresM = require('autobind.features') -- cached (entry loads it earlier); dialogIds + markDialogForResponse
local captureM = require('autobind.capture') -- cached (entry loads it earlier); handleCapture
local vestM = require('autobind.vest') -- cached (entry loads it earlier); setDonorGuardTime
local keybindsM = require('autobind.keybinds') -- cached (entry loads it earlier); getKeybindKeys
local commandsM = require('autobind.commands') -- cached (entry requires it ~50 lines earlier); clientCommands
local loginM = require('akacross.login')
local rpM = require('akacross.rp') -- shared roleplay facts; observes the stream, never suppresses

local M = { _VERSION = '0.4.11' }  -- 0.4.11: Unity Roleplay's (empty) table replaces Paraiso's; 0.4.10: chat gate from the entry's row; handlers follow rpM.onProfile

local logM = require('akacross.log')
local logChat = logM.scope('chat')
local logCapture = logM.scope('capture')

-- injected from autobind.lua via M.init (values come from core.setup)
local shortName

function M.init(core)
    shortName = core.shortName
end

--[[
    Login /stats: which replies autobind HIDES, and which it only READS.

    A line one script returns false for never reaches the scripts loaded after
    it, and autobind loads before PE-MENU, vstorage and wanted. Hiding from the
    welcome line onward therefore swallowed whichever reply came first - PE-MENU
    asks the moment the player spawns, before the login schedule sends - and
    starved those scripts of the org line they authorise and identify from.

    So statsCmdSent (hide) is armed only by a request autobind itself sent:
    its own automatic send here, or /ab detectmode. The welcome only arms a
    read, so mode is still detected from the first reply after login, whoever
    asked for it, and that reply is left in chat for the scripts after us.
    With the chat gate running, even our own reply reaches them: the hide is
    applied for the client only (gate:route, below).
]]
local statsAwaitingMode = false

function M.onLoginStats(event)
    if event == 'sent' then
        statsCmdSent[0] = true
    elseif event == 'welcome' then
        statsAwaitingMode = true
    elseif event == 'reset' then
        statsCmdSent[0], statsAwaitingMode = false, false
    elseif event == 'timeout' or event == 'manual' then
        statsCmdSent[0] = false
    end
    -- The reply parser owns its delayed clear, including trailing lines.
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
                captureM.handleCapture(_str(Settings.mode))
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
                    --[[
                        Welcome identifies the player; it does not mean the
                        interior has streamed. loginM owns the pending request
                        and waits for readiness, preventing the old collision
                        with storage and wanted. Every state parses the reply
                        whoever asked; autobind hides only its own (onLoginStats).
                    ]]

                    wait(500)
                    CurrentPlayerInfo.welcomeMessage[0] = true
                    return
                end)

                return {clrRGBA["NEWS"], string.format("Welcome to Horizon Roleplay, {%06x}%s.", clr_GREY, name)}
            end
        end
    },
    {
        name = "MOTD",
        -- NOTE: factions.names is a string-keyed map, so table.concat over it
        -- always yields "" (concat only reads the array part) - the old
        -- dynamic concat contributed nothing. Written as the equivalent
        -- literal so this table has no load-time dependency on entry state.
        -- ([...] is a character CLASS in Lua patterns, not alternation; if
        -- real faction-name matching is ever wanted, build the pattern inside
        -- setMessageHandlers instead.)
        pattern = "^([Family||LSFMD].+) MOTD: (.+)",
        color = clrRGBA["YELLOW"],
        action = function(type, motdMsg)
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
                return {clrRGBA["PUBLICRADIO_COLOR"], string.format("** %s Radio ** {%06x}%s (%d){%06x}: %s", _str(Settings.mode), colors.stripAlpha(playerColor), playerName, playerId, clr_PUBLICRADIO_COLOR, message)}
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
            if statsCmdSent[0] or statsAwaitingMode then
                statsAwaitingMode = false
                local typeName = type:gsub("Faction: ", ""):gsub("Family: ", "")
                if type:match("^Faction%:%s*None$") then
                    setBuffer(Settings.mode, "Civilian")
                    setBuffer(Faction.type, typeName)
                elseif type:match("^Faction%:%s*(.-)$") and factions.active[typeName] then
                    setBuffer(Settings.mode, "Faction")
                    setBuffer(Faction.type, typeName)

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
                    setBuffer(Settings.mode, "Family")
                    setBuffer(Family.name, typeName)

                    Family()
                else
                    logChat.debug("unrecognised /stats type %s", tostring(typeName))
                end

                Settings()
                CurrentPlayerInfo()

                -- Someone else's reply: read, never hidden (see onLoginStats).
                if not statsCmdSent[0] then return end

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
            if not AutoVest.guardFeatures[0] then
                return
            end

            setTimer(1.0, timers.Vest)
            bodyguard.received[0] = false
        end
    },
    {
        name = "Can't Guard While Aiming",
        pattern = "You can't /guard while aiming%.$",
        color = clrRGBA["GREY"],
        action = function()
            if not AutoVest.guardFeatures[0] then
                return
            end

            setTimer(1.0, timers.Vest)
            bodyguard.received[0] = false
        end
    },
    {
        name = "Must Wait Before Selling Vest",
        pattern = "You must wait (%d+) seconds? before selling another vest%.?",
        color = clrRGBA["GREY"],
        action = function(cooldown)
            if not AutoVest.guardFeatures[0] then
                return
            end

            setTimer(tonumber(cooldown) + 0.5, timers.Vest)
            bodyguard.received[0] = false
        end
    },
    {
        name = "Offered Protection",
        pattern = "%* You offered protection to (.+) for %$([%d,]+)%.$",
        color = clrRGBA["LIGHTBLUE"],
        action = function(nickname, price)
            if not AutoVest.guardFeatures[0] then
                return
            end

            setBuffer(bodyguard.playerName, nickname:gsub("%s+", "_"))
            bodyguard.playerId[0] = sampGetPlayerIdByNickname(_str(bodyguard.playerName))

            local cleanPrice = price:gsub(",", "")
            bodyguard.price[0] = tonumber(cleanPrice)

            if bodyguard.received[0] then
                bodyguard.received[0] = false
                timers.Vest.last = os.clock()
            end

            if bodyguard.playerId[0] == -1 or bodyguard.playerId[0] == nil or _str(bodyguard.playerName) == "" or bodyguard.price[0] == nil then
                return
            end

            return {clrRGBA["LIGHTBLUE"], string.format("* You offered protection to %s (%d) for $%s.", _str(bodyguard.playerName), bodyguard.playerId[0], bodyguard.price[0])}
        end
    },
    {
        name = "Not a Bodyguard",
        pattern = "You are not a bodyguard%.$",
        color = clrRGBA["GREY"],
        action = function()
            if not AutoVest.guardFeatures[0] then
                return
            end

            bodyguard.received[0] = false

            if bodyguard.enable[0] then
                bodyguard.enable[0] = false
                setBuffer(bodyguard.playerName, "")
                bodyguard.playerId[0] = -1
            end
        end
    },
    {
        name = "Now a Bodyguard",
        pattern = "%* You are now a Bodyguard, type %/help to see your new commands%.$",
        color = clrRGBA["LIGHTBLUE"],
        action = function()
            if not AutoVest.guardFeatures[0] then
                return
            end

            bodyguard.received[0] = false

            safeThread("thread:chat:5", function()
                wait(0)
                formattedAddChatMessage(string.format("You can %s autoguard at any time by typing /%s.", bodyguard.enable[0] and "disable" or "enable", commandsM.clientCommands.autoguard.cmd), clr_LIGHTBLUE)
                return
            end)
        end
    },
    {
        name = "Not near accepter",
        pattern = "You are not near the person offering you guard!",
        color = clrRGBA["GRAD2"],
        action = function()
            if not AutoVest.acceptFeatures[0] then
                return
            end

            accepter.received[0] = false
        end
    },
    {
        name = "Protection Offer",
        pattern = "^%* Bodyguard (.+) wants to protect you for %$([%d,]+)%, type %/accept bodyguard to accept%.$",
        color = clrRGBA["LIGHTBLUE"],
        action = function(nickname, price)
            if not AutoVest.acceptFeatures[0] then
                return
            end

            setBuffer(accepter.playerName, nickname:gsub("%s+", "_"))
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

                --[[
                    `family.enteredPoint[0]`, not a bare `enteredPoint`.

                    That name has never been a global. It is a FIELD of the
                    entry's `family` table (autobind.lua) and every other reader
                    of it says so - capture.lua sets `family.enteredPoint[0]` on
                    the way in and out of a point. This one site was written
                    unqualified in the original upload and copied forward
                    through every refactor since, so the second half of this
                    condition read nil and was permanently FALSE: standing on a
                    family point never accepted a vest, only the heal timer
                    expiring did. Nothing threw, which is why it survived.

                    The `[0]` is not optional. It is `new.bool(false)` cdata
                    now, and a bare cdata is ALWAYS TRUTHY - dropping the index
                    would swap this from never firing to always firing.
                ]]
                if getCharArmour(ped) < 49 and sampGetPlayerAnimationId(ped) ~= 746 and ((accepter.enable[0] and not checkTimer(timers.Heal)) or (accepter.enable[0] and family.enteredPoint[0])) and not checkTimer(timers.Muted) then
                    sampSendChat("/accept bodyguard")
                    wait(1000)
                end

                accepter.received[0] = true
                accepter.thread = nil
                return
            end)

            if accepter.playerId[0] == -1 or accepter.playerId[0] == nil or _str(accepter.playerName) == "" or accepter.price[0] == nil then
                return
            end
                
            local acceptKeys = keybindsM.getKeybindKeys("Accept")
            if not acceptKeys or acceptKeys == "" then
                acceptKeys = "unbound"
            end

            local acceptType = "type /accept bodyguard to accept"
            if Keybinds.Accept.Toggle[0] then
                acceptType = string.format("press %s to accept", acceptKeys)
            end

            return {clrRGBA["LIGHTBLUE"], string.format("* %s (%d) wants to protect you for $%s, %s.", _str(accepter.playerName), accepter.playerId[0], accepter.price[0], acceptType)}
        end
    },
    {
        name = "You Accepted Protection",
        pattern = "^%* You accepted the protection for %$(%d+) from (.+)%.$",
        color = clrRGBA["LIGHTBLUE"],
        action = function(price, nickname)
            if not AutoVest.acceptFeatures[0] then
                return
            end

            if accepter.thread and accepter.enable[0] then -- terminate the thread if it's still running
                accepter.thread:terminate()
                accepter.thread = nil
            end

            setBuffer(accepter.playerName, "")
            accepter.playerId[0] = -1
            accepter.received[0] = false
            accepter.price[0] = 0
        end
    },
    {
        name = "They Accepted Protection",
        pattern = "%* (.+) accepted your protection, and the %$(%d+) was added to your money.$",
        color = clrRGBA["LIGHTBLUE"],
        action = function(nickname, price)
            if not AutoVest.acceptFeatures[0] then
                return
            end

            setBuffer(bodyguard.playerName, "")
            bodyguard.playerId[0] = -1
            bodyguard.received[0] = false
        end
    },
    {
        name = "Can't Afford Protection",
        pattern = "You can't afford the Protection!",
        color = clrRGBA["GREY"],
        action = function()
            if not AutoVest.acceptFeatures[0] then
                return
            end

            accepter.received[0] = false
        end
    },
    {
        name = "Can't Use Locker Recently Shot",
        pattern = "You can't use your lockers if you were recently shot.",
        color = clrRGBA["WHITE"],
        action = function()
            setTimer(5, timers.Heal)

            safeThread("thread:chat:6", function()
                wait(0)
                formattedAddChatMessage("Locker bind timer extended by 5 seconds.")
                return
            end)

            if lockers["FactionLocker"].thread then -- terminate the thread if it's still running
                lockers["FactionLocker"].thread:terminate()
            end

            lockers["FactionLocker"].isBindActive = false
            lockers["FactionLocker"].isProcessing = false
        end
    },
    {
        name = "Heal Timer Extended",
        pattern = "^You can't heal if you were recently shot, except within points, events, minigames, and paintball%.$",
        color = clrRGBA["WHITE"],
        action = function()
            setTimer(5, timers.Heal)
        end
    },
    {
        name = "Not Diamond Donator",
        pattern = "^You are not a Diamond Donator%!",
        color = clrRGBA["GREY"],
        action = function()
            AutoVest.donor[0] = false
            timers.Vest.timer = vestM.setDonorGuardTime(AutoVest.donor[0])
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
            if not Automation.autoFind[0] then
                return
            end

            if not autofind.enable[0] then
                return
            end

            setTimer(5.0, timers.Find)
            autofind.received[0] = false
            if autofind.counter[0] > 0 then
                autofind.counter[0] = 0
            end
        end
    },
    {--
        name = "Can't Find Person Hidden in Turf",
        pattern = "^You can't find that person as they're hidden in one of their turfs%.$",
        color = clrRGBA["GREY"],
        action = function()
            if not Automation.autoFind[0] then
                return
            end

            if not autofind.enable[0] then
                return
            end

            setTimer(5.0, timers.Find)
            autofind.received[0] = false
            if autofind.counter[0] > 0 then
                autofind.counter[0] = 0
            end
        end
    },
    {
        name = "Not a Detective",
        pattern = "^You are not a detective%.$",
        color = clrRGBA["GREY"],
        action = function()
            if not Automation.autoFind[0] then
                return
            end

            if not autofind.enable[0] then
                return
            end

            autofind.enable[0] = false
            autofind.received[0] = false
            if autofind.counter[0] > 0 then
                autofind.counter[0] = 0
            end
        end
    },
    {
        name = "Now a Detective",
        pattern = "^%* You are now a Detective, type %/help to see your new commands%.$",
        color = clrRGBA["LIGHTBLUE"],
        action = function()
            if not Automation.autoFind[0] then
                return
            end

            setTimer(0.1, timers.Find)
            autofind.received[0] = false
            if autofind.counter[0] > 0 then
                autofind.counter[0] = 0
            end
        end
    },
    {
        name = "Unable to Find Person",
        pattern = "^You are unable to find this person%.$",
        color = clrRGBA["GREY"],
        action = function()
            if not Automation.autoFind[0] then
                return
            end

            if not autofind.enable[0] then
                return
            end

            setTimer(5, timers.Find)
            autofind.received[0] = false
            autofind.counter[0] = autofind.counter[0] + 1
            if autofind.counter[0] >= 5 then
                autofind.counter[0] = 0
                autofind.enable[0] = false
                formattedAddChatMessage("Auto-find disabled.")

                setBuffer(autofind.playerName, "")
                autofind.playerId[0] = -1
            end
        end
    },
    {
        name = "Last Seen Location",
        pattern = "^(.+) has been last seen at%s*(.-)%.$",
        color = clrRGBA["GRAD2"],
        action = function(nickname, location)
            if not Automation.autoFind[0] then
                return
            end

            if not autofind.enable[0] then
                return
            end

            timers.Find.last = os.clock()
            autofind.received[0] = false

            local cleanLocation = location:match("^%s*(.-)%s*$") or ""
            if _str(autofind.playerName):gsub("_", " "):match(nickname) then
                setBuffer(autofind.location, cleanLocation)
            end
        end
    },
    {
        name = "Need whereabouts",
        pattern = "^SMS: I need the where%-abouts of ([^,]+), Sender: ([^%(]+)%((%d+)%)$",
        color = clrRGBA["YELLOW"],
        action = function(nickname, sender, phonenumber)
            if not Automation.autoFind[0] then
                return
            end

            if not autofind.enable[0] then
                return
            end

            timers.Find.last = os.clock()
            autofind.received[0] = false
        end
    },
    {
        name = "Backup request cleared",
        pattern = "^Your backup request has been cleared%.$",
        color = clrRGBA["GRAD2"],
        action = function()
            backup.enable[0] = false
        end
    },
    {
        name = "Backup request already active",
        pattern = "^You already have an active backup request!$",
        color = clrRGBA["GREY"],
        action = function()
            backup.enable[0] = true
        end
    },
    {
        name = "Backup request not active",
        pattern = "^You don't have an active backup request!$",
        color = clrRGBA["GRAD2"],
        action = function()
            backup.enable[0] = false
        end
    },
    {
        name = "Backup request cleared automatically",
        pattern = "^Your backup request has been cleared automatically.$",
        color = clrRGBA["GRAD2"],
        action = function()
            backup.enable[0] = false
        end
    },
    {
        name = "Requesting immediate backup",
        pattern = "^(.+) is requesting immediate backup at%s*(.-)%.$",
        color = clrRGBA["TEAM_BLUE_COLOR"],
        action = function(nickname, location)
            local cleanLocation = location:match("^%s*(.-)%s*$") or ""
            -- resolvePlayerId -> nil when the requester isn't streamed (the
            -- HQ-dispatch case); safeGetPlayerColor never touches a bad id
            local playerId = resolvePlayerId(nickname:gsub("%s+", "_"))
            local playerColor = safeGetPlayerColor(playerId)
            if playerId then
                local _, localPlayerId = sampGetPlayerIdByCharHandle(ped)
                if localPlayerId == playerId then
                    backup.enable[0] = true
                else
                    setBuffer(backup.playerName, nickname)
                    backup.playerId[0] = playerId
                    setBuffer(backup.location, location)
                end
            end
            -- always render the line (streamed or not); only show the id
            -- when known
            local idText = playerId and string.format(" (%d)", playerId) or ""
            return {clrRGBA["WHITE"], string.format("{%06x}%s%s {%06x}is requesting immediate backup %s.", colors.stripAlpha(playerColor), nickname, idText, clr_GREY, (cleanLocation == "" and "out of the map or no location was provided" or string.format("at {%06x}%s", clr_YELLOW, cleanLocation)))}
        end
    },
    {
        name = "You have cleared your beacon",
        pattern = "^You have cleared your beacon.$",
        color = clrRGBA["GRAD2"],
        action = function()
            backup.enable[0] = false
        end
    },
    {
        name = "Beacon cleared automatically",
        pattern = "^Your beacon has been cleared automatically.$",
        color = clrRGBA["GRAD2"],
        action = function()
            backup.enable[0] = false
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
                    setBuffer(backup.playerName, nickname)
                    backup.playerId[0] = playerId
                    setBuffer(backup.location, location)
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
            if Automation.autoRepair[0] and not checkTimer(timers.Muted) then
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
        name = "Picklock Failed",
        pattern = "^You have failed to pick the lock%!$",
        color = clrRGBA["WHITE"],
        action = function()
            if Automation.autoPicklockOnFail[0] then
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
            if Automation.autoPicklockOnSuccess[0] then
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
            if Automation.autoFarm[0] then
                farmer.farming[0] = true
            else
                sampShowDialog(featuresM.dialogIds.farmer.id2, string.format("{%06x}%s{%06x} - Auto Farming", clr_GREY, shortName:upper(), clr_WHITE), "Do you want to enable auto farming?\nThis will automatically type /farm and /harvest for you.", "Close", "Enable", 0)
                featuresM.markDialogForResponse()
            end
        end
    },
    {
        name = "Farm Harvested",
        pattern = "^%* You received (.-) for delivering the harvest%.$",
        color = clrRGBA["LIGHTBLUE"],
        action = function(amount)
            if Automation.autoFarm[0] then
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
            if Automation.autoFarm[0] then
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
            if Automation.autoFarm[0] then
                safeThread("thread:chat:11", function()
                    wait(0)
                    local key = gkeys.player.ENTERVEHICLE
                    setGameKeyState(key, 255)
                    wait(0)
                    setGameKeyState(key, 0)
                    farmer.harvesting[0] = false
                    farmer.harvestingCount[0] = 8
                    if sampGetCurrentDialogId() == featuresM.dialogIds.farmer.id then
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
            if Automation.autoFarm[0] then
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
        name = "Turf or Point Ended",
        pattern = "^(.-)%s*has taken control of%s*(.-)%s*for%s*(.-)%.$",
        color = clrRGBA["YELLOW"],
        action = function(name, location, capturedBy)
            location = location:gsub("the ", "")
            local locationType = locationTypes[location]
            if locationType then
                if locationType == "turf" then
                    if autoCapture[0] and _str(Settings.mode) == "Family" and 
                    Family.turf[0] and Family.disableAfterCapturing[0] then
                        autoCapture[0] = false
                        formattedAddChatMessage("Auto-capture has been disabled after failed turf capture.")
                    end
                elseif locationType == "point" then
                    if autoCapture[0] and _str(Settings.mode) == "Family" and 
                    Family.point[0] and Family.disableAfterCapturing[0] then
                        autoCapture[0] = false
                        formattedAddChatMessage("Auto-capture has been disabled after failed point capture.")
                    end
                end
            else
                -- a location the table does not know is one to add to it
                logCapture.debug("unknown capture location %q", location)
                return
            end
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
            local numeric = balance:gsub(",", "")
            menu.ATM.bankBalance[0] = tonumber(numeric)
        end
    }
}

--[[
    Unity Roleplay: EMPTY, deliberately - a mock until its lines are captured.
    Unity runs NGG's script, not Horizon Gaming's, so not one of Horizon's
    patterns above is assumed to hold there (Horizon's own script started from
    NGG, which is exactly what makes a borrowed pattern look plausible). Each
    handler goes in when its line has been seen on the live server.
]]
local messageHandlersURP = {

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

--[[
    Which handler table belongs to which server, keyed by the profile id
    akacross.rp reports.

    The mapping is all that is autobind's here. "Which server am I on" used to
    be answered in this function for a SECOND time - a list of names matched
    independently of the entry's own `find("Paraiso")` a few hundred lines
    away, and of every other mod on the runtime. Three answers to one question,
    free to disagree after any server rename.
]]
local HANDLERS_BY_PROFILE = {
    hrp = function() return messageHandlersHRP end,
    urp = function() return messageHandlersURP end,
    lrp = function() return messageHandlersLRP end,
}

--- Called from rpM.onProfile: the handlers for the server akacross.rp attached.
local function setMessageHandlers(profile)
    local pick = profile and HANDLERS_BY_PROFILE[profile.id]
    -- Unknown server: leave whatever is loaded alone, exactly as before. There
    -- is no sensible default - running one server's 109 patterns against
    -- another's chat is worse than running none.
    if not pick then return end

    messageHandlers = deepCopy(pick())
    indexMessageHandlers()
    logChat.debug("message handlers set for %s", profile.name)
end

--[[
    Hiding a line (false) or rewriting it (a table) from here would also hide
    or rewrite it for every script loaded after autobind - PE-MENU, vstorage,
    wanted - since MoonLoader stops at the first false and later scripts read
    the rewritten text. The chat gate applies it last instead, so they see the
    line as the server sent it. When the gate cannot take a line, the handler's
    own result is returned exactly as before. See akacross.chat_gate_core.
]]
-- The entry's optional DEPENDENCIES row (akacross.chat_gate_client), the same
-- two lines as every mod's: no gate, the old return.
local chatGateM = package.loaded['akacross.chat_gate_client']
local chatGate = chatGateM and chatGateM.new() or nil

function sampev.onServerMessage(color, text)
    -- Shared roleplay facts (SPLIT_RP.md A3). Every Lua state sees this same
    -- stream, so each mod split out of autobind derives mute/identity/org/mode
    -- for itself instead of reaching for the entry's globals. This only
    -- observes: it never returns and never suppresses, and it contains its own
    -- errors so a bad profile pattern cannot break the chat pipeline.
    loginM.feedRp(rpM.feed(color, text))

    local bucket = handlersByColor[color]
    if not bucket then return end

    for _, handler in ipairs(bucket) do
        local captures = {text:match(handler.pattern)}
        if #captures > 0 then
            local ok, result = safeCall(handler.label, handler.action, table.unpack(captures))
            if not ok then
                -- matches the old behavior: a failing handler ends processing
                logChat.error("handler %s failed: %s", handler.name, removeScriptPath(result))
                return
            end

            if result ~= nil then
                if chatGate then return chatGate:route(color, text, result) end
                return result
            end
        end
    end
end

-- Entry-facing wiring points; the handler tables stay module-private.
M.setMessageHandlers = setMessageHandlers

--- From the entry's main tick: connects the chat gate, never from an event.
function M.pumpGate()
    if chatGate then chatGate:pump() end
end

return M
