--[[
    autobind.keybinds - keybind dispatch and editor UI split out of autobind.lua.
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
    the entry's own require - safe: lockers has no eager global reads at
    load; entry still calls its .init(core) afterwards). Named lockersM
    because `lockers` is the entry's runtime state table.
]]

local lockersM = require('autobind.lockers')

local M = { _VERSION = '0.3.2' }

local scaleM = require('autobind.ui.scale') -- leaf module: safe to top-require regardless of entry load order

-- ui/widgets loads after this module in the entry sequence, so it can't be
-- top-required here; keyEditor assigns this on first render (a cache hit)
local getImGuiFontIcon

-- autobind.vest also loads after this module; the Accept/Offer keyFunctions
-- resolve it on first press (a cache hit - binds fire long after load)
local vestM
local function vest()
    vestM = vestM or require('autobind.vest')
    return vestM
end

-- leaf, so this is a cache hit by the time any bind can fire).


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
        local keyName = shortenKeyName(vk.id_to_name(key))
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
-- sorted list is cached and refreshed at most once a second - bind edits in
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

-- ui/style loads after this module; imguiRGBA (ImVec4 palette) is bound on first
-- render, a cache hit. Card colours + rounding derive from it, once.
local imguiRGBA
local kbCardBg, kbCardRounding, kbCol

-- Scaled sizes for the modern keybind "card". scaleM.v2 allocates, so these are
-- built once and rebuilt on UI-scale change (never per frame). Card height is
-- content-fit (computed per bind), so only its width is a constant here.
local kbCardWidth, kbKeycapSize, kbModeSize, kbRemoveSize, kbAddSize, kbPillSize, kbGhostSize
local kbCardPad, kbInnerSpacing, kbSepGap, kbCardScratch
local kbKeycapH, kbKeycapPadX, kbKeycapScratch
local function rebuildKeybindCardSizes()
    kbCardWidth    = scaleM.f(163)
    kbKeycapSize   = scaleM.v2(46, 20)   -- ghost / minimum keycap size
    kbKeycapH      = scaleM.f(20)
    kbKeycapPadX   = scaleM.f(14)        -- text padding so real keycaps grow to fit long names
    kbModeSize     = scaleM.v2(46, 20)
    kbRemoveSize   = scaleM.v2(20, 20)
    kbAddSize      = scaleM.v2(22, 20)
    kbPillSize     = scaleM.v2(40, 20)
    kbGhostSize    = scaleM.v2(46 + 46 + 20 + 8, 20) -- keycap + mode + remove + gaps: a full row
    kbCardPad      = scaleM.v2(7, 6)
    kbInnerSpacing = scaleM.v2(4, 4)
    kbSepGap       = scaleM.f(7)
    kbCardRounding = scaleM.f(6)
end
rebuildKeybindCardSizes()
scaleM.onRebuild(rebuildKeybindCardSizes)

-- Bind the ImVec4 palette + build the per-element colour sets once (base,
-- hover, active, text) - passed straight to imgui_funcs.CustomButton.
local function ensureKeybindColors()
    if kbCol then return end
    -- autofps cyan #3ACFDE, the accent the whole family opens on; 0.6/0.8 are
    -- the resting and hot alphas the purple pair used. Built HERE rather than
    -- at file scope: this module deliberately does not top-require mimgui, so
    -- `imgui` is a global that only exists once the entry has published it.
    local ACCENT_CHIP     = imgui.ImVec4(0x3A / 255, 0xCF / 255, 0xDE / 255, 0.6)
    local ACCENT_CHIP_HOT = imgui.ImVec4(0x3A / 255, 0xCF / 255, 0xDE / 255, 0.8)
    imguiRGBA = imguiRGBA or require('autobind.ui.style').imguiRGBA
    kbCardBg = imgui.ImVec4(1, 1, 1, 0.045) -- faint raised panel over the dark window
    kbCol = {
        on     = {imguiRGBA["REALGREEN"], imguiRGBA["GREEN"],    imguiRGBA["REALGREEN"], imguiRGBA["WHITE"]},
        off    = {imguiRGBA["DARKGREY"],  imguiRGBA["ALTRED"],   imguiRGBA["RED"],       imguiRGBA["LIGHTGREY"]},
        keycap = {imguiRGBA["DARKGREY"],  imguiRGBA["ALTRED"],   imguiRGBA["RED"],       imguiRGBA["WHITE"]},
        rebind = {imguiRGBA["YELLOW"],    imguiRGBA["ORANGE"],   imguiRGBA["ORANGE"],    imguiRGBA["BLACK"]},
        --[[
            hold/tap are a PAIR: the trigger type of the chord's last key, and
            they have to read as two different things at a glance. That is why
            both are fixed colours rather than following the accent picker -
            same as on/off (green/red) and rebind (yellow) above.

            The hold chip was TWPURPLE, which was autobind's accent before the
            shared theme moved to cyan - so it was the one control left wearing
            the old colour, sitting purple in a cyan window. It is the family
            accent now, at the alphas the purple carried; tap keeps its orange,
            so the pair is still one glance apart.

            Built here rather than pulled from imguiRGBA because that table is
            a chat/RP palette and has no cyan in it, and adding a UI accent to
            a chat palette every other mod also loads is not where this belongs.
        ]]
        hold   = {ACCENT_CHIP, ACCENT_CHIP_HOT, ACCENT_CHIP_HOT, imguiRGBA["WHITE"]},
        tap    = {imguiRGBA["ORANGE"],    imguiRGBA["RED"],      imguiRGBA["RED"],       imguiRGBA["BLACK"]},
        remove = {imguiRGBA["DARKGREY"],  imguiRGBA["REALRED"],  imguiRGBA["RED"],       imguiRGBA["WHITE"]},
        add    = {imguiRGBA["DARKGREY"],  imguiRGBA["ALTRED"],   imguiRGBA["RED"],       imguiRGBA["LIGHTGREY"]},
        ghost  = {imgui.ImVec4(1,1,1,0.04), imgui.ImVec4(1,1,1,0.11), imgui.ImVec4(1,1,1,0.16), imguiRGBA["GREY"]},
    }
end

local function cbtn(set, label, size)
    return imgui_funcs.CustomButton(label, set[1], set[2], set[3], set[4], size)
end

local KB_MAX_KEYS = 3

-- One key row height (frame + inner spacing); used for the card height.
local function kbRowHeight()
    return imgui.GetFrameHeight() + kbInnerSpacing.y
end

-- Card height. Cards always show KB_MAX_KEYS slots (real keys + ghost slots), so
-- every vertical card is the same height; a horizontal card is a single strip
-- (name + keys on one row).
local function keyEditorHeight(horizontal)
    local rowH = kbRowHeight()
    if horizontal then
        return kbCardPad.y * 2 + rowH + kbInnerSpacing.y
    end
    -- + one inner spacing of slack so the 3rd slot never overflows into a scrollbar
    return kbCardPad.y * 2 + rowH + kbSepGap + rowH * KB_MAX_KEYS + kbInnerSpacing.y
end

-- Begin capturing the next keypress into slot `slot` of this bind.
local function beginRebind(index, keyBinds, slot)
    changeKey[index] = slot
    safeThread("thread:keybinds:1", function()
        while changeKey[index] == slot do
            wait(0)
            local keydown, result = getDownKeys(true)
            if result then
                keyBinds.Keys[slot] = keydown
                changeKey[index] = false
            end
        end
        return
    end)
end

-- Append an empty slot and immediately start capturing a key for it.
local function addKeyAndRebind(index, keyBinds)
    table.insert(keyBinds.Keys, 0)
    if type(keyBinds.Types) ~= "table" then
        keyBinds.Types = {keyBinds.Types or "KeyDown"}
    end
    table.insert(keyBinds.Types, "KeyDown")
    beginRebind(index, keyBinds, #keyBinds.Keys)
end

-- A filled key slot: keycap (click to rebind) + Hold/Tap toggle + remove.
-- Returns true if the key was removed this frame (caller stops the loop).
local function renderKeySlot(index, i, keyBinds)
    local key = keyBinds.Keys[i]
    local rebinding = changeKey[index] == i
    local capText = rebinding and (getImGuiFontIcon("KEYBOARD") .. " ..")
        or (key ~= 0 and shortenKeyName(vk.id_to_name(key)) or getImGuiFontIcon("KEYBOARD"))
    -- keycap grows to fit long names (e.g. "Left Button") so the text never clips
    kbKeycapScratch = kbKeycapScratch or imgui.ImVec2(0, 0)
    kbKeycapScratch.x = math.max(kbKeycapSize.x, imgui_funcs.calcTextSize(capText).x + kbKeycapPadX)
    kbKeycapScratch.y = kbKeycapH
    if cbtn(rebinding and kbCol.rebind or kbCol.keycap, capText .. "##k" .. index .. i, kbKeycapScratch) then
        beginRebind(index, keyBinds, i)
    end
    imgui_funcs.CustomTooltip(rebinding and "Press any key to bind it..." or "Click to rebind this key.")

    imgui.SameLine()
    local currentType = keyBinds.Types
    if type(currentType) == "table" then
        currentType = currentType[i] or "KeyDown"
    elseif type(currentType) ~= "string" then
        currentType = "KeyDown"
    end
    local isTap = currentType == "KeyPressed"
    if cbtn(isTap and kbCol.tap or kbCol.hold, (isTap and "Tap" or "Hold") .. "##mode" .. index .. i, kbModeSize) then
        if type(keyBinds.Types) ~= "table" then
            keyBinds.Types = {keyBinds.Types or "KeyDown"}
        end
        keyBinds.Types[i] = isTap and "KeyDown" or "KeyPressed"
    end
    showKeyTypeTooltip(currentType)

    imgui.SameLine()
    local removed = false
    if cbtn(kbCol.remove, getImGuiFontIcon("TIMES") .. "##rm" .. index .. i, kbRemoveSize) then
        table.remove(keyBinds.Keys, i)
        if type(keyBinds.Types) == "table" then
            table.remove(keyBinds.Types, i)
        end
        removed = true
    end
    imgui_funcs.CustomTooltip("Remove this key.")
    return removed
end

-- An empty "ghost" slot: a faint placeholder that keeps every card a constant
-- KB_MAX_KEYS tall. Clicking it appends a key and captures at once. Vertical
-- ghosts fill the whole key-row width; horizontal ones are keycap-sized inline.
local function renderGhostSlot(index, i, keyBinds, horizontal)
    if cbtn(kbCol.ghost, getImGuiFontIcon("PLUS") .. "##ghost" .. index .. i,
            horizontal and kbKeycapSize or kbGhostSize) then
        addKeyAndRebind(index, keyBinds)
    end
    imgui_funcs.CustomTooltip("Empty slot - click to add a key (max 3).")
end

-- Modern keybind editor card. opts = { width = <px>, horizontal = <bool> }.
--  * vertical (default): enable pill + name header, then KB_MAX_KEYS stacked
--    slots (filled keys, then faint ghost slots). Used in the Keybinds window.
--  * horizontal: name row over a single strip of slots - fills wide space, used
--    for the kit keybind in the lockers menu.
-- Same widget in both places, per the shared-editor design.
local function keyEditor(title, index, description, opts)
    opts = opts or {}
    local horizontal = opts.horizontal
    -- ui/widgets loads after this module in the entry sequence; bound on
    -- first render (a cache hit - this only runs long after load)
    getImGuiFontIcon = getImGuiFontIcon or require('autobind.ui.widgets').getImGuiFontIcon
    ensureKeybindColors()

    local keyBinds = Keybinds[index]
    if not keyBinds then
        Keybinds[index] = deepCopyCdata(DefaultKeybinds[index])
        keyBinds = Keybinds[index]
    end
    if not keyBinds then return end -- unknown bind with no default: nothing to draw
    if not keyBinds.Keys then
        keyBinds.Keys = deepCopyCdata(DefaultKeybinds[index].Keys)
    end
    if not keyBinds.Types then
        keyBinds.Types = deepCopyCdata(DefaultKeybinds[index].Types)
    end

    kbCardScratch = kbCardScratch or imgui.ImVec2(0, 0)
    kbCardScratch.x = opts.width or kbCardWidth
    kbCardScratch.y = keyEditorHeight(horizontal)

    imgui.PushStyleColor(imgui.Col.ChildBg, kbCardBg)
    imgui.PushStyleVarFloat(imgui.StyleVar.ChildRounding, kbCardRounding)
    imgui.PushStyleVarVec2(imgui.StyleVar.WindowPadding, kbCardPad)
    imgui.PushStyleVarVec2(imgui.StyleVar.ItemSpacing, kbInnerSpacing)
    imgui.BeginChild("##kbcard_" .. index, kbCardScratch, true, imgui.WindowFlags.NoScrollbar)

    -- Header: enable pill + name.
    local on = keyBinds.Toggle[0]
    if cbtn(on and kbCol.on or kbCol.off, (on and "ON" or "OFF") .. "##tgl" .. index, kbPillSize) then
        keyBinds.Toggle[0] = not keyBinds.Toggle[0]
    end
    imgui_funcs.CustomTooltip(on and "Enabled - click to disable this keybind." or "Disabled - click to enable this keybind.")

    imgui.SameLine()
    imgui.AlignTextToFramePadding()
    imgui.Text(title)
    if description then
        imgui_funcs.CustomTooltip(description)
    end

    if not horizontal then
        imgui.Separator()
    end

    -- KB_MAX_KEYS slots: filled keys first, ghost placeholders after. Horizontal
    -- keeps everything on the header row (name then keys); vertical stacks them.
    local nKeys = #keyBinds.Keys
    for i = 1, KB_MAX_KEYS do
        if horizontal then
            imgui.SameLine(0, i == 1 and kbInnerSpacing.x * 3 or kbInnerSpacing.x * 2)
        end
        if i <= nKeys then
            if renderKeySlot(index, i, keyBinds) then break end -- array shifted
        else
            renderGhostSlot(index, i, keyBinds, horizontal)
        end
    end

    imgui.EndChild()
    imgui.PopStyleVar(3)
    imgui.PopStyleColor(1)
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
}

local function renderKeybinds()
    local cols = keybindColumns[0]
    local gapX, gapY = scaleM.f(8), scaleM.f(8)
    local rightPad = scaleM.f(10)
    local startPos = imgui.GetCursorPos()
    local y = startPos.y

    -- Cards fill the panel width evenly (less a right margin), so the grid never
    -- runs into the window edge however wide the UI is scaled.
    local cardW = (imgui.GetContentRegionAvail().x - rightPad - gapX * (cols - 1)) / cols
    -- Every card shows all 3 slots (ghosts fill the empties), so the whole grid
    -- is a uniform height - one measurement drives every row.
    local rowH = keyEditorHeight(false)

    local i = 1
    while i <= #keyEditors do
        for c = 0, cols - 1 do
            local editor = keyEditors[i + c]
            if editor then
                imgui.SetCursorPosX(startPos.x + c * (cardW + gapX))
                imgui.SetCursorPosY(y)
                keyEditor(editor.label, editor.key, editor.description, {width = cardW})
            end
        end

        y = y + rowH + gapY
        i = i + cols
    end

    -- reserve the grid's height so the child scrolls to the last row
    imgui.SetCursorPosY(y)
    imgui.NewLine()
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
