--[[
    autobind.ui.widgets — reusable imgui widget helpers split out of
    autobind.lua. Loaded with require() into the same Lua state.
    Globals (transitional). getImGuiFontIcon must be defined before
    ui.style's pivotTypes and the entry's skin-icon state initializers run
    (it is: this module is required before ui.style).
]]

local M = { _VERSION = '0.1.0' }

-- render-path locals: these run per widget per frame; global lookups there
-- are wasted work (same cached instances the dep loop injects into _G)
local imgui = require('mimgui')
local imgui_funcs = require('akacross.imgui_funcs')

-- fAwesome5 icon table: same cached instance the dependency loop later
-- injects as the global `fa`; set here so load-time icon lookups resolve.
fa = fa or require('fAwesome5')

local iconCache = {}
function getImGuiFontIcon(icon)
    local cached = iconCache[icon]
    if cached then return cached end
    cached = fa and fa["ICON_FA_" .. icon] or "?"
    iconCache[icon] = cached
    return cached
end

function createFontMenuElement(name, title, element, disableColor)
    if element.enable == nil then
        return
    end

    imgui.PushStyleVarVec2(imgui.StyleVar.WindowPadding, fontMenuPadding)

    imgui.Columns(7, title .. "_columns_row1", false)
    
    imgui.SetColumnWidth(0, fontMenuColumnWidths.toggle[0])
    imgui.SetColumnWidth(1, fontMenuColumnWidths.alignment[0])
    imgui.SetColumnWidth(2, fontMenuColumnWidths.flags[0])
    imgui.SetColumnWidth(3, fontMenuColumnWidths.fontName[0])
    imgui.SetColumnWidth(4, fontMenuColumnWidths.fontSize[0])
    imgui.SetColumnWidth(5, fontMenuColumnWidths.textColor[0])
    imgui.SetColumnWidth(6, fontMenuColumnWidths.valueColor[0])

    imgui.SetCursorPosX(imgui.GetCursorPosX() - 8)
    imgui.Checkbox(string.format("%s##%s_toggle", element.enable[0] and "On" or "Off", title), element.enable)
    imgui.NextColumn()

    imgui.PushItemWidth(68)
    local alignments = {"Left", "Center", "Right"}
    local currentAlignment = _str(element.align) == "left" and 1 or _str(element.align) == "center" and 2 or 3
    if imgui.BeginCombo("##align_" .. title, alignments[currentAlignment]) then
        for i = 1, #alignments do
            if imgui.Selectable(alignments[i], currentAlignment == i) then
                copy(element.align, alignments[i]:lower(), sizeof(element.align))
            end
        end
        imgui.EndCombo()
    end
    imgui.PopItemWidth()
    imgui.NextColumn()

    imgui.PushItemWidth(68)
    if imgui.BeginCombo("##flags_" .. title, "Flags") then
        local flagNames = {'Bold', 'Italics', 'Border', 'Shadow', 'Underline', 'Strikeout'}
        for _, flagName in ipairs(flagNames) do
            imgui.PushStyleVarVec2(imgui.StyleVar.ItemSpacing, fontMenuItemSpacing)
            if imgui.Checkbox(flagName, element.flags[flagName:upper()]) then
                createFont(name, element)
            end
            imgui.PopStyleVar()
        end
        imgui.EndCombo()
    end
    imgui.PopItemWidth()
    imgui.NextColumn()

    imgui.PushItemWidth(80)
    if imgui.InputText("##font_" .. title, element.font, sizeof(element.font), imgui.InputTextFlags.EnterReturnsTrue) then
        createFont(name, element)
    end
    imgui.PopItemWidth()
    imgui.NextColumn()

    imgui.PushItemWidth(40)
    if imgui.BeginCombo("##size_" .. title, tostring(element.size[0])) then
        imgui.PushItemWidth(imgui.GetWindowWidth() * 0.65)
        if imgui.InputInt("Size##custom_size_" .. title, element.size, 1) then
            if element.size[0] >= 4 and element.size[0] <= 72 then
                createFont(name, element)
            end
        end
        imgui.PopItemWidth()

        imgui.SetCursorPosY(imgui.GetCursorPosY() + 2)
        imgui.Separator()
        imgui.SetCursorPosY(imgui.GetCursorPosY() + 5)
        for _, size in ipairs(commonSizes) do
            if imgui.Selectable(tostring(size), element.size[0] == size) then
                element.size[0] = size
                createFont(name, element)
            end
        end
        
        imgui.EndCombo()
    end
    imgui.PopItemWidth()
    imgui.NextColumn()

    if not disableColor then
        imgui.BeginGroup()
        imgui.PushItemWidth(95)
        local clrText = colors.convertColor(element.colors.text, true, false, false)
        local clrEdit1 = new.float[3](clrText.r, clrText.g, clrText.b)
        if imgui.ColorEdit3("##text_color_" .. title, clrEdit1, imgui.ColorEditFlags.NoInputs + imgui.ColorEditFlags.NoLabel) then
            element.colors.text = colors.joinARGB(0, clrEdit1[0], clrEdit1[1], clrEdit1[2], true)
        end
        imgui.PopItemWidth()
        imgui.SameLine(25)
        imgui.Text("Text")
        imgui.EndGroup()
        imgui.NextColumn()

        imgui.BeginGroup()
        imgui.PushItemWidth(95)
        local clrValue = colors.convertColor(element.colors.value, true, false, false)
        local clrEdit2 = new.float[3](clrValue.r, clrValue.g, clrValue.b)
        if imgui.ColorEdit3("##value_color_" .. title, clrEdit2, imgui.ColorEditFlags.NoInputs + imgui.ColorEditFlags.NoLabel) then
            element.colors.value = colors.joinARGB(0, clrEdit2[0], clrEdit2[1], clrEdit2[2], true)
        end
        imgui.PopItemWidth()
        imgui.SameLine(25)
        imgui.Text("Value")
        imgui.EndGroup()

        imgui.Columns(1)
    end
    imgui.PopStyleVar()
end

M.getImGuiFontIcon = getImGuiFontIcon
M.createFontMenuElement = createFontMenuElement

return M
