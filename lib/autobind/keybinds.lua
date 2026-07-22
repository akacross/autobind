--[[
    autobind.keybinds — keybind dispatch and editor UI split out of autobind.lua.
    Loaded with require() into the same Lua state as the main script.

    Owns the keyFunctions dispatch table (file-local: the per-bind actions,
    including dynamically registered locker kits), the createKeybinds poll
    loop body, key-name helpers, and the keybind editor windows.
    De-globalized: everything is module-local; features' functionsToRun
    captures keybindsM.createKeybinds, the entry uses keybindsM.*
    (locker-key setup/reset, decodeKeyLParam, renderKeybinds), chat uses
    getKeybindKeys, and lockers binds keyEditor lazily (this module
    requires lockers, so lockers must not top-require it back).
    Shared state (Keybinds config, timers, lockers, menu, UI size globals)
    still lives in autobind.lua.

    lockersM: the lockers module is required here (loads it slightly before
    the entry's own require — safe: lockers has no eager global reads at
    load; entry still calls its .init(core) afterwards). Named lockersM
    because `lockers` is the entry's runtime state table.
]]

local lockersM = require('autobind.lockers')

local M = { _VERSION = '0.2.0' }

-- ui/widgets loads after this module in the entry sequence, so it can't be
-- top-required here; keyEditor assigns this on first render (a cache hit)
local getImGuiFontIcon

-- autobind.vest also loads after this module; the Accept/Offer keyFunctions
-- resolve it on first press (a cache hit — binds fire long after load)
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
    FastMap = function()
        if FastMap.Enable[0] then
            menu.FastMap.window[0] = not menu.FastMap.window[0]
        end
    end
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
        local keyName = vk.id_to_name(key)
        if keyName then
            table.insert(keys, keyName)
        else
            table.insert(keys, "Unknown Key")
        end
    end
    return table.concat(keys, " + ")
end

-- createKeybinds runs every frame (interval 0). Rebuilding + sorting the
-- bind list per frame was the script's largest per-frame allocation, so the
-- sorted list is cached and refreshed at most once a second — bind edits in
-- the editor show up within that window.
local keybindCache = nil
local keybindCacheTime = -1

local function buildKeybindCache()
    local list = {}
    for key, value in pairs(Keybinds) do
        if value.Keys and value.Types and key ~= "BikeBind" then
            table.insert(list, {
                key = key,
                value = value,
                lockerType = (key:find("FactionLocker", 1, true) and "FactionLocker")
                    or (key:find("BlackMarket", 1, true) and "BlackMarket") or false,
                label = "keybind:" .. key
            })
        end
    end
    table.sort(list, function(a, b)
        return #a.value.Keys > #b.value.Keys
    end)
    return list
end

local function createKeybinds()
    local currentTime = os.clock()

    if not keybindCache or currentTime - keybindCacheTime > 1 then
        keybindCache = buildKeybindCache()
        keybindCacheTime = currentTime
    end

    for _, entry in ipairs(keybindCache) do
        local key, value = entry.key, entry.value

        if entry.lockerType and lockers[entry.lockerType].isProcessing then
            goto skipKeybinds
        end

        if not value.Toggle[0] then
            goto skipKeybinds
        end

        if keycheck(value) and #value.Keys > 0 and #value.Types > 0 then
            if checkChatDialogScoreboardConsolePause(true, true, true, true, true) then
                if not timers.Binds.last[key] or (currentTime - timers.Binds.last[key]) >= timers.Binds.timer then
                    if not keyFunctions[key] then
                        goto skipKeybinds
                    end

                    local ok, result = safeCall(entry.label, keyFunctions[key])
                    if not ok then
                        formattedAddChatMessage(string.format("Error in %s function: %s", key, removeScriptPath(result)), clr_YELLOW)
                    end

                    timers.Binds.last[key] = currentTime
                    if entry.lockerType then
                        break
                    end
                end
            end
        end

        if key == "FastMap" and #value.Keys > 0 then
            if wasKeyReleased(value.Keys[#value.Keys]) then
                menu.FastMap.window[0] = false
            end
        end

        ::skipKeybinds::
    end
end

local function decodeKeyLParam(lparam)
    local repeatCount = bit.band(lparam, 0xFFFF)
    local scanCode    = bit.band(bit.rshift(lparam, 16), 0xFF)
    local extended    = bit.band(bit.rshift(lparam, 24), 0x1) ~= 0
    local altDown     = bit.band(bit.rshift(lparam, 29), 0x1) ~= 0
    local wasDown     = bit.band(bit.rshift(lparam, 30), 0x1) ~= 0
    local released    = bit.band(bit.rshift(lparam, 31), 0x1) ~= 0
    return repeatCount, scanCode, extended, altDown, wasDown, released
end

local function showKeyTypeTooltip(keyType)
    local tooltips = {
        KeyDown = "Triggers when the key is held down. (Repeats until the key is released)",
        KeyPressed = "Triggers when the key is just pressed down. (Does not repeat until the key is released and pressed again)."
    }
    imgui_funcs.CustomTooltip(tooltips[keyType] or "Unknown key type.")
end

local changeKey = {}
local function keyEditor(title, index, description)
    -- ui/widgets loads after this module in the entry sequence; bound on
    -- first render (a cache hit — this only runs long after load)
    getImGuiFontIcon = getImGuiFontIcon or require('autobind.ui.widgets').getImGuiFontIcon
    local keyBinds = Keybinds[index]

    if not keyBinds then
        Keybinds[index] = deepCopyCdata(DefaultKeybinds[index])
    end

    if not keyBinds.Keys then
        Keybinds[index].Keys = deepCopyCdata(DefaultKeybinds[index].Keys)
    end

    if not keyBinds.Types then
        Keybinds[index].Types = deepCopyCdata(DefaultKeybinds[index].Types)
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
            local buttonText = changeKey[index] and changeKey[index] == i and getImGuiFontIcon("KEYBOARD") or (key ~= 0 and vk.id_to_name(key) or getImGuiFontIcon("KEYBOARD"))
            local buttonSize = imgui_funcs.calcTextSize(buttonText) + keyEditorPadding

            imgui.AlignTextToFramePadding()
            if imgui.Button(buttonText .. '##' .. index .. i, buttonSize) then
                changeKey[index] = i
                safeThread("thread:keybinds:1", function()
                    while changeKey[index] == i do 
                        wait(0)
                        local keydown, result = getDownKeys(true)
                        if result then
                            keyBinds.Keys[i] = keydown
                            changeKey[index] = false
                        end
                    end
                    return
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

local keyEditors = {
    {label = "Accept", key = "Accept", description = "Accepts a vest from someone. (Options are in Bodyguard Tab)"},
    {label = "Offer", key = "Offer", description = "Offers a vest to someone. (Options are in Bodyguard Tab)"},
    {label = "Request Backup", key = "RequestBackup", description = "Types the backup command depending on what mode is detected"},
    {label = "Use Crack", key = "UseCrack", description = "Types /usecrack."},
    {label = "Use Pot", key = "UsePot", description = "Types /usepot."},
    {label = "Accept-Death", key = "AcceptDeath", description = "Types /acceptdeath."},
    {label = "Bike-Bind", key = "BikeBind", description = "Makes bikes/motorcycles/quads faster by holding the bind key while riding."},
    {label = "Frisk", key = "Frisk", description = "Frisks a player. (Options are in Autobind Tab)"},
    {label = "Take-Pills", key = "TakePills", description = "Types /takepills."},
    {label = "Reload Weapon", key = "ReloadWeapon", description = "Reloads your weapon."},
    {label = "First Aid", key = "FirstAid", description = "Types /faid."},
    {label = "Reconnect", key = "Reconnect", description = "Reconnects to the server."},
    {label = "Fast Map", key = "FastMap", description = "Opens the fast map."}
}

local function renderKeybinds()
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

-- Wiring points: features (createKeybinds), entry (setupLockerKeyFunctions/
-- resetLockerKeyFunctions/decodeKeyLParam/renderKeybinds), chat
-- (getKeybindKeys), lockers (keyEditor). keyFunctions, setLockerKeyFunctions
-- and showKeyTypeTooltip are internal-only.
M.createKeybinds = createKeybinds
M.setupLockerKeyFunctions = setupLockerKeyFunctions
M.resetLockerKeyFunctions = resetLockerKeyFunctions
M.getKeybindKeys = getKeybindKeys
M.decodeKeyLParam = decodeKeyLParam
M.keyEditor = keyEditor
M.renderKeybinds = renderKeybinds

return M
