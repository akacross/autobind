--[[
    autobind.ui.menus - settings-window tab/menu renderers split out of
    autobind.lua. Loaded with require() into the same Lua state.

    De-globalized: every renderer is module-local; the entry binds `menusM`
    and wires renderFunctions / settings tabs to menusM.render*.
    Entry-script locals used by the Settings/Confirm tabs are injected via
    M.init(core); SKINS_ATLAS co-moved (only renderSkins/renderNames use it).
    UI-state globals (topMenuButtons, ...) still live in
    autobind.lua.
]]

local M = { _VERSION = '0.3.5' }

-- render-path locals: every renderer in this file runs per frame while its
-- window is open; resolving imgui/imgui_funcs as globals on each of the
-- hundreds of calls per frame is wasted work (same cached instances the
-- dependency loop later injects into _G)
local imgui = require('mimgui')
local imgui_funcs = require('akacross.imgui_funcs')
-- cached (entry loads commands earlier); bound once so the many
-- "/<cmd>" label sites read clientCommands.<name>.cmd unchanged
local clientCommands = require('autobind.commands').clientCommands
-- ui/widgets + ui/style (entry loads both earlier); bound by name so the
-- render sites below read unchanged
local widgetsM = require('autobind.ui.widgets')
local styleM = require('autobind.ui.style')
local scaleM = require('autobind.ui.scale') -- Phase 2 inline sweep: scaleM.f() is a non-allocating scalar, safe on render paths
local getImGuiFontIcon, createFontMenuElement = widgetsM.getImGuiFontIcon, widgetsM.createFontMenuElement
local imguiRGBA, pivotTypes = styleM.imguiRGBA, styleM.pivotTypes
-- The update button's colour follows the update state, which is the only cue
-- that one is waiting. Bound here rather than read as a global: the entry
-- binds it as a local of its own, and that is not visible from this module.
local updateButtonColor = styleM.updateButtonColor
local editColor, comparePivots, findPivotIndex = styleM.editColor, styleM.comparePivots, styleM.findPivotIndex
-- The Display/Colors section: undoColor is autobind's own widget, and the
-- accent editors re-apply the theme through apply_custom_style, which is now a
-- one-line delegation into akacross.style.
local undoColor, apply_custom_style = styleM.undoColor, styleM.apply_custom_style
-- The x where a colour row's caption starts, so the swatches line up in a
-- column. Same 195 vstorage and wanted use, for the same reason: these panels
-- sit next to each other and a different gutter reads as a different program.
local SWATCH_X = 195
local setDonorGuardTime = require('autobind.vest').setDonorGuardTime -- cached (entry loads vest earlier)
--[[
    akacross.style - the theme, and its section/card helpers.

    Bound as `sharedStyleM` rather than `styleM` because `styleM` is
    autobind.ui.style, which is still a real module: it owns the imguiRGBA
    palette, the window chrome and undoColor. What it no longer owns is a
    theme. Since ui/style.lua 0.3.0 its apply_custom_style is a one-line call
    into THIS module, which takes autobind's accent as an argument.

    That is also why `section` now draws in the user's accent instead of the
    shared purple: the heading colour is derived when apply() runs, so there is
    one accent per mod and it reaches the frame and the headings inside it
    alike. Before, this window wore two.
]]
local sharedStyleM = require('akacross.style')

-- Short-TTL caches for per-frame data-model rebuilds (UI plan Phase C):
-- these windows rebuilt + sorted their lists EVERY frame; 250 ms staleness
-- is imperceptible in a settings window and, unlike dirty flags, cannot
-- miss a mutation site.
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
local coreM -- the core module table itself (update check/script, fetch helpers, update state)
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

-- names added via the "Add Name" button but not yet renamed; co-moved from
-- the entry (renderNames is the only consumer)
local NewNames = {}

local SKINS_ATLAS = {
    atlas_sizes = { { 4010, 3928 } },
    cell_size = { 165, 300 },
    padding = 2,
}

local applyUIScale = false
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

    sharedStyleM.section("Peds")
    imgui.Indent()
    createFontMenuElement("PedsCount", "Peds", Elements.PedsCount, false)
    imgui.Unindent()

    sharedStyleM.section("Auto Find")
    imgui.Indent()

    imgui.Checkbox(string.format("Autofind %s", Automation.autoFind[0] and "Enabled" or "Disabled"), Automation.autoFind)
    imgui_funcs.CustomTooltip("When this is disabled all features related to auto finding will be disabled.")

    createFontMenuElement("AutoFind", "Auto Find", Elements.AutoFind, false)
    imgui.Unindent()

    imgui.PopFont()
end

--[[
    THE DISPLAY TAB.

    This was the tail of renderAutoBind - the UI-scale slider and the colour
    editors sat underneath that page's feature toggles, so "how the mod looks"
    and "what the mod does" shared one scroll. It is a tab of its own now, which
    is also how the settings reach it: /ab editcolors opens this page directly
    rather than the Autobind page with a scroll to the bottom.

    Its own PushFont/PopFont pair, because it is no longer inside
    renderAutoBind's.
]]
local function renderDisplay()
    imgui.PushFont(fontData.medium.ptr)

    --[[
        DISPLAY - the UI section, in the shape every other mod in the runtime
        already uses.

        vstorage, wanted and driving all lay their UI options out with
        akacross.style's labelled()/endLabelled() gutter and group the colours
        under their own heading. autobind used none of those: the scale slider
        set its own PushItemWidth, its two buttons hung off a SameLine after it,
        and the colours lived in a SEPARATE floating "Color Editor" window
        opened by /ab editcolors - raw imgui.Begin, never registered with
        akacross.window, positioned at a hard-coded unscaled ImVec2(10, 610)
        that lands off-screen below 720p, and with a manual "Re-Apply Style"
        button because nothing re-applied on change.

        It is one section here now, laid out like its siblings.
    ]]
    sharedStyleM.section("Display")

    -- UI-scale slider (Phase 3/4): a multiplier on top of the automatic
    -- resolution scaling. Changes are STAGED (applyUIScale) and committed by
    -- Apply, so the constants rebuild once rather than on every drag frame.
    -- Persisted via Settings.uiScale (saved on exit).
    sharedStyleM.labelled("UI scale")
    if imgui.SliderFloat("##abUiScale", Settings.uiScale, 0.5, 5.0, "%.2fx") then
        applyUIScale = true
    end
    sharedStyleM.endLabelled()
    imgui_funcs.CustomTooltip("Multiplier on top of automatic resolution scaling.\n1.00x = auto only, higher = larger. Click Apply to commit (saved on exit).")

    -- Flag the change; the entry commits it on the render thread (before-frame):
    -- recompute + font-atlas re-bake + style. Must NOT do the mimgui work here.
    if imgui.Button("Apply UI Scale") then
        if applyUIScale then
            uiScaleDirty = true
            applyUIScale = false
            formattedAddChatMessage(("UI Scale applied (%.2fx)."):format(Settings.uiScale[0]), clr_GREEN)
        else
            formattedAddChatMessage("UI Scale is already applied.", clr_YELLOW)
        end
    end
    imgui_funcs.CustomTooltip("Commit the scale above: rebuilds the layout constants and re-bakes the fonts.")

    imgui.SameLine()
    -- recenter the openable menu windows (overlays keep their user-set HUD
    -- position); the on-load clamp already prevents a hard off-screen lockout,
    -- so this is a manual convenience.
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

    --[[
        Whether a menu left open when you quit comes back open next launch.

        sharedStyleM.toggle is the runtime's state-carrying checkbox - it
        appends On/Off to the caption, which is the convention the sibling mods
        use for anything whose state you want to read without hunting for the
        tick. Its `id` argument is the ImGui id, so the caption can change with
        the state without the widget losing identity.

        The change takes effect at the NEXT launch by construction: the restore
        happens once at startup (see Settings.restoreOpenWindows in the entry),
        so the note says so rather than leaving the user to wonder why nothing
        moved.
    ]]
    sharedStyleM.toggle("Reopen menus on launch", "abRestoreWins",
        Settings.restoreOpenWindows)
    imgui_funcs.CustomTooltip("On: a menu left open when you quit comes back open next launch.\nOff: autobind always starts with every menu closed.\nWhich windows were open is still recorded either way, so turning this\nback on restores what you had. Applies from the next launch.")

    imgui.PopFont()
end

--[[
    COLORS - the accent, and the chrome derived from it.

    Its own tab since b55. It was the second half of Display, and at the
    window's 480px design height the last picker ("Text") sat under the fold
    behind a scrollbar - on the one page whose whole job is to be looked at
    while you change it. Four rows of scale and window options above six
    colour rows is more than the page holds, and they are two different jobs
    anyway: one decides how big the UI is, the other what colour it is.

    Every editor re-applies the theme on change instead of leaving it to a
    button, because akacross.style 0.3.0 takes the accent as an argument:
    `main` IS the accent the whole window is themed from, so an edit that did
    not re-apply left the picker and the window disagreeing until the user
    found the button. Re-applying only when an editor actually returns true
    keeps it off the idle path.
]]
local function renderColors()
    imgui.PushFont(fontData.medium.ptr)

    sharedStyleM.section("Colors")

    local COLORS = {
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

    for i = 1, #COLORS do
        local c = COLORS[i]
        -- Caption in the gutter, swatch at SWATCH_X - the order vstorage and
        -- wanted use. AlignTextToFramePadding because the caption is plain text
        -- next to a frame-height control; without it the label rides high.
        imgui.AlignTextToFramePadding()
        imgui.Text(c.label)
        imgui_funcs.CustomTooltip(c.tip)
        imgui.SameLine(scaleM.f(SWATCH_X))
        if editColor("##abClr_" .. c.key, c.buf, Windows.colors[c.key], "", true) then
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
    -- Faction mode adds a guarded-colors badge line and a "Use Skins" toggle;
    -- everything else is identical across modes, so it renders from one path.
    local isFaction = mode == "Faction"

    imgui.PushFont(fontData.medium.ptr)

    imgui.Checkbox(string.format("Guard %s", AutoVest.guardFeatures[0] and "Enabled" or "Disabled"), AutoVest.guardFeatures)
    imgui_funcs.CustomTooltip("When this is disabled all features related to sending guard requests will be disabled.")
    imgui.SameLine()
    imgui.Checkbox(string.format("Accept %s", AutoVest.acceptFeatures[0] and "Enabled" or "Disabled"), AutoVest.acceptFeatures)
    imgui_funcs.CustomTooltip("When this is disabled all features related to accepting vest requests will be disabled.")

    imgui.Text(string.format("Current Mode: %s", mode))
    imgui_funcs.CustomTooltip(string.format("Mode is automatically detected but you can use /%s to switch the current mode.", clientCommands.changemode.cmd))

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

    imgui.NewLine()

    sharedStyleM.section("Offered To")
    imgui.Indent()
    createFontMenuElement("OfferedTo", "Vest To", Elements.OfferedTo, false)
    imgui.Unindent()
    sharedStyleM.section("Offered From")
    imgui.Indent()
    createFontMenuElement("OfferedFrom", "Vest From", Elements.OfferedFrom, false)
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

        sharedStyleM.section("Last Backup")
        imgui.Indent()
        createFontMenuElement("LastBackup", "Last Backup", Elements.LastBackup, false)
        imgui.Unindent()

        sharedStyleM.section("Badge")
        imgui.Indent()
        createFontMenuElement("FactionBadge", "Badge", Elements.FactionBadge, true)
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
--[[
    What the window is configuring, live, at the top of it - the pattern autofps
    settled on and akacross.style.card now carries for every mod in this set.

    The fact it exists to surface HERE is different from the other mods', and
    it is the one this script has no other way to tell you: which of its
    features have been handed to a script split out of it.

    Since the extraction (docs/SPLIT_RP.md) a user can be running autobind next
    to driving, wanted, vstorage or fastmap, and akacross.claims makes autobind
    stand down for whatever they own. That is the intended behaviour and it is
    completely invisible - the tab still draws, the checkbox still ticks, and
    the feature is simply being run by something else. Before this there was
    nothing anywhere in the UI that said so.

    Every string is cached on the value that decides it: the card's callbacks
    run once per frame, and claims.owner() reads a registry file (it caches,
    but the string building would not).
]]
local FEATURE_CLAIMS = {
    {claim = 'gearbox.control', label = 'manual gearbox'},
    {claim = 'speedo.render',   label = 'speedometer'},
    {claim = 'wanted.refresh',  label = 'wanted list'},
    {claim = 'map.render',      label = 'fast map'},
    {claim = 'vstorage.window', label = 'vehicle storage'},
}

local CARD_POLL = 2.0   -- seconds; the registry only changes when a script loads

local cardCache = {
    modeFor = nil, mode = 'AUTOBIND',
    serverFor = nil, server = '',
    statusStamp = -math.huge, statusKey = nil, status = '',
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
    local ok, name = pcall(sampGetCurrentServerName)
    name = (ok and type(name) == 'string' and name ~= '') and name or 'not connected'
    if cardCache.serverFor ~= name then
        cardCache.serverFor = name
        cardCache.server = name
    end
    return cardCache.server
end

--- Which features another script is running. Polled rather than read per
--- frame: the answer only changes when a script is loaded or unloaded, and
--- five registry lookups a frame for that is five too many.
local function cardStatus()
    local now = os.clock()
    if (now - cardCache.statusStamp) >= CARD_POLL then
        cardCache.statusStamp = now

        local claimsOk, claimsM = pcall(require, 'akacross.claims')
        local taken = {}
        if claimsOk and type(claimsM) == 'table' and claimsM.owner then
            for _, feature in ipairs(FEATURE_CLAIMS) do
                local okOwner, owner = pcall(claimsM.owner, feature.claim)
                if okOwner and owner and owner ~= 'autobind' then
                    taken[#taken + 1] = feature.label
                end
            end
        end

        local key = table.concat(taken, ',')
        if cardCache.statusKey ~= key then
            cardCache.statusKey = key
            if #taken == 0 then
                cardCache.status = 'Running every feature itself'
            else
                cardCache.status = ('Handed to other scripts: %s')
                    :format(table.concat(taken, ', '))
            end
        end
    end
    return cardCache.status
end

--[[
    No onClick. The other mods' cards toggle the one thing the window is about;
    this window is about thirty things and the mode is not a switch - cycling
    it from a headline nobody expected to be a button would be a surprise, not
    a shortcut.
]]
local CARD = {
    title = cardTitle,
    right = cardRight,
    status = cardStatus,
    tooltip = 'The roleplay mode this script is running in. Change it on the Autobind page.',
}

--[[
    THE SETTINGS WINDOW BODY.

    WHAT THIS REPLACED. Four children at literal SetCursorPos offsets - a
    column of five UNLABELLED square icon buttons, a 5x2 grid of tab buttons
    with its own column/row/spacing arithmetic, a fixed-size page child, and a
    one-button strip along the bottom - plus a dozen scaled layout constants in
    the entry that all had to be rebuilt by hand on every UI-scale change.

    It is what hud looked like before 1.4.38, and this is the same rebuild:
    a status card, a real tab bar over a MEASURED body, and a labelled footer.
    driving, wanted, vstorage, fastmap, reports and hud all draw this shape.

    The tab bodies themselves are untouched - renderAutoBind, renderGuard,
    lockersM.renderLockers, keybindsM.renderKeybinds and renderGroups are the
    same functions the old grid called. Only the chrome around them changed.
]]

--[[
    Tab captions, built once rather than concatenated per button per frame.

    The Factions/Families tab is the exception: its caption follows the roleplay
    mode. It therefore carries an explicit `###` id, because ImGui keys a tab on
    its LABEL - a caption that changes would be a brand new tab, and switching
    mode would silently drop the user back to the first one.
]]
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

--[[
    ImGuiTabItemFlags_SetSelected, so `/ab lockers` can still open its tab.

    commands.lua sets menu.Settings.pageId to jump straight to a page; under
    the old custom buttons that WAS the selection. A real tab bar owns its own
    selection, so the id becomes a REQUEST that is honoured for one frame.

    Read off the enum rather than hard-coded, with the literal as the fallback
    for a mimgui too old to carry it - a wrong value here would silently pin
    the window to one tab, so it is worth the pcall.
]]
local TAB_SET_SELECTED = 2
do
    local ok, lib = pcall(function() return require('mimgui.imgui').lib end)
    if ok and lib then
        local okFlag, value = pcall(function() return lib.ImGuiTabItemFlags_SetSelected end)
        if okFlag and type(value) == 'number' then TAB_SET_SELECTED = value end
    end
end

--[[
    The page the next frame should switch to, or nil. Consumed once.

    `lastDrawnPage` is what makes an EXTERNAL write to menu.Settings.pageId
    still work: commands.lua sets it directly (`/ab lockers` -> page 3), and
    under the old custom buttons that assignment WAS the selection. A real tab
    bar owns its selection, so a pageId that no longer matches the tab actually
    being drawn is read as "someone asked for this page" and honoured once.
]]
local pendingPage = nil
local lastDrawnPage = nil

local settingsBody = imgui.ImVec2(0, 0)

--[[
    Height for a tab body: MEASURED, never guessed.

    GetContentRegionAvail is already past the title bar, the card and the tab
    bar by the time this runs inside a tab item, so the only thing to reserve
    is the footer - one button row, the spacing above it and the window padding
    below. The old code reserved nothing and hard-coded 278px instead, which is
    why the page had dead space under it at one scale and clipped at another.
]]
local function bodySize()
    local avail = imgui.GetContentRegionAvail()
    local st = imgui.GetStyle()
    local footer = imgui.GetFrameHeightWithSpacing() + st.ItemSpacing.y + st.WindowPadding.y
    settingsBody.x = 0
    settingsBody.y = math.max(avail.y - footer, scaleM.i(120))
    return settingsBody
end

--[[
    The footer, which is what the unlabelled side column became.

    Every one of those five buttons was a bare glyph whose tooltip was the only
    thing that said what it did. They are captioned buttons now, in the order
    they are actually used, and the Update one keeps its status-driven colour
    because that colour is the only indication an update is waiting.
]]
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

    local mode = _str(Settings.mode)

    -- Someone wrote pageId behind the tab bar's back; honour it once.
    if pendingPage == nil and menu.Settings.pageId ~= lastDrawnPage then
        pendingPage = menu.Settings.pageId
    end

    --[[
        Guarded INSIDE Begin/End rather than around it: an error thrown by a
        page must not skip the EndChild/EndTabItem/EndTabBar that balance it.
        Bounded reporting, because a page that faults faults every frame.
    ]]
    --[[
        The font is pushed OUTSIDE the pcall for the same reason the Begins
        are: a page that throws must not skip the PopFont that balances it, or
        every frame after the first leaks a font-stack entry.

        It also has to be pushed at all - the icon glyphs are merged into these
        faces, not into ImGui's default one, so anything drawn outside a
        PushFont renders every icon as the '?' fallback. That is what the old
        side buttons were doing with their per-button PushFont.
    ]]
    imgui.PushFont(fontData.medium.ptr)
    local ok, err = pcall(function()
        if imgui.BeginTabBar('##abTabs') then
            for i = 1, #topMenuButtons do
                local button = topMenuButtons[i]
                local flags = (pendingPage == button.id) and TAB_SET_SELECTED or 0
                if imgui.BeginTabItem(tabCaption(button, mode), nil, flags) then
                    -- The bar owns the selection; pageId follows it so the rest
                    -- of the script can still ask which page is open.
                    menu.Settings.pageId = button.id
                    lastDrawnPage = button.id
                    if imgui.BeginChild('##abBody' .. button.id, bodySize(), false) then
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

    -- The update button keeps its status colour: it is the only thing that
    -- says an update is waiting without opening the menu.
    imgui.SameLine()
    -- coreM, not `core`: the module table is handed in by M.init and kept
    -- module-local. `core` is the entry's own name for it and is not visible
    -- from here.
    local updateIcon = updateStatusIcons[coreM.getUpdateStatus()](true) or 'Update'
    if imgui_funcs.CustomButton(updateIcon .. ' Update', updateButtonColor(),
            Windows.colors.hovered, Windows.colors.active, Windows.colors.text,
            nil) then
        menu.Confirm.update[0] = true
        menu.Confirm.window[0] = true
    end
    imgui_funcs.CustomTooltip('Check for and install updates.')

    --[[
        The roleplay mode, which was a lone button in a child of its own along
        the bottom. Same button, same cycle, now next to the rest of the footer
        instead of in a strip that existed only to hold it.
    ]]
    imgui.SameLine()
    if imgui.Button(mode ~= '' and mode or 'N/A') then
        if mode == 'Civilian' then
            copy(Settings.mode, 'Faction')
        elseif mode == 'Faction' then
            copy(Settings.mode, 'Family')
        else
            copy(Settings.mode, 'Civilian')
        end
    end
    imgui_funcs.CustomTooltip('The roleplay mode this script runs in. Cycles Civilian - Faction - Family.')

    --[[
        The leaf. It was the first of the five side buttons and the only one
        that was not a config action, so it has no place among Save/Reload/
        Reset - but it is a feature someone wrote on purpose, and dropping it
        silently while tidying the chrome would be deleting it by accident.

        Kept at the end of the row, still icon-only, still with its tooltip.
        It is not a mystery button any more: everything beside it is captioned,
        so this reads as the decoration it is.
    ]]
    imgui.SameLine()
    if imgui_funcs.CustomButton(getImGuiFontIcon('CANNABIS'), Windows.colors.main,
            Windows.colors.hovered, Windows.colors.active, imguiRGBA['GREEN'], nil) then
        runAction('Logo')
    end
    imgui_funcs.CustomTooltip('Click me!')

    imgui.PopFont()
end

--- Ask for a page by id. commands.lua calls this through menu.Settings.pageId;
--- the tab bar honours it on the next frame it draws.
function M.requestPage(id)
    pendingPage = id
end

local function renderConfirm()
    if menu.Confirm.update[0] then
        -- fetched per frame: core REASSIGNS these on every update check, so
        -- a load-time binding would go stale
        local currentContent = coreM.getCurrentContent()
        local updateStatus = coreM.getUpdateStatus()
        imgui.SetCursorPos(cursorMenuPos)
        if imgui.BeginChild("##confirm", confirmChildSize, false) then
            imgui.PushFont(fontData.medium.ptr)
            imgui_funcs.TextColoredRGB(string.format('{%06x}Installed: {%06x}%s', 
                clr_GREY,
                clr_WHITE,
                scriptVersion
            ))
            imgui_funcs.TextColoredRGB(string.format('{%06x}Latest: {%06x}%s', 
                clr_GREY, 
                clr_WHITE,
                currentContent.version
            ))
            imgui_funcs.TextColoredRGB(string.format('{%06x}Last: {%06x}%s',
                clr_GREY,
                clr_WHITE,
                currentContent.lastversion
            ))
            imgui_funcs.TextColoredRGB(string.format('{%06x}Channel: {%06x}%s{%06x}%s',
                clr_GREY,
                clr_WHITE,
                getBranchFile(),
                clr_GREY,
                Settings.fetchBeta[0] and " (beta updates enabled)" or ""
            ))
            imgui_funcs.TextColoredRGB(string.format('{%06x}Updated by: {%06x}%s', 
                clr_GREY, 
                clr_WHITE,
                currentContent.updatedBy
            ))
            imgui.SameLine()
            imgui_funcs.TextColoredRGB(string.format('{%06x}Date: {%06x}%s', 
                clr_GREY, 
                clr_WHITE,
                currentContent.date
            ))
            imgui.SameLine()
            -- Prefer update.json's `timestamp` (UTC epoch, written at deploy).
            -- The date/time strings are the author's LOCAL wall clock with no
            -- zone, and os.time(table) reads a table as the CLIENT's local
            -- time - so the fallback is wrong by the offset between the two
            -- (6h for Europe, 12h for Asia against an EDT push, and negative
            -- for anyone ahead of the author). Kept only for update.json files
            -- published before the timestamp field existed.
            local published = tonumber(currentContent.timestamp)
            if not published then
                local parsedDate = parseDateString(currentContent.date .. " " .. currentContent.time)
                published = parsedDate and os.time(parsedDate) or nil
            end
            if published then
                imgui_funcs.TextColoredRGB(string.format("(%s)", timeAgoString(published)))
            else
                imgui_funcs.TextColoredRGB("(unknown)")
            end
            imgui.PopFont()

            imgui.PushFont(fontData.large.ptr)
            imgui_funcs.TextColoredRGB(string.format('{%06x}Are you sure you want to update %s?', clr_GREY, scriptName))

            local mainClr = (updateStatus == "new_version" or updateStatus == "beta_version" or updateStatus == "outdated") and imguiRGBA["GREEN"] or Windows.colors.mainAlt
            if imgui_funcs.CustomButton(getImGuiFontIcon("CHECK") .. '  Update', mainClr, Windows.colors.hovered, Windows.colors.active, Windows.colors.text, confirmBtnSize) then
                coreM.updateScript()
                menu.Confirm.update[0] = false
                menu.Confirm.window[0] = false
            end
            imgui.PushFont(fontData.medium.ptr)
            imgui_funcs.CustomTooltip(Urls.script)
            imgui.PopFont()
            imgui.SameLine()
            if imgui_funcs.CustomButton(getImGuiFontIcon("TIMES") .. '  Cancel', Windows.colors.mainAlt, Windows.colors.hovered, Windows.colors.active, Windows.colors.text, confirmBtnSize) then
                menu.Confirm.update[0] = false
                menu.Confirm.window[0] = false

                if autoReboot_Script[0] then
                    script.load(workingDir .. "\\AutoReboot.lua")
                end
            end
            imgui.PopFont()
            imgui.PushFont(fontData.medium.ptr)
            imgui_funcs.CustomTooltip("Close the update menu.")
            imgui.SameLine()
            -- computed live from the CURRENT branch: update.json's commitURL
            -- field is branch-agnostic (main mirrors beta 1:1), so relying on
            -- it showed the wrong branch after a channel switch
            local commitsUrl = ("%s-/commits/%s/"):format(scriptUrl, getBranchFile())
            if imgui_funcs.CustomButton(getImGuiFontIcon("QUESTION_CIRCLE") .. ' Changes', Windows.colors.main, Windows.colors.hovered, Windows.colors.active, Windows.colors.text, confirmChangesBtnSize) then
                os.execute('start ' .. commitsUrl)
            end
            imgui_funcs.CustomTooltip(commitsUrl)

            imgui.SetCursorPos(confirmGitLinkPos)
            if imgui_funcs.CustomButton(getImGuiFontIcon("SEARCH_LOCATION") .. ' GitLab', Windows.colors.main, Windows.colors.hovered, Windows.colors.active, Windows.colors.text, confirmGitLinkSize) then
                os.execute('start ' .. scriptUrl)
            end
            imgui_funcs.CustomTooltip(scriptUrl)
            
            imgui.SetCursorPos(confirmLinkCopyPos)
            if imgui.Button(getImGuiFontIcon("COPY"), confirmCopyBtnSize) then
                setClipboardText(scriptUrl)
            end
            imgui_funcs.CustomTooltip("Copy the URL to the clipboard.")
            
            imgui.SetCursorPos(confirmBetaPos)
            local betaClr = Settings.fetchBeta[0] and imguiRGBA["GREEN"] or Windows.colors.mainAlt
            local activeClr = Settings.fetchBeta[0] and imguiRGBA["RED"] or imguiRGBA["GREEN"]
            if imgui_funcs.CustomButton(getImGuiFontIcon("SYNC") .. ' Beta', betaClr, imguiRGBA["GREEN2"], activeClr, Windows.colors.text, confirmBetaSize) then
                Settings.fetchBeta[0] = not Settings.fetchBeta[0]
                -- updateCheck owns the main/beta channel choice: it switches
                -- to beta only when beta is actually ahead of main
                coreM.updateCheck()
            end
            imgui_funcs.CustomTooltip("Pull beta versions when the beta branch is ahead of main.\nThe channel switches back to main automatically once main catches up.")
            imgui.PopFont()
        end
        imgui.EndChild()
    else
        imgui.PushFont(fontData.medium.ptr)
        if imgui.Button("Update") then
            menu.Confirm.update[0] = true
        end
        imgui.PopFont()
    end
end

local function renderSkins()
    waitAndLoadTexture("skins") -- on-demand: atlas loads on first open
    local mode = _str(Settings.mode)
    imgui.PushFont(fontData.medium.ptr)
    imgui.PushStyleVarFloat(imgui.StyleVar.ScrollbarSize, skinScrollSize[0])
    if mode == "Family" or mode == "Civilian" then
        if not menu.Skins.editingSkins[0] then
            imgui.SetCursorPos(cursorMenuPos)
            

            imgui.PushItemWidth(skinUrlWidth[0])
            imgui.InputText('##skins_url', AutoVest.skinsUrl, sizeof(AutoVest.skinsUrl))

            local skinsUrl = _str(AutoVest.skinsUrl)
            imgui_funcs.CustomTooltip(string.format('URL to fetch skins from, must be a JSON array of skin IDs,\n%s "%s"', skinLinkIcon, skinsUrl))
            imgui.PopItemWidth()

            imgui.SameLine()

            if imgui.Button("Fetch") then
                coreM.fetchJsonDataDirectlyFromURL(skinsUrl, function(data)
                    if type(data) ~= "table" then
                        formattedAddChatMessage("Failed to fetch skins, check the URL and your connection.")
                        return
                    end
                    for _, skinId in ipairs(data) do
                        AutoVest.skins[tostring(skinId)] = true
                    end
                end)
            end
            imgui_funcs.CustomTooltip("Fetches skins from provided URL")
            imgui.SameLine()
            imgui.Checkbox("Auto", AutoVest.autoFetchSkins)
            imgui_funcs.CustomTooltip("Fetch skins at startup")
            imgui.SameLine()

            if imgui.Button("Clear") then
                AutoVest.skins = {}
            end

            local skinList = cachedList("familySkins", 0.25, function()
                local list = {}
                for skinId, _ in pairs(AutoVest.skins) do
                    list[#list + 1] = tonumber(skinId)
                end
                table.sort(list)
                copy(skinSelectedText, table.concat(list, ","))
                list[#list + 1] = "__edit_button__"
                return { list = list }
            end).list

            imgui.SetCursorPosX(scaleM.f(8))
            imgui.PushItemWidth(skinSelectedWidth[0])
            imgui.InputText("##selected_skins", skinSelectedText, sizeof(skinSelectedText), imgui.InputTextFlags.ReadOnly)
            imgui.PopItemWidth()
            imgui_funcs.CustomTooltip("Selected skins used in family or civilian mode")

            imgui.SameLine()

            if imgui.Button(getImGuiFontIcon("COPY")) then
                setClipboardText(_str(skinSelectedText))
            end
            imgui_funcs.CustomTooltip("Copy selected skin IDs to clipboard")

            imgui.SetCursorPosX(scaleM.f(8))
            skinChildSize.y = menu.Skins.size.y - imgui.GetCursorPos().y - scaleM.f(8)
            if imgui.BeginChild("mainSkinList", skinChildSize, false) then
                local startPos = imgui.GetCursorPos()
                for index, skinId in ipairs(skinList) do
                    local column = (index - 1) % skinColumns[0]
                    local row = math.floor((index - 1) / skinColumns[0])
                    local posX = startPos.x + column * (skinImageSize.x + skinSpacing[0])
                    local posY = startPos.y + row * (skinImageSize.y + (skinSpacing[0] / 4) + scaleM.f(5))
                    imgui.SetCursorPosX(posX)
                    imgui.SetCursorPosY(posY)
                    
                    if skinId == "__edit_button__" then
                        if imgui.Button(" Edit\nSkins", skinBlankSize) then
                            menu.Skins.editingSkins[0] = not menu.Skins.editingSkins[0]
                        end
                        imgui_funcs.CustomTooltip("Edit the skin list")
                    else
                        if imguiTextures.skins ~= nil then
                            local u0, v0, u1, v1 = getTextureRect(SKINS_ATLAS, tonumber(skinId))
                            imgui.Image(imguiTextures.skins, imgui.ImVec2(skinImageSize.x, skinImageSize.y),
                                    imgui.ImVec2(u0, v0), imgui.ImVec2(u1, v1))
                        end
                        --imgui.Button(imguiTextures.skins ~= nil and "" or "No\nTexture", skinBlankSize)
                        imgui_funcs.CustomTooltip("Skin " .. skinId)
                    end
                end
            end
            imgui.EndChild()
        else
            imgui.SetCursorPos(cursorMenuPos)
            skinChildSize.y = menu.Skins.size.y - imgui.GetCursorPos().y - scaleM.f(8)
            if imgui.BeginChild("SkinList", skinChildSize, false) then
                imgui.SetCursorPosY(imgui.GetScrollY())
                if imgui.BeginChild("ReturnButton", skinReturnButtonSize, false) then
                    if imgui.Button(skinReturnIcon) then
                        menu.Skins.editingSkins[0] = not menu.Skins.editingSkins[0]
                    end
                    imgui_funcs.CustomTooltip("Return to the main menu")
                end
                imgui.EndChild()

                imgui.SetCursorPosY(0)
                local startPos = imgui.GetCursorPos()
                for skinId = 0, 311 do
                    local column = skinId % skinColumns[0]
                    local row = math.floor(skinId / skinColumns[0])
                    local posX = startPos.x + column * (skinImageSize.x + skinSpacing[0])
                    local posY = startPos.y + row * (skinImageSize.y + (skinSpacing[0] / 4) + scaleM.f(5))
                    imgui.SetCursorPosX(posX)
                    imgui.SetCursorPosY(posY)

                    local isSelected = AutoVest.skins[tostring(skinId)] == true
                    if isSelected then
                        imgui.PushStyleColor(imgui.Col.Button, imguiRGBA["REALGREEN2"])
                        imgui.PushStyleColor(imgui.Col.ButtonHovered, imguiRGBA["REALGREEN3"])
                        imgui.PushStyleColor(imgui.Col.ButtonActive, imguiRGBA["REALGREEN"])
                    end

                    if imguiTextures.skins ~= nil then
                        local u0, v0, u1, v1 = getTextureRect(SKINS_ATLAS, skinId)
                        imgui.Image(imguiTextures.skins, imgui.ImVec2(skinImageSize.x, skinImageSize.y), imgui.ImVec2(u0, v0), imgui.ImVec2(u1, v1))
                    end

                    --[[if imgui.Button(imguiTextures.skins ~= nil and "" or "No\nTexture", skinBlankSize) then
                        if isSelected then
                            AutoVest.skins[tostring(skinId)] = nil
                        else
                            AutoVest.skins[tostring(skinId)] = true
                        end
                    end]]
                    

                    if isSelected then
                        imgui.PopStyleColor(3)
                    end

                    imgui_funcs.CustomTooltip("Skin " .. skinId)
                end
            end
            imgui.EndChild()
        end
    elseif mode == "Faction" then
        local skinList = cachedList("factionSkins", 0.25, function()
            local list = {}
            for skinId, _ in pairs(factions.skins) do
                list[#list + 1] = skinId
            end
            table.sort(list, function(a, b) return tonumber(a) < tonumber(b) end)
            return { list = list }
        end).list

        imgui.SetCursorPos(cursorMenuPos)
        skinChildSize.y = menu.Skins.size.y - imgui.GetCursorPos().y - 8
        if imgui.BeginChild("SkinList", skinChildSize, false) then
            local startPos = imgui.GetCursorPos()
            for index, skinId in ipairs(skinList) do
                local isSelected = factions.skins[skinId] == true
                if isSelected then
                    local column = (index - 1) % skinColumns[0]
                    local row = math.floor((index - 1) / skinColumns[0])
                    local posX = startPos.x + column * (skinImageSize.x + skinSpacing[0])
                    local posY = startPos.y + row * (skinImageSize.y + (skinSpacing[0] / 4) + scaleM.f(5))
                    imgui.SetCursorPosX(posX)
                    imgui.SetCursorPosY(posY)

                    if imguiTextures.skins ~= nil then
                        local u0, v0, u1, v1 = getTextureRect(SKINS_ATLAS, skinId)
                        imgui.Image(imguiTextures.skins, imgui.ImVec2(skinImageSize.x, skinImageSize.y),
                                imgui.ImVec2(u0, v0), imgui.ImVec2(u1, v1))
                    end
                    
                    --imgui.Button(imguiTextures.skins ~= nil and "" or "No\nTexture", skinBlankSize)
                    imgui_funcs.CustomTooltip("Skin " .. skinId)
                end
            end
        end
        imgui.EndChild()
    end
    imgui.PopFont()

    imgui.PopStyleVar()
end

local function renderNames()
    waitAndLoadTexture("skins") -- on-demand: shares the skins atlas
    imgui.PushFont(fontData.medium.ptr)

    imgui.SetCursorPos(cursorMenuPos)
    local url = _str(AutoVest.namesUrl)
    imgui.PushItemWidth(NameUrlWidth[0])
    imgui.InputText('##names_url', AutoVest.namesUrl, sizeof(AutoVest.namesUrl))
    imgui_funcs.CustomTooltip(string.format("%s '%s'", NameLinkIcon, url))
    imgui.SameLine()
    imgui.PopItemWidth()
    if imgui.Button("Fetch") then
        coreM.fetchJsonDataDirectlyFromURL(url, function(data)
            if type(data) ~= "table" then
                formattedAddChatMessage("Failed to fetch names, check the URL and your connection.")
                return
            end
            for _, name in ipairs(data) do
                AutoVest.names[tostring(name)] = true
            end
            NewNames = {}
        end)
    end
    imgui_funcs.CustomTooltip("URL to fetch names must be a JSON formatted array of names.")
    imgui.SameLine()
    imgui.Checkbox("Auto", AutoVest.autoFetchNames)
    imgui_funcs.CustomTooltip("Fetch names at startup")
    imgui.SameLine()

    if imgui.Button("Clear") then
        AutoVest.names = {}
    end

    imgui.SetCursorPosX(scaleM.f(8))
    local getCursorPos = imgui.GetCursorPos()
    NameChildSize.y = menu.Names.size.y - getCursorPos.y - 8
    if imgui.BeginChild("##names", NameChildSize, false) then
        imgui.PushStyleVarVec2(imgui.StyleVar.ItemSpacing, NameItemSpacing)

        local index = 0
        for name, _ in pairs(AutoVest.names) do
            if not NewNames[name] then
                imgui.PushItemWidth(NameInputWidth[0])
                copy(NameBuffer, name, sizeof(NameBuffer))
                if imgui.InputText('##Nickname'..name, NameBuffer, sizeof(NameBuffer), imgui.InputTextFlags.EnterReturnsTrue) then
                    AutoVest.names[name] = nil
                    AutoVest.names[_str(NameBuffer)] = true
                end
                imgui.PopItemWidth()
                imgui.SameLine()
                imgui.SetCursorPosX(imgui.GetCursorPosX() - scaleM.f(4))
                if imgui.Button("x##"..name) then
                    AutoVest.names[name] = nil
                end
                index = index + 1
                if index % NameRowCount[0] ~= 0 then
                    imgui.SameLine()
                end
            end
        end

        for name, _ in pairs(NewNames) do
            imgui.PushItemWidth(NameInputWidth[0])
            copy(NameBuffer, name, sizeof(NameBuffer))
            if imgui.InputText('##Nickname'..name, NameBuffer, sizeof(NameBuffer), imgui.InputTextFlags.EnterReturnsTrue) then
                NewNames[name] = nil
                AutoVest.names[name] = nil
                AutoVest.names[_str(NameBuffer)] = true
            end
            imgui.PopItemWidth()
            imgui.SameLine()
            imgui.SetCursorPosX(imgui.GetCursorPosX() - scaleM.f(4))
            if imgui.Button("x##"..name) then
                NewNames[name] = nil
                AutoVest.names[name] = nil
            end
            index = index + 1
            if index % NameRowCount[0] ~= 0 then
                imgui.SameLine()
            end
        end
        imgui.PopStyleVar()

        if imgui.Button("Add Name", NameAddButtonSize) then
            local newName = "Name"
            AutoVest.names[newName] = true
            NewNames[newName] = true
        end
    end
    imgui.EndChild()

    imgui.PopFont()
end

local renderATMTargetInput -- forward declaration: renderATM calls it, defined below

-- --------------------------------------------------------------------------
-- ATM helpers (NEW)
-- --------------------------------------------------------------------------
-- Disabled button colours. Local constants rather than imguiRGBA keys: these
-- are a widget state, not one of the mod's palette entries, and they never
-- scale, so there is nothing for rebuildScaledConstants to own.
local ATM_DISABLED_BG   = imgui.ImVec4(0.24, 0.24, 0.26, 1)
local ATM_DISABLED_TEXT = imgui.ImVec4(0.55, 0.55, 0.58, 1)
local ATM_AMOUNT_HINT   = "{C86464}Enter a whole amount above 0."

--[[
    The amount the three buttons act on, or nil when the box does not hold one.

    Whole numbers only, and no sign or exponent: the field feeds a chat command
    the server parses, and "1e3", "-50" and "12.5" are all things it would take
    badly. Parsing here, once, is also what keeps the three call sites from
    disagreeing about what counts as valid - they each had their own copy of
    the test, which is how all three ended up with the same nil crash.
]]
local function atmAmount()
    local raw = _str(menu.ATM.inputAmount):trim()
    if raw == "" or raw:find("%D") then return nil end
    local n = tonumber(raw)
    if not n or n <= 0 then return nil end
    return n
end

--[[
    Resolve a typed name to a connected player, at most once per 250 ms.

    Single slot, invalidated by the query changing as well as by age, so editing
    the box re-resolves on the next frame instead of showing the previous name's
    verdict for a quarter second.
]]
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

-- One send button, greyed and inert when the amount is not usable. Kept next to
-- atmAmount so the disabled look and the guard cannot drift apart.
local function atmSendButton(label, enabled, color, hovered, active)
    if not enabled then
        imgui_funcs.CustomButton(label, ATM_DISABLED_BG, ATM_DISABLED_BG,
            ATM_DISABLED_BG, ATM_DISABLED_TEXT, atmBtnSize)
        return false
    end
    return imgui_funcs.CustomButton(label, color, hovered, active,
        imguiRGBA["WHITE"], atmBtnSize)
end

--[[
    CHANGED - the ATM body used to open its font scope outside the child and
    close it inside (and vice versa for the medium font), call EndChild only on
    the BeginChild success path, and allocate its child size every frame.

    Three separate faults, one visible symptom:

    1. EndChild inside the `if`. BeginChild pushes a window whatever it returns,
       so it must always be matched - every other BeginChild in this file and in
       lockers.lua already pairs it outside the branch; this was the one outlier.
       When the child was clipped the parent's End() closed the child instead,
       corrupting the window stack for every window drawn after the ATM.
    2. Fonts crossing the child boundary. ui/style.lua's titlebar already
       documents this: ImGui 1.92 snapshots stack sizes at Begin*/End* and
       complains if they moved inside the scope. Pushing `large` before
       BeginChild and popping it after, then pushing `medium` inside and popping
       it after EndChild, trips that check in both directions, every frame.
    3. PushFont(large) with no pop at all when BeginChild returned false, so the
       font stack grew by one per frame and the rest of the UI drew large.

    Both fonts are now pushed and popped wholly inside the child, and EndChild
    is unconditional.
]]
local function renderATM()
    local shown = imgui.BeginChild("##atm_content", atmChildSize, false)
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

        --[[
            CHANGED - each button used to do `tonumber(_str(...)) > 0` on the
            raw field. tonumber returns nil for an empty or non-numeric box, and
            `nil > 0` throws "attempt to compare nil with number" out of the
            render callback. The draw is abandoned mid-child, so the unclosed
            BeginChild and unpopped PushFont above turn one click on an empty
            box into a corrupted frame for every window drawn after this one -
            which is why the pairing above had to be fixed as well.

            The amount is parsed once, validated once, and the buttons say why
            they will not fire instead of failing silently or throwing.
        ]]
        local amount = atmAmount()
        local enabled = amount ~= nil

        imgui.SetCursorPosY(imgui.GetCursorPosY() + scaleM.f(30))
        imgui.SetCursorPosX((menu.ATM.size.x - scaleM.f(300)) / 2)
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

        -- Inline reason, in the space the buttons already reserve. Silence
        -- while the box is empty: that is "not finished typing", not an error.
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
                copy(menu.ATM._targetPlaceholder, "ID or Username...", sizeof(menu.ATM._targetPlaceholder))
            else
                copy(menu.ATM.inputTarget, menu.ATM._targetPlaceholder, sizeof(menu.ATM._targetPlaceholder))
            end
        end
        if imgui.IsItemHovered() then
            copy(menu.ATM._targetPlaceholder, "", sizeof(menu.ATM._targetPlaceholder))
        else
            if _str(menu.ATM._targetPlaceholder) ~= "ID or Username..." then
                copy(menu.ATM._targetPlaceholder, "ID or Username...", sizeof(menu.ATM._targetPlaceholder))
            end
        end
        imgui.PopStyleColor()
    else
        if menu.ATM._targetFocus[0] then
            imgui.SetKeyboardFocusHere(0)
            menu.ATM._targetFocus[0] = false
        end
        --[[
            CHANGED - SetMouseCursor ran unconditionally, so while this field
            held any text the I-beam was forced for the WHOLE frame, over every
            window drawn after the ATM as well. It is now set from the field's
            own hover state, after the item exists to be asked about.

            NOTE for the cursor-handling overhaul: this is a per-frame ImGui
            cursor-shape call and does not go through akacross.cursor. If the
            overhaul takes ownership of the shape as well as the refcounts, this
            line is one of its call sites - it is deliberately left as the
            narrowest correct version rather than rewritten against an API that
            does not exist yet.
        ]]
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
            --[[
                CHANGED - this walked all 501 player slots, calling
                sampIsPlayerConnected and sampGetPlayerNickname on each, EVERY
                frame that the box held a non-numeric string. Typing a name meant
                ~1000 SA-MP API calls per frame for as long as the window stayed
                open.

                It now resolves at most once per 250 ms, through a single-slot
                cache rather than this file's shared `cachedList`: that table is
                keyed by fixed strings everywhere else and never evicts, so
                keying it by a box the user types into would add an entry per
                keystroke and hold them all for the session. There is one target
                field, so one slot is the whole requirement.
            ]]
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
-- renderATMTargetInput is internal-only, not exported.
M.renderAutoBind = renderAutoBind
M.renderDisplay = renderDisplay
M.renderColors = renderColors
M.renderGuard = renderGuard
M.renderGroups = renderGroups
M.renderMainSettings = renderMainSettings
M.renderConfirm = renderConfirm
M.renderSkins = renderSkins
M.renderNames = renderNames
M.renderATM = renderATM

return M
