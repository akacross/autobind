--[[
    autobind.ui.style - imgui theme/window-chrome helpers split out of
    autobind.lua. Loaded with require() into the same Lua state.
    De-globalized: imguiRGBA/pivotTypes and all helpers are module-local,
    exported on M (both tables are populated in place and never reassigned,
    so consumers may bind them by name). Style-state globals (noBackground,
    window color arrays, sideMenuButtons) still live in autobind.lua.
]]

local M = { _VERSION = '0.2.1' }

local imgui = require('mimgui')
local imgui_funcs = require('akacross.imgui_funcs') -- render path: avoid per-call global lookups
local colors = require('akacross.colors')
local scaleM = require('autobind.ui.scale') -- resolution-aware UI scaling (leaf module; no cycle)
local getImGuiFontIcon = require('autobind.ui.widgets').getImGuiFontIcon -- cached (entry loads widgets first); pivotTypes icons resolve at load

local imguiRGBA = {}
for name, color in pairs(colors.list()) do
    local clrs = colors.convertColor(color, true, true, false)

    if name == "REALRED" or 
       name == "REALGREEN" or
       name == "RED" or
       name == "GREEN" or
       name == "FADE5" or
       name == "DARKGREY" or
       name == "YELLOW" or
       name == "ORANGE" or
       name == "ARES" or
       name == "TWPURPLE" then
        clrs.a = 0.8
    else
        clrs.a = 1.0
    end

    if name == "GREEN" then
        imguiRGBA["GREEN2"] = imgui.ImVec4(clrs.r, clrs.g, clrs.b, 0.5)
    end

    if name == "TWPURPLE" then
        imguiRGBA["TWPURPLEALT"] = imgui.ImVec4(clrs.r, clrs.g, clrs.b, 0.6)
        imguiRGBA["TWPURPLEALT2"] = imgui.ImVec4(clrs.r, clrs.g, clrs.b, 0.5)
        imguiRGBA["TWPURPLEALT3"] = imgui.ImVec4(clrs.r, clrs.g, clrs.b, 0.4)
    end

    if name == "REALGREEN" then
        imguiRGBA["REALGREEN2"] = imgui.ImVec4(clrs.r, clrs.g, clrs.b, 0.5)
        imguiRGBA["REALGREEN3"] = imgui.ImVec4(clrs.r, clrs.g, clrs.b, 0.4)
    end

    imguiRGBA[name] = imgui.ImVec4(clrs.r, clrs.g, clrs.b, clrs.a)
end

local pivotTypes = {
    {name = "Top-Left", value = imgui.ImVec2(0.0, 0.0), icon = getImGuiFontIcon("ARROW_LEFT")},
    {name = "Top-Center", value = imgui.ImVec2(0.5, 0.0), icon = getImGuiFontIcon("ARROW_UP")},
    {name = "Top-Right", value = imgui.ImVec2(1.0, 0.0), icon = getImGuiFontIcon("ARROW_RIGHT")},
    {name = "Center-Left", value = imgui.ImVec2(0.0, 0.5), icon = getImGuiFontIcon("ARROW_LEFT")},
    {name = "Center", value = imgui.ImVec2(0.5, 0.5), icon = getImGuiFontIcon("SQUARE")},
    {name = "Center-Right", value = imgui.ImVec2(1.0, 0.5), icon = getImGuiFontIcon("ARROW_RIGHT")},
    {name = "Bottom-Left", value = imgui.ImVec2(0.0, 1.0), icon = getImGuiFontIcon("ARROW_LEFT")},
    {name = "Bottom-Center", value = imgui.ImVec2(0.5, 1.0), icon = getImGuiFontIcon("ARROW_DOWN")},
    {name = "Bottom-Right", value = imgui.ImVec2(1.0, 1.0), icon = getImGuiFontIcon("ARROW_RIGHT")}
}

local function apply_custom_style(color)
    imgui.SwitchContext()
    local ImVec4 = imgui.ImVec4
    local ImVec2 = imgui.ImVec2
    local style = imgui.GetStyle()
    -- Pixel metrics scale with resolution (scale.* == identity at 1080p);
    -- alignment fractions (0.5), rounding of 0, Alpha and quality tolerances
    -- are unitless and stay as-is. scale.v2 allocates, but this runs only at
    -- init + on color change, never per frame.
	style.WindowRounding = 0
    style.WindowBorderSize = scaleM.f(1)
	style.WindowPadding = scaleM.v2(8, 8)
	style.WindowTitleAlign = ImVec2(0.5, 0.5)
	style.FrameRounding = 0
	style.ItemSpacing = scaleM.v2(8, 4)
	style.ScrollbarSize = scaleM.f(10)
	style.ScrollbarRounding = scaleM.f(3)
	style.GrabMinSize = scaleM.f(10)
	style.GrabRounding = 0
	style.Alpha = 1
	style.FramePadding = scaleM.v2(4, 3)
	style.ItemInnerSpacing = scaleM.v2(4, 4)
	style.TouchExtraPadding = ImVec2(0, 0)
	style.IndentSpacing = scaleM.f(21)
	style.ColumnsMinSpacing = scaleM.f(6)
	style.ButtonTextAlign = ImVec2(0.5, 0.5)
	style.DisplayWindowPadding = scaleM.v2(22, 22)
	style.DisplaySafeAreaPadding = ImVec2(0, 0)
	style.AntiAliasedLines = true
	style.CurveTessellationTol = 1.25
    local colors = style.Colors
    local clr = imgui.Col
    colors[clr.FrameBg]                = ImVec4(color.x, color.y, color.z, 0.7)
	colors[clr.FrameBgHovered]         = ImVec4(color.x, color.y, color.z, 0.4)
	colors[clr.FrameBgActive]          = ImVec4(color.x, color.y, color.z, 0.9)
	colors[clr.TitleBg]                = ImVec4(color.x, color.y, color.z, 1.0)
	colors[clr.TitleBgActive]          = ImVec4(color.x, color.y, color.z, 1.0)
	colors[clr.TitleBgCollapsed]       = ImVec4(color.x, color.y, color.z, 0.79)
    colors[clr.CheckMark]              = ImVec4(color.x + 0.13, color.y + 0.13, color.z + 0.13, 1.00)
    colors[clr.SliderGrab]             = ImVec4(0.88, 0.26, 0.24, 1.00)
    colors[clr.SliderGrabActive]       = ImVec4(0.98, 0.26, 0.26, 1.00)
    colors[clr.Button]                 = ImVec4(color.x, color.y, color.z, 0.8)
	colors[clr.ButtonHovered]          = ImVec4(color.x, color.y, color.z, 0.63)
	colors[clr.ButtonActive]           = ImVec4(color.x, color.y, color.z, 1.0)
	colors[clr.Header]                 = ImVec4(color.x, color.y, color.z, 0.6)
	colors[clr.HeaderHovered]          = ImVec4(color.x, color.y, color.z, 0.43)
	colors[clr.HeaderActive]           = ImVec4(color.x, color.y, color.z, 0.8)
    colors[clr.Separator]              = colors[clr.Border]
    colors[clr.SeparatorHovered]       = ImVec4(0.75, 0.10, 0.10, 0.78)
    colors[clr.SeparatorActive]        = ImVec4(0.75, 0.10, 0.10, 1.00)
    colors[clr.ResizeGrip]             = ImVec4(color.x, color.y, color.z, 0.8)
	colors[clr.ResizeGripHovered]      = ImVec4(color.x, color.y, color.z, 0.63)
	colors[clr.ResizeGripActive]       = ImVec4(color.x, color.y, color.z, 1.0)
    colors[clr.TextSelectedBg]         = ImVec4(0.98, 0.26, 0.26, 0.35)
    colors[clr.Text]                   = ImVec4(1.00, 1.00, 1.00, 1.00)
    colors[clr.TextDisabled]           = ImVec4(0.50, 0.50, 0.50, 1.00)
    colors[clr.WindowBg]               = ImVec4(0.06, 0.06, 0.06, 0.98)
    colors[clr.PopupBg]                = ImVec4(0.08, 0.08, 0.08, 0.94)
    colors[clr.Border]                 = ImVec4(color.x, color.y, color.z, 1.0)
    colors[clr.BorderShadow]           = ImVec4(0.00, 0.00, 0.00, 0.00)
    colors[clr.MenuBarBg]              = ImVec4(0.14, 0.14, 0.14, 1.00)
    colors[clr.ScrollbarBg]            = ImVec4(0.02, 0.02, 0.02, 0.53)
    colors[clr.ScrollbarGrab]          = ImVec4(color.x, color.y, color.z, 0.8)
    colors[clr.ScrollbarGrabHovered]   = ImVec4(0.41, 0.41, 0.41, 1.00)
    colors[clr.ScrollbarGrabActive]    = ImVec4(0.51, 0.51, 0.51, 1.00)
    colors[clr.PlotLines]              = ImVec4(0.61, 0.61, 0.61, 1.00)
    colors[clr.PlotLinesHovered]       = ImVec4(1.00, 0.43, 0.35, 1.00)
    colors[clr.PlotHistogram]          = ImVec4(0.90, 0.70, 0.00, 1.00)
    colors[clr.PlotHistogramHovered]   = ImVec4(1.00, 0.60, 0.00, 1.00)
end

local function editColor(label, color, colorVec, displayLabel, useAlpha)
    local result = false
    color[0] = colorVec.x
    color[1] = colorVec.y
    color[2] = colorVec.z
    if useAlpha then
        color[3] = colorVec.w
    end
    if imgui[useAlpha and "ColorEdit4" or "ColorEdit3"](label .. displayLabel, color, imgui.ColorEditFlags.NoInputs + imgui.ColorEditFlags.NoLabel + (useAlpha and imgui.ColorEditFlags.AlphaBar or 0)) then
        colorVec.x = color[0]
        colorVec.y = color[1]
        colorVec.z = color[2]
        if useAlpha then
            colorVec.w = color[3]
        end
        result = true
    end
    imgui.SameLine()
    imgui.Text(displayLabel)
    return result
end

local function undoColor(colorVec, defaultColorVec, label, useAlpha)
    if colorVec.x ~= defaultColorVec.x or 
        colorVec.y ~= defaultColorVec.y or 
        colorVec.z ~= defaultColorVec.z or 
        (useAlpha and colorVec.w ~= defaultColorVec.w) then
        imgui.SameLine()
        if imgui.Button(getImGuiFontIcon("UNDO") .. "##" .. label) then
            colorVec.x = defaultColorVec.x
            colorVec.y = defaultColorVec.y
            colorVec.z = defaultColorVec.z
            if useAlpha then
                colorVec.w = defaultColorVec.w
            end
        end
    end
end

-- needCursor() used to live here: it answered "does any open window want the
-- cursor" for the entry's hand-rolled HideCursor math. akacross.cursor now owns
-- that decision (and factors in the game-state guards this never did), so the
-- predicate is gone rather than left around to drift. Ask cursorM.count(...)
-- or cursorM.cursorWanted() instead.

local function comparePivots(pivot1, pivot2)
    return pivot1.x == pivot2.x and pivot1.y == pivot2.y
end

local function findPivotIndex(pivot)
    for i, p in ipairs(pivotTypes) do
        if comparePivots(p.value, pivot) then
            return p.name .. " " .. p.icon
        end
    end
    return "Unknown"
end

local function setupWindowDraggingAndSize(label)
    local Menu = menu[label]
    if not Menu then return end
    local result, posX, posY = imgui_funcs.handleWindowDragging(label, Menu.pos, Menu.size, Menu.pivot, Menu.borderSize[0], mousePos, screenRes, Menu.dragging[0], Menu.titlebarHeight[0])
    if result then
        Menu.pos.x = posX
        Menu.pos.y = posY
    end
    imgui.SetNextWindowPos(Menu.pos, imgui.Cond.Always, Menu.pivot)
    imgui.SetNextWindowSize(Menu.size, imgui.Cond.Always)
end

-- runs per (non-overlay) window per frame: ids memoized, the close icon is
-- a constant (widgets loads before this module, so the icon resolves at
-- load), and the child size reuses one scratch vector (UI plan Phase D)
local titleBarIds = {}
local titleChildSize = imgui.ImVec2(0, scaleM.i(30)) -- .y matches the scaled per-window titlebarHeight
local TITLEBAR_CLOSE_ICON = getImGuiFontIcon("WINDOW_CLOSE")

local function customTitleBar(label, title)
    local Menu = menu[label]
    if not Menu then return end

    local childId = titleBarIds[label]
    if not childId then
        childId = "##titlebar_" .. label
        titleBarIds[label] = childId
    end

    imgui.SetCursorPos(titleMainPos)
    imgui.PushStyleColor(imgui.Col.ChildBg, Windows.colors.titleBar)
    -- font must be pushed BEFORE BeginChild: ImGui 1.92 snapshots stack
    -- sizes at Begin* and complains at End* if they changed within the
    -- scope (push-inside/pop-outside ran fine on 1.72, warns every frame
    -- now). The font stays active through the close button below.
    imgui.PushFont(fontData.medium.ptr)
    titleChildSize.x = Menu.size.x - titleCloseBtnSize.x
    titleChildSize.y = Menu.titlebarHeight[0] -- tracks the scaled titlebar height (live on UI-scale change)
    imgui.BeginChild(childId, titleChildSize, false)

    imgui.SetCursorPos(titleTextPos)
    imgui_funcs.TextColoredRGB(title)

    imgui.EndChild()
    imgui.PopStyleColor()

    imgui.SetCursorPosX(Menu.size.x - titleCloseBtnSize.x)
    imgui.SetCursorPosY(0)
    if imgui_funcs.CustomButton(TITLEBAR_CLOSE_ICON, Windows.colors.titleBar, Windows.colors.hovered, Windows.colors.active, Windows.colors.text, titleCloseBtnSize) then
        Menu.window[0] = false
    end
    imgui.PopFont()
    imgui.PushFont(fontData.small.ptr)
    imgui_funcs.CustomTooltip("Close (ESC)")
    imgui.PopFont()
end

local function updateButtonColor()
    return menu.Confirm.update[0] and Windows.colors.active or Windows.colors.mainAlt
end

M.imguiRGBA = imguiRGBA
M.pivotTypes = pivotTypes
M.apply_custom_style = apply_custom_style
M.editColor = editColor
M.undoColor = undoColor
M.comparePivots = comparePivots
M.findPivotIndex = findPivotIndex
M.setupWindowDraggingAndSize = setupWindowDraggingAndSize
M.customTitleBar = customTitleBar
M.updateButtonColor = updateButtonColor

return M
