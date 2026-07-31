--[[
    autobind.wanted - wanted-list subsystem split out of autobind.lua.
    Loaded with require() into the same Lua state as the main script.

    De-globalized: everything is module-local and the entry-facing surface
    is exported on M - chat calls updateWantedList/checkWantedList/
    clearWantedList, commands calls formatWantedString, features'
    functionsToRun captures createWantedCommand (all via their own
    wantedM/top-require bindings), and the entry uses wantedM.* for
    renderWanted/renderWantedMenu/clearWantedList/formatWantedString.
    Shared state (the lowercase `wanted` runtime table, the `Wanted`
    config, `timers`, `lockers`, UI color arrays) still lives in
    autobind.lua as globals.
]]

local M = { _VERSION = '0.2.0' }

-- scale is a leaf module (only requires mimgui), so unlike ui/widgets+ui/style
-- below it is safe to top-require here regardless of entry load order.
local scaleM = require('autobind.ui.scale')

-- forward declarations: formatWantedString calls both, defined below
local getEntryRemovalTitle, getEntryExpiryTime

-- ui/widgets + ui/style load after this module in the entry sequence, so
-- they can't be top-required here; bound on first use (a cache hit - the
-- format/render paths only run long after all modules are loaded)
local getImGuiFontIcon, pivotTypes, editColor, comparePivots, findPivotIndex
local function bindUiLibs()
    if not getImGuiFontIcon then
        local widgetsM = require('autobind.ui.widgets')
        local styleM = require('autobind.ui.style')
        getImGuiFontIcon = widgetsM.getImGuiFontIcon
        pivotTypes, editColor = styleM.pivotTypes, styleM.editColor
        comparePivots, findPivotIndex = styleM.comparePivots, styleM.findPivotIndex
    end
end

local function formatWantedString(entry, usePing, useStars)
    bindUiLibs()
    if entry.charges > 0 then
        -- entry.id is nil for unstreamed/disconnected suspects (never -1
        -- now); isValidPlayerId gates the native so a bad id can't reach
        -- the SA-MP pool (the HQ-dispatch crash class)
        local pingInfo = usePing and string.format(" (Ping: %d):", entry.demo and entry.ping or (isValidPlayerId(entry.id) and sampGetPlayerPing(entry.id) or 0)) or ""
        local chargeColor = entry.charges == 6 and Wanted.MostWantedColor or clr_LIGHTGREY
        local chargeInfo = useStars and
            string.rep(getImGuiFontIcon("STAR"), entry.charges) or
            string.format("%d outstanding %s.", entry.charges, entry.charges == 1 and "charge" or "charges")

        return string.format("%s (%d):%s {%06x}%s",
            entry.name,
            entry.id or -1,
            pingInfo,
            chargeColor, 
            chargeInfo
        )
    else
        local currentTime = entry.demo and 0 or os.clock()
        local timeRemaining = entry.timestamp + getEntryExpiryTime(entry) - currentTime + 1

        local entryId = not entry.disconnected and string.format(" (%d)", entry.id or -1) or ""
        return string.format("%s%s - %s (%ds)", entry.name, entryId, getEntryRemovalTitle(entry), timeRemaining)
    end
end

function getEntryRemovalTitle(entry) -- assigns the forward-declared local above
    for _, name in ipairs(wanted.wantedTypes) do
        if entry[name] then
            return name:upperFirst()
        end
    end
    return "Unknown"
end

function getEntryExpiryTime(entry) -- assigns the forward-declared local above
    for name, expiry in pairs(Wanted.Expiry) do
        if entry[name] then
            return expiry[0]
        end
    end
    return 10.0
end

local function clearWantedList()
    if Wanted.List and #Wanted.List > 0 then
        Wanted.List = {}
    end
end

local function createWantedEntry(name, id, charges, currentTime)
    return {
        name = name,
        id = id,
        charges = charges or 0,
        timestamp = currentTime or os.clock(),
        active = true,
        lawyerd = false,
        disconnected = false,
        processed = false,
        cleared = false,
        markedDeactivated = false,
        updated = true,
        demo = false
    }
end

local function updateEntry(entry, updates)
    for k, v in pairs(updates) do
        entry[k] = v
    end
    return entry
end

local function resetEntry(entry, currentTime)
    return updateEntry(entry, {
        active = false,
        lawyerd = false,
        disconnected = false,
        processed = false,
        cleared = false,
        charges = 0,
        timestamp = currentTime or os.clock(),
        markedDeactivated = true,
        updated = false,
        demo = false
    })
end

local function updateWantedList(updateId, updateType, playerName, playerId, playerCharges)
    local currentTime = os.clock()
    local found = false
    
    for _, entry in ipairs(Wanted.List) do
        if entry.name == playerName then
            entry.id = playerId
            
            if updateType == "add" and entry.charges < 6 then
                entry.charges = entry.charges + 1
            elseif updateType == "set" and entry.charges ~= playerCharges then
                entry.charges = playerCharges
            end
            
            updateEntry(entry, {
                timestamp = currentTime,
                active = true,
                lawyerd = false,
                disconnected = false,
                processed = false,
                cleared = false,
                markedDeactivated = false,
                updated = true,
                demo = false
            })
            
            found = true
            break
        end
    end
    
    if not found then
        local newEntry = createWantedEntry(playerName, playerId, playerCharges, currentTime)
        table.insert(Wanted.List, newEntry)
        
        table.sort(Wanted.List, function(a, b)
            return (a.id or -1) > (b.id or -1)
        end)
    end
end

local function checkWantedList(updateType, playerName, playerId)
    local currentTime = os.clock()
    
    for _, entry in ipairs(Wanted.List) do
        if updateType == "cleared" or updateType == "processed" then
            if entry.name == playerName then
                resetEntry(entry, currentTime)
                entry.processed = (updateType == "processed")
                entry.cleared = (updateType == "cleared")
                break
            end
        elseif updateType == "update" then
            if not entry.updated then
                if entry.active and not entry.markedDeactivated then
                    entry = resetEntry(entry, currentTime)

                    -- safeGetPlayerColor returns a default for a nil/invalid
                    -- id, so it never matches clr_ORANGE - unstreamed
                    -- suspects simply aren't flagged processed here
                    local playerColor = safeGetPlayerColor(entry.id)
                    if playerColor == clr_ORANGE then
                        entry.processed = true
                    end

                    if not isValidPlayerId(entry.id) then
                        entry.disconnected = true
                    end

                    entry.lawyerd = not (entry.processed or entry.cleared or entry.disconnected)
                elseif entry.active and entry.markedDeactivated then
                    entry.active = false
                end
            end
            if entry.active then
                entry.updated = false
            end
        end
    end
end

local function createWantedCommand()
    local currentTime = os.clock()

    for entryId = #Wanted.List, 1, -1 do
        local entry = Wanted.List[entryId]
        if entry then
            if not entry.updated then
                if not entry.active and entry.markedDeactivated then
                    if (currentTime - entry.timestamp >= getEntryExpiryTime(entry)) then
                        table.remove(Wanted.List, entryId)
                    elseif (currentTime - entry.timestamp <= -20) then
                        entry.timestamp = currentTime
                    end
                end
            end
        
            if (currentTime - entry.timestamp >= (getEntryExpiryTime(entry) + 15)) then
                entry.timestamp = currentTime
            end
        end
    end

    if PausedLength[0] >= 600 and PausedLength[0] ~= 0 then
        if PausedLength[0] >= currentTime - (timers.Pause.last + timers.Pause.timer) then
            notification.Notification("Wanted list cleared", string.format("You were paused for %s", formatTimeSeconds(PausedLength[0])), "success", 8.0)
            PausedLength[0] = 0
            clearWantedList()
            wanted.lastUpdate[0] = currentTime - Wanted.Timer[0] + 1
        end
    end

    if isLoadingObjects[0] then
        goto skipWantedCommand
    end

    if Wanted.Enabled[0] and Wanted.Timer[0] <= currentTime - wanted.lastUpdate[0] then
        if sampGetGamestate() ~= 3 then
            goto skipWantedTimer
        end

        if autoCapture[0] then
            goto skipWantedTimer
        end

        if (isPlayerAFK[0] or not isGameFocused[0]) and not isPlayerSpectating[0] then
            goto skipWantedTimer
        end

        if not wanted.lawyer[0] then
            goto skipWantedTimer
        end

        if checkTimer(timers.Muted) then
            goto skipWantedTimer
        end

        if (lockers.FactionLocker.isProcessing or lockers.FactionLocker.isBindActive) or 
           (lockers.BlackMarket.isProcessing or lockers.BlackMarket.isBindActive) then
            goto skipWantedTimer
        end

        sampSendChat("/wanted")
        wanted.lastUpdate[0] = currentTime

        ::skipWantedTimer::
    end

    ::skipWantedCommand::
end

local ExpiryDesc = {
    ["cleared"] = "Set the expiry time for cleared wanted entries.",
    ["disconnected"] = "Set the expiry time for disconnected players.",
    ["lawyerd"] = "Set the expiry time for lawyerd players.",
    ["processed"] = "Set the expiry time for processed wanted entries."
}

local function renderWanted()
    bindUiLibs()
    imgui.Checkbox('Show Wanted List', Wanted.Enabled)
    imgui_funcs.CustomTooltip("Enable wanted list and its on-screen window.")
    imgui.SameLine()
    if imgui.Button("Reset Defaults") then
        Wanted("reset")

        local wantedRefreshClrs = colors.convertColor(DefaultWanted.RefreshColor, true, false)
        wantedRefreshClr[0] = wantedRefreshClrs.r
        wantedRefreshClr[1] = wantedRefreshClrs.g
        wantedRefreshClr[2] = wantedRefreshClrs.b

        local wantedAFKClrs = colors.convertColor(DefaultWanted.AFKTextColor, true, false)
        wantedAFKClr[0] = wantedAFKClrs.r
        wantedAFKClr[1] = wantedAFKClrs.g
        wantedAFKClr[2] = wantedAFKClrs.b

        paddingWanted[0] = DefaultWanted.Padding.x
        paddingWanted[1] = DefaultWanted.Padding.y

        wantedBgAlpha[0] = DefaultWanted.BackgroundColor.w * 100
        wantedBorderAlpha[0] = DefaultWanted.BorderColor.w * 100

        local mostWantedClrs = colors.convertColor(DefaultWanted.MostWantedColor, true, false)
        mostWantedClr[0] = mostWantedClrs.r
        mostWantedClr[1] = mostWantedClrs.g
        mostWantedClr[2] = mostWantedClrs.b
    end
    imgui_funcs.CustomTooltip("Reset the window's appearance (colors, size, alignment) to defaults.")

    imgui.Text("Refresh Settings")
    imgui.Indent()
    imgui.Checkbox('Show Refresh', Wanted.ShowRefresh)
    imgui.SameLine()
    imgui_funcs.CustomTooltip("Show the colored checkmark in the wanted list.")
    if imgui.ColorEdit3('##Refresh Color Wanted', wantedRefreshClr, imgui.ColorEditFlags.NoInputs + imgui.ColorEditFlags.NoLabel) then
        Wanted.RefreshColor = colors.joinARGB(0, wantedRefreshClr[0], wantedRefreshClr[1], wantedRefreshClr[2], true)
    end
    imgui.SameLine()
    imgui.Text("Refresh Color")
    imgui_funcs.CustomTooltip("Set the color of the checkmark in the wanted list.")
    imgui.SameLine()
    imgui.PushItemWidth(scaleM.f(25))
    imgui.DragFloat('Refresh Rate', Wanted.Timer, 1, 8, 15, "%.f")
    imgui_funcs.CustomTooltip("Set how often the wanted command is sent.")
    imgui.PopItemWidth()
    imgui.Unindent()

    imgui.BeginGroup()
    imgui.Text("Expiry Times")
    imgui.SameLine(imgui.GetCursorPosX() + 60)
    imgui.PushFont(fontData.small.ptr)
    imgui.Text("(seconds)")
    imgui.EndGroup()
    --imgui_funcs.CustomTooltip("Set the expiry times for each wanted level.")
    imgui.PopFont()
    imgui.Indent()
    imgui.PushItemWidth(scaleM.f(25))
    for name, expiry in pairs(Wanted.Expiry) do
        if DefaultWanted.Expiry[name] then
            imgui.DragFloat(name:upperFirst() .. "##" .. name, expiry, 1, 5, 60, "%.f")
            imgui.SameLine()
            imgui_funcs.CustomTooltip(ExpiryDesc[name] or "Set the expiry time for " .. name .. " wanted entries.")
        end
    end
    imgui.PopItemWidth()
    imgui.NewLine()
    imgui.Unindent()

    imgui.PushItemWidth(scaleM.f(20))
    imgui.Text("Appearance")
    imgui.Indent()
    imgui.DragFloat('Border Size', Wanted.BorderSize, 1, 1, 5, "%.f")
    imgui_funcs.CustomTooltip("Set the border window size of the wanted list.")
    imgui.PopItemWidth()

    imgui.SameLine()
    imgui.PushItemWidth(scaleM.f(20))
    imgui.DragFloat('Rounding', Wanted.Rounding, 1, 0, 10, "%.f")
    imgui_funcs.CustomTooltip("Set the rounding of the wanted list window.")
    imgui.PopItemWidth()

    imgui.SameLine()
    imgui.PushItemWidth(scaleM.f(35))
    if imgui.DragFloat2('Padding', paddingWanted, 0.1, 1, 10, "%.1f") then
        Wanted.Padding.x = paddingWanted[0]
        Wanted.Padding.y = paddingWanted[1]
    end
    imgui_funcs.CustomTooltip("Set the padding of the wanted list window.")
    imgui.PopItemWidth()

    imgui.SameLine()
    imgui.PushItemWidth(scaleM.f(125))
    if imgui.BeginCombo("Align", findPivotIndex(Wanted.Pivot)) then
        for i = 1, #pivotTypes do
            local pivot = pivotTypes[i]
            if imgui.Selectable(pivot.name .. " " .. pivot.icon, comparePivots(Wanted.Pivot, pivot.value)) then
                Wanted.Pivot.x = pivot.value.x
                Wanted.Pivot.y = pivot.value.y
            end
        end
        imgui.EndCombo()
    end
    imgui_funcs.CustomTooltip("Set the alignment of the wanted list window.")
    imgui.PopItemWidth()

    imgui.Checkbox("Show Ping", Wanted.Ping)
    imgui_funcs.CustomTooltip("Set to show the ping indicator in the wanted list.")
    imgui.SameLine()
    imgui.Checkbox("Show Stars", Wanted.Stars)
    imgui_funcs.CustomTooltip("Set whether to show stars as wanted levels or plain text.")
    imgui.SameLine()
    imgui.Checkbox('Show AFK', Wanted.ShowAFK)
    imgui_funcs.CustomTooltip("Replaces the wanted level text with an AFK message.")
    imgui.SameLine()
    if imgui.ColorEdit3('##AFK Text Color Wanted', wantedAFKClr, imgui.ColorEditFlags.NoInputs + imgui.ColorEditFlags.NoLabel) then
        Wanted.AFKTextColor = colors.joinARGB(0, wantedAFKClr[0], wantedAFKClr[1], wantedAFKClr[2], true)
    end
    imgui.SameLine()
    imgui.Text("AFK Text Color")
    imgui_funcs.CustomTooltip("Set the color of the AFK message in the wanted list.")

    imgui.Unindent()

    imgui.Text("Colors")
    imgui.Indent()

    -- Background
    imgui.Checkbox(string.format('%s##WantedBackground', Wanted.ShowBackground[0] and "On" or "Off"), Wanted.ShowBackground)
    imgui_funcs.CustomTooltip("Show the background window of the wanted list.")
    imgui.SameLine()
    if editColor('##Wanted Background Color Editor', wantedBgClr, Wanted.BackgroundColor, "Background", true) then
        wantedBgAlpha[0] = wantedBgClr[3] * 100
    end
    imgui_funcs.CustomTooltip("Set the background color of the wanted list.")
    imgui.SameLine()
    imgui.PushItemWidth(scaleM.f(70))
    if imgui.SliderFloat('##Background Alpha', wantedBgAlpha, 0, 100, "Alpha: %.0f%%") then
        wantedBgClr[3] = wantedBgAlpha[0] / 100
        Wanted.BackgroundColor.w = wantedBgClr[3]
    end
    imgui_funcs.CustomTooltip("Set the background alpha of the wanted list.")
    imgui.PopItemWidth()

    -- Border
    imgui.Checkbox(string.format('%s##WantedBorder', Wanted.ShowBorder[0] and "On" or "Off"), Wanted.ShowBorder)
    imgui_funcs.CustomTooltip("Show the border window of the wanted list.")
    imgui.SameLine()
    if editColor('##Wanted Border Color Editor', wantedBorderClr, Wanted.BorderColor, "Border", true) then
        wantedBorderAlpha[0] = wantedBorderClr[3] * 100
    end
    imgui_funcs.CustomTooltip("Set the border color of the wanted list.")
    imgui.SameLine()
    imgui.PushItemWidth(scaleM.f(70))
    if imgui.SliderFloat('##Border Alpha', wantedBorderAlpha, 0, 100, "Alpha: %.0f%%") then
        wantedBorderClr[3] = wantedBorderAlpha[0] / 100
        Wanted.BorderColor.w = wantedBorderClr[3]
    end
    imgui_funcs.CustomTooltip("Set the border alpha of the wanted list.")
    imgui.PopItemWidth()

    -- Most Wanted Color
    if imgui.ColorEdit3('##Most Wanted Color Wanted', mostWantedClr, imgui.ColorEditFlags.NoInputs + imgui.ColorEditFlags.NoLabel) then
        Wanted.MostWantedColor = colors.joinARGB(0, mostWantedClr[0], mostWantedClr[1], mostWantedClr[2], true)
    end
    imgui.SameLine()
    imgui.Text("Most Wanted Color")
    imgui_funcs.CustomTooltip("Set the color of the most wanted player in the wanted list.")

    imgui.Unindent()

    imgui.SetCursorPosX(wantedPreviewPos.x + wantedPreviewPos.y - scaleM.f(40))
    imgui.SetCursorPosY(wantedPreviewPos.y - scaleM.f(23))
    imgui.Checkbox(string.format('%s##WantedPreview', "Preview " .. (Wanted.ShowPreview[0] and "On" or "Off")), Wanted.ShowPreview)
    imgui_funcs.CustomTooltip("Show a preview of the wanted list window.")

    if Wanted.ShowPreview[0] then
        imgui.SameLine()
        imgui.PushFont(fontData.small.ptr)
        imgui.PushStyleColor(imgui.Col.ChildBg, Wanted.ShowBackground[0] and Wanted.BackgroundColor or noBackground)
        imgui.PushStyleColor(imgui.Col.Border, Wanted.ShowBorder[0] and Wanted.BorderColor or noBackground)
        imgui.PushStyleVarFloat(imgui.StyleVar.ChildBorderSize, Wanted.BorderSize[0])
        imgui.PushStyleVarFloat(imgui.StyleVar.ChildRounding, Wanted.Rounding[0])
        imgui.PushStyleVarVec2(imgui.StyleVar.WindowPadding, Wanted.Padding)

        imgui.SetCursorPos(wantedPreviewPos)
        if imgui.BeginChild("##prewviewwanted", wantedPreviewSize, true) then
            for _, wanted in pairs(displayWanted) do
                local formattedWanted = formatWantedString(wanted, Wanted.Ping[0], Wanted.Stars[0])
                imgui_funcs.TextColoredRGB(formattedWanted)
            end

            if Wanted.ShowRefresh[0] then
                imgui.PushFont(fontData.xsmall.ptr)
                local icon = string.format("{%06x}%s", Wanted.RefreshColor, getImGuiFontIcon("CHECK"))
                imgui.SetCursorPosX(imgui.GetWindowWidth() - imgui_funcs.calcTextSize(icon).x * 1.5 - Wanted.BorderSize[0] / 2)
                imgui.SetCursorPosY(imgui_funcs.calcTextSize(icon).y / 2 + Wanted.BorderSize[0] / 2)
                imgui_funcs.TextColoredRGB(icon)
                imgui.PopFont()
            end
        end
        imgui.EndChild()

        imgui.PopStyleVar(3)
        imgui.PopStyleColor(2)
        imgui.PopFont()
    end
end

local function renderWantedMenu(textLines)
    bindUiLibs()
    if (not isPlayerAFK[0] or not Wanted.ShowAFK[0]) or isPlayerSpectating[0] then
        local lineHeight = imgui.GetTextLineHeightWithSpacing()
        local totalTextHeight = #textLines * lineHeight
        local startY = (menu.Wanted.size.y - totalTextHeight) / 2
        for i, text in ipairs(textLines) do
            local textSize = imgui_funcs.calcTextSize(text)
            imgui.SetCursorPosX((menu.Wanted.size.x - textSize.x) / 2)
            imgui.SetCursorPosY((startY + (i - 1) * lineHeight) + 1)
            imgui_funcs.TextColoredRGB(text)
        end
    else
        local afkText = string.format("{%06x}You are AFK.", Wanted.AFKTextColor)
        local textSize = imgui_funcs.calcTextSize(afkText)
        imgui.SetCursorPosX((menu.Wanted.size.x - textSize.x) / 2)
        imgui.SetCursorPosY((menu.Wanted.size.y - textSize.y) / 2.2)
        imgui_funcs.TextColoredRGB(afkText)
    end

    if Wanted.ShowRefresh[0] then
        local timeRemaining = Wanted.Timer[0] - (os.clock() - wanted.lastUpdate[0])
        if timeRemaining >= (Wanted.Timer[0] - 1) and timeRemaining <= Wanted.Timer[0] + 1 then
            local icon = string.format("{%06x}%s", Wanted.RefreshColor, getImGuiFontIcon("CHECK"))
            local iconSize = imgui_funcs.calcTextSize(icon)
            imgui.SetCursorPosX(menu.Wanted.size.x - iconSize.x - (Wanted.BorderSize[0] * 0.25 - 2))
            imgui.SetCursorPosY((iconSize.y - Wanted.BorderSize[0]) / 2)
            imgui.PushFont(fontData.xsmall.ptr)
            imgui_funcs.TextColoredRGB(icon)
            imgui.PopFont()
        end
    end    
end

-- Only the entry-facing wiring points are mirrored here; the entry helpers
-- (createWantedEntry, updateEntry, resetEntry, getEntryRemovalTitle,
-- getEntryExpiryTime) are internal and will become module-local in the
-- de-globalization pass.
M.formatWantedString = formatWantedString
M.clearWantedList = clearWantedList
M.updateWantedList = updateWantedList
M.checkWantedList = checkWantedList
M.createWantedCommand = createWantedCommand
M.renderWanted = renderWanted
M.renderWantedMenu = renderWantedMenu

return M
