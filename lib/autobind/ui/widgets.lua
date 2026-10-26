--[[
    autobind.ui.widgets - imgui widget helpers (getImGuiFontIcon,
    createFontMenuElement). ui.style top-requires this module; lockers and
    keybinds load earlier and bind it on first render.
]]

local M = { _VERSION = '0.2.2' }

-- render-path locals: these run per widget per frame
local imgui = require('akacross.mimgui')
local imgui_funcs = require('akacross.imgui_funcs')
local akui = require('akacross.ui')   -- the shared font picker; see fontCombo
local hudM = require('autobind.hud') -- createFont for HUD-element font rebuilds
local scaleM = require('autobind.ui.scale') -- Phase 2 inline sweep (scalar scaleM.f is non-allocating)

-- fAwesome5 icon table (the global `fa` is the same instance)
local fa = require('fAwesome5')

local iconCache = {}
local function getImGuiFontIcon(icon)
    local cached = iconCache[icon]
    if cached then return cached end
    cached = fa and fa["ICON_FA_" .. icon] or "?"
    iconCache[icon] = cached
    return cached
end

-- createFontMenuElement runs per HUD-element row per frame: ids are memoized
-- per title, option tables are constants, and colour buffers reconvert only
-- when the stored colour changes.
-- The size range hud.createFont builds; the clamp, tooltip and presets share it.
local FONT_SIZE_MIN, FONT_SIZE_MAX = 4, 72
local FONT_SIZE_HINT = ("Font size, {DCDC64}%d{STANDART} to {DCDC64}%d{STANDART}. Values outside that are clamped."):format(FONT_SIZE_MIN, FONT_SIZE_MAX)

local FONT_ALIGNMENTS = { "Left", "Center", "Right" }
local FONT_ALIGNMENTS_LOWER = { "left", "center", "right" }
local FONT_FLAG_NAMES = { "Bold", "Italics", "Border", "Shadow", "Underline", "Strikeout" }
local FONT_FLAG_KEYS = { "BOLD", "ITALICS", "BORDER", "SHADOW", "UNDERLINE", "STRIKEOUT" }

local fontMenuIds = {}
local function fontMenuIdsFor(title)
    local ids = fontMenuIds[title]
    if not ids then
        ids = {
            columns = title .. "_columns_row1",
            toggleOn = "On##" .. title .. "_toggle",
            toggleOff = "Off##" .. title .. "_toggle",
            align = "##align_" .. title,
            flags = "##flags_" .. title,
            font = "##font_" .. title,
            size = "##size_" .. title,
            sizeCustom = "Size##custom_size_" .. title,
            textColor = "##text_color_" .. title,
            valueColor = "##value_color_" .. title
        }
        fontMenuIds[title] = ids
    end
    return ids
end

local intLabels = {}
local function intLabel(n)
    local s = intLabels[n]
    if not s then
        s = tostring(n)
        intLabels[n] = s
    end
    return s
end

local colorEditBuffers = {}
local function colorEditBuffer(key, argb)
    local buf = colorEditBuffers[key]
    if not buf then
        buf = { value = nil, edit = new.float[3](0, 0, 0) }
        colorEditBuffers[key] = buf
    end
    if buf.value ~= argb then
        buf.value = argb
        local clr = colors.convertColor(argb, true, false, false)
        buf.edit[0], buf.edit[1], buf.edit[2] = clr.r, clr.g, clr.b
    end
    return buf.edit
end

local function createFontMenuElement(name, title, element, disableColor)
    if element.enable == nil then
        return
    end

    local ids = fontMenuIdsFor(title)

    imgui.PushStyleVarVec2(imgui.StyleVar.WindowPadding, fontMenuPadding)

    imgui.Columns(7, ids.columns, false)

    imgui.SetColumnWidth(0, fontMenuColumnWidths.toggle[0])
    imgui.SetColumnWidth(1, fontMenuColumnWidths.alignment[0])
    imgui.SetColumnWidth(2, fontMenuColumnWidths.flags[0])
    imgui.SetColumnWidth(3, fontMenuColumnWidths.fontName[0])
    imgui.SetColumnWidth(4, fontMenuColumnWidths.fontSize[0])
    imgui.SetColumnWidth(5, fontMenuColumnWidths.textColor[0])
    imgui.SetColumnWidth(6, fontMenuColumnWidths.valueColor[0])

    imgui.SetCursorPosX(imgui.GetCursorPosX() - scaleM.f(8))
    imgui.Checkbox(element.enable[0] and ids.toggleOn or ids.toggleOff, element.enable)
    imgui.NextColumn()

    imgui.PushItemWidth(scaleM.f(68))
    -- an unrecognised align (including empty) falls back to the default
    local align = _str(element.align)
    local currentAlignment = align == "center" and 2 or align == "right" and 3 or 1
    if imgui.BeginCombo(ids.align, FONT_ALIGNMENTS[currentAlignment]) then
        for i = 1, #FONT_ALIGNMENTS do
            if imgui.Selectable(FONT_ALIGNMENTS[i], currentAlignment == i) then
                setBuffer(element.align, FONT_ALIGNMENTS_LOWER[i])
            end
        end
        imgui.EndCombo()
    end
    imgui.PopItemWidth()
    imgui.NextColumn()

    imgui.PushItemWidth(scaleM.f(68))
    if imgui.BeginCombo(ids.flags, "Flags") then
        for i = 1, #FONT_FLAG_NAMES do
            imgui.PushStyleVarVec2(imgui.StyleVar.ItemSpacing, fontMenuItemSpacing)
            if imgui.Checkbox(FONT_FLAG_NAMES[i], element.flags[FONT_FLAG_KEYS[i]]) then
                hudM.createFont(name, element)
            end
            imgui.PopStyleVar()
        end
        imgui.EndCombo()
    end
    imgui.PopItemWidth()
    imgui.NextColumn()

    -- Families akacross.fonts can vouch for; the filter box still accepts
    -- others (see akacross.ui.fontCombo).
    local face = akui.fontCombo(ids.font, _str(element.font), scaleM.f(80))
    if face then
        setBuffer(element.font, face)
        hudM.createFont(name, element)
    end
    imgui.NextColumn()

    imgui.PushItemWidth(scaleM.f(40))
    if imgui.BeginCombo(ids.size, intLabel(element.size[0])) then
        -- clamped in place, so the field always shows the size in use
        imgui.PushItemWidth(imgui.GetWindowWidth() * 0.65)
        if imgui.InputInt(ids.sizeCustom, element.size, 1) then
            local size = element.size[0]
            if size < FONT_SIZE_MIN then size = FONT_SIZE_MIN end
            if size > FONT_SIZE_MAX then size = FONT_SIZE_MAX end
            element.size[0] = size
            hudM.createFont(name, element)
        end
        imgui.PopItemWidth()
        imgui_funcs.CustomTooltip(FONT_SIZE_HINT)

        imgui.SetCursorPosY(imgui.GetCursorPosY() + scaleM.f(2))
        imgui.Separator()
        imgui.SetCursorPosY(imgui.GetCursorPosY() + scaleM.f(5))
        for _, size in ipairs(commonSizes) do
            if imgui.Selectable(intLabel(size), element.size[0] == size) then
                element.size[0] = size
                hudM.createFont(name, element)
            end
        end

        imgui.EndCombo()
    end
    imgui.PopItemWidth()
    imgui.NextColumn()

    if not disableColor then
        imgui.BeginGroup()
        imgui.PushItemWidth(scaleM.f(95))
        local clrEdit1 = colorEditBuffer(ids.textColor, element.colors.text)
        if imgui.ColorEdit3(ids.textColor, clrEdit1, imgui.ColorEditFlags.NoInputs + imgui.ColorEditFlags.NoLabel) then
            element.colors.text = colors.joinARGB(0, clrEdit1[0], clrEdit1[1], clrEdit1[2], true)
        end
        imgui.PopItemWidth()
        imgui.SameLine(scaleM.f(25))
        imgui.Text("Text")
        imgui.EndGroup()
        imgui.NextColumn()

        imgui.BeginGroup()
        imgui.PushItemWidth(scaleM.f(95))
        local clrEdit2 = colorEditBuffer(ids.valueColor, element.colors.value)
        if imgui.ColorEdit3(ids.valueColor, clrEdit2, imgui.ColorEditFlags.NoInputs + imgui.ColorEditFlags.NoLabel) then
            element.colors.value = colors.joinARGB(0, clrEdit2[0], clrEdit2[1], clrEdit2[2], true)
        end
        imgui.PopItemWidth()
        imgui.SameLine(scaleM.f(25))
        imgui.Text("Value")
        imgui.EndGroup()
    end

    -- Reset on both paths: a disableColor row (FactionBadge) must not leave
    -- the window in the 7-column layout.
    imgui.Columns(1)
    imgui.PopStyleVar()
end

M.getImGuiFontIcon = getImGuiFontIcon
M.createFontMenuElement = createFontMenuElement
M.fa = fa -- the fAwesome5 instance (same one the entry's dep loop injects as _G.fa)

return M
