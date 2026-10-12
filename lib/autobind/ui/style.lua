--[[
    autobind.ui.style - imgui theme/window-chrome helpers split out of
    autobind.lua. Loaded with require() into the same Lua state.
    0.3.0: THIS FILE NO LONGER CARRIES A THEME. akacross.style owns it, takes
    autobind's accent as an argument, and `apply_custom_style` is a one-line
    delegation kept only so the entry's call sites read unchanged. The pivot
    list and colour editor come from akacross.ui with no local fallback, and
    the dead setupWindowDraggingAndSize is gone (akacross.window places every
    window). What is left here is what is genuinely autobind's: the imguiRGBA
    palette, its window chrome, and undoColor.

    De-globalized: imguiRGBA and all helpers are module-local, exported on M
    (imguiRGBA is populated in place and never reassigned, so consumers may
    bind it by name). Style-state globals (noBackground, window color arrays,
    sideMenuButtons) still live in autobind.lua.
]]

local M = { _VERSION = '0.3.5' }  -- 0.3.5: the update button lights while the shared update window is open

local imgui = require('akacross.mimgui')
local imgui_funcs = require('akacross.imgui_funcs') -- render path: avoid per-call global lookups
local colors = require('akacross.colors')
local scaleM = require('autobind.ui.scale') -- resolution-aware UI scaling (leaf module; no cycle)
local getImGuiFontIcon = require('autobind.ui.widgets').getImGuiFontIcon -- cached (entry loads widgets first)
-- THE theme, and the shared pivot/colour-editor widgets. Hard requires: both
-- are in the entry's manifest, so a missing copy is a download+validate
-- failure named at startup rather than a silent fall back to a second
-- implementation that then drifts. That drift is what this version removes.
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

--[[
    The nine anchor points, from akacross.ui.

    This file used to soft-require that module and keep a byte-identical local
    list as a fallback, which meant two copies of the same nine vectors and two
    icon-lookup policies - and the shared one is the better of them: it falls
    back to '' where this one printed a literal "?", which is exactly what a
    codepoint with no glyph behind it already renders, so the deliberate one was
    indistinguishable from the failure.
]]
local pivotTypes = sharedUI.pivotTypes

--[[
    THE THEME IS akacross.style's, IN FULL.

    This was a second copy of it. The metrics were identical - the comment that
    used to sit here said so outright, "the metrics are akacross.style's, to the
    pixel" - and the colour table was the same structure with the same reasoning
    written out twice. The only thing keeping them apart was that the shared one
    hard-coded its purple while autobind's accent is a user setting.

    akacross.style 0.3.0 takes the accent as an argument, so there is nothing
    left for a copy to do. What the copy cost, meanwhile, was real: it had
    already drifted (SliderGrab and TextSelectedBg were still a leftover red
    from a default theme, on a purple window), and every section heading drawn
    by sharedStyleM.section came out in the shared purple while the frame around
    it wore the user's colour. One accent now reaches both.

    The name stays. The entry and three call sites bind `apply_custom_style`,
    and renaming a function whose body is one line buys nothing.
]]
--[[
    THE DIM HALF, DERIVED - because autobind's accent is a USER SETTING.

    akacross.style 0.5.0 takes two colours: the accent for the small live marks
    and a dim one for the big resting fills (tabs, headers, hovers, borders).
    The sibling mods pass a fixed pair. This one cannot: `main` is whatever the
    Colors tab is set to, and a fixed dim beside it would be a teal tab bar
    under a red accent the moment anyone moved the picker.

    So the dim is the SAME HUE at roughly half brightness. That is not inventing
    a colour the user did not pick - it is a shade of the one they did, and it
    is what the reference palette turns out to be: #3ACFDE -> #1C6E78 is a
    factor of 0.48 / 0.53 / 0.54 per channel. 0.52 reproduces it to within a
    couple of bits and holds for any hue.

    Alpha is carried over untouched: the picker owns it, and scaling it would
    make the window translucent as a side effect of a brightness change.
]]
local DIM_FACTOR = 0.52
local dimAccent = imgui.ImVec4(0, 0, 0, 1)

--[[
    SCROLLBARS, autobind's one metric override (0.3.3).

    The shared theme's 12px bar is sized for the sibling mods' short panels.
    autobind's windows are long scrolling lists - skins, names, lockers,
    keybinds - where the bar is dragged, not glanced at, and 12px (the Skins
    window even pushed it down to 8) was too thin a target. Set here, after
    apply(), so every autobind window gets the same width and the siblings keep
    theirs. Design px: scaleM grows it with the UI factor like every other metric.
]]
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

-- editColor lives in akacross.ui (see the pivot note above); the local copy it
-- used to keep here is gone.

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

-- comparePivots / findPivotIndex are akacross.ui's too.

--[[
    setupWindowDraggingAndSize was here. It is gone rather than left exported:
    akacross.window's Registry:_placeWindow has done this since the registry
    landed, nothing has called this copy since (the entry's own comment at the
    bind site said as much), and it reached for the `menu`, `mousePos` and
    `screenRes` globals to do it. A second placement path that nothing calls is
    the thing that forks the next time someone needs one.
]]

--[[
    The window title bar - akacross.style's now, with autobind supplying the
    parts that are its own: the accent, the close glyph, and the menu font.

    What was here positioned itself with SetCursorPos(0, 0) and sized itself to
    `Menu.size.x`, which assumes the cursor origin is the window's corner and the
    window width is the drawable width. Both hold only while WindowPadding is
    zero - which is exactly what autobind used to force on every menu window.
    Once the window got the theme's real padding, the bar inset itself at each
    end and left a strip of window background either side (6px at 1280x800,
    growing with the UI scale). The shared one takes its rect from
    GetWindowPos/GetWindowSize instead, so padding cannot reach it.

    It also drew its own child in the bar colour and then a close BUTTON in the
    same colour beside it; the two never quite matched and the join read as a
    seam. The shared bar is one filled rect with a transparent button on top.
]]
local TITLEBAR_CLOSE_ICON = getImGuiFontIcon("WINDOW_CLOSE")

local function customTitleBar(label, title)
    local Menu = menu[label]
    if not Menu then return end

    imgui.PushFont(fontData.medium.ptr)
    sharedStyleM.titleBar{
        title      = title,
        -- the SAME number akacross.window uses for this window's drag zone, so
        -- the bar you can grab and the bar you can see are the same rectangle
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
--[[
    editColor / comparePivots / findPivotIndex are re-exported straight from
    akacross.ui under their old names, so the ~30 call sites in ui/menus.lua and
    the entry read unchanged - the same compatibility shape autobind.ui.scale
    uses for akacross.scale. There is no local fallback behind them any more.

    `undoColor` stays local: it draws an UNDO button through autobind's own
    getImGuiFontIcon and compares against autobind's defaults, so it is this
    mod's widget rather than a shared one.
]]
M.editColor = sharedUI.editColor
M.undoColor = undoColor
M.comparePivots = sharedUI.comparePivots
M.findPivotIndex = sharedUI.findPivotIndex
M.customTitleBar = customTitleBar
M.updateButtonColor = updateButtonColor

return M
