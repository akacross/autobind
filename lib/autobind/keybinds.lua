--[[
    autobind.keybinds - what autobind's binds DO, and where they are edited.
    Loaded with require() into the same Lua state as the main script.

    The binds themselves go through the bind set every mod shares
    (akacross.hotkeys, made in the entry over Keybinds): one poll, the same
    gate, the shared row editor. This module owns the keyFunctions dispatch
    table (file-local: the per-bind actions, including dynamically registered
    locker kits), the editor rows, getKeybindKeys for chat lines, and the
    one-row kit editor the lockers menu draws.

    Until 1.8.32b68 autobind had an editor of its own (a card grid with a
    Tap/Hold chip per key, ghost slots and a capture thread polling every key
    each frame) and a dispatch loop of its own; both are the shared ones now.
    A saved chord keeps its per-key types: the shared editor only rewrites
    them when a bind is captured again.

    lockersM: the lockers module is required here (loads it slightly before
    the entry's own require - safe: lockers has no eager global reads at
    load; entry still calls its .init(core) afterwards). Named lockersM
    because `lockers` is the entry's runtime state table.
]]

local lockersM = require('autobind.lockers')

local M = { _VERSION = '0.4.0', _COMPAT = '0.4.0' }  -- 0.4.0: dispatch and editor through the shared bind set (akacross.hotkeys)

-- autobind.vest loads after this module; the Accept/Offer keyFunctions
-- resolve it on first press (a cache hit - binds fire long after load)
local vestM
local function vest()
    vestM = vestM or require('autobind.vest')
    return vestM
end

local keyFunctions = {
    Accept = function()
        local success, message = vest().checkAndAcceptVest(true)
        if message then
            formattedAddChatMessage(message)
        end
    end,
    Offer = function()
        local success, message = vest().checkAndSendVest(true)
        if message then
            formattedAddChatMessage(message)
        end
    end,
    Frisk = function()
        if checkTimer(timers.Muted) then
            goto skipFrisk
        end
        
        local targeting = getCharPlayerIsTargeting(h)
        for _, player in ipairs(getVisiblePlayers(5, "all")) do
            if (isButtonPressed(h, gkeys.player.LOCKTARGET) and AutoVest.mustAimToFrisk[0]) or not AutoVest.mustAimToFrisk[0] then
                if (targeting and AutoVest.mustTargetToFrisk[0]) or not AutoVest.mustTargetToFrisk[0] then
                    local animId = sampGetPlayerAnimationId(player.playerId)
                    if (animId == 746 and AutoVest.friskOnlyInjured[0]) or not AutoVest.friskOnlyInjured[0] then
                        sampSendChat(string.format("/frisk %d", player.playerId))
                        break
                    end
                end
            end
        end

        ::skipFrisk::
    end,
    TakePills = function()
        if checkTimer(timers.Muted) then
            goto skipTakePills
        end

        if checkTimer(timers.Heal) then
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
        if checkTimer(timers.Muted) then
            goto skipRequestBackup
        end

        if backup.enable[0] then
            sampSendChat("/nobackup")
            goto skipRequestBackup
        end

        local mode = _str(Settings.mode)
        local backupPrimary = mode == "Faction" and "backup" or "fbackup"
        sampSendChat(string.format("/%s", backupPrimary))

        if Faction.callSecondaryBackup[0] then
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
        reconnectToServer("manual")
    end,
    UsePot = function()
        if checkTimer(timers.Heal) then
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
        if checkTimer(timers.Heal) then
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
    -- the bindable Menu key (unbound by default; /ab does the same)
    Menu = function()
        menu.Settings.window[0] = not menu.Settings.window[0]
    end,
}

local setLockerKeyFunctions -- forward declaration: setupLockerKeyFunctions calls it, defined below

local function setupLockerKeyFunctions()
    for name, _ in pairs(lockers) do
        setLockerKeyFunctions(name)
    end
end

function setLockerKeyFunctions(name) -- assigns the forward-declared local above
    if not lockers[name] or not Lockers[name] then
        goto skipSetLockerKeyFunctions
    end

    local label = lockers[name].name
    local maxKits = Lockers[name].maxKits[0]

    if not label or not maxKits then
        goto skipSetLockerKeyFunctions
    end

    for kitId = maxKits, 1, -1 do
        if keyFunctions[name .. kitId] == nil then
            keyFunctions[name .. kitId] = function()
                -- one kit at a time: a press while this locker is still buying does nothing
                if lockers[name].isProcessing then return end
                local success = lockersM.handleLocker(kitId, name, label)
                if not success then
                    return
                end
            end
        end
    end

    ::skipSetLockerKeyFunctions::
end

local function resetLockerKeyFunctions()
    for name, _ in pairs(lockers) do
        for kitId = 1, maxLockerKits do
            keyFunctions[name .. kitId] = nil
        end

        Lockers[name].maxKits[0] = 3
    end
end

local function getKeybindKeys(bind)
    local keybind = Keybinds[bind]
    if not keybind then
        return ""
    end

    if #keybind.Keys == 0 then
        return ""
    end

    local keys = {}
    for _, key in ipairs(keybind.Keys) do
        local keyName = shortenKeyName(vk.id_to_name(key))
        if keyName then
            table.insert(keys, keyName)
        else
            table.insert(keys, "Unknown Key")
        end
    end
    return table.concat(keys, " + ")
end

--[[
    The editor rows (akacross.keybinds): label, description, and the trigger
    the last key gets when a chord is captured. Bike-Bind is a HOLD - it acts
    for as long as the chord is down - so its trigger is KeyDown. The Menu row
    is the set's own.
]]
M.ROWS = {
    {label = "Accept", key = "Accept", desc = "Accepts a vest from someone. (Options are in Bodyguard Tab)"},
    {label = "Offer", key = "Offer", desc = "Offers a vest to someone. (Options are in Bodyguard Tab)"},
    {label = "Request Backup", key = "RequestBackup", desc = "Types the backup command depending on what mode is detected"},
    {label = "Use Crack", key = "UseCrack", desc = "Types /usecrack."},
    {label = "Use Pot", key = "UsePot", desc = "Types /usepot."},
    {label = "Accept-Death", key = "AcceptDeath", desc = "Types /acceptdeath."},
    {label = "Bike-Bind", key = "BikeBind", trigger = "KeyDown", desc = "Makes bikes/motorcycles/quads faster by holding the bind key while riding."},
    {label = "Frisk", key = "Frisk", desc = "Frisks a player. (Options are in Autobind Tab)"},
    {label = "Take-Pills", key = "TakePills", desc = "Types /takepills."},
    {label = "Reload Weapon", key = "ReloadWeapon", desc = "Reloads your weapon."},
    {label = "First Aid", key = "FirstAid", desc = "Types /faid."},
    {label = "Reconnect", key = "Reconnect", desc = "Reconnects to the server."},
}
for _, row in ipairs(M.ROWS) do row.trigger = row.trigger or "KeyPressed" end

-- The entry's bind set, handed over once it is made (M.useSet).
local bindSet

--- The entry hands its bind set over right after making it.
function M.useSet(set) bindSet = set end

--- Every frame (features' functionsToRun): fire what is pressed. BikeBind has
--- no action here - the present tick reads it as a held state.
function M.poll()
    if bindSet then bindSet:poll(keyFunctions) end
end

--- The Keybinds window: the shared row editor.
function M.renderKeybinds()
    if bindSet then bindSet:render() end
end

--- One locker kit's bind, as a single editor row inside the lockers menu.
local kitRow = {{key = "", label = "Kit Keybind", trigger = "KeyPressed",
                 desc = "Bind a key to instantly buy this kit while standing at the locker."}}
function M.renderKit(index)
    if not Keybinds[index] and DefaultKeybinds[index] then
        Keybinds[index] = deepCopyCdata(DefaultKeybinds[index])
    end
    if not bindSet or not Keybinds[index] then return end
    kitRow[1].key = index
    bindSet:render(kitRow)
end

-- Wiring points: features (poll), entry (useSet, setupLockerKeyFunctions,
-- resetLockerKeyFunctions, renderKeybinds), chat (getKeybindKeys), lockers
-- (renderKit). keyFunctions and setLockerKeyFunctions are internal-only.
M.setupLockerKeyFunctions = setupLockerKeyFunctions
M.resetLockerKeyFunctions = resetLockerKeyFunctions
M.getKeybindKeys = getKeybindKeys

return M
