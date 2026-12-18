-- AutoBind's cdata/config adapter for the shared on-screen text editor.
local M = { _VERSION = '0.2.4' }
local shared = require('akacross.element_editor')
local scaleM = require('akacross.scale')
local ffi = require('ffi')
local fa = require('fAwesome5')
local TITLES = {
    OfferedTo = 'Offered To', OfferedFrom = 'Offered From', PedsCount = 'Peds',
    AutoFind = 'Auto Find', LastBackup = 'Last Backup', FactionBadge = 'Badge',
}
local FLAGS = {
    {'BOLD', 'Bold'}, {'ITALICS', 'Italic'}, {'BORDER', 'Border'},
    {'SHADOW', 'Shadow'}, {'UNDERLINE', 'Underline'}, {'STRIKEOUT', 'Strike'},
}
-- Preserve AutoBind's existing codepage-to-UTF-8 conversion for menu text.
local function str(value) return _str(value) end
local function write(buf, value)
    ffi.fill(buf, ffi.sizeof(buf))
    ffi.copy(buf, value, math.min(#value, ffi.sizeof(buf) - 1))
end
local function fontSpec(c)
    local spec = str(c.font) .. ':' .. c.size[0]
    for _, f in ipairs(FLAGS) do spec = spec .. ':' .. tostring(c.flags[f[1]][0]) end
    return spec
end
local editor
function M.init(opts)
    local hud, boxes = opts.hud, {}
    -- items() runs every frame of an edit: each element keeps one table, refilled
    local byKey, items, kept, NO_COLORS = {}, {}, {}, {}
    local function keptFor(key)
        local s = kept[key]
        if s then return s end
        -- shown: hud draws a switched-off element's text in preview mode
        s = {key = key, label = TITLES[key] or key, shown = true, position = {}, box = {}, flags = {},
             colorList = {{key = 'text', label = 'Label'}, {key = 'value', label = 'Value'}}}
        for i, f in ipairs(FLAGS) do s.flags[i] = {key = f[1], label = f[2]} end
        kept[key] = s
        return s
    end
    editor = shared.new{
        items = function()
            hud.boxes(boxes)
            for k in pairs(byKey) do byKey[k] = nil end
            for _, b in ipairs(boxes) do byKey[b.key] = b end
            local n = 0
            for _, key in ipairs(hud.keys()) do
                local c, b = hud.config(key), byKey[key]
                if c then
                    local s = keptFor(key)
                    n = n + 1
                    items[n] = s
                    for i, f in ipairs(FLAGS) do s.flags[i].value = c.flags[f[1]][0] end
                    if key ~= 'FactionBadge' and c.colors then
                        s.colors = s.colorList
                        s.colorList[1].value, s.colorList[2].value = c.colors.text, c.colors.value
                    else
                        s.colors = NO_COLORS
                    end
                    s.text, s.enabled, s.size = b and b.text or '', c.enable[0], c.size[0]
                    s.position.x, s.position.y = c.pos.x, c.pos.y
                    s.bounds = b and s.box or nil
                    if b then s.box.left, s.box.top, s.box.width, s.box.height = b.left, b.top, b.w, b.h end
                    -- the conversion allocates: only when the text changes
                    local align, font = ffi.string(c.align), ffi.string(c.font)
                    if align ~= s.rawAlign then s.rawAlign, s.align = align, str(c.align) end
                    if font ~= s.rawFont then s.rawFont, s.font = font, str(c.font) end
                end
            end
            for i = n + 1, #items do items[i] = nil end
            return items
        end,
        setField = function(key, path, value)
            local c = hud.config(key)
            if not c then return end
            local before = fontSpec(c)
            if path == 'enabled' then c.enable[0] = value
            elseif path == 'align' or path == 'font' then write(c[path], value)
            elseif path == 'size' then c.size[0] = math.max(4, math.min(72, value))
            else
                local flag = path:match('^flags%.(.+)$')
                local color = path:match('^colors%.(.+)$')
                if flag and c.flags[flag] then c.flags[flag][0] = value
                elseif color and key ~= 'FactionBadge' and c.colors and c.colors[color] ~= nil then c.colors[color] = value end
            end
            if before ~= fontSpec(c) then hud.createFont(key, c) end
        end,
        setPosition = function(key, x, y)
            local c = hud.config(key)
            if c then c.pos.x, c.pos.y = x, y end
        end,
        reset = function(key)
            local c, d = hud.config(key), opts.defaults()[key]
            if not (c and d) then return end
            local before = fontSpec(c)
            c.enable[0], c.pos.x, c.pos.y = d.enable[0], d.pos.x, d.pos.y
            write(c.align, str(d.align)); write(c.font, str(d.font))
            c.size[0] = d.size[0]
            for _, f in ipairs(FLAGS) do c.flags[f[1]][0] = d.flags[f[1]][0] end
            if c.colors and d.colors then c.colors.text, c.colors.value = d.colors.text, d.colors.value end
            if before ~= fontSpec(c) then hud.createFont(key, c) end
        end,
        beginDrag = hud.beginDrag, moveDrag = hud.moveDrag, endDrag = hud.endDrag,
        settingsOpen = opts.settingsOpen, setSettingsOpen = opts.setSettingsOpen,
        -- only while the layout is edited, so a stray click can't move an element
        editWhen = opts.editWhen, accent = opts.accent, font = opts.font,
        scale = scaleM.f, icon = function(name) return fa['ICON_FA_' .. name] end, log = opts.log,
    }
    return M
end
-- The entry's dot-call API, one per line for the export audit in check.sh.
local function forward(name)
    return function(...) if editor then return editor[name](editor, ...) end end
end
M.open        = forward('open')
M.close       = forward('close')
M.editing     = forward('editing')
M.standalone  = forward('standalone')
M.selected    = forward('selected')
M.escapeArmed = forward('escapeArmed')
M.escape      = forward('escape')
M.render      = forward('render')
M.busyAt      = forward('busyAt')
return M
