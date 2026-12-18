--[[
    autobind.hud - the draggable screen-text elements (fonts, draw, drag).
    The entry's onD3DPresent calls drawElements/dragElements, settings code
    createFonts, ui/widgets createFont.

    Fonts are refcounted and deduped through akacross.draw (a widget firing
    per keystroke never leaks a font; elements on the same spec share one).
    The overlay host draws the text with mimgui; without the host nothing is
    drawn. Text, visibility, width and alignment refresh on a 250 ms tick; the
    width is re-measured only when the text changes; position is never
    cached (dragging stays live). Dragging is one slot, hit-tested in reverse
    draw order (the element on top is the one grabbed). Each element's
    text/visibility call is pcall'd: a raising element goes quiet, logged
    once every 5 s (docs/CRASH_ANALYSIS.md #6).

    init() is optional: everything falls back to the entry's globals, so a
    newer hud.lua works under an older autobind.lua.
]]

local M = { _VERSION = '0.10.1', _COMPAT = '0.7.0' }

local render = require('akacross.render')   -- flags, plain, alignFactor
local drawM = require('akacross.draw')
local badgesM = require('akacross.badges')   -- the colour -> badge map every badge drawer shares
local rpM = require('akacross.rp')           -- which server's map (cached: the entry set it up)
local overlayClient = require('akacross.overlay_client')
local overlay

--[[
    The badge claim: FactionBadge, badge.lua and hud's Badge row all draw the
    player's faction badge, arbitrated by akacross.claims. autobind claims
    only while FactionBadge is enabled, at a NEGATIVE priority - a tie breaks
    on script name ascending, so at 0 autobind would beat `badge` on the
    letter A:

        hud      priority  10   the HUD that draws everything else
        badge    priority   0   the dedicated mod
        autobind priority -10   the copy the other two were extracted from

    Soft-required: without claims everything resolves to owned.
]]
local BADGE_CLAIM = 'badge.render'
local injected = {}
local elementsConfig

-- The entry's claim set (akacross.claims, priority -10 for the whole script).
local claimSet

--- Do we own the badge? True until the set exists, and when claims cannot be read.
local function ownsBadge()
    if not claimSet then return true end
    return claimSet:owns(BADGE_CLAIM)
end

--- The entry hands its claim set over once it is made.
function M.useClaims(set) claimSet = set end

--- Claim badge.render while FactionBadge is on, release it while off (the
--- registry is written only on a change).
function M.syncBadgeClaim()
    if not claimSet then return false end
    local cfg = elementsConfig()
    local badge = type(cfg) == 'table' and cfg.FactionBadge
    claimSet:want(BADGE_CLAIM, badge and badge.enable and badge.enable[0])
    return true
end

-- ---------------------------------------------------------------------------
-- Wiring
-- ---------------------------------------------------------------------------
-- init{elements =, screenRes =, mousePos =, log =}, all optional: anything
-- omitted resolves from _G at use time. hides = true: the entry calls
-- hideElements() on every present it does not draw, so unchanged elements
-- can stand on the overlay host without a call per frame.
function M.init(opts)
    if type(opts) ~= 'table' then return M end
    injected.elements = opts.elements or injected.elements
    injected.screenRes = opts.screenRes or injected.screenRes
    injected.mousePos = opts.mousePos or injected.mousePos
    injected.log = opts.log or injected.log
    injected.editing = opts.editing or injected.editing
    injected.hides = opts.hides or injected.hides
    if injected.hides and overlay and overlay.sticky then overlay:sticky(true) end
    return M
end


elementsConfig = function() return injected.elements or Elements end
local function screenVec() return injected.screenRes or screenRes end
local function mouseVec() return injected.mousePos or mousePos end

-- menu.Settings.window[0]: the settings window doubles as the element editor,
-- so every element shows placeholder text while it is open. Read once per pass.
local function previewMode()
    -- the on-screen editor can be open without the settings window
    if injected.editing and injected.editing() then return true end
    local m = menu
    if type(m) ~= 'table' then return false end
    local settings = m.Settings
    return (settings and settings.window and settings.window[0]) and true or false
end

-- Rate-limited, so a native that raises every tick cannot fill the log.
local LOG_INTERVAL = 5.0
local function report(slot, err, now)
    if now - slot.errStamp < LOG_INTERVAL then return end
    slot.errStamp = now
    local log = injected.log or debugMessage
    if type(log) == 'function' then
        pcall(log, ('element %s failed: %s'):format(slot.key, tostring(err)), true, true)
    end
end

-- ---------------------------------------------------------------------------
-- The elements
-- ---------------------------------------------------------------------------
-- Each definition is `visible(cfg, preview)` and `text(cfg, preview)`; `cfg` is
-- the element's own config table.
local defs = {}

-- Draw order, and therefore hit-test order (reversed): a fixed list.
local ORDER = {'OfferedTo', 'OfferedFrom', 'PedsCount', 'AutoFind', 'LastBackup', 'FactionBadge'}

local PREVIEW_NAME = "Player_Name (ID)"

local function nameAndId(namePtr, idPtr)
    return string.format("%s (%d)", (_str(namePtr):gsub("_", " ")), idPtr[0])
end

local function namedTargetVisible(namePtr, idPtr)
    return _str(namePtr) ~= "" and idPtr[0] ~= -1
end

-- Whole seconds remaining on a timer, floored at zero.
local function secondsLeft(timer)
    local left = math.ceil(timer.timer - (os.clock() - timer.last))
    return left > 0 and left or 0
end

defs.OfferedTo = {
    visible = function(cfg, preview)
        return preview or namedTargetVisible(bodyguard.playerName, bodyguard.playerId)
    end,
    text = function(cfg, preview)
        return string.format("{%06x}Offered To: {%06x}%s [%s] [%02d]",
            cfg.colors.text, cfg.colors.value,
            preview and PREVIEW_NAME or nameAndId(bodyguard.playerName, bodyguard.playerId),
            formatNumber(bodyguard.price[0]),
            secondsLeft(timers.Vest))
    end
}

defs.OfferedFrom = {
    visible = function(cfg, preview)
        return preview or namedTargetVisible(accepter.playerName, accepter.playerId)
    end,
    text = function(cfg, preview)
        return string.format("{%06x}Offered From: {%06x}%s [%s]",
            cfg.colors.text, cfg.colors.value,
            preview and PREVIEW_NAME or nameAndId(accepter.playerName, accepter.playerId),
            formatNumber(accepter.price[0]))
    end
}

-- With SAMPFUNCS.asi + CLEO.asi the streamed count runs one high (subtract 1);
-- under SF.lua + RakLua it is right. Detected by loaded modules
-- (isSampfuncsLoaded() is faked true by RakLua's shim), on first use
-- (getModuleHandle is not in the plain-luajit smoke).
local pedCountOffset
defs.PedsCount = {
    visible = function() return true end,
    text = function(cfg)
        if not pedCountOffset then
            pedCountOffset = (getModuleHandle("SAMPFUNCS.asi") ~= 0 and getModuleHandle("CLEO.asi") ~= 0) and 1 or 0
        end
        return string.format("{%06x}Peds: {%06x}%d",
            cfg.colors.text, cfg.colors.value, sampGetPlayerCount(true) - pedCountOffset)
    end
}

defs.AutoFind = {
    visible = function(cfg, preview)
        return preview or (Automation.autoFind[0] and namedTargetVisible(autofind.playerName, autofind.playerId))
    end,
    text = function(cfg, preview)
        local location
        if preview then
            location = " [Location]"
        else
            local where = _str(autofind.location)
            location = where == "" and "" or (" [" .. where .. "]")
        end
        return string.format("{%06x}Auto Find: {%06x}%s [%02d]%s",
            cfg.colors.text, cfg.colors.value,
            preview and PREVIEW_NAME or nameAndId(autofind.playerName, autofind.playerId),
            secondsLeft(timers.Find), location)
    end
}

defs.LastBackup = {
    visible = function(cfg, preview)
        return preview or namedTargetVisible(backup.playerName, backup.playerId)
    end,
    text = function(cfg, preview)
        return string.format("{%06x}Last Backup: {%06x}%s [%s]",
            cfg.colors.text, cfg.colors.value,
            preview and PREVIEW_NAME or nameAndId(backup.playerName, backup.playerId),
            preview and "Location" or _str(backup.location))
    end
}

defs.FactionBadge = {
    -- `preview` (the settings window) shows it even when another script owns the
    -- badge, so it can be placed; otherwise not ours means not drawn.
    visible = function(cfg, preview)
        if not preview and not ownsBadge() then return false end
        return true
    end,
    text = function(cfg, preview)
        local okId, playerId = sampGetPlayerIdByCharHandle(ped)
        -- the editor needs something to show where the badge goes
        if not okId then return preview and "Badge" or "" end

        -- The LOCAL ped's colour (no validated-id chokepoint needed,
        -- docs/CRASH_ANALYSIS.md #6). The server's own map (CO-8): every
        -- faction of this server, nothing on one rp does not know.
        local playerColor = colors.stripAlpha(sampGetPlayerColor(playerId))
        local label = badgesM.lookup(rpM.profileId(), playerColor)
        if not label then return "No Badge" end
        return string.format("{%06x}%s", playerColor, label)
    end
}

-- ---------------------------------------------------------------------------
-- Slots: one live record per element, allocated once
-- ---------------------------------------------------------------------------
local slots = {}       -- key -> slot
local order = {}       -- slots in ORDER, the array both passes walk
local boundTo          -- the config table `order` was built from

local function newSlot(key, cfg)
    return {
        key = key, def = defs[key], cfg = cfg,
        font = nil, fontKey = nil,
        text = nil, width = 0, height = 0, factor = 0,
        drawnWidth = nil,  -- what the overlay host measured it at, when it draws it
        visible = false,
        stamp = -1,        -- last refresh, os.clock()
        errStamp = -1,     -- last logged failure
    }
end

local function slotFor(key, cfg)
    local slot = slots[key]
    if slot then
        slot.cfg = cfg
        return slot
    end
    slot = newSlot(key, cfg)
    slots[key] = slot
    return slot
end

-- Rebuild `order` from the config table, only when the table's identity changed
-- (a full reload). `force` is createFonts' (a reset).
local function bindElements(force)
    local cfg = elementsConfig()
    if type(cfg) ~= 'table' then return false end
    if boundTo == cfg and not force and #order > 0 then return true end

    boundTo = cfg
    for i = #order, 1, -1 do order[i] = nil end
    for i = 1, #ORDER do
        local key = ORDER[i]
        local elementCfg = cfg[key]
        if elementCfg and defs[key] then
            order[#order + 1] = slotFor(key, elementCfg)
        end
    end
    return #order > 0
end

-- ---------------------------------------------------------------------------
-- Fonts
-- ---------------------------------------------------------------------------
-- A slot's font in line with its config, holding one reference. Most widget
-- calls (every keystroke in the name box) leave the spec unchanged, and swap()
-- then returns the same handle.
local function syncFont(slot)
    local cfg = slot.cfg
    if not cfg then return nil end

    local name = _str(cfg.font)
    local size = cfg.size[0]
    local flags = render.flags(cfg.flags)
    local key = name .. '\0' .. size .. '\0' .. flags
    if slot.font ~= nil and slot.fontKey == key then return slot.font end

    local font = drawM.swapFont(slot.font, name, size, flags)
    slot.font = font
    slot.fontKey = (font ~= nil) and key or nil
    slot.height = drawM.height(font)

    -- A full refresh, text included: a new size keeps the string, so without it
    -- the width (alignment, drag box) would stay the old face's.
    slot.stamp = -1
    slot.text = nil
    return font
end

--- (Re)build one element's font. Called by ui/widgets on every font edit.
local function createFont(name, element)
    if not defs[name] then return nil end
    bindElements()
    local slot = slots[name]
    if not slot then
        if not element then return nil end
        slot = slotFor(name, element)
    elseif element then
        slot.cfg = element
    end
    return syncFont(slot)
end

--- (Re)build every element's font. Startup, config load and config reset.
local function createFonts()
    if not bindElements(true) then return end
    for i = 1, #order do syncFont(order[i]) end
end

-- ---------------------------------------------------------------------------
-- Refresh
-- ---------------------------------------------------------------------------
-- Every value shown is a whole-second countdown, a name, an id or a count: a
-- 250 ms refresh never visibly skips. The width (a native measurement) is taken
-- only when the string changed.
local REFRESH = 0.25

local function refresh(slot, now, preview)
    if now - slot.stamp < REFRESH then return end
    slot.stamp = now

    local cfg, def = slot.cfg, slot.def
    slot.factor = render.alignFactor(_str(cfg.align))

    local ok, visible = pcall(def.visible, cfg, preview)
    if not ok then
        report(slot, visible, now)
        slot.visible = false
        return
    end
    if not visible then
        slot.visible = false
        return
    end

    local okText, text = pcall(def.text, cfg, preview)
    if not okText then
        report(slot, text, now)
        slot.visible = false
        return
    end
    if type(text) ~= 'string' or text == '' then
        slot.visible = false
        return
    end

    if text ~= slot.text then
        slot.text = text
        slot.width = drawM.measure(slot.font, text)
    end
    -- A font is measured once it is baked (the next mimgui frame); a zero
    -- width or height is asked again here (a read, rate-limited by REFRESH).
    if slot.width <= 0 then slot.width = drawM.measure(slot.font, text) end
    if slot.height <= 0 then slot.height = drawM.height(slot.font) end
    slot.visible = true
end

-- ---------------------------------------------------------------------------
-- Draw
-- ---------------------------------------------------------------------------
-- With a host that supports it the element sends its ANCHOR and alignment and
-- the host aligns with its own measurement; while the editor is open the
-- host's widths come back for hit testing and clamping.
local STREAM = 'autobind:elements'

local function hitWidth(slot)
    return slot.drawnWidth or slot.width
end

-- shown: the host holds elements from this script, which a skipped present
-- must take down (a stuck stream would stay).
local shown = false

--- This present draws no elements (paused, hidden chat, F10).
local function hideElements()
    if not shown then return end
    shown = false
    if overlay and overlay.releaseStream then overlay:releaseStream() end
end

-- The command lists are reused: two of them, filled in turn, because send()
-- compares the next list against the last one it accepted (client:last()) and
-- that one must not be written into. Each element's command and args tables
-- stay in its list; its font spec is a new table only when its font changes
-- (a spec in the accepted list is never edited). Before, every present built
-- a list, a command, an args table and a font spec per element.
local commandLists = {{}, {}}
local function commandAt(list, n)
    local c = list[n]
    if not c then
        c = {op = 'text', args = {false, '', 0, 0, -1}}
        list[n] = c
    end
    return c
end
local function fontSpecOf(slot, font)
    if slot.specFont ~= font or slot.spec == nil then
        slot.spec, slot.specFont = drawM.describeFont(font), font
    end
    return slot.spec
end

local function drawElements()
    if not bindElements() then return hideElements() end
    if not overlay and type(import) == 'function' then
        overlay = overlayClient.new(STREAM, 200)
        if injected.hides and overlay.sticky then overlay:sticky(true) end
    end
    local central = overlay and overlay:ready()
    local hostAligns = central and overlay.supports and overlay:supports('widths')
    -- An older client without last() gets a new list, as before.
    local commands
    if central and overlay.last then
        commands = commandLists[1] == overlay:last() and commandLists[2] or commandLists[1]
    else
        commands = {}
    end
    local n = 0

    local preview = previewMode()
    local now

    for i = 1, #order do
        local slot = order[i]
        local cfg = slot.cfg
        -- While editing, a switched-off element is drawn too, with its sample
        -- text, so it can be placed; the editor tags it "(hidden)".
        if cfg.enable[0] or preview then
            local font = slot.font or syncFont(slot)
            if font ~= nil then
                now = now or os.clock()
                refresh(slot, now, preview)
                if slot.visible then
                    local pos = cfg.pos
                    local x = pos.x - slot.width * slot.factor
                    if central then
                        n = n + 1
                        local c = commandAt(commands, n)
                        local args = c.args
                        args[1], args[2], args[4], args[5] = fontSpecOf(slot, font), slot.text, pos.y, -1
                        if hostAligns then
                            c.align, c.tag, args[3] = slot.factor, i, pos.x
                        else
                            c.align, c.tag, args[3] = nil, nil, x
                        end
                    end
                end
            end
        end
    end
    for k = n + 1, #commands do commands[k] = nil end
    -- send(): unchanged elements are kept, not resubmitted (an older client:
    -- plain submit).
    local submitted = central and (overlay.send and overlay:send('imgui', commands)
        or (not overlay.send and overlay:submit('imgui', commands)))
    shown = submitted and true or false

    -- the host's widths, only while someone can drag (cheap, but not free)
    local widths = submitted and hostAligns and preview and overlay:widths(STREAM)
    for i = 1, #order do
        local slot = order[i]
        local w = widths and widths[i]
        slot.drawnWidth = (w and w > 0) and w or nil
    end
end

-- ---------------------------------------------------------------------------
-- Drag
-- ---------------------------------------------------------------------------
-- One slot at a time; the grab offset is against the element's LEFT edge, so
-- the alignment factor is applied once, on write-back.
local dragSlot, dragOffsetX, dragOffsetY = nil, 0, 0

--- Whether an element is being dragged right now.
function M.isDragging() return dragSlot ~= nil end

-- Screen edges, matching the old margins exactly.
local MARGIN_RIGHT, MARGIN_BOTTOM = 4, 3

local function clampInto(value, limit)
    if value < 0 then return 0 end
    if value > limit then return limit end
    return value
end

local function beginDrag(slot, mx, my)
    dragSlot = slot
    dragOffsetX = mx - (slot.cfg.pos.x - hitWidth(slot) * slot.factor)
    dragOffsetY = my - slot.cfg.pos.y
end

local function moveDrag(mx, my)
    local slot = dragSlot
    local cfg = slot.cfg
    local res = screenVec()
    local width = hitWidth(slot)
    local left = clampInto(mx - dragOffsetX, math.max(0, res.x - width - MARGIN_RIGHT))
    local top = clampInto(my - dragOffsetY, math.max(0, res.y - slot.height - MARGIN_BOTTOM))
    cfg.pos.x = left + width * slot.factor
    cfg.pos.y = top
end

-- A slot has a box once measured; `anyState` counts switched-off elements too.
local function hasBox(slot, anyState)
    return (anyState or slot.cfg.enable[0]) and slot.visible
        and slot.font ~= nil and slot.width > 0
end

local function hitTest(mx, my, anyState)
    -- Reverse of the draw order: the element on top is the one you grab.
    for i = #order, 1, -1 do
        local slot = order[i]
        local cfg = slot.cfg
        if hasBox(slot, anyState) then
            local width = hitWidth(slot)
            local left = cfg.pos.x - width * slot.factor
            local top = cfg.pos.y
            if mx >= left and mx <= left + width
               and my >= top and my <= top + slot.height then
                return slot
            end
        end
    end
    return nil
end

-- Edit-mode drag, from onD3DPresent while the settings window is open, always
-- after drawElements (which keeps width, height and factor fresh).
local function dragElements()
    if not isCursorActive() then
        dragSlot = nil
        return
    end
    if not bindElements() then return end

    local mouse = mouseVec()
    local mx, my = mouse.x, mouse.y

    if dragSlot then
        if dragSlot.cfg.enable[0] then
            moveDrag(mx, my)
        else
            dragSlot = nil    -- switched off mid-drag
        end
        if wasKeyReleased(VK_LBUTTON) then dragSlot = nil end
        return
    end

    -- Two native key polls per frame, not two per element per frame.
    if not isKeyJustPressed(VK_LBUTTON) then return end

    local slot = hitTest(mx, my)
    if slot then beginDrag(slot, mx, my) end
end

-- ---------------------------------------------------------------------------
-- The editor's surface (autobind.ui.element_editor): it reads the mouse from its
-- own ImGui frame (a click on a menu never reaches an element under it) and
-- drives the same drag slot.
-- ---------------------------------------------------------------------------

--- The element key at a screen point, switched-off ones included.
function M.pick(mx, my)
    bindElements()
    local slot = hitTest(mx, my, true)
    return slot and slot.key or nil
end

function M.beginDrag(key, mx, my)
    local slot = slots[key]
    if slot and hasBox(slot, true) then beginDrag(slot, mx, my); return true end
    return false
end

function M.moveDrag(mx, my)
    if dragSlot then moveDrag(mx, my) end
end

function M.endDrag() dragSlot = nil end

function M.draggingKey() return dragSlot and dragSlot.key or nil end

-- Every element's box, in draw order, into `out` (reused):
-- {key, text, left, top, w, h, enabled}. Only measured elements, switched-off
-- ones included while the editor is open.
function M.boxes(out)
    out = out or {}
    local n = 0
    if bindElements() then
        for i = 1, #order do
            local slot = order[i]
            if hasBox(slot, true) then
                n = n + 1
                local b = out[n] or {}
                out[n] = b
                local width = hitWidth(slot)
                b.key, b.w, b.h = slot.key, width, slot.height
                b.text = slot.text
                b.left, b.top = slot.cfg.pos.x - width * slot.factor, slot.cfg.pos.y
                b.enabled = slot.cfg.enable[0] and true or false
            end
        end
    end
    for i = n + 1, #out do out[i] = nil end
    return out
end

--- The element keys in draw order, and one element's config.
function M.keys() return ORDER end
function M.config(key)
    local cfg = elementsConfig()
    return type(cfg) == 'table' and cfg[key] or nil
end

-- ---------------------------------------------------------------------------
-- Entry-facing surface; the element definitions stay module-private
-- ---------------------------------------------------------------------------
M.createFont = createFont
M.createFonts = createFonts
M.drawElements = drawElements
M.hideElements = hideElements
M.dragElements = dragElements

--- left/center/right offset for a width (for outside callers).
function M.getAlignment(align, width)
    return (width or 0) * render.alignFactor(align)
end

--- Release every font this module holds. For script teardown.
function M.releaseFonts()
    for i = 1, #order do
        local slot = order[i]
        if slot.font ~= nil then
            drawM.releaseFont(slot.font)
            slot.font, slot.fontKey, slot.height = nil, nil, 0
        end
    end
end

--- Diagnostics: what the element cache and the shared font cache are holding.
function M.stats()
    local enabled, visible = 0, 0
    for i = 1, #order do
        local slot = order[i]
        if slot.cfg.enable[0] then enabled = enabled + 1 end
        if slot.visible then visible = visible + 1 end
    end
    local okStats, fonts = pcall(function() return require('akacross.draw_imgui').stats() end)
    return {elements = #order, enabled = enabled, visible = visible, fonts = okStats and fonts or {}}
end

return M
