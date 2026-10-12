-- AutoBind's cdata/config adapter for the shared on-screen text editor.
local M = { _VERSION = '0.2.2' }  -- 0.2.2: items are `shown` (autobind.hud draws switched-off text while editing); 0.2.1: edits in place while the layout is edited (opts.editWhen), not while the settings window is open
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
    editor = shared.new{
        items = function()
            hud.boxes(boxes)
            local byKey, items = {}, {}
            for _, b in ipairs(boxes) do byKey[b.key] = b end
            for _, key in ipairs(hud.keys()) do
                local c, b = hud.config(key), byKey[key]
                if c then
                    local flags, colors = {}, {}
                    for _, f in ipairs(FLAGS) do
                        flags[#flags + 1] = {key = f[1], label = f[2], value = c.flags[f[1]][0]}
                    end
                    if key ~= 'FactionBadge' and c.colors then
                        colors = {{key = 'text', label = 'Label', value = c.colors.text},
                                  {key = 'value', label = 'Value', value = c.colors.value}}
                    end
                    items[#items + 1] = {
                        key = key, label = TITLES[key] or key, text = b and b.text or '',
                        -- shown: autobind.hud draws a switched-off element's
                        -- text too while the editor is up (preview mode)
                        enabled = c.enable[0], shown = true, position = {x = c.pos.x, y = c.pos.y},
                        bounds = b and {left = b.left, top = b.top, width = b.w, height = b.h},
                        align = str(c.align), font = str(c.font), size = c.size[0], flags = flags, colors = colors,
                    }
                end
            end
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
        -- in place while the layout is edited (akacross.window), not whenever
        -- the settings window is open: a stray click must not shove an element
        editWhen = opts.editWhen, accent = opts.accent, font = opts.font,
        scale = scaleM.f, icon = function(name) return fa['ICON_FA_' .. name] end, log = opts.log,
    }
    return M
end
-- Keep the entry's existing dot-call API, including its registered callbacks.
-- Spelled out one per line so the export audit in check.sh can see them.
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
return M
