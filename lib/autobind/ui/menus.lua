--[[
    autobind.ui.menus - the settings window and its tabs, the skins and names
    editors and the ATM. Module-local renderers; the entry binds `menusM` and
    wires renderFunctions and the settings tabs to menusM.render*. Entry
    state comes through M.init(core).
]]

local M = { _VERSION = '0.4.5', _COMPAT = '0.4.0' }

-- Bound once: these renderers run every frame their window is open.
local imgui = require('akacross.mimgui')
local imgui_funcs = require('akacross.imgui_funcs')
-- Bound once; label sites read clientCommands.<name>.cmd.
local clientCommands = require('autobind.commands').clientCommands
-- ui/widgets and ui/style, bound by name.
local widgetsM = require('autobind.ui.widgets')
local styleM = require('autobind.ui.style')
local scaleM = require('autobind.ui.scale') -- Phase 2 inline sweep: scaleM.f() is a non-allocating scalar, safe on render paths
local getImGuiFontIcon, createFontMenuElement = widgetsM.getImGuiFontIcon, widgetsM.createFontMenuElement
local imguiRGBA, pivotTypes = styleM.imguiRGBA, styleM.pivotTypes
-- The update button's colour follows the update state (the only cue one is
-- waiting).
local updateButtonColor = styleM.updateButtonColor
local editColor, comparePivots, findPivotIndex = styleM.editColor, styleM.comparePivots, styleM.findPivotIndex
-- undoColor is autobind's own widget; apply_custom_style re-applies the theme
-- through akacross.style.
local undoColor, apply_custom_style = styleM.undoColor, styleM.apply_custom_style
-- Where a colour row's swatch sits, so they line up (as in vstorage and wanted).
local SWATCH_X = 195
local setDonorGuardTime = require('autobind.vest').setDonorGuardTime -- cached (entry loads vest earlier)
-- akacross.style - the theme and its section/card helpers, as `sharedStyleM`
-- (`styleM` is autobind.ui.style: the imguiRGBA palette, the window chrome,
-- undoColor). Headings follow autobind's accent through apply().
local sharedStyleM = require('akacross.style')
local editorM = require('autobind.ui.element_editor') -- the text elements are edited on screen now
local logM = require('akacross.log')

-- Short-TTL caches (250 ms) for lists rebuilt and sorted per frame: invisible in
-- a settings window, and unlike dirty flags they cannot miss a mutation.
local listCache = {}
local function cachedList(key, ttl, build)
    local now = os.clock()
    local entry = listCache[key]
    if not entry or now - entry.stamp > ttl then
        entry = build()
        entry.stamp = now
        listCache[key] = entry
    end
    return entry
end

-- injected from autobind.lua via M.init (values come from core.setup)
local coreM -- the core module table itself (the release, fetch helpers)
-- the update banner, section and window, over coreM.release
local updateUiM = require('akacross.update_ui')
local scriptName, scriptVersion, scriptUrl, shortName, workingDir
local Urls, setBranch, getBranchFile

function M.init(core)
    coreM = core
    scriptName = core.scriptName
    scriptVersion = core.scriptVersion
    scriptUrl = core.scriptUrl
    shortName = core.shortName
    workingDir = core.workingDir
    Urls = core.Urls
    setBranch = core.setBranch
    getBranchFile = core.getBranchFile
end


-- The skin atlas is padded to 4096x4096 (the artwork is 4012x3928): a mipmapped
-- D3D9 texture with a non-power-of-two side is decompressed and rescaled at
-- creation. The pixels start top-left, so the cells stay put; only these
-- denominators changed (UVs are x/W, y/H).
local SKINS_ATLAS = {
    atlas_sizes = { { 4096, 4096 } },
    cell_size = { 165, 300 },
    padding = 2,
}

-- Reuse the FFI vectors across skin cells to reduce temporary allocations.
local skinImageSizeVec = imgui.ImVec2(0, 0)
local skinUv0 = imgui.ImVec2(0, 0)
local skinUv1 = imgui.ImVec2(1, 1)
local skinNoBg = imgui.ImVec4(0, 0, 0, 0)

-- tint nil draws the skin at full colour.
local function drawSkinImage(id, tint)
    if imguiTextures.skins == nil then return end
    local u0, v0, u1, v1 = getTextureRect(SKINS_ATLAS, tonumber(id))
    if not (u0 and v0 and u1 and v1) then return end
    if perfStats and perfStats.enabled then
        if perfStats.skinImageLimit and perfStats.skinImages >= perfStats.skinImageLimit then
            imgui.Dummy(skinImageSize) -- preserve cell bounds and selection layout
            return
        end
        perfStats.skinImages = perfStats.skinImages + 1
    end
    skinImageSizeVec.x, skinImageSizeVec.y = skinImageSize.x, skinImageSize.y
    skinUv0.x, skinUv0.y = u0, v0
    skinUv1.x, skinUv1.y = u1, v1
    imgui.ImageWithBg(imguiTextures.skins, skinImageSizeVec, skinUv0, skinUv1, skinNoBg, tint)
end

local function skinGridColumns()
    -- Reserve the scrollbar gutter up front, so the column count holds when a
    -- long list first opens.
    local width = imgui.GetContentRegionAvail().x - imgui.GetStyle().ScrollbarSize
    return math.max(1, math.floor((width + scaleM.f(6)) /
        (skinImageSize.x + scaleM.f(6))))
end

local function placeSkinCell(x, y)
    imgui.SetCursorPosX(x)
    imgui.SetCursorPosY(y)
    -- Clipped images still need layout space (or the child cannot scroll to its
    -- last row): reserve it, then draw over it.
    imgui.Dummy(skinImageSize)
    imgui.SetCursorPosX(x)
    imgui.SetCursorPosY(y)
end

-- Logging: the menu face of akacross.log (the same state as /ab log). One
-- dropdown for what shows in chat, worded as what you will see, and a checkbox
-- per area. Saved on every change. moonloader.log always gets errors and
-- warnings; logs\akacross.log info and above.
local LOG_CHOICES = {
    [0] = 'Off',
    'Errors',
    'Warnings and errors',
    'Info and above',
    'Debug and above',
    'Everything',
}
-- names that do not read right with just the first letter raised
local AREA_LABELS = {ui = 'UI', hud = 'HUD', rp = 'Roleplay'}
local AREA_COLUMNS, AREA_COLUMN_W = 4, 130
local areaChecks = {}   -- area name -> scratch bool, reused every frame

local function renderLogging()
    local logger = logM.get()
    sharedStyleM.section("Logging")

    sharedStyleM.labelled("Show in chat")
    if imgui.BeginCombo("##abLogLevel", LOG_CHOICES[logger.level] or LOG_CHOICES[0]) then
        for level = 0, #LOG_CHOICES do
            if imgui.Selectable(LOG_CHOICES[level], level == logger.level) then
                logger.set(level)
            end
        end
        imgui.EndCombo()
    end
    sharedStyleM.endLabelled()
    imgui_funcs.CustomTooltip("What autobind prints in chat. Each choice includes the ones above it.\nWhatever is picked here, errors and warnings go to moonloader.log, and\ninfo and above (or more, if chat shows more) is written to logs\\akacross.log.")
    local logFile = logger.filePath
    if logFile then
        imgui.TextDisabled('Written to logs\\akacross.log')
        imgui_funcs.CustomTooltip(logFile)
    end

    imgui.Text("Also show")
    imgui_funcs.CustomTooltip("Turn on everything one part of autobind reports, debug included,\nwithout raising the level above for all the rest.")
    local areas = logger.knownAreas()
    for i, area in ipairs(areas) do
        local check = areaChecks[area]
        if not check then
            check = imgui.new.bool(false)
            areaChecks[area] = check
        end
        check[0] = logger.areas[area] ~= nil
        local column = (i - 1) % AREA_COLUMNS
        if column > 0 then imgui.SameLine(scaleM.f(20 + column * AREA_COLUMN_W)) end
        if imgui.Checkbox((AREA_LABELS[area] or area:upperFirst()) .. "##abLogArea", check) then
            logger.toggle(area)
        end
    end
end

local interfaceM = require('akacross.interface')
local INTERFACE_OPTS = {
    min = 0.5, max = 5.0,
    onApply = function() coreM.app:requestScale() end,
    notes = {'Apply rebuilds the font atlas once at the selected size.'},
}
local function renderAutoBind()
    imgui.PushFont(fontData.medium.ptr)

    sharedStyleM.section(scriptName:upperFirst())
    imgui.Indent()
    imgui.Checkbox(string.format('Auto Repair (/%s)', clientCommands.repairnear.cmd), Automation.autoRepair)
    imgui_funcs.CustomTooltip('Auto Repair will automatically accept repair requests.')

    imgui.Unindent()

    sharedStyleM.section("Frisk")
    imgui.Indent()
    imgui.Checkbox('Target', AutoVest.mustTargetToFrisk)
    imgui_funcs.CustomTooltip('Must be targeting a player to frisk. (Green Blip above the player)')
    imgui.SameLine()
    imgui.Checkbox('Must Aim', AutoVest.mustAimToFrisk)
    imgui_funcs.CustomTooltip('Must be aiming to frisk.')
    imgui.SameLine()
    imgui.Checkbox('Frisk Only Injured', AutoVest.friskOnlyInjured)
    imgui_funcs.CustomTooltip('Only frisk players that are injured.')
    imgui.Unindent()

    sharedStyleM.section("Auto Find")
    imgui.Indent()

    imgui.Checkbox(string.format("Autofind %s", Automation.autoFind[0] and "Enabled" or "Disabled"), Automation.autoFind)
    imgui_funcs.CustomTooltip("When this is disabled all features related to auto finding will be disabled.")
    imgui.Unindent()

    imgui.PopFont()
end

-- The Display tab: how the mod looks (UI scale, windows), apart from what it does.
-- /ab editcolors opens it. Its own PushFont/PopFont pair.
local function renderDisplay()
    imgui.PushFont(fontData.medium.ptr)

    -- Display, laid out like the sibling mods (akacross.style's labelled gutter).
    sharedStyleM.section("Display")

    -- The shared Interface block: a pending scale behind Apply/Revert, committed
    -- on the render thread before the next frame. autobind keeps its wider range.
    INTERFACE_OPTS.uiScale = Settings.uiScale
    interfaceM.render(INTERFACE_OPTS)
    updateUiM.section(coreM.release)

    -- Recenter the openable menu windows (overlays keep their HUD positions).
    if imgui.Button("Reset Windows") then
        for _, data in pairs(menu) do
            if data.pos and data.overlay and not data.overlay[0] then
                data.pos.x = screenRes.x / 2
                data.pos.y = screenRes.y / 2
            end
        end
        clampWindowPositions()
        formattedAddChatMessage("Menu window positions reset.", clr_GREEN)
    end
    imgui_funcs.CustomTooltip("Recenter the autobind menu windows (use if one is stuck off-screen).")

    -- Whether a menu left open at quit reopens next launch (sharedStyleM.toggle:
    -- On/Off in the caption; `id` keeps its identity). Takes effect next launch:
    -- the restore happens once at startup.
    sharedStyleM.toggle("Reopen menus on launch", "abRestoreWins",
        Settings.restoreOpenWindows)
    imgui_funcs.CustomTooltip("On: a menu left open when you quit comes back open next launch.\nOff: autobind always starts with every menu closed.\nWhich windows were open is still recorded either way, so turning this\nback on restores what you had. Applies from the next launch.")

    renderLogging()

    -- The text elements (Offered To/From, Peds, Auto Find, Last Backup, Badge) are
    -- edited where they are drawn: outlined while this window is open, clicked to
    -- open their panel (autobind.ui.element_editor).
    sharedStyleM.section("Screen text")
    imgui.TextWrapped("Click any text on screen while this window is open to edit it, or drag it to move it.")
    if imgui.Button("Edit screen text") then editorM.open() end
    imgui_funcs.CustomTooltip("Hides this window while you edit, so it cannot cover the text. Done or Esc brings it back.")

    imgui.PopFont()
end

--[[
    Colors: the accent and the chrome derived from it, on a page of its own
    (Display had no room left above the fold). Every editor re-applies the
    theme when it returns true: `main` IS the accent the window is themed
    from.
]]
-- The rows are built once and again only when one of the six colour buffers
-- is a different object (they are globals a reload may replace); the ids too.
local colorRows
local function colorRowsCurrent()
    local r = colorRows
    if r and r[1].buf == mainWindowColor and r[2].buf == titleBarWindowColor and r[3].buf == mainAltWindowColor
        and r[4].buf == hoveredWindowColor and r[5].buf == activeWindowColor and r[6].buf == textWindowColor then
        return r
    end
    r = {
        {buf = mainWindowColor,     key = "main",     label = "Accent",
         tip = "The colour the whole window theme is built from."},
        {buf = titleBarWindowColor, key = "titleBar", label = "Title bar",
         tip = "The bar across the top of every autobind window."},
        {buf = mainAltWindowColor,  key = "mainAlt",  label = "Secondary",
         tip = "Buttons that are not the primary action."},
        {buf = hoveredWindowColor,  key = "hovered",  label = "Hovered",
         tip = "Fill under the pointer."},
        {buf = activeWindowColor,   key = "active",   label = "Active",
         tip = "Fill while a control is held down."},
        {buf = textWindowColor,     key = "text",     label = "Text",
         tip = "Caption colour on the chrome above."},
    }
    for i = 1, #r do r[i].id = "##abClr_" .. r[i].key end
    colorRows = r
    return r
end

local function renderColors()
    imgui.PushFont(fontData.medium.ptr)

    sharedStyleM.section("Colors")

    local COLORS = colorRowsCurrent()
    for i = 1, #COLORS do
        local c = COLORS[i]
        -- Caption in the gutter, swatch at SWATCH_X; AlignTextToFramePadding, or
        -- the label rides high beside a frame-height control.
        imgui.AlignTextToFramePadding()
        imgui.Text(c.label)
        imgui_funcs.CustomTooltip(c.tip)
        imgui.SameLine(scaleM.f(SWATCH_X))
        if editColor(c.id, c.buf, Windows.colors[c.key], "", true) then
            apply_custom_style(Windows.colors.main)
        end
        imgui_funcs.CustomTooltip(c.tip)
        -- the undo arrow only appears once a colour differs from its default
        undoColor(Windows.colors[c.key], DefaultWindows.colors[c.key], c.key, true)
    end

    imgui.PopFont()
end

local function renderGuard()
    local mode = _str(Settings.mode)
    if mode ~= "Family" and mode ~= "Civilian" and mode ~= "Faction" then
        imgui.Text("Mode not found.")
        return
    end
    -- Faction mode adds a guarded-colors line and a "Use Skins" toggle; the rest
    -- renders from one path.
    local isFaction = mode == "Faction"

    imgui.PushFont(fontData.medium.ptr)

    imgui.Checkbox(string.format("Guard %s", AutoVest.guardFeatures[0] and "Enabled" or "Disabled"), AutoVest.guardFeatures)
    imgui_funcs.CustomTooltip("When this is disabled all features related to sending guard requests will be disabled.")
    imgui.SameLine()
    imgui.Checkbox(string.format("Accept %s", AutoVest.acceptFeatures[0] and "Enabled" or "Disabled"), AutoVest.acceptFeatures)
    imgui_funcs.CustomTooltip("When this is disabled all features related to accepting vest requests will be disabled.")

    imgui.Text(string.format("Current Mode: %s", mode))
    if imgui.IsItemHovered() then imgui_funcs.CustomTooltip(string.format("Mode is automatically detected but you can use /%s to switch the current mode.", clientCommands.changemode.cmd)) end   -- built only when shown

    if isFaction then
        imgui.SameLine()
        imgui.BeginGroup()
        local badgeLine = cachedList("factionBadges", 0.5, function()
            local parts = {}
            for color, factionName in pairs(factions.badges) do
                parts[#parts + 1] = string.format("{%06x}%s", color, factionName)
            end
            return { text = string.format("(%s{FFFFFF})", table.concat(parts, "{FFFFFF}, ")) }
        end).text
        imgui_funcs.TextColoredRGB(badgeLine)
        imgui.EndGroup()
        imgui_funcs.CustomTooltip("Colors you are currently guarding [Factions].")
    end

    imgui.Indent()

    if imgui.Button("Skin List") then
        menu.Skins.window[0] = not menu.Skins.window[0]
    end
    imgui.SameLine()
    if isFaction then
        imgui.Checkbox("Use Skins", AutoVest.useSkins)
        imgui_funcs.CustomTooltip("Checks if the player has the skins listed below, otherwise it relies on color.")
        imgui.SameLine()
    end
    if imgui.Button("Name List") then
        menu.Names.window[0] = not menu.Names.window[0]
    end
    imgui.SameLine()
    imgui.BeginGroup()
    imgui.Checkbox("Use Names", AutoVest.useNames)
    imgui_funcs.CustomTooltip("Checks if the player has the names listed below, otherwise it relies on skins.")
    imgui.SameLine()
    imgui.SetCursorPosX(imgui.GetCursorPosX() - scaleM.f(7))
    imgui.SetCursorPosY(imgui.GetCursorPosY() - scaleM.f(1))
    imgui.Text("(?)")
    imgui_funcs.CustomTooltip("Names are prioritized over colors and skins.")
    imgui.EndGroup()

    imgui.Checkbox(string.format("Auto Send Guard (/%s)", clientCommands.autoguard.cmd), AutoVest.autoGuard)
    imgui_funcs.CustomTooltip("Auto Send Guard will automatically send a guard request to the nearest player.")
    imgui.SameLine()
    imgui.Checkbox(string.format("Auto Accept Vest (/%s)", clientCommands.autovest.cmd), accepter.enable)
    imgui_funcs.CustomTooltip("Accept Vest will automatically accept vest requests.")

    if imgui.Checkbox(string.format("Diamond Donator (/%s)", clientCommands.ddmode.cmd), AutoVest.donor) then
        timers.Vest.timer = setDonorGuardTime(AutoVest.donor[0])
    end
    imgui_funcs.CustomTooltip("Enable for Diamond Donators. Uses /guardnear does not have armor/paused checks.")
    imgui.SameLine()
    imgui.Checkbox(string.format("Allow Everyone (/%s)", clientCommands.vestall.cmd), AutoVest.everyone)
    imgui_funcs.CustomTooltip("With this enabled, the vest will be applied to everyone on the server.")

    imgui.Unindent()


    imgui.PopFont()
end

local function renderGroups(mode)
    if mode == "Faction" then
        sharedStyleM.section("Settings")
        imgui.Indent()

        if imgui.Checkbox(string.format("Auto Capture (/%s)", clientCommands.autocap.cmd), autoCapture) then
            formattedAddChatMessage(autoCapture[0] and  ("Starting capture attempt... {%06x}(type /%s to toggle)"):format(clr_YELLOW, clientCommands.autocap.cmd) or "Auto Capture ended.")
        end
        imgui_funcs.CustomTooltip("Auto Capture will automatically type /capturf every 1.5 seconds.")
        imgui.SameLine()
        imgui.Checkbox(string.format('Capturf at Signcheck (/%s)', clientCommands.capcheck.cmd), Faction.turf)
        imgui_funcs.CustomTooltip("Capture (Turfs) will automatically type /capturf at signcheck time.")

        imgui.Checkbox(string.format('Auto Badge (/%s)', clientCommands.autobadge.cmd), Faction.autoBadge)
        imgui_funcs.CustomTooltip("Automatically types /badge after spawning from the hospital.")

        imgui.Checkbox("Show Cades", Faction.showCades)
        imgui_funcs.CustomTooltip("Show HQ radio messages when any faction member deploys or destroys a barricade.")
        imgui.SameLine()
        imgui.Checkbox("Show Cades Locally", Faction.showCadesLocal)
        imgui_funcs.CustomTooltip("Only show barricade messages from players near you (~150m). Overrides Show Cades.")

        imgui.Checkbox("Show Spikes", Faction.showSpikes)
        imgui_funcs.CustomTooltip("Show HQ radio messages when any faction member deploys or removes a spike strip.")
        imgui.SameLine()
        imgui.Checkbox("Show Spikes Locally", Faction.showSpikesLocal)
        imgui_funcs.CustomTooltip("Only show spike messages from players near you (~150m). Overrides Show Spikes.")

        imgui.Checkbox("Show Cones", Faction.showCones)
        imgui_funcs.CustomTooltip("Show HQ radio messages when a faction member deploys traffic cones.")
        imgui.SameLine()
        imgui.Checkbox("Show Flares", Faction.showFlares)
        imgui_funcs.CustomTooltip("Show HQ radio messages when a faction member deploys flares.")

        imgui.Unindent()

        sharedStyleM.section('Radio Chat')
        imgui.Indent()
        imgui.Checkbox('Modify [WIP]', Faction.modifyRadioChat)
        imgui_funcs.CustomTooltip("Modify the radio chat to your liking.")
        imgui.Unindent()

    elseif mode == "Family" or mode == "Civilian" then
        sharedStyleM.section("Families")
        imgui.Indent()

        if imgui.Checkbox(string.format('Auto Cap (/%s)', clientCommands.autocap.cmd), autoCapture) then
            formattedAddChatMessage(autoCapture[0] and  ("Starting capture attempt... {%06x}(type /%s to toggle)"):format(clr_YELLOW, clientCommands.autocap.cmd) or "Auto Capture ended.")
        end
        imgui_funcs.CustomTooltip("Auto Capture will automatically type /capturf every 1.5 seconds.")

        if imgui.Checkbox(string.format('Capturf at Signcheck (/%s)', clientCommands.capcheck.cmd), Family.turf) then
            Family.point[0] = false
        end
        imgui_funcs.CustomTooltip("Capture (Turfs) will automatically type /capturf at signcheck time.")
        
        imgui.Checkbox('Disable capturing', Family.disableAfterCapturing)
        imgui_funcs.CustomTooltip("Disable capturing after capturing: turns off auto capturing after the point/turf has been secured.")

        if imgui.Checkbox('Capture (Points)', Family.point) then
            if Family.point[0] then
                Family.turf[0] = false
            end
        end
        imgui_funcs.CustomTooltip("Capture (Points) will automatically type /capturf at signcheck time.")
        
        imgui.Unindent()
    end
end

-- ---------------------------------------------------------------------------
-- The status card
-- ---------------------------------------------------------------------------
-- The roleplay mode and the server, live (akacross.style.card). Strings cached
-- on what decides them: the callbacks run every frame.
local cardCache = {
    modeFor = nil, mode = 'AUTOBIND',
    serverFor = nil, server = '',
}

local function cardTitle()
    local mode = _str(Settings.mode)
    if cardCache.modeFor ~= mode then
        cardCache.modeFor = mode
        cardCache.mode = ('AUTOBIND - %s'):format(mode:upper())
    end
    return cardCache.mode
end

local function cardRight()
    local ok, name = pcall(sampGetCurrentServerName)   -- shown: the card's server line
    name = (ok and type(name) == 'string' and name ~= '') and name or 'not connected'
    if cardCache.serverFor ~= name then
        cardCache.serverFor = name
        cardCache.server = name
    end
    return cardCache.server
end

-- No onClick: the window holds thirty settings, and the mode is not a switch.
local CARD = {
    title = cardTitle,
    right = cardRight,
    height = 34,
    tooltip = 'The roleplay mode this script is running in. Change it on the Autobind page.',
}

-- The settings window body: the status card, a tab bar over a measured body,
-- and a labelled footer - the shape every mod draws. The tab bodies are
-- renderAutoBind, renderGuard, lockersM.renderLockers, keybindsM.renderKeybinds
-- and renderGroups.

-- Tab captions, built once. The Factions/Families caption follows the mode, so
-- it carries a `###` id (ImGui keys a tab on its label; a changed caption would
-- be a new tab).
local tabCaptionCache = {}

local function tabCaption(button, mode)
    local dynamic = type(button.icon) == 'function'
    local key = dynamic and (button.id .. '\0' .. tostring(mode)) or button.id
    local cached = tabCaptionCache[key]
    if cached then return cached end
    local icon = dynamic and button.icon(mode) or button.icon
    cached = ('%s###abTab%d'):format(icon, button.id)
    tabCaptionCache[key] = cached
    return cached
end

-- ImGuiTabItemFlags_SetSelected, so `/ab lockers` can open its tab: the tab bar
-- owns the selection, and a page id becomes a one-frame request. From the enum,
-- the literal as fallback (a wrong value would pin the window to one tab).
local TAB_SET_SELECTED = 2
do
    local ok, lib = pcall(function() return require('akacross.mimgui').lib end)
    if ok and lib then
        local okFlag, value = pcall(function() return lib.ImGuiTabItemFlags_SetSelected end)
        if okFlag and type(value) == 'number' then TAB_SET_SELECTED = value end
    end
end

-- The page the next frame switches to, or nil (consumed once). A
-- menu.Settings.pageId that no longer matches the drawn tab (`/ab lockers` sets
-- it directly) is read as a request (`lastDrawnPage`).
local pendingPage = nil
local lastDrawnPage = nil

--[[
    The watermark: name, version and copyright, dim, bottom-right of the
    settings, update, skins and names windows (not the ATM: no room), so a
    screenshot says which build. Two short lines (it shares a band with a
    footer row). Drawn last and absolutely positioned: it costs the layout
    nothing. `small` is the 10pt face.
]]
local WATERMARK_AUTHOR = '(C) 2026 akacross'
local watermarkLines

-- Built on first draw: scriptName/scriptVersion arrive with M.init.
local function watermarkText()
    if not watermarkLines then
        watermarkLines = {
            ('%s %s'):format(tostring(scriptName), tostring(scriptVersion)),
            WATERMARK_AUTHOR,
        }
    end
    return watermarkLines
end

-- The room a footer leaves for the watermark (the update window's footers span
-- the full width and subtract this).
local function watermarkWidth()
    local lines = watermarkText()
    imgui.PushFont(fontData.small.ptr)
    local width = 0
    for i = 1, #lines do
        width = math.max(width, imgui.CalcTextSize(lines[i]).x)
    end
    imgui.PopFont()
    return width + imgui.GetStyle().ItemSpacing.x * 2
end

local watermarkPos   -- one ImVec2 for the lines' positions (one per line per frame before)
local function watermark()
    local lines = watermarkText()
    watermarkPos = watermarkPos or imgui.ImVec2(0, 0)
    imgui.PushFont(fontData.small.ptr)
    local line = imgui.GetTextLineHeight()
    -- ContentRegionMax is in cursor coordinates and excludes a visible scrollbar;
    -- ScrollY keeps the block at the visible bottom of a scrolling window.
    local right = imgui.GetWindowContentRegionMax().x
    local bottom = imgui.GetWindowHeight() - imgui.GetStyle().WindowPadding.y + imgui.GetScrollY()
    local top = bottom - line * #lines
    for i = 1, #lines do
        local text = lines[i]
        watermarkPos.x, watermarkPos.y = right - imgui.CalcTextSize(text).x, top + line * (i - 1)
        imgui.SetCursorPos(watermarkPos)
        imgui.TextDisabled('%s', text)
    end
    imgui.PopFont()
end

--- Height for a tab body: measured (akacross.style).
local bodySize = sharedStyleM.tabBodySize

-- The footer: captioned buttons in the order they are used; Update keeps its
-- status colour (the only sign an update is waiting).
local FOOTER = {
    {name = 'Save',   icon = 'SAVE',   label = 'Save',   tip = 'Write every configuration file.'},
    {name = 'Reload', icon = 'SYNC',   label = 'Reload', tip = 'Re-read every configuration file, discarding unsaved changes.'},
    {name = 'Reset',  icon = 'ERASER', label = 'Reset',  tip = 'Load the default configuration for every feature.'},
}

local footerCaptionCache = {}
local function footerCaption(entry)
    local cached = footerCaptionCache[entry.name]
    if cached then return cached end
    cached = ('%s %s'):format(getImGuiFontIcon(entry.icon), entry.label)
    footerCaptionCache[entry.name] = cached
    return cached
end

--- The side-button action of the same name, so the behaviour is not copied.
local function sideAction(name)
    for _, button in ipairs(sideMenuButtons or {}) do
        if button.name == name then return button.action end
    end
end

local function runAction(name)
    local action = sideAction(name)
    if type(action) ~= 'function' then return end
    local ok, result = pcall(action)
    if not ok then
        logToFile(('Error in %s action: %s'):format(name, removeScriptPath(result)), 'error')
    end
end

local drawFails = 0

local function renderMainSettings()
    imgui.SetCursorPosY(scaleM.f(30))
    sharedStyleM.card(CARD)
    updateUiM.banner(coreM.release)

    local mode = _str(Settings.mode)

    -- Someone wrote pageId behind the tab bar's back; honour it once.
    if pendingPage == nil and menu.Settings.pageId ~= lastDrawnPage then
        pendingPage = menu.Settings.pageId
    end

    -- The page runs in a pcall inside Begin/End (an error must not skip the
    -- EndChild/EndTabItem/EndTabBar), with bounded reporting. The font is pushed
    -- outside it, for the same balance - and must be pushed: the icon glyphs are
    -- merged into these faces only (outside them every icon is '?').
    imgui.PushFont(fontData.medium.ptr)
    local ok, err = pcall(function()
        if imgui.BeginTabBar('##abTabs') then
            for i = 1, #topMenuButtons do
                local button = topMenuButtons[i]
                local flags = (pendingPage == button.id) and TAB_SET_SELECTED or 0
                if imgui.BeginTabItem(tabCaption(button, mode), nil, flags) then
                    -- The bar owns the selection; pageId follows it.
                    menu.Settings.pageId = button.id
                    lastDrawnPage = button.id
                    if imgui.BeginChild('##abBody' .. button.id, bodySize()) then
                        if button.render then
                            local okPage, result = pcall(button.render, mode)
                            if not okPage then
                                logToFile('Error in render page function: ' .. removeScriptPath(result), 'error')
                            end
                        end
                    end
                    imgui.EndChild()
                    imgui.EndTabItem()
                end
            end
            imgui.EndTabBar()
        end
    end)
    pendingPage = nil
    if not ok then
        drawFails = drawFails + 1
        if drawFails <= 3 then
            logToFile('settings window error: ' .. removeScriptPath(err), 'error')
        end
    end

    -- Outside every child, so it cannot be scrolled away from.
    imgui.Separator()
    for i = 1, #FOOTER do
        if i > 1 then imgui.SameLine() end
        if imgui.Button(footerCaption(FOOTER[i])) then runAction(FOOTER[i].name) end
        imgui_funcs.CustomTooltip(FOOTER[i].tip)
    end

    -- The update button keeps its status colour.
    imgui.SameLine()
    -- coreM: the module table M.init handed in.
    local release = coreM.release
    local updateIcon = (updateStatusIcons[release.status] or updateStatusIcons.idle)(true)
    if imgui_funcs.CustomButton(updateIcon .. ' Update', updateButtonColor(),
            Windows.colors.hovered, Windows.colors.active, Windows.colors.text,
            nil) then
        updateUiM.open(release)
    end
    imgui_funcs.CustomTooltip('Check for and install updates.')

    -- The roleplay mode button, cycling, beside the rest of the footer.
    imgui.SameLine()
    if imgui.Button(mode ~= '' and mode or 'N/A') then
        if mode == 'Civilian' then
            setBuffer(Settings.mode, 'Faction')
        elseif mode == 'Faction' then
            setBuffer(Settings.mode, 'Family')
        else
            setBuffer(Settings.mode, 'Civilian')
        end
    end
    imgui_funcs.CustomTooltip('The roleplay mode this script runs in. Cycles Civilian - Faction - Family.')

    -- The leaf, icon-only with its tooltip, at the end of the row.
    imgui.SameLine()
    if imgui_funcs.CustomButton(getImGuiFontIcon('CANNABIS'), Windows.colors.main,
            Windows.colors.hovered, Windows.colors.active, imguiRGBA['GREEN'], nil) then
        runAction('Logo')
    end
    imgui_funcs.CustomTooltip('Click me!')

    watermark()
    imgui.PopFont()
end

--- Ask for a page by id. commands.lua calls this through menu.Settings.pageId;
--- the tab bar honours it on the next frame it draws.
function M.requestPage(id)
    pendingPage = id
end

-- The update window and its changelog page are akacross.update_ui's, over the
-- release (coreM.release).

--[[
    Skins and names windows: both edit the logged-in username's profiles
    (autobind.skins, autobind.names, on akacross.profiles) with one editor. A
    sidebar lists the profiles (the highlighted one is what the vest check
    uses); the panel edits the selected one - a URL profile fetches its list
    (read-only), a Manual profile is typed or picked. What differs is the KIND
    table below: its words, how a list is drawn, and the picker. Faction
    mode's Skins window shows the guarded factions' built-in skins, read-only.
]]
local skinsM = require('autobind.skins')
local namesM = require('autobind.names')

local PROFILE_SIDEBAR_W = 150
local skinTintDim = imgui.ImVec4(1, 1, 1, 0.35)
local skinTintHover = imgui.ImVec4(1, 1, 1, 0.7)
local profSegSize = imgui.ImVec2(0, 0)
local profAutoFetch = imgui.new.bool(false)
local profFullSize = imgui.ImVec2(0, 0)
local skinCellMin, skinCellMax = imgui.ImVec2(0, 0), imgui.ImVec2(0, 0)

local function newProfileUi(textSize)
    return {
        viewUser = nil,  -- nil follows the logged-in name
        showPicker = false, -- manual: the picker instead of the selected list
        urlBuf = imgui.new.char[512](),
        nameBuf = imgui.new.char[48](),
        textBuf = imgui.new.char[textSize](),
        textTooLong = false,
        bufProfile = nil,
        bufRevision = -1,
        editing = false,
        confirm = nil,   -- {text, action} awaiting a yes/no
        openConfirm = false,
        note = nil,      -- {text, ok, at} short feedback under the controls
        cache = {profile = nil, revision = -1, items = {}, text = ''},
    }
end

-- setBuffer (akacross.functions): clamped and zero-filled.
local function setProfileBuffer(buf, text)
    setBuffer(buf, tostring(text or ''))
end

local function profileNote(K, text, ok)
    K.ui.note = {text = text, ok = ok ~= false, at = os.clock()}
end

-- Sorted items and their text for one profile, rebuilt only when the store's
-- revision moves or another profile is shown.
local function profileItems(K, p)
    local c = K.ui.cache
    if c.profile ~= p or c.revision ~= K.mod.revision then
        c.profile, c.revision = p, K.mod.revision
        c.items = K.mod.sorted(K.mod.items(p))
        c.text = table.concat(c.items, ', ')
    end
    return c.items, c.text
end

local function syncProfileBuffers(K, p)
    local ui = K.ui
    if ui.editing then return end
    if ui.bufProfile == p and ui.bufRevision == K.mod.revision then return end
    ui.bufProfile, ui.bufRevision = p, K.mod.revision
    setProfileBuffer(ui.urlBuf, p.url)
    setProfileBuffer(ui.nameBuf, p.name)
    local _, text = profileItems(K, p)
    -- A list longer than the buffer must never be edited as text: Apply would
    -- replace it with the truncated copy.
    ui.textTooLong = #text + 1 > sizeof(ui.textBuf)
    setProfileBuffer(ui.textBuf, ui.textTooLong and '' or text)
end

local function emptyHint(text)
    imgui.Spacing()
    imgui.PushTextWrapPos(0)
    imgui.TextDisabled('%s', text)
    imgui.PopTextWrapPos()
end

--- Segmented control half. Returns true when the inactive half is clicked.
local function profileSegment(label, active, width)
    profSegSize.x, profSegSize.y = width, 0
    local c = active and Windows.colors.main or Windows.colors.mainAlt
    local clicked = imgui_funcs.CustomButton(label, c, Windows.colors.hovered, Windows.colors.active, Windows.colors.text, profSegSize)
    return clicked and not active
end

local function askProfileConfirm(K, text, action)
    K.ui.confirm = {text = text, action = action}
    K.ui.openConfirm = true
end

local function renderProfileConfirm(K)
    local ui = K.ui
    if ui.openConfirm then
        imgui.OpenPopup('##profileconfirm')
        ui.openConfirm = false
    end
    if imgui.BeginPopup('##profileconfirm') then
        local c = ui.confirm
        if c then
            imgui.Text('%s', c.text)
            imgui.Spacing()
            if imgui_funcs.CustomButton(getImGuiFontIcon('CHECK') .. ' Yes', imguiRGBA['RED'], Windows.colors.hovered, Windows.colors.active, Windows.colors.text, nil) then
                c.action()
                ui.confirm = nil
                imgui.CloseCurrentPopup()
            end
            imgui.SameLine()
            if imgui.Button('Cancel') then
                ui.confirm = nil
                imgui.CloseCurrentPopup()
            end
        else
            imgui.CloseCurrentPopup()
        end
        imgui.EndPopup()
    end
end

--[[
    Skins: image grids
]]
local allSkinIds = {}
for id = 0, skinsM.MAX_SKIN do allSkinIds[#allSkinIds + 1] = id end

--- ids: array of skin IDs. selected: set to highlight (nil = plain grid).
--- onToggle: makes each cell a button.
local function drawSkinGrid(ids, selected, onToggle)
    local startPos = imgui.GetCursorPos()
    local columns = skinGridColumns()
    local stepX = skinImageSize.x + scaleM.f(6)
    local stepY = skinImageSize.y + (skinSpacing[0] / 4) + scaleM.f(5)
    local dl = imgui.GetWindowDrawList()
    local accent = imgui.GetColorU32_Vec4(Windows.colors.main)
    for index, skinId in ipairs(ids) do
        local posX = startPos.x + ((index - 1) % columns) * stepX
        local posY = startPos.y + math.floor((index - 1) / columns) * stepY
        placeSkinCell(posX, posY)
        if imgui.IsRectVisible(skinImageSize) then
            if onToggle then
                local isSelected = selected[tostring(skinId)] == true
                imgui.PushID(skinId)
                if imgui.InvisibleButton('##skincell', skinImageSize) then onToggle(skinId) end
                imgui.PopID()
                local hovered = imgui.IsItemHovered()
                if imgui.IsItemHovered() then imgui_funcs.CustomTooltip(('Skin %d - click to %s'):format(skinId, isSelected and 'remove' or 'add')) end   -- built only when shown
                imgui.SetCursorPosX(posX)
                imgui.SetCursorPosY(posY)
                local tint = nil
                if not isSelected then tint = hovered and skinTintHover or skinTintDim end
                drawSkinImage(skinId, tint)
                if isSelected then
                    local a, b = imgui.GetItemRectMin(), imgui.GetItemRectMax()
                    skinCellMin.x, skinCellMin.y = a.x - 1, a.y - 1
                    skinCellMax.x, skinCellMax.y = b.x + 1, b.y + 1
                    dl:AddRect(skinCellMin, skinCellMax, accent, scaleM.f(4), scaleM.f(2))
                end
            else
                drawSkinImage(skinId)
                if imgui.IsItemHovered() then imgui_funcs.CustomTooltip('Skin ' .. skinId) end   -- built only when shown
            end
        end
    end
end

--[[
    Names: chips
]]
local chipSize = imgui.ImVec2(0, 0)
local nameAddBuf = imgui.new.char[32]()
local nameFilterBuf = imgui.new.char[32]()

--- Wrapping row of name chips. opts.onRemove adds an x to each chip;
--- opts.selected + opts.onToggle make each chip a toggle (the online picker).
local function drawNameChips(names, opts)
    opts = opts or {}
    local style = imgui.GetStyle()
    local avail = imgui.GetContentRegionAvail().x
    local removeW = imgui.CalcTextSize('x').x + style.FramePadding.x * 2
    local x = 0
    for i, name in ipairs(names) do
        local w = imgui.CalcTextSize(name).x + style.FramePadding.x * 2
        local total = opts.onRemove and (w + removeW) or w
        if i > 1 and x + style.ItemSpacing.x + total <= avail then
            imgui.SameLine()
            x = x + style.ItemSpacing.x + total
        else
            x = total
        end
        imgui.PushID(name)
        chipSize.x, chipSize.y = w, 0
        if opts.onToggle then
            local isSelected = opts.selected[name] == true
            local bg = isSelected and Windows.colors.main or Windows.colors.mainAlt
            if imgui_funcs.CustomButton(name, bg, Windows.colors.hovered, Windows.colors.active, Windows.colors.text, chipSize) then
                opts.onToggle(name)
            end
            imgui_funcs.CustomTooltip(isSelected and 'Click to remove' or 'Click to add')
        else
            imgui_funcs.CustomButton(name, Windows.colors.mainAlt, Windows.colors.mainAlt, Windows.colors.mainAlt, Windows.colors.text, chipSize)
            if opts.onRemove then
                imgui.SameLine(0, 0)
                if imgui_funcs.CustomButton('x', Windows.colors.mainAlt, imguiRGBA['RED'], imguiRGBA['RED'], Windows.colors.text, nil) then
                    opts.onRemove(name)
                end
                if imgui.IsItemHovered() then imgui_funcs.CustomTooltip('Remove ' .. name) end   -- built only when shown
            end
        end
        imgui.PopID()
    end
end

-- Connected players' nicknames, refreshed at most once a second.
local onlineCache = {at = -math.huge, list = {}, filter = nil, filtered = {}}
local function onlinePlayers(filter)
    local now = os.clock()
    if now - onlineCache.at >= 1 then
        onlineCache.at = now
        local list = {}
        if isSampAvailable() then
            local okMax, maxId = pcall(sampGetMaxPlayerId, false)
            for id = 0, okMax and tonumber(maxId) or -1 do
                if isValidPlayerId(id) then
                    local nick = sampGetPlayerNickname(id)
                    if type(nick) == 'string' and nick ~= '' then list[#list + 1] = nick end
                end
            end
        end
        onlineCache.list = namesM.sorted((function()
            local set = {}
            for _, n in ipairs(list) do set[n] = true end
            return set
        end)())
        onlineCache.filter = nil
    end
    if onlineCache.filter ~= filter then
        onlineCache.filter = filter
        local needle, out = filter:lower(), {}
        for _, n in ipairs(onlineCache.list) do
            if needle == '' or n:lower():find(needle, 1, true) then out[#out + 1] = n end
        end
        onlineCache.filtered = out
    end
    return onlineCache.filtered, #onlineCache.list
end

--[[
    Kinds
]]
local skinsKind = {
    id = 'skins', mod = skinsM, ui = newProfileUi(2048),
    word = 'skin', words = 'skins', Words = 'Skins',
    urlSourceTip = 'Fetch the list from a URL, such as an akacross.com skin list share link.',
    urlTip = 'Skin list URL. Each akacross.com list (1-5) has its own share URL;\npaste your own to use your lists.',
    textTip = 'Skin IDs separated by commas or spaces. Ranges work: 280-288',
    pickerLabel = 'All skins',
    pickerTip = 'Show every skin and click to add or remove.',
    emptyUrl = 'This list is empty. Fetch it, or check the URL.',
    emptyManual = 'No skins yet. Open "All skins" and click the ones to guard, or type IDs above.',
    drawList = function(K, p, items) drawSkinGrid(items) end,
    drawPicker = function(K, p)
        drawSkinGrid(allSkinIds, p.skins, function(skinId) skinsM.toggleSkin(p, skinId) end)
    end,
}

local namesKind = {
    id = 'names', mod = namesM, ui = newProfileUi(16384),
    word = 'name', words = 'names', Words = 'Names',
    urlSourceTip = 'Fetch the list from a URL: a JSON array of names.',
    urlTip = 'Name list URL: a JSON array of names, or {"names": [...]}.',
    textTip = 'Names separated by commas, spaces or new lines.',
    pickerLabel = 'Online',
    pickerTip = 'Show the players on the server and click to add or remove.',
    emptyUrl = 'This list is empty. Fetch it, or check the URL.',
    emptyManual = 'No names yet. Add one below, pick from "Online", or type names above.',
    extraUserRow = function()
        local label = 'Use Names'
        imgui.SameLine(imgui.GetWindowContentRegionWidth() - imgui.CalcTextSize(label).x - imgui.GetFrameHeight() - imgui.GetStyle().ItemInnerSpacing.x)
        imgui.Checkbox(label, AutoVest.useNames)
        imgui_funcs.CustomTooltip('Guard the players in your active name profile, whatever the mode.')
    end,
    drawList = function(K, p, items)
        if p.source == 'manual' then
            local label = getImGuiFontIcon('PLUS') .. ' Add'
            local btnW = imgui.CalcTextSize(label).x + imgui.GetStyle().FramePadding.x * 2
            imgui.PushItemWidth(math.min(scaleM.f(220), imgui.GetContentRegionAvail().x - btnW - imgui.GetStyle().ItemSpacing.x))
            local submitted = imgui.InputText('##nameadd', nameAddBuf, sizeof(nameAddBuf), imgui.InputTextFlags.EnterReturnsTrue)
            imgui.PopItemWidth()
            if imgui.IsItemActive() then K.ui.editing = true end
            imgui_funcs.CustomTooltip('Type a name and press Enter')
            imgui.SameLine()
            if imgui.Button(label) or submitted then
                local name = _str(nameAddBuf)
                if namesM.add(p, name) then
                    setProfileBuffer(nameAddBuf, '')
                    profileNote(K, ('Added %s.'):format(namesM.normalize(name)))
                elseif namesM.normalize(name) then
                    profileNote(K, 'Already in the list.', false)
                else
                    profileNote(K, 'Not a valid SA-MP name.', false)
                end
            end
            imgui.Spacing()
        end
        if #items == 0 then
            emptyHint(p.source == 'url' and K.emptyUrl or K.emptyManual)
            return
        end
        drawNameChips(items, {onRemove = p.source == 'manual' and function(name) namesM.remove(p, name) end or nil})
    end,
    drawPicker = function(K, p)
        local icon = getImGuiFontIcon('SEARCH')
        imgui.AlignTextToFramePadding()
        imgui.Text('%s', icon)
        imgui.SameLine()
        imgui.PushItemWidth(scaleM.f(220))
        imgui.InputText('##namefilter', nameFilterBuf, sizeof(nameFilterBuf))
        imgui.PopItemWidth()
        imgui_funcs.CustomTooltip('Filter the players online')
        local list, total = onlinePlayers(_str(nameFilterBuf))
        imgui.SameLine()
        imgui.TextDisabled('%s', ('%d of %d online'):format(#list, total))
        imgui.Spacing()
        if total == 0 then
            emptyHint('No players online, or not connected to a server.')
            return
        end
        drawNameChips(list, {selected = p.names, onToggle = function(name) namesM.toggle(p, name) end})
    end,
}

--[[
    The editor
]]
local function renderProfileUserRow(K, current, viewing)
    local mod, ui = K.mod, K.ui
    imgui.AlignTextToFramePadding()
    imgui.Text('%s', getImGuiFontIcon('USER'))
    if imgui.IsItemHovered() then imgui_funcs.CustomTooltip(K.Words .. ' profiles are stored per username.\nThe one you are logged in as is marked (you).') end   -- built only when shown
    imgui.SameLine()
    imgui.PushItemWidth(scaleM.f(190))
    if imgui.BeginCombo('##profuser', viewing == current and (viewing .. ' (you)') or viewing) then
        for _, name in ipairs(mod.userNames()) do
            local label = name == current and (name .. ' (you)') or name
            if imgui.Selectable(label, name == viewing) then
                ui.viewUser = name ~= current and name or nil
                ui.bufProfile = nil
            end
        end
        imgui.EndCombo()
    end
    imgui.PopItemWidth()

    local users = mod.userNames()
    if #users > 1 then
        imgui.SameLine()
        imgui.PushItemWidth(scaleM.f(130))
        if imgui.BeginCombo('##profcopy', getImGuiFontIcon('CLONE') .. ' Copy from') then
            for _, name in ipairs(users) do
                if name ~= viewing and imgui.Selectable(name) then
                    askProfileConfirm(K, ("Replace every %s profile of %s with a copy of %s's?"):format(K.word, viewing, name), function()
                        mod.copyUser(name, viewing)
                        ui.bufProfile = nil
                        profileNote(K, ("Copied %s's profiles."):format(name))
                    end)
                end
            end
            imgui.EndCombo()
        end
        imgui.PopItemWidth()
        imgui_funcs.CustomTooltip('Copy another username\'s profiles into this one.')
    end

    if viewing ~= current then
        imgui.SameLine()
        if imgui.Button(getImGuiFontIcon('TRASH') .. '##profuserdel') then
            askProfileConfirm(K, ('Delete every %s profile stored for %s?'):format(K.word, viewing), function()
                mod.removeUser(viewing)
                ui.viewUser = nil
            end)
        end
        imgui_funcs.CustomTooltip('Delete this username\'s profiles.')
    end

    if K.extraUserRow then K.extraUserRow(K) end
end

local function renderProfileSidebar(K, user, viewing)
    local mod, ui = K.mod, K.ui
    sharedStyleM.section('Profiles')
    if imgui.IsItemHovered() then imgui_funcs.CustomTooltip(('The highlighted profile is the list autobind uses while you play as %s.'):format(viewing)) end   -- built only when shown
    local rowH = scaleM.f(24)
    local width = imgui.GetContentRegionAvail().x
    for index, p in ipairs(user.profiles) do
        local isActive = index == user.active
        profFullSize.x, profFullSize.y = width, rowH
        imgui.PushID(index)
        local rowY = imgui.GetCursorPosY()
        if imgui.Selectable('##profile', isActive, 0, profFullSize) then
            mod.setActive(index, viewing)
        end
        imgui_funcs.CustomTooltip(p.source == 'url' and p.url or 'Manual list')
        imgui.SameLine(scaleM.f(6))
        imgui.SetCursorPosY(rowY + (rowH - imgui.GetTextLineHeight()) / 2)
        imgui.Text('%s', getImGuiFontIcon(p.source == 'url' and 'LINK' or 'PEN'))
        imgui.SameLine(scaleM.f(26))
        imgui.Text('%s', p.name)
        local countText = tostring(p.count or 0)
        imgui.SameLine(width - imgui.CalcTextSize(countText).x - scaleM.f(6))
        imgui.TextDisabled('%s', countText)
        imgui.SetCursorPosY(rowY + rowH + imgui.GetStyle().ItemSpacing.y)
        imgui.PopID()
    end
    imgui.Spacing()
    profFullSize.x, profFullSize.y = width, 0
    if imgui.Button(getImGuiFontIcon('PLUS') .. ' New profile', profFullSize) then
        mod.addProfile('', viewing)
        ui.showPicker = true
        ui.bufProfile = nil
    end
    imgui_funcs.CustomTooltip('Adds an empty Manual profile and makes it active.')
end

local function profileStatusText(K, p)
    if K.mod.isFetching(p) then return 'Fetching...', true end
    local err = K.mod.lastError(p)
    if err then return 'Fetch failed: ' .. err, false end
    if p.source == 'url' then
        if (p.fetchedAt or 0) == 0 then return 'Not fetched yet', true end
        return ('%d %s, fetched %s'):format(p.count or 0, K.words, timeAgoString(p.fetchedAt)), true
    end
    return ('%d %s selected'):format(p.count or 0, K.words), true
end

local function renderProfileEditor(K, user, viewing)
    local mod, ui = K.mod, K.ui
    local p, index = user.profiles[user.active], user.active
    syncProfileBuffers(K, p)
    ui.editing = false
    local spacing = imgui.GetStyle().ItemSpacing.x

    -- name + delete
    local trash = getImGuiFontIcon('TRASH')
    local trashW = imgui.CalcTextSize(trash).x + imgui.GetStyle().FramePadding.x * 2
    imgui.PushItemWidth(imgui.GetContentRegionAvail().x - trashW - spacing)
    imgui.InputText('##profname', ui.nameBuf, sizeof(ui.nameBuf))
    imgui.PopItemWidth()
    if imgui.IsItemActive() then ui.editing = true end
    if imgui.IsItemDeactivatedAfterEdit() then mod.renameProfile(p, _str(ui.nameBuf)) end
    imgui_funcs.CustomTooltip('Profile name')
    imgui.SameLine()
    if #user.profiles > 1 then
        if imgui.Button(trash .. '##profdel') then
            askProfileConfirm(K, ('Delete the profile "%s"?'):format(p.name), function()
                mod.removeProfile(index, viewing)
                ui.bufProfile = nil
            end)
        end
        imgui_funcs.CustomTooltip('Delete this profile')
    else
        imgui.TextDisabled('%s', trash)
        imgui_funcs.CustomTooltip('The last profile cannot be deleted.')
    end

    -- source
    local half = (imgui.GetContentRegionAvail().x - spacing) / 2
    if profileSegment(getImGuiFontIcon('LINK') .. ' URL', p.source == 'url', half) then
        mod.setSource(p, 'url')
        ui.showPicker = false
    end
    imgui_funcs.CustomTooltip(K.urlSourceTip)
    imgui.SameLine()
    if profileSegment(getImGuiFontIcon('PEN') .. ' Manual', p.source == 'manual', half) then
        mod.setSource(p, 'manual')
        ui.showPicker = true
    end
    if imgui.IsItemHovered() then imgui_funcs.CustomTooltip(('Pick %s yourself. The current list is kept as the starting point.'):format(K.words)) end   -- built only when shown

    if p.source == 'url' then
        local label = getImGuiFontIcon('DOWNLOAD') .. ' Fetch'
        local btnW = imgui.CalcTextSize(label).x + imgui.GetStyle().FramePadding.x * 2
        imgui.PushItemWidth(imgui.GetContentRegionAvail().x - btnW - spacing)
        if imgui.InputText('##profurl', ui.urlBuf, sizeof(ui.urlBuf), imgui.InputTextFlags.EnterReturnsTrue) then
            mod.setUrl(p, _str(ui.urlBuf))
            mod.fetch(p)
        end
        imgui.PopItemWidth()
        if imgui.IsItemActive() then ui.editing = true end
        if imgui.IsItemDeactivatedAfterEdit() then mod.setUrl(p, _str(ui.urlBuf)) end
        imgui_funcs.CustomTooltip(K.urlTip)
        imgui.SameLine()
        if imgui.Button(label) then
            mod.setUrl(p, _str(ui.urlBuf))
            mod.fetch(p, function(ok, result)
                if ok then profileNote(K, ('Fetched %d %s.'):format(result, K.words)) end
            end)
        end
        imgui_funcs.CustomTooltip('Replace this list with the one at the URL. A failed fetch keeps the current list.')

        profAutoFetch[0] = p.autoFetch == true
        if imgui.Checkbox('Auto-fetch', profAutoFetch) then mod.setAutoFetch(p, profAutoFetch[0]) end
        imgui_funcs.CustomTooltip('Fetch at startup and whenever this profile becomes active.')
        imgui.SameLine()
    else
        local label = getImGuiFontIcon('CHECK') .. ' Apply'
        local btnW = imgui.CalcTextSize(label).x + imgui.GetStyle().FramePadding.x * 2
        if ui.textTooLong then
            imgui.AlignTextToFramePadding()
            imgui.TextDisabled('%s', ('Too many %s to edit as text - use the list below.'):format(K.words))
        else
            imgui.PushItemWidth(imgui.GetContentRegionAvail().x - btnW - spacing)
            local submitted = imgui.InputText('##proftext', ui.textBuf, sizeof(ui.textBuf), imgui.InputTextFlags.EnterReturnsTrue)
            imgui.PopItemWidth()
            if imgui.IsItemActive() then ui.editing = true end
            imgui_funcs.CustomTooltip(K.textTip)
            imgui.SameLine()
            if imgui.Button(label) or submitted then
                local set, count, invalid = mod.parseText(_str(ui.textBuf))
                mod.setItems(p, set)
                if #invalid > 0 then
                    profileNote(K, ('%d %s set, ignored: %s'):format(count, K.words, table.concat(invalid, ' ', 1, math.min(#invalid, 6))), false)
                else
                    profileNote(K, ('%d %s set.'):format(count, K.words))
                end
                ui.bufProfile = nil
            end
        end

        local third = (imgui.GetContentRegionAvail().x - spacing * 2) / 3
        if profileSegment('Selected', not ui.showPicker, third) then ui.showPicker = false end
        imgui.SameLine()
        if profileSegment(K.pickerLabel, ui.showPicker, third) then ui.showPicker = true end
        imgui_funcs.CustomTooltip(K.pickerTip)
        imgui.SameLine()
        profSegSize.x, profSegSize.y = third, 0
        if imgui.Button(getImGuiFontIcon('ERASER') .. ' Clear', profSegSize) and (p.count or 0) > 0 then
            askProfileConfirm(K, ('Remove all %d %s from "%s"?'):format(p.count, K.words, p.name), function()
                mod.setItems(p, {})
            end)
        end
    end

    -- status line + copy
    local status, ok = profileStatusText(K, p)
    local note = ui.note
    if note and os.clock() - note.at < 4 then status, ok = note.text, note.ok end
    local copyLabel = getImGuiFontIcon('COPY')
    imgui.AlignTextToFramePadding()
    if ok then imgui.TextDisabled('%s', status) else imgui_funcs.TextColoredRGB('{FF6B6B}' .. status) end
    imgui.SameLine(imgui.GetWindowContentRegionWidth() - imgui.CalcTextSize(copyLabel).x - imgui.GetStyle().FramePadding.x * 2)
    if imgui.Button(copyLabel .. '##profcopyitems') then
        local _, text = profileItems(K, p)
        setClipboardText(text)
        profileNote(K, K.Words .. ' copied.')
    end
    if imgui.IsItemHovered() then imgui_funcs.CustomTooltip('Copy the ' .. K.words) end   -- built only when shown

    imgui.Separator()
    if imgui.BeginChild('##proflist', imgui.ImVec2(0, 0)) then
        local items = profileItems(K, p)
        if p.source == 'manual' and ui.showPicker then
            K.drawPicker(K, p)
        elseif K.id == 'skins' and #items == 0 then
            emptyHint(p.source == 'url' and K.emptyUrl or K.emptyManual)
        else
            K.drawList(K, p, items)
        end
    end
    imgui.EndChild()
end

--- The whole window body for one kind: user row, sidebar, editor.
local function renderProfileWindow(K)
    local current = K.mod.currentUser()
    local viewing = K.ui.viewUser or current
    renderProfileUserRow(K, current, viewing)
    local user = K.mod.user(viewing)
    if viewing ~= current then
        imgui.TextDisabled('%s', ('These profiles apply when you play as %s.'):format(viewing))
    end
    imgui.Spacing()

    if imgui.BeginChild('##profsidebar', imgui.ImVec2(scaleM.f(PROFILE_SIDEBAR_W), 0)) then
        renderProfileSidebar(K, user, viewing)
    end
    imgui.EndChild()
    imgui.SameLine()
    if imgui.BeginChild('##profeditor', imgui.ImVec2(0, 0), imgui.ChildFlags.None, imgui.WindowFlags.NoScrollbar + imgui.WindowFlags.NoScrollWithMouse) then
        renderProfileEditor(K, user, viewing)
    end
    imgui.EndChild()
end

local function renderFactionSkins()
    local skinList = cachedList("factionSkins", 0.25, function()
        local list, active = {}, {}
        for skinId in pairs(factions.skins) do list[#list + 1] = tonumber(skinId) end
        table.sort(list)
        for name in pairs(factions.active) do active[#active + 1] = name end
        table.sort(active)
        return { list = list, status = 'Guarding: ' .. (#active > 0 and table.concat(active, ', ') or 'none') }
    end)

    sharedStyleM.card({
        title = function() return 'Faction skins' end,
        right = function() return 'read-only' end,
        status = function() return skinList.status end,
    })
    imgui.PushTextWrapPos(0)
    imgui.TextDisabled('%s', 'These are the skins the factions you guard use. They are built into autobind and are only checked when "Use Skins" is on; otherwise guarding goes by player colour.')
    imgui.PopTextWrapPos()
    imgui.Separator()
    if imgui.BeginChild('##factionskins', imgui.ImVec2(0, 0)) then
        if #skinList.list == 0 then
            emptyHint('No faction is being guarded right now.')
        else
            drawSkinGrid(skinList.list)
        end
    end
    imgui.EndChild()
end

local function renderSkins()
    waitAndLoadTexture("skins") -- on-demand: atlas loads on first open
    local mode = _str(Settings.mode)
    imgui.PushFont(fontData.medium.ptr)
    imgui.SetCursorPos(cursorMenuPos)
    if imgui.BeginChild('##skinsbody', imgui.ImVec2(0, 0), imgui.ChildFlags.None, imgui.WindowFlags.NoScrollbar + imgui.WindowFlags.NoScrollWithMouse) then
        if mode == "Faction" then
            renderFactionSkins()
        else
            renderProfileWindow(skinsKind)
        end
        renderProfileConfirm(skinsKind)
    end
    imgui.EndChild()
    watermark()
    imgui.PopFont()
end

local function renderNames()
    imgui.PushFont(fontData.medium.ptr)
    imgui.SetCursorPos(cursorMenuPos)
    if imgui.BeginChild('##namesbody', imgui.ImVec2(0, 0), imgui.ChildFlags.None, imgui.WindowFlags.NoScrollbar + imgui.WindowFlags.NoScrollWithMouse) then
        renderProfileWindow(namesKind)
        renderProfileConfirm(namesKind)
    end
    imgui.EndChild()
    watermark()
    imgui.PopFont()
end

local renderATMTargetInput -- forward declaration: renderATM calls it, defined below

-- --------------------------------------------------------------------------
-- ATM helpers
-- --------------------------------------------------------------------------
-- Disabled button colours (a widget state; they never scale).
local ATM_DISABLED_BG   = imgui.ImVec4(0.24, 0.24, 0.26, 1)
local ATM_DISABLED_TEXT = imgui.ImVec4(0.55, 0.55, 0.58, 1)
local ATM_AMOUNT_HINT   = "{C86464}Enter a whole amount above 0."

-- The amount the three buttons act on, or nil when the box does not hold one:
-- whole numbers only, no sign or exponent (it feeds a chat command). Parsed in
-- one place for all three.
local function atmAmount()
    local raw = _str(menu.ATM.inputAmount):trim()
    if raw == "" or raw:find("%D") then return nil end
    local n = tonumber(raw)
    if not n or n <= 0 then return nil end
    return n
end

-- Resolve a typed name to a connected player at most once per 250 ms; a single
-- slot, invalidated by a changed query as well as by age.
local atmTarget = {query = nil, stamp = 0, result = {}}
local function atmTargetLookup(query)
    local now = os.clock()
    if atmTarget.query == query and now - atmTarget.stamp < 0.25 then
        return atmTarget.result
    end
    local wanted = query:lower():gsub("_", " ")
    local found = {}
    for i = 0, 500 do
        if sampIsPlayerConnected(i) then
            local name = sampGetPlayerNickname(i)
            if name and name:lower():gsub("_", " ") == wanted then
                found.id, found.name = i, name:gsub("_", " ")
                break
            end
        end
    end
    atmTarget.query, atmTarget.stamp, atmTarget.result = query, now, found
    return found
end

-- One send button, greyed and inert when the amount is not usable (beside
-- atmAmount, so the look and the guard cannot drift).
local function atmSendButton(label, enabled, color, hovered, active)
    if not enabled then
        imgui_funcs.CustomButton(label, ATM_DISABLED_BG, ATM_DISABLED_BG,
            ATM_DISABLED_BG, ATM_DISABLED_TEXT, atmBtnSize)
        return false
    end
    return imgui_funcs.CustomButton(label, color, hovered, active,
        imguiRGBA["WHITE"], atmBtnSize)
end

-- The ATM body. EndChild is unconditional (BeginChild pushes a window whatever
-- it returns), and both fonts are pushed and popped wholly inside the child
-- (ImGui 1.92 checks stack sizes across Begin*/End*).
local function renderATM()
    local shown = imgui.BeginChild("##atm_content", atmChildSize, imgui.ChildFlags.None,
        imgui.WindowFlags.NoScrollbar + imgui.WindowFlags.NoScrollWithMouse)
    if shown then
        imgui.PushFont(fontData.large.ptr)
        imgui.SetCursorPosX(0)
        imgui.SetCursorPosY(0)

        local cashText = string.format("{%06x}Cash:{STANDART} ${FFFFFF}%s", clr_REALGREEN, formatNumber(menu.ATM.handBalance[0]))
        imgui.SetCursorPosX((menu.ATM.size.x - imgui_funcs.calcTextSize(cashText).x) / 1.5)
        imgui_funcs.TextColoredRGB(cashText)

        local bankText = string.format("{%06x}Bank:{STANDART} ${FFFFFF}%s", clr_REALGREEN, formatNumber(menu.ATM.bankBalance[0]))
        imgui.SetCursorPosX((menu.ATM.size.x - imgui_funcs.calcTextSize(bankText).x) / 1.5)
        imgui_funcs.TextColoredRGB(bankText)

        imgui.PopFont()

        imgui.SetCursorPosY(scaleM.f(60))
        imgui.PushFont(fontData.medium.ptr)

        imgui.SetCursorPosX(scaleM.f(30))
        imgui.AlignTextToFramePadding()
        imgui.Text("Amount:")
        imgui.SameLine()
        imgui.PushItemWidth(scaleM.f(160))
        imgui.InputText("##atm_amount", menu.ATM.inputAmount, sizeof(menu.ATM.inputAmount))
        imgui.PopItemWidth()

        imgui.SetCursorPosY(imgui.GetCursorPosY() + scaleM.f(15))
        imgui.SetCursorPosX(scaleM.f(30))
        renderATMTargetInput()

        -- Parsed and validated once (tonumber of an empty box is nil, and `nil > 0`
        -- would throw out of the render callback); the buttons say why they will
        -- not fire.
        local amount = atmAmount()
        local enabled = amount ~= nil

        imgui.SetCursorPosY(imgui.GetCursorPosY() + scaleM.f(30))
        imgui.SetCursorPosX((menu.ATM.size.x - scaleM.f(325)) / 2)
        if atmSendButton("Deposit", enabled, atmDepositColor, atmDepositHoverClr, atmDepositActClr) then
            sampSendChat("/adeposit " .. amount)
        end
        imgui.SameLine(nil, atmBtnSpacing[0])
        if atmSendButton("Withdraw", enabled, atmWithdrawColor, atmWithdrawHoverClr, atmWithdrawActClr) then
            sampSendChat("/awithdraw " .. amount)
        end
        imgui.SameLine(nil, atmBtnSpacing[0])
        if atmSendButton("Transfer", enabled, atmTransferColor, atmTransferHoverClr, atmTransferActClr) then
            sampSendChat("/atransfer " .. amount)
        end

        -- Silent while the box is empty ("not finished typing").
        local raw = _str(menu.ATM.inputAmount)
        if not enabled and raw ~= "" then
            imgui.SetCursorPosY(imgui.GetCursorPosY() + scaleM.f(6))
            imgui.SetCursorPosX((menu.ATM.size.x - imgui_funcs.calcTextSize(ATM_AMOUNT_HINT).x) / 2)
            imgui_funcs.TextColoredRGB(ATM_AMOUNT_HINT)
        end

        imgui.PopFont()
    end
    imgui.EndChild()
end

function renderATMTargetInput() -- assigns the forward-declared local above
    imgui.PushItemWidth(scaleM.f(160))
    local input_str = str(menu.ATM.inputTarget)
    if input_str == "" then
        imgui.PushStyleColor(imgui.Col.Text, imgui.ImVec4(0.5, 0.5, 0.5, 1.0))
        if imgui.InputText("##atm_target", menu.ATM._targetPlaceholder, 32) then
            if _str(menu.ATM._targetPlaceholder) == "" then
                setBuffer(menu.ATM._targetPlaceholder, "ID or Username...")
            else
                copy(menu.ATM.inputTarget, menu.ATM._targetPlaceholder, sizeof(menu.ATM._targetPlaceholder))
            end
        end
        if imgui.IsItemHovered() then
            setBuffer(menu.ATM._targetPlaceholder, "")
        else
            if _str(menu.ATM._targetPlaceholder) ~= "ID or Username..." then
                setBuffer(menu.ATM._targetPlaceholder, "ID or Username...")
            end
        end
        imgui.PopStyleColor()
    else
        if menu.ATM._targetFocus[0] then
            imgui.SetKeyboardFocusHere(0)
            menu.ATM._targetFocus[0] = false
        end
        -- The I-beam only while this field is hovered. A per-frame ImGui cursor
        -- shape, outside akacross.cursor.
        imgui.InputText("##atm_target", menu.ATM.inputTarget, sizeof(menu.ATM.inputTarget))
        if imgui.IsItemHovered() then
            imgui.SetMouseCursor(imgui.MouseCursor.TextInput)
        end
    end
    imgui.PopItemWidth()
    imgui.SameLine()
    if input_str == "" then
        imgui.TextColored(imgui.ImVec4(1, 1, 1, 1), "ID or Username...")
    else
        local id = tonumber(input_str)
        if id and id >= 0 and id <= 500 then
            if sampIsPlayerConnected(id) then
                local playerName = sampGetPlayerNickname(id):gsub("_", " ")
                imgui.TextColored(imgui.ImVec4(0, 1, 0, 1), string.format("%s.", playerName))
            else
                imgui.TextColored(imgui.ImVec4(1, 0, 0, 1), "Disconnected.")
            end
        else
            -- Resolved at most once per 250 ms through a single-slot cache (not
            -- the shared `cachedList`, which never evicts and would gain an entry
            -- per keystroke).
            local match = atmTargetLookup(input_str)
            if match.id then
                imgui.TextColored(imgui.ImVec4(0, 1, 0, 1), string.format("ID %d: %s", match.id, match.name))
            else
                imgui.TextColored(imgui.ImVec4(1, 0, 0, 1), "Invalid ID/Name.")
            end
        end
    end
end

-- Entry-facing wiring points (renderFunctions / settings tabs).
M.renderAutoBind = renderAutoBind
M.renderDisplay = renderDisplay
M.renderColors = renderColors
M.renderGuard = renderGuard
M.renderGroups = renderGroups
M.renderMainSettings = renderMainSettings
M.renderSkins = renderSkins
M.renderNames = renderNames
M.renderATM = renderATM

return M
