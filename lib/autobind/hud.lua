--[[
    autobind.hud — screen text elements (fonts, draw, drag) split out of
    autobind.lua. Loaded with require() into the same Lua state.

    De-globalized: element definitions and myFonts/dragState/flagValues are
    module-local. Consumers use the returned M table — the entry's
    onD3DPresent calls hudM.drawElements/hudM.dragElements, settings code
    calls hudM.createFonts, and ui/widgets calls hudM.createFont.
    elementDragged stays in the entry (it needs imgui's `new`, which doesn't
    exist at module load time).
]]

local M = { _VERSION = '0.2.1' }

local myFonts = {}
local dragState = {}
local flagValues = {
    BOLD = 0x1, 
    ITALICS = 0x2,
    BORDER = 0x4, 
    SHADOW = 0x8,
    UNDERLINE = 0x10,
    STRIKEOUT = 0x20
}

local pedCountOffset -- see PedsCount: 1 under real SAMPFUNCS+CLEO, else 0

local elements = {
    OfferedTo = {
        textFunc = function()
            local offeredTo = string.format("%s (%d)", _str(bodyguard.playerName):gsub("_", " "), bodyguard.playerId[0])
            local timeLeft = math.ceil(timers.Vest.timer - (os.clock() - timers.Vest.last))
            return string.format("{%06x}Offered To: {%06x}%s [%s] [%02d]", Elements.OfferedTo.colors.text, Elements.OfferedTo.colors.value, menu.Settings.window[0] and "Player_Name (ID)" or offeredTo, formatNumber(bodyguard.price[0]), (timeLeft > 0 and timeLeft or 0) or 0)
        end,
        isVisible = function()
            return (_str(bodyguard.playerName) and _str(bodyguard.playerName) ~= "" and bodyguard.playerId[0] and bodyguard.playerId[0] ~= -1) or menu.Settings.window[0]
        end
    },
    OfferedFrom = {
        textFunc = function()
            local offeredFrom = string.format("%s (%d)", _str(accepter.playerName):gsub("_", " "), accepter.playerId[0])
            return string.format("{%06x}Offered From: {%06x}%s [%s]", Elements.OfferedFrom.colors.text, Elements.OfferedFrom.colors.value, menu.Settings.window[0] and "Player_Name (ID)" or offeredFrom, formatNumber(accepter.price[0]))
        end,
        isVisible = function()
            return (_str(accepter.playerName) and _str(accepter.playerName) ~= "" and accepter.playerId[0] and accepter.playerId[0] ~= -1) or menu.Settings.window[0]
        end
    },
    PedsCount = {
        textFunc = function()
            -- With real SAMPFUNCS.asi + CLEO.asi the streamed count runs one
            -- high, so subtract 1; under SF.lua + RakLua it's already right.
            -- Detected via loaded modules: isSampfuncsLoaded() can't be used
            -- here because RakLua's compatibility shim fakes it to true.
            -- Computed on first draw (getModuleHandle isn't available to the
            -- plain-luajit smoke at module load).
            if not pedCountOffset then
                pedCountOffset = (getModuleHandle("SAMPFUNCS.asi") ~= 0 and getModuleHandle("CLEO.asi") ~= 0) and 1 or 0
            end
            local pedCount = sampGetPlayerCount(true) - pedCountOffset
            return string.format("{%06x}Peds: {%06x}%d", Elements.PedsCount.colors.text, Elements.PedsCount.colors.value, pedCount)
        end,
        isVisible = function()
            return true
        end
    },
    AutoFind = {
        textFunc = function()
            local playerName = string.format("%s (%d)", _str(autofind.playerName):gsub("_", " "), autofind.playerId[0])
            local timeLeft = math.ceil(timers.Find.timer - (os.clock() - timers.Find.last))
            local locationText = menu.Settings.window[0] and " [Location]" or (_str(autofind.location) == "" and "" or (" [" .. _str(autofind.location) .. "]"))
            return string.format("{%06x}Auto Find: {%06x}%s [%02d]%s", Elements.AutoFind.colors.text, Elements.AutoFind.colors.value, menu.Settings.window[0] and "Player_Name (ID)" or playerName, timeLeft < 0 and 0 or timeLeft, locationText)
        end,
        isVisible = function()
            return (_str(autofind.playerName) and _str(autofind.playerName) ~= "" and autofind.playerId[0] and autofind.playerId[0] ~= -1 and Settings.autoFind[0]) or menu.Settings.window[0]
        end
    },
    LastBackup = {
        textFunc = function()
            local lastBackup = string.format("%s (%d)", _str(backup.playerName):gsub("_", " "), backup.playerId[0])
            return string.format("{%06x}Last Backup: {%06x}%s [%s]", Elements.LastBackup.colors.text, Elements.LastBackup.colors.value, menu.Settings.window[0] and "Player_Name (ID)" or lastBackup, menu.Settings.window[0] and "Location" or _str(backup.location))
        end,
        isVisible = function()
            return (_str(backup.playerName) and _str(backup.playerName) ~= "" and backup.playerId[0] and backup.playerId[0] ~= -1) or menu.Settings.window[0]
        end
    },
    FactionBadge = {
        textFunc = function()
            local okId, playerId = sampGetPlayerIdByCharHandle(ped)
            if not okId then return "" end

            -- We are getting the local peds color not another players color should be safe
            local playerColor = colors.stripAlpha(sampGetPlayerColor(playerId))
            local badges = factions.badges[playerColor] or extraBadges[playerColor]

            -- If there is no match just return "No Badge"
            local displayBadges = badges and string.format("{%06x}%s", playerColor, badges) or "No Badge"
            return displayBadges
        end,
        isVisible = function()
            return (_str(Settings.mode) == "Faction" and true or false) or menu.Settings.window[0]
        end
    }
}

for name, element in pairs(elements) do
    dragState[name] = {dragging = false, offsetX = 0, offsetY = 0}
end

local function createFont(name, element)
    local flag_sum = 0

    for flagName, flagValue in pairs(flagValues) do
        if element.flags[flagName][0] then
            flag_sum = flag_sum + flagValue
        end
    end

    myFonts[name] = renderCreateFont(_str(element.font), element.size[0], flag_sum)
end

local function createFonts()
    for name, element in pairs(Elements) do
        createFont(name, element)
    end
end

local function getAlignment(type, width)
    local align = 0
    if type == "center" then
        align = width / 2
    elseif type == "right" then
        align = width
    end

    return align
end

-- Element text/visibility/width refresh at 4 Hz instead of per frame (UI
-- plan Phase C): every displayed value is an integer countdown, name or
-- count, and the old path ran string.format + a gsub + a native text
-- measurement per element per frame. Position is NOT cached (dragging
-- stays perfectly live).
local elementStateCache = {}
local function getElementState(key, value)
    local now = os.clock()
    local cached = elementStateCache[key]
    if not cached then
        cached = { stamp = -1 }
        elementStateCache[key] = cached
    end
    if now - cached.stamp > 0.25 then
        cached.stamp = now
        cached.visible = elements[key].isVisible()
        local font = myFonts[key]
        if cached.visible and font then
            local text = elements[key].textFunc()
            cached.text = text
            cached.width = renderGetFontDrawTextLength(font, removeHexBrackets(text))
            cached.height = renderGetFontDrawHeight(font)
        end
    end
    return cached
end

local function drawElements()
    for key, value in pairs(Elements) do
        if not value.enable[0] or not elements[key] then
            goto continue
        end

        local font = myFonts[key]
        if not font then
            goto continue
        end

        local state = getElementState(key, value)
        if not state.visible or not state.text then
            goto continue
        end

        local align = getAlignment(_str(value.align), state.width)
        renderFontDrawText(font, state.text, value.pos.x - align, value.pos.y, -1)

        ::continue::
    end
end

local function dragElements()
    if not isCursorActive() then return end

    for key, value in pairs(Elements) do
        if not value.enable[0] or not elements[key] then
            goto continue
        end

        local font = myFonts[key]
        if not font then
            goto continue
        end

        local state = getElementState(key, value)
        if not state.visible or not state.text then
            goto continue
        end

        local width = state.width
        local height = state.height
        local align = getAlignment(_str(value.align), width)

        local pos = value.pos

        if isKeyJustPressed(VK_LBUTTON) and not elementDragged[0] then
            if mousePos.x >= pos.x - align and mousePos.x <= (pos.x - align + width) and
               mousePos.y >= pos.y and mousePos.y <= (pos.y + height) then
                dragState[key].dragging = true
                dragState[key].offsetX = mousePos.x - (pos.x - align)
                dragState[key].offsetY = mousePos.y - pos.y
                elementDragged[0] = true
            else
                elementDragged[0] = false
            end
        end

        if dragState[key].dragging then
            local newX = mousePos.x - dragState[key].offsetX + align
            local newY = mousePos.y - dragState[key].offsetY

            local left = newX - align
            local top = newY
            local maxLeft = math.max(0, screenRes.x - width - 4)
            local maxTop = math.max(0, screenRes.y - height - 3)

            if left < 0 then left = 0 end
            if top < 0 then top = 0 end
            if left > maxLeft then left = maxLeft end
            if top > maxTop then top = maxTop end

            pos.x = left + align
            pos.y = top
        end

        if wasKeyReleased(VK_LBUTTON) then
            if dragState[key].dragging then
                dragState[key].dragging = false
                elementDragged[0] = false
            end
        end

        ::continue::
    end
end

-- Entry-facing wiring points; the elements table stays module-private.
M.createFont = createFont
M.createFonts = createFonts
M.getAlignment = getAlignment
M.drawElements = drawElements
M.dragElements = dragElements

return M
