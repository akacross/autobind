--[[
    autobind.ui.style - autobind's imguiRGBA palette, window chrome and
    undoColor. The theme is akacross.style's (apply_custom_style passes it
    autobind's accent); pivots and the colour editor come from akacross.ui.
    imguiRGBA is filled in place and never reassigned, so consumers may bind it.
]]

local M = { _VERSION = '0.3.6' }

local imgui = require('akacross.mimgui')
local imgui_funcs = require('akacross.imgui_funcs') -- render path: avoid per-call global lookups
local colors = require('akacross.colors')
local scaleM = require('autobind.ui.scale') -- resolution-aware UI scaling (leaf module; no cycle)
local getImGuiFontIcon = require('autobind.ui.widgets').getImGuiFontIcon -- cached (entry loads widgets first)
-- Hard requires: both are in the entry's manifest.
local sharedStyleM = require('akacross.style')
local sharedUI = require('akacross.ui')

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

local pivotTypes = sharedUI.pivotTypes

-- The dim colour is the accent's hue at about half brightness, because the
-- accent is a user setting (reference #3ACFDE -> #1C6E78 is 0.48/0.53/0.54 per
-- channel). Alpha belongs to the picker and is left untouched.
local DIM_FACTOR = 0.52
local dimAccent = imgui.ImVec4(0, 0, 0, 1)

-- autobind's one metric override: its windows are long scrolling lists where
-- the bar is dragged. Design px, scaled by scaleM.
local SCROLLBAR_W = 16

local function apply_custom_style(color)
    if color then
        dimAccent.x = color.x * DIM_FACTOR
        dimAccent.y = color.y * DIM_FACTOR
        dimAccent.z = color.z * DIM_FACTOR
        dimAccent.w = color.w
        sharedStyleM.apply(color, dimAccent)
    else
        sharedStyleM.apply()
    end
    local style = imgui.GetStyle()
    style.ScrollbarSize = scaleM.f(SCROLLBAR_W)
    style.ScrollbarRounding = scaleM.f(SCROLLBAR_W / 2)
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

-- Title bar: akacross.style's, with autobind's accent, close glyph and menu font.
local TITLEBAR_CLOSE_ICON = getImGuiFontIcon("WINDOW_CLOSE")

local function customTitleBar(label, title)
    local Menu = menu[label]
    if not Menu then return end

    imgui.PushFont(fontData.medium.ptr)
    sharedStyleM.titleBar{
        title      = title,
        -- the same number akacross.window uses for the drag zone
        scaledHeight = Menu.titlebarHeight[0],
        color      = Windows.colors.titleBar,
        textColor  = Windows.colors.text,
        closeIcon  = TITLEBAR_CLOSE_ICON,
        onClose    = function() Menu.window[0] = false end,
    }
    imgui.PopFont()
end

local function updateButtonColor()
    local release = require('autobind.core').release
    local open = release and release.ui and release.ui.open[0]
    return open and Windows.colors.active or Windows.colors.mainAlt
end

M.imguiRGBA = imguiRGBA
M.pivotTypes = pivotTypes
M.apply_custom_style = apply_custom_style
-- editColor/comparePivots/findPivotIndex are akacross.ui's, re-exported under
-- the names ui/menus.lua and the entry call. undoColor stays local: it uses
-- autobind's icon font and defaults.
M.editColor = sharedUI.editColor
M.undoColor = undoColor
M.comparePivots = sharedUI.comparePivots
M.findPivotIndex = sharedUI.findPivotIndex
M.customTitleBar = customTitleBar
M.updateButtonColor = updateButtonColor

return M
