local imgui_funcs = {}
imgui_funcs._VERSION = '0.1.7'
imgui_funcs.__index = imgui_funcs

local imgui = require("mimgui")

local tempOffset = imgui.ImVec2(0, 0)
local currentlyDragging = nil

local offset = imgui.ImVec2(0, 0)
local boxPos = imgui.ImVec2(0, 0)
local newBoxPos = imgui.ImVec2(0, 0)

function imgui_funcs.handleWindowDragging(menuId, pos, size, pivot, borderSize, mousePos, screenRes, dragging, titlebarHeight)
    if not dragging then
        return false, pos.x, pos.y
    end

    offset.x = size.x * pivot.x
    offset.y = size.y * pivot.y
    boxPos.x = pos.x - offset.x
    boxPos.y = pos.y - offset.y

    local inDragZone = mousePos.x >= boxPos.x and mousePos.x <= boxPos.x + size.x and
                       mousePos.y >= boxPos.y and mousePos.y <= boxPos.y + (titlebarHeight == -1 and size.y or titlebarHeight)

    if inDragZone then
        if imgui.IsMouseClicked(0) and not imgui.IsAnyItemHovered() then
            currentlyDragging = menuId
            tempOffset.x = mousePos.x - boxPos.x
            tempOffset.y = mousePos.y - boxPos.y
        end
    end

    if currentlyDragging == menuId then
        if imgui.IsMouseReleased(0) then
            tempOffset.x = 0
            tempOffset.y = 0
            currentlyDragging = nil
        else
            newBoxPos.x = mousePos.x - tempOffset.x
            newBoxPos.y = mousePos.y - tempOffset.y

            newBoxPos.x = math.max(borderSize / 2, math.min(newBoxPos.x, screenRes.x - size.x - borderSize / 2 + 0.5))
            newBoxPos.y = math.max(borderSize / 2, math.min(newBoxPos.y, screenRes.y - size.y - borderSize / 2 + 0.5))

            return true, newBoxPos.x + offset.x, newBoxPos.y + offset.y
        end
    end

    return false, pos.x, pos.y
end

function imgui_funcs.resetCurrentWindowDragging()
    currentlyDragging = nil
    tempOffset.x = 0
    tempOffset.y = 0
end

function imgui_funcs.calcTextSize(text)
    local processedText = text:gsub("{%x+}", "")
    return imgui.CalcTextSize(processedText)
end

function imgui_funcs.calculateWindowSize(lines, padding)
    local totalHeight = 0
    local maxWidth = 0
    local lineSpacing = imgui.GetTextLineHeightWithSpacing() - imgui.GetTextLineHeight()

    for _, text in ipairs(lines) do
        local textSize = imgui_funcs.calcTextSize(text)
        totalHeight = totalHeight + textSize.y + lineSpacing
        if textSize.x > maxWidth then
            maxWidth = textSize.x
        end
    end
    totalHeight = totalHeight - lineSpacing

    return maxWidth + padding.x * 2, totalHeight + padding.y * 2
end

function imgui_funcs.TextColoredRGB(text)
    local style = imgui.GetStyle()
    local colors = style.Colors
    local col = imgui.Col

    local function designText(text__)
        local pos = imgui.GetCursorPos()
        if sampGetChatDisplayMode() == 2 then
            for i = 1, 1 --[[Shadow degree]] do
                imgui.SetCursorPos(imgui.ImVec2(pos.x + i, pos.y))
                imgui.TextColored(imgui.ImVec4(0, 0, 0, 1), text__) -- shadow
                imgui.SetCursorPos(imgui.ImVec2(pos.x - i, pos.y))
                imgui.TextColored(imgui.ImVec4(0, 0, 0, 1), text__) -- shadow
                imgui.SetCursorPos(imgui.ImVec2(pos.x, pos.y + i))
                imgui.TextColored(imgui.ImVec4(0, 0, 0, 1), text__) -- shadow
                imgui.SetCursorPos(imgui.ImVec2(pos.x, pos.y - i))
                imgui.TextColored(imgui.ImVec4(0, 0, 0, 1), text__) -- shadow
            end
        end
        imgui.SetCursorPos(pos)
    end

    -- Ensure color codes are in the form of {RRGGBBAA}
    text = text:gsub('{(%x%x%x%x%x%x)}', '{%1FF}')

    local color = colors[col.Text]
    local start = 1
    local a, b = text:find('{........}', start)

    while a do
        local t = text:sub(start, a - 1)
        if #t > 0 then
            designText(t)
            imgui.TextColored(color, t)
            imgui.SameLine(nil, 0)
        end

        local clr = text:sub(a + 1, b - 1)
        if clr:upper() == 'STANDART' then
            color = colors[col.Text]
        else
            clr = tonumber(clr, 16)
            if clr then
                local r = bit.band(bit.rshift(clr, 24), 0xFF)
                local g = bit.band(bit.rshift(clr, 16), 0xFF)
                local b = bit.band(bit.rshift(clr, 8), 0xFF)
                local a = bit.band(clr, 0xFF)
                color = imgui.ImVec4(r / 255, g / 255, b / 255, a / 255)
            end
        end

        start = b + 1
        a, b = text:find('{........}', start)
    end

    imgui.NewLine()
    if #text >= start then
        imgui.SameLine(nil, 0)
        designText(text:sub(start))
        imgui.TextColored(color, text:sub(start))
    end
end

customSizeButton = imgui.ImVec2(0, 0)
function imgui_funcs.CustomButton(name, color, colorHovered, colorActive, textColor, size)
    local clr = imgui.Col
    imgui.PushStyleColor(clr.Button, color)
    imgui.PushStyleColor(clr.ButtonHovered, colorHovered)
    imgui.PushStyleColor(clr.ButtonActive, colorActive)
    imgui.PushStyleColor(clr.Text, textColor)
    if not size then 
        size = customSizeButton 
    end
    local result = imgui.Button(name, size)
    imgui.PopStyleColor(4)
    return result
end

tooltipPadding = imgui.ImVec2(8, 8)
function imgui_funcs.CustomTooltip(tooltip)
    if imgui.IsItemHovered() and tooltip then
        imgui.PushStyleVarVec2(imgui.StyleVar.WindowPadding, tooltipPadding)
        imgui.BeginTooltip()
        imgui_funcs.TextColoredRGB(tooltip)
        imgui.EndTooltip()
        imgui.PopStyleVar()
    end
end

function imgui_funcs.loadFontIcons(fileOrMemory, fontSize, min, max, fontdata)
    local config = imgui.ImFontConfig()
    config.MergeMode = true
    config.PixelSnapH = true
    local iconRanges = imgui.new.ImWchar[3](min, max, 0)
	if fileOrMemory then
		imgui.GetIO().Fonts:AddFontFromFileTTF(fontdata, fontSize, config, iconRanges)
	else
		imgui.GetIO().Fonts:AddFontFromMemoryCompressedBase85TTF(fontdata, fontSize, config, iconRanges)
	end
end

function imgui_funcs.AnimProgressBar(label, int, int2, duration, size, color, color2)
	-- (rewritten without `then;` empty statements — those are Lua 5.2-only
	-- syntax that happened to parse under MoonLoader's 5.2-compat LuaJIT)
	local function bringFloatTo(from, to, start_time, duration)
		local timer = os.clock() - start_time
		if timer >= 0.00 and timer <= duration then
			local count = timer / (duration / int2)
			return from + (count * (to - from) / int2), timer, false
		end
		return (timer > duration) and to or from, timer, true
	end
    if int > int2 then imgui.TextColored(imgui.ImVec4(1,0,0,0.7),'error func imgui_funcs.AnimProgressBar(*),int > 100') return end
    if IMGUI_ANIM_PROGRESS_BAR == nil then IMGUI_ANIM_PROGRESS_BAR = {} end
    if IMGUI_ANIM_PROGRESS_BAR ~= nil and IMGUI_ANIM_PROGRESS_BAR[label] == nil then
        IMGUI_ANIM_PROGRESS_BAR[label] = {int = (int or 0),clock = 0}
    end
    local mf = math.floor
    local p = IMGUI_ANIM_PROGRESS_BAR[label];
    if (p['int']) ~= (int) then
        if p.clock == 0 then p.clock = os.clock() end
        local d = {bringFloatTo(p.int,int,p.clock,(duration or 2.25))}
        if d[1] > int  then
            if ((d[1])-0.01) < (int) then p.clock = 0; p.int = mf(d[1]-0.01) end
        elseif d[1] < int then
            if ((d[1])+0.01) > (int) then p.clock = 0; p.int = mf(d[1]+0.01) end
        end
        p.int = d[1];
    end
	local clr = imgui.Col
    imgui.PushStyleColor(clr.Text, imgui.ImVec4(0,0,0,0))
    imgui.PushStyleColor(clr.FrameBg, color) -- background color progress bar
    imgui.PushStyleColor(clr.PlotHistogram, color2) -- fill color progress bar
    imgui.ProgressBar(p.int / int2,size or imgui.ImVec2(-1,15))
    imgui.PopStyleColor(3)
end

return imgui_funcs
