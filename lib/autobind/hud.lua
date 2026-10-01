--[[
    autobind.hud - the draggable screen-text elements (fonts, draw, drag),
    split out of autobind.lua. Loaded with require() into the same Lua state.

    De-globalized: the element definitions and all runtime state are
    module-local. Consumers use the returned M table - the entry's
    onD3DPresent calls hudM.drawElements/hudM.dragElements, settings code calls
    hudM.createFonts, and ui/widgets calls hudM.createFont.

    WHAT 0.3.0 CHANGED, AND WHY

    1. FONTS ARE REFCOUNTED, THROUGH akacross.render.

       The old createFont called renderCreateFont and overwrote the handle. Six
       imgui widgets in ui/widgets.lua call it - a flag checkbox, the font-name
       box, the size InputInt, every entry in the size preset list - so holding
       the InputInt's arrow key leaked one D3D font per repeat, forever, with
       no way to get them back. badge.lua had already found and fixed this bug
       in its own copy of the same code; the fix lives in the shared runtime
       now, so there is one implementation and it is the one that is correct.

       Deduping falls out of the same cache: five of the six elements ship on
       "Arial 9, bold+border+shadow", so they now share ONE font object instead
       of holding five identical ones, and toggling a checkbox off and back on
       re-acquires the same handle rather than allocating.

    2. THE PER-FRAME WORK IS GONE.

       Both passes ran per element per frame: `pairs` over the config table,
       `_str(value.align)` (a u8 conversion plus an ffi.string allocation),
       plus - before 0.2.1 cached them - a string.format, a gsub and a native
       text measurement. dragElements added two native key polls PER ELEMENT.

       Now: the element list is an array built once; text, visibility, width
       and the alignment factor refresh on a 250 ms tick (every value shown is
       a whole-second countdown, an id or a count); the width is re-measured
       only when the text actually CHANGES, so a steady countdown costs one
       format and nothing else; height is cached per font handle by the shared
       module. Position is deliberately NOT cached - dragging stays live.

    3. DRAGGING IS ONE SLOT, NOT A FLAG PER ELEMENT.

       The old loop polled isKeyJustPressed/wasKeyReleased inside the element
       loop and kept a `dragging` boolean per element. One slot is both cheaper
       (two native polls per frame instead of twelve) and better defined: the
       hit test walks the draw order in REVERSE, so when two elements overlap
       the one drawn on top is the one you grab, instead of whichever `pairs`
       happened to reach first.

       This also retires the `elementDragged` global. Nothing else ever read
       it; hud owns the state and answers M.isDragging().

    4. A FAILING ELEMENT NO LONGER TAKES THE HUD WITH IT.

       Every textFunc calls natives (sampGetPlayerColor, sampGetPlayerCount,
       sampGetPlayerIdByCharHandle). The entry wraps the whole pass in
       safeCall, so one element raising killed the draw for all six. Each
       element's text/visibility call is pcall'd here and a raising element
       just goes quiet, with the reason logged once every 5 s rather than
       sixty times a second. See docs/CRASH_ANALYSIS.md crash #6 - the
       render-text path is exactly where this mattered.

    INJECTION IS OPTIONAL. init() binds the config table and the screen/mouse
    vectors, but every one of them falls back to the entry's global if the
    entry never calls it - module files and the entry update independently, so
    a newer hud.lua has to work under an older autobind.lua.
]]

local M = { _VERSION = '0.6.1' }

local render = require('akacross.render')
local overlayClient = require('akacross.overlay_client')
local overlay

--[[
    THE BADGE CLAIM.

    FactionBadge draws the player's faction from their own colour - and so do
    `badge.lua` and `hud`'s Badge row. All three drew, because none of them
    asked. They arbitrate through akacross.claims now.

    autobind claims it at a NEGATIVE priority only while FactionBadge is
    enabled, and that number is doing real
    work. claims breaks a priority tie on script NAME ASCENDING, so autobind at
    the default 0 would beat `badge` at the default 0 on the letter A - the
    legacy copy quietly outranking the dedicated mod. The order wanted is:

        hud      priority  10   the HUD that draws everything else
        badge    priority   0   the dedicated mod
        autobind priority -10   the copy the other two were extracted from

    SOFT-REQUIRED. A missing claims.lua must never stop autobind loading, and
    a script that cannot coordinate has to still work alone - claims resolves
    everything to owned in that case, which is the right answer for the only
    script running.
]]
local BADGE_CLAIM = 'badge.render'
local BADGE_PRIORITY = -10
local badgeClaimed = false
local injected = {}
local elementsConfig

local claims
do
    local ok, mod = pcall(require, 'akacross.claims')
    claims = (ok and type(mod) == 'table' and mod.owns) and mod or nil
end

--- Do we own the badge? True when claims is absent, or when it is present but
--- was never set up by the entry.
local function ownsBadge()
    if not claims then return true end
    return claims.owns(BADGE_CLAIM)
end

--[[
    Called by the entry once it knows its script name. Kept here rather than in
    autobind.lua because the claim exists for THIS element and nothing else in
    autobind claims anything - putting the setup next to the only thing that
    reads it is what stops the two drifting apart.
]]
function M.setupClaims(scriptName)
    if not (claims and claims.setup) then return false end
    claims.setup{script = scriptName, priority = BADGE_PRIORITY}
    return true
end

--- Claim or release only when the element's enabled state changes.
function M.syncBadgeClaim()
    if not claims then return false end
    local cfg = elementsConfig()
    local badge = type(cfg) == 'table' and cfg.FactionBadge
    local enabled = badge and badge.enable and badge.enable[0]
    local want = enabled and true or false
    if want == badgeClaimed then return true end

    if want then
        if not claims.claim then return false end
        claims.claim(BADGE_CLAIM)
    else
        if not claims.release then return false end
        claims.release(BADGE_CLAIM)
    end
    badgeClaimed = want
    return true
end

--- Re-read live participants, then reconcile our local enabled state.
function M.refreshClaims()
    if not claims then return false end
    if claims.refresh then claims.refresh() end
    return M.syncBadgeClaim()
end

-- ---------------------------------------------------------------------------
-- Wiring
-- ---------------------------------------------------------------------------
--[[
    init{elements =, screenRes =, mousePos =, log =} - all optional.

    Called by the entry next to the other module inits. Anything omitted (or
    the whole call, on an older entry) resolves from _G at use time instead.
]]
function M.init(opts)
    if type(opts) ~= 'table' then return M end
    injected.elements = opts.elements or injected.elements
    injected.screenRes = opts.screenRes or injected.screenRes
    injected.mousePos = opts.mousePos or injected.mousePos
    injected.log = opts.log or injected.log
    injected.editing = opts.editing or injected.editing
    return M
end

elementsConfig = function() return injected.elements or Elements end
local function screenVec() return injected.screenRes or screenRes end
local function mouseVec() return injected.mousePos or mousePos end

-- menu.Settings.window[0]: the settings window doubles as the element editor,
-- so every element shows placeholder text while it is open. Read ONCE per
-- pass rather than the two or three times per element the old textFuncs did.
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
--[[
    Each definition is `visible(cfg, preview)` and `text(cfg, preview)`.

    `cfg` is the element's own config table, handed in rather than looked up:
    the old bodies read the `Elements` global and indexed twice into it for
    every colour, on every call.
]]
local defs = {}

-- Draw order, and therefore hit-test order (reversed). An explicit list, not
-- `pairs` over the config: hash order is arbitrary, and "which element did I
-- just grab" should not be.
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

--[[
    With real SAMPFUNCS.asi + CLEO.asi the streamed count runs one high, so
    subtract 1; under SF.lua + RakLua it is already right. Detected via loaded
    modules - isSampfuncsLoaded() cannot be used, because RakLua's
    compatibility shim fakes it to true. Resolved on first use, not at module
    load: getModuleHandle is not available to the plain-luajit smoke.
]]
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
    --[[
        `preview` is the settings window forcing every element visible so it
        can be positioned - it stays visible there even when another script
        owns the badge, so the placement can still be set up for when it comes
        back. Everywhere else, not ours to draw means not drawn.
    ]]
    visible = function(cfg, preview)
        if not preview and not ownsBadge() then return false end
        return true
    end,
    text = function(cfg, preview)
        local okId, playerId = sampGetPlayerIdByCharHandle(ped)
        -- the editor needs something to show where the badge goes
        if not okId then return preview and "Badge" or "" end

        -- The LOCAL ped's colour, never another player's, so the validated
        -- id chokepoint is not needed here (docs/CRASH_ANALYSIS.md #6).
        local playerColor = colors.stripAlpha(sampGetPlayerColor(playerId))
        local badges = factions.badges[playerColor] or extraBadges[playerColor]
        if not badges then return "No Badge" end
        return string.format("{%06x}%s", playerColor, badges)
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

--[[
    Rebuild `order` from the config table. Cheap and idempotent: it returns
    immediately unless the config table IDENTITY changed, which is what a full
    config reload looks like from here. `force` is for createFonts, which is
    also the "the user just reset everything" path.
]]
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
--[[
    Bring a slot's font in line with its config, holding exactly one reference.

    The spec key short-circuits the common case: drawElements calls this only
    when the slot has no font, and createFont is only reached from a settings
    widget, but the widget fires on EVERY keystroke in the font-name box and
    every repeat of the size arrows - and most of those leave the spec
    unchanged (a name that is still being typed is not a font that exists).
    swap() then hands back the same handle, having allocated nothing.
]]
local function syncFont(slot)
    local cfg = slot.cfg
    if not cfg then return nil end

    local name = _str(cfg.font)
    local size = cfg.size[0]
    local flags = render.flags(cfg.flags)
    local key = name .. '\0' .. size .. '\0' .. flags
    if slot.font ~= nil and slot.fontKey == key then return slot.font end

    local font = render.swap(slot.font, name, size, flags)
    slot.font = font
    slot.fontKey = (font ~= nil) and key or nil
    slot.height = render.height(font)

    -- Force a full refresh, TEXT INCLUDED. `stamp` alone is not enough: the
    -- refresh only re-measures when the string changed, and changing the font
    -- size does not change the string - so the element would keep the width it
    -- was measured at in the old face, and both its alignment and its drag box
    -- would stay wrong until the text happened to tick over.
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
--[[
    Every value on screen is a whole-second countdown, a player name, an id or
    a count, so re-deriving them sixty times a second buys nothing. 250 ms is
    fast enough that a countdown never visibly skips (UI_OPTIMIZATION_PLAN
    Phase C, item 9).

    The width is the expensive half - a native measurement - and it is taken
    only when the STRING changed. A ticking countdown changes the text once a
    second; a name or a count usually does not change at all.
]]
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
        slot.width = render.measure(slot.font, render.plain(text))
    end
    -- syncFont reads the height when the font is made, which at startup is
    -- init - a context where some builds answer 0 (see render.height). A zero
    -- height is a drag box nobody can hit, so keep asking from here, on the
    -- present path, until the real one arrives. It reads a font; it never
    -- creates one, and REFRESH already rate limits it.
    if slot.height <= 0 then slot.height = render.height(slot.font) end
    slot.visible = true
end

-- ---------------------------------------------------------------------------
-- Draw
-- ---------------------------------------------------------------------------
--[[
    WHERE THE WIDTH COMES FROM.

    `slot.width` is a native (GDI) measurement. When the overlay host draws
    the elements it may draw them with ImGui - it does whenever another HUD in
    the frame uses ImGui - and ImGui's glyphs are not GDI's: brackets, spaces
    and underscores come out narrower. Right-aligned text then stopped short
    of its anchor, and the drag box and the screen-edge clamp used a width
    wider than the text, so an element could not be dragged flush to the right
    edge of the screen (left, top and bottom were fine: they do not depend on
    the width).

    So with a host that supports it (overlay_host 0.4.0) the element sends its
    ANCHOR and alignment and the host aligns it with its own measurement, and
    while the editor is open the host's widths come back for hit testing and
    clamping. Drawing locally, or with an older host, is the old path exactly.
]]
local STREAM = 'autobind:elements'

local function hitWidth(slot)
    return slot.drawnWidth or slot.width
end

local function drawElements()
    if not bindElements() then return end
    if not overlay and type(import) == 'function' then
        overlay = overlayClient.new(STREAM, 200)
    end
    local central = overlay and overlay:ready()
    local hostAligns = central and overlay.supports and overlay:supports('widths')
    local commands, fallback = {}, {}

    local preview = previewMode()
    local now

    for i = 1, #order do
        local slot = order[i]
        local cfg = slot.cfg
        -- While editing, a switched-off element is still measured (not drawn)
        -- so the editor can show where it is and switch it back on.
        if cfg.enable[0] or preview then
            local font = slot.font or syncFont(slot)
            if font ~= nil then
                now = now or os.clock()
                refresh(slot, now, preview)
                if slot.visible and cfg.enable[0] then
                    local pos = cfg.pos
                    local x = pos.x - slot.width * slot.factor
                    if central then
                        if hostAligns then
                            commands[#commands + 1] = {op = 'text', align = slot.factor, tag = i,
                                args = {render.describe(font), slot.text, pos.x, pos.y, -1}}
                        else
                            commands[#commands + 1] = {op = 'text',
                                args = {render.describe(font), slot.text, x, pos.y, -1}}
                        end
                        fallback[#fallback + 1] = {font, slot.text, x, pos.y, -1}
                    else
                        render.draw(font, slot.text, x, pos.y, -1)
                    end
                end
            end
        end
    end
    local submitted = central and overlay:submit('native', commands)
    if central and not submitted then
        for _, args in ipairs(fallback) do render.draw(unpack(args)) end
    end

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
-- One slot at a time. The grab offset is stored against the element's LEFT
-- edge, so the alignment factor only has to be applied once, on write-back.
local dragSlot, dragOffsetX, dragOffsetY = nil, 0, 0

--- Whether an element is being dragged right now. Replaces the old
--- `elementDragged` global, which lived in the entry and nothing else read.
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

-- A slot has a box once it has been measured. `anyState` counts switched-off
-- elements too: the editor shows those so they can be switched back on.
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

--[[
    Edit-mode drag. Called from onD3DPresent only while the settings window is
    open, and always AFTER drawElements - which is what keeps width/height/
    factor fresh here without this pass refreshing anything itself.
]]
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
-- The editor's surface (autobind.ui.element_editor). It reads mouse state
-- from its own ImGui frame, so a click on a menu never reaches an element
-- underneath, and drives the same drag slot as dragElements.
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

--[[
    Every element's box, in draw order, into `out` (reused by the caller):
    {key, text, left, top, w, h, enabled}. Only measured elements have one; while
    the editor is open that includes switched-off ones.
]]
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
M.dragElements = dragElements

--- left/center/right offset for a width. Kept for callers outside this module;
--- everything in here works from the cached factor instead.
function M.getAlignment(align, width)
    return (width or 0) * render.alignFactor(align)
end

--- Release every font this module holds. For script teardown.
function M.releaseFonts()
    for i = 1, #order do
        local slot = order[i]
        if slot.font ~= nil then
            render.release(slot.font)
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
    return {elements = #order, enabled = enabled, visible = visible, fonts = render.stats()}
end

return M
