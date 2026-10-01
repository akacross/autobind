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

local M = { _VERSION = '0.3.18' }

-- render-path locals: every renderer in this file runs per frame while its
-- window is open; resolving imgui/imgui_funcs as globals on each of the
-- hundreds of calls per frame is wasted work (same cached instances the
-- dependency loop later injects into _G)
local imgui = require('akacross.mimgui')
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
local editorM = require('autobind.ui.element_editor') -- the text elements are edited on screen now
local logM = require('akacross.log')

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


--[[
    The skin atlas, and why its size is 4096x4096 when the artwork is
    4012x3928.

    A mipmapped D3D9 texture with a non-power-of-two dimension is decompressed
    AND RESCALED when it is created - that rescale, not the DXT decode, is the
    cost, and it is what made opening the Skins window hitch. The maps and the
    fastmap icon strip were padded to POT for exactly this reason (the strip
    measured 73 ms at 4096x68 against ~4 ms once padded); the skin atlas was
    the one left behind.

    The pixels are unchanged and still start at the top-left - the padded
    region is transparent - so every cell keeps its position and only these
    denominators move, because the UVs are x/W and y/H.
]]
local SKINS_ATLAS = {
    atlas_sizes = { { 4096, 4096 } },
    cell_size = { 165, 300 },
    padding = 2,
}

-- Reuse the FFI vectors across skin cells to reduce temporary allocations.
local skinImageSizeVec = imgui.ImVec2(0, 0)
local skinUv0 = imgui.ImVec2(0, 0)
local skinUv1 = imgui.ImVec2(1, 1)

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
    imgui.Image(imguiTextures.skins, skinImageSizeVec, skinUv0, skinUv1, tint)
end

local function skinGridColumns()
    -- Reserve the scrollbar gutter even before it appears, so the column
    -- count stays stable when a long list first opens.
    local width = imgui.GetContentRegionAvail().x - imgui.GetStyle().ScrollbarSize
    return math.max(1, math.floor((width + scaleM.f(6)) /
        (skinImageSize.x + scaleM.f(6))))
end

local function placeSkinCell(x, y)
    imgui.SetCursorPosX(x)
    imgui.SetCursorPosY(y)
    -- Clipped images still need layout space or the child cannot scroll to
    -- its last row. Reset the cursor to draw over the reserved rectangle.
    imgui.Dummy(skinImageSize)
    imgui.SetCursorPosX(x)
    imgui.SetCursorPosY(y)
end

--[[
    LOGGING - the menu face of akacross.log, the same state /ab log changes.

    One dropdown for what shows in chat, worded as what you will SEE rather
    than the level names, and a checkbox per area for following one part of
    the mod without drowning in the rest. Both go through the logger, which
    saves on every change, so there is no Apply and nothing to lose on a
    crash. moonloader.log gets errors and warnings whatever is chosen here,
    and logs\akacross.log gets info and above as well (akacross.log 0.2.0).
]]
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

    sharedStyleM.section("Auto Find")
    imgui.Indent()

    imgui.Checkbox(string.format("Autofind %s", Automation.autoFind[0] and "Enabled" or "Disabled"), Automation.autoFind)
    imgui_funcs.CustomTooltip("When this is disabled all features related to auto finding will be disabled.")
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

    renderLogging()

    --[[
        The text elements (Offered To/From, Peds, Auto Find, Last Backup,
        Badge) are edited where they are drawn, not from rows here: while this
        window is open each one is outlined and clicking it opens its own
        panel beside it. "Edit screen text" does the same with this window out
        of the way. See autobind.ui.element_editor.
    ]]
    sharedStyleM.section("Screen text")
    imgui.TextWrapped("Click any text on screen while this window is open to edit it, or drag it to move it.")
    if imgui.Button("Edit screen text") then editorM.open() end
    imgui_funcs.CustomTooltip("Hides this window while you edit, so it cannot cover the text. Done or Esc brings it back.")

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
--[[
    What the window is configuring, live, at the top of it - the pattern autofps
    settled on and akacross.style.card now carries for every mod in this set:
    the roleplay mode and the server.

    It used to carry a status line naming the features "handed to other
    scripts" (manual gearbox, speedometer, wanted list, fast map, vehicle
    storage) through akacross.claims. Those were DELETED from autobind in the
    split, not left to stand down, so the line only ever listed things autobind
    no longer has. Gone with it; the card is one line tall.

    Every string is cached on the value that decides it: the card's callbacks
    run once per frame.
]]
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
    local ok, name = pcall(sampGetCurrentServerName)
    name = (ok and type(name) == 'string' and name ~= '') and name or 'not connected'
    if cardCache.serverFor ~= name then
        cardCache.serverFor = name
        cardCache.server = name
    end
    return cardCache.server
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
    height = 34,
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
    local ok, lib = pcall(function() return require('akacross.mimgui').lib end)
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

--[[
    THE WATERMARK

    Name, version and copyright, dim, in the bottom-right corner of the
    settings, update, skins and names windows. It exists so a screenshot
    answers "which build is this?" without anyone having to ask - the update
    window was the only place the version appeared, and it appeared there as a
    row in a plan, not as something you could read off a picture.

    Two short lines rather than one long one: it shares its band with a footer
    row, and one line of this runs into the last button at the narrower window
    sizes.

    NOT the ATM window: 350x256 already overflows into a scrollbar, and its
    buttons reach the corner.

    Drawn LAST in each render function and positioned absolutely, so it costs
    the layout nothing: nothing is drawn after it, and the cursor it moves is
    about to be discarded. `small` is the 10pt face; the icon glyphs are merged
    into it like every other, though this draws none.
]]
local WATERMARK_AUTHOR = '(C) 2026 akacross'
local watermarkLines

-- built on first draw, not at load: scriptName/scriptVersion arrive with
-- M.init, which runs after this file is required
local function watermarkText()
    if not watermarkLines then
        watermarkLines = {
            ('%s %s'):format(tostring(scriptName), tostring(scriptVersion)),
            WATERMARK_AUTHOR,
        }
    end
    return watermarkLines
end

--[[
    The room a footer has to leave the watermark.

    Settings, Skins and Names have footers that stop well short of the right
    edge, so the corner is already free. The update window's does not: its
    buttons split the whole content width between them, and the watermark
    landed on the last one. Its two footers subtract this first.
]]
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

local function watermark()
    local lines = watermarkText()
    imgui.PushFont(fontData.small.ptr)
    local line = imgui.GetTextLineHeight()
    -- ContentRegionMax, not GetWindowSize: it is already in the cursor's own
    -- coordinates and already excludes a visible scrollbar. ScrollY puts the
    -- block at the VISIBLE bottom of a window that scrolls, since SetCursorPos
    -- is relative to the content origin and that origin scrolls away.
    local right = imgui.GetWindowContentRegionMax().x
    local bottom = imgui.GetWindowHeight() - imgui.GetStyle().WindowPadding.y + imgui.GetScrollY()
    local top = bottom - line * #lines
    for i = 1, #lines do
        local text = lines[i]
        imgui.SetCursorPos(imgui.ImVec2(right - imgui.CalcTextSize(text).x, top + line * (i - 1)))
        imgui.TextDisabled('%s', text)
    end
    imgui.PopFont()
end

--- Height for a tab body: measured, never guessed. akacross.style owns the
--- rule now - this was one of ten identical copies, and the hard-coded-278px
--- story that used to be written out above is in its comment.
local bodySize = sharedStyleM.tabBodySize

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
            setBuffer(Settings.mode, 'Faction')
        elseif mode == 'Faction' then
            setBuffer(Settings.mode, 'Family')
        else
            setBuffer(Settings.mode, 'Civilian')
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

    watermark()
    imgui.PopFont()
end

--- Ask for a page by id. commands.lua calls this through menu.Settings.pageId;
--- the tab bar honours it on the next frame it draws.
function M.requestPage(id)
    pendingPage = id
end

--[[
    THE CHANGELOG PAGE

    Changes used to open GitLab's commit list in a browser, and `/ab changelog`
    printed the same history into a SA-MP dialog - which caps at ~4 KB, so it
    was cut off mid-history and said so. Both are gone. The history is
    published as changelog.json beside update.json, so Changes now opens it as
    a PAGE of this window, Back where the plan was: nothing truncated, nothing
    written for the author rather than for the person deciding whether to press
    Update, and no alt-tab out of the game to read it.

    The file is fetched per channel - Urls.changelog follows the branch - and
    an answer that arrives after a channel switch is dropped rather than shown
    under the new channel's name.
]]
local changelogState = {
    open = false,
    status = 'idle',  -- idle | loading | ready | failed
    branch = nil,     -- the channel the loaded copy came from
    entries = nil,
    note = nil,
}

--- Where the commits behind these releases live. Computed live from the
--- CURRENT branch: update.json's commitURL field is branch-agnostic (main
--- mirrors beta 1:1), so relying on it showed the wrong branch after a switch.
local function changelogCommitsUrl()
    return ("%s-/commits/%s/"):format(scriptUrl, getBranchFile())
end

local function changelogFetch(force)
    local branch = getBranchFile()
    if changelogState.status == 'loading' then return end
    if not force and changelogState.status == 'ready' and changelogState.branch == branch then return end
    changelogState.status, changelogState.branch = 'loading', branch
    changelogState.note = ('Fetching changelog.json from the %s branch...'):format(branch)
    coreM.fetchJsonDataDirectlyFromURL(Urls.changelog, function(data)
        -- the callback always fires (nil on failure), so a dead network leaves
        -- a Refresh that works rather than a page stuck on "Fetching"
        if changelogState.branch ~= branch then return end -- channel switched mid-flight
        if type(data) ~= 'table' or type(data.entries) ~= 'table' or #data.entries == 0 then
            changelogState.status = 'failed'
            changelogState.note = ('Could not read changelog.json from the %s branch.'):format(branch)
            return
        end
        local entries = {}
        for _, entry in ipairs(data.entries) do
            local version = tostring(entry.version or '?')
            local changes = {}
            for _, change in ipairs(entry.changes or {}) do
                changes[#changes + 1] = tostring(change)
            end
            entries[#entries + 1] = {
                version = version,
                date = entry.date and tostring(entry.date) or nil,
                changes = changes,
                cmp = compareVersions(version, tostring(scriptVersion)),
            }
        end
        changelogState.entries, changelogState.status = entries, 'ready'
        changelogState.note = ('%d release(s), newest first. You are running %s.'):format(#entries, tostring(scriptVersion))
    end)
end

local function changelogOpen()
    changelogState.open = true
    changelogFetch(false)
end

local CHANGELOG_CARD = {
    title = function() return 'Changelog' end,
    right = function() return (changelogState.branch or getBranchFile()) .. ' channel' end,
    status = function() return changelogState.note or 'Press Refresh to fetch the published history.' end,
}

local confirmCopyBg = imgui.ImVec4(0, 0, 0, 0)

--- Changes / GitLab (copy inside) / Beta, right-aligned on the first row of
--- the info panel. Leaves the cursor where it found it.
local function renderConfirmLinks()
    local startPos = imgui.GetCursorPos()
    local spacing = imgui.GetStyle().ItemSpacing.x
    local copyInset = scaleM.f(3)
    local gitLabel = getImGuiFontIcon("SEARCH_LOCATION") .. ' GitLab'
    confirmGitLinkSize.x = imgui.CalcTextSize(gitLabel).x + imgui.GetStyle().FramePadding.x * 2
        + confirmCopyBtnSize.x + copyInset
    local rowWidth = confirmChangesBtnSize.x + confirmGitLinkSize.x + confirmBetaSize.x + spacing * 2
    imgui.SetCursorPos(imgui.ImVec2(startPos.x + imgui.GetContentRegionAvail().x - rowWidth, startPos.y))

    if imgui_funcs.CustomButton(getImGuiFontIcon("QUESTION_CIRCLE") .. ' Changes', Windows.colors.main, Windows.colors.hovered, Windows.colors.active, Windows.colors.text, confirmChangesBtnSize) then
        changelogOpen()
    end
    imgui_funcs.CustomTooltip(('Read the full %s changelog here, without leaving the game.'):format(getBranchFile()))
    imgui.SameLine()

    -- The copy button sits over the GitLab button's right edge. Hovering it
    -- must not also highlight/click GitLab, so test its rect up front.
    local gitPos = imgui.GetCursorScreenPos()
    local copyMin = imgui.ImVec2(gitPos.x + confirmGitLinkSize.x - confirmCopyBtnSize.x - copyInset,
        gitPos.y + (confirmGitLinkSize.y - confirmCopyBtnSize.y) / 2)
    local copyMax = imgui.ImVec2(copyMin.x + confirmCopyBtnSize.x, copyMin.y + confirmCopyBtnSize.y)
    local overCopy = imgui.IsWindowHovered() and imgui.IsMouseHoveringRect(copyMin, copyMax)

    imgui.PushStyleVarVec2(imgui.StyleVar.ButtonTextAlign, imgui.ImVec2(0, 0.5))
    local gitClicked = imgui_funcs.CustomButton(gitLabel, Windows.colors.main,
        overCopy and Windows.colors.main or Windows.colors.hovered,
        overCopy and Windows.colors.main or Windows.colors.active,
        Windows.colors.text, confirmGitLinkSize)
    imgui.PopStyleVar()
    if gitClicked and not overCopy then
        os.execute('start ' .. scriptUrl)
    end
    if not overCopy then imgui_funcs.CustomTooltip(scriptUrl) end
    imgui.SetItemAllowOverlap()
    imgui.SameLine()
    local afterGit = imgui.GetCursorScreenPos()

    imgui.SetCursorScreenPos(copyMin)
    if imgui_funcs.CustomButton(getImGuiFontIcon("COPY") .. '##confirmcopy', confirmCopyBg,
            Windows.colors.hovered, Windows.colors.active, Windows.colors.text, confirmCopyBtnSize) then
        setClipboardText(scriptUrl)
    end
    imgui_funcs.CustomTooltip("Copy the URL to the clipboard.")

    imgui.SetCursorScreenPos(afterGit)
    local betaClr = Settings.fetchBeta[0] and imguiRGBA["GREEN"] or Windows.colors.mainAlt
    local activeClr = Settings.fetchBeta[0] and imguiRGBA["RED"] or imguiRGBA["GREEN"]
    if imgui_funcs.CustomButton(getImGuiFontIcon("SYNC") .. ' Beta', betaClr, imguiRGBA["GREEN2"], activeClr, Windows.colors.text, confirmBetaSize) then
        Settings.fetchBeta[0] = not Settings.fetchBeta[0]
        -- updateCheck owns the main/beta channel choice: it switches
        -- to beta only when beta is actually ahead of main
        coreM.updateCheck()
    end
    imgui_funcs.CustomTooltip("Pull beta versions when the beta branch is ahead of main.\nThe channel switches back to main automatically once main catches up.")

    imgui.SetCursorPos(startPos)
end

--[[
    THE UPDATE WINDOW

    Says what an update will actually do before it does it. Since b57 a release
    carries a module manifest (akacross.deps TIER 2), so the window lists every
    file the release needs: what gets downloaded and from which version, what is
    already fine, and any conflict with another installed mod - the same plan
    the install runs, read from core.releasePlan, never a guess.

    UPDATE is live only when a check has actually found a release (a version and
    a publish date) and the plan has no conflict. The fake "published today"
    date a failed check used to show is gone (core.hasRelease).

    REINSTALL downloads the release again: the entry plus this mod's own files
    the release still ships compatibly. It never replaces a third-party DLL and
    never downgrades a shared library another installed mod needs newer.
]]
local CONFIRM_DISABLED_BG = imgui.ImVec4(0.24, 0.24, 0.26, 1)
local CONFIRM_DISABLED_TEXT = imgui.ImVec4(0.55, 0.55, 0.58, 1)
local CONFIRM_LABEL_W = 92
local confirmFooterBtn = imgui.ImVec2(0, 0)
local confirmSegSize = imgui.ImVec2(0, 0)
local confirmState = {
    view = 'update',       -- which plan the file list previews: 'update' | 'reinstall'
    showAll = imgui.new.bool(false),
    allowBack = imgui.new.bool(false),  -- the downgrade opt-in
    key = nil, rows = nil, counts = nil, note = nil,
    headKey = nil, headline = '', channel = '', published = '',
}

local function confirmStatusHeadline(status, content, hasRelease)
    if status == 'checking' then return 'Checking for updates...' end
    if status == 'failed' then return 'Update check failed' end
    if not hasRelease then return 'No release information yet' end
    local v = tostring(content.version)
    if status == 'new_version' then return 'Update available - ' .. v end
    if status == 'beta_version' then return 'Beta update available - ' .. v end
    if status == 'outdated' then return 'Update required - ' .. v end
    if status == 'ahead' then
        return ('Installed %s is newer than %s %s'):format(tostring(scriptVersion), getBranchFile(), v)
    end
    return 'Up to date - ' .. tostring(scriptVersion)
end

--[[
    Why this build is ahead of the channel, in the card's second line. The two
    cases need different advice: a development copy has nothing to go back to
    and should be left alone, while Beta switched off by accident is one click
    from being right again.
]]
local function confirmAheadNote(status)
    if status ~= 'ahead' then return nil end
    local kind = coreM.releaseKind and coreM.releaseKind() or 'unknown'
    if kind == 'development' then
        return 'Development build: no branch publishes this version. Nothing to install.'
    end
    if kind == 'beta_build' then
        return Settings.fetchBeta[0]
            and 'Beta build. Main has not caught up yet.'
            or 'This is a beta build and Beta updates are off, so the check answered with main.'
    end
    return 'This build is newer than the release on this channel.'
end

local function confirmPublished(content)
    -- Prefer update.json's `timestamp` (UTC epoch, written at deploy). The
    -- date/time strings are the author's LOCAL wall clock with no zone, and
    -- os.time(table) reads a table as the CLIENT's local time - so the fallback
    -- is wrong by the offset between the two. Kept only for update.json files
    -- published before the timestamp field existed.
    local published = tonumber(content.timestamp)
    if not published then
        local parsed = parseDateString(tostring(content.date) .. ' ' .. tostring(content.time))
        published = parsed and os.time(parsed) or nil
    end
    return ('Published %s %s by %s%s'):format(tostring(content.date), tostring(content.time),
        tostring(content.updatedBy), published and (' (' .. timeAgoString(published) .. ')') or '')
end

local function confirmHeader(content, status, hasRelease)
    local key = tostring(content) .. status .. tostring(hasRelease) .. getBranchFile()
        .. tostring(Settings.fetchBeta[0]) .. math.floor(os.clock() / 30)
    if confirmState.headKey ~= key then
        confirmState.headKey = key
        confirmState.headline = confirmStatusHeadline(status, content, hasRelease)
        confirmState.channel = getBranchFile() .. ' channel'
        confirmState.published = confirmAheadNote(status)
            or (hasRelease and confirmPublished(content))
            or 'Check for updates to see what a release would change.'
    end
end

local CONFIRM_CARD = {
    title = function() return confirmState.headline end,
    right = function() return confirmState.channel end,
    status = function() return confirmState.published end,
}

local function constraintText(row)
    local parts = {}
    for _, c in ipairs(row.constraints or {}) do
        parts[#parts + 1] = ('%s %s'):format(c.mod, c.range ~= '' and c.range or '(present)')
    end
    return 'Needed by: ' .. (#parts > 0 and table.concat(parts, ', ') or 'nothing')
end

--- The file list for the current view, rebuilt only when the plan table, the
--- view or the show-all toggle changes (the plan itself is cached in core).
local function confirmRows(content, hasRelease)
    local force = confirmState.view == 'reinstall'
    local report = hasRelease and coreM.releasePlan(force) or {kind = 'none'}
    local key = tostring(report) .. tostring(force) .. tostring(confirmState.showAll[0])
    if confirmState.key == key then return report end
    confirmState.key = key

    local rows, counts = {}, {fetch = 0, keep = 0, conflict = 0, modified = 0, bytes = 0}
    local green, red, accent = imguiRGBA['GREEN'], imguiRGBA['RED'], Windows.colors.main

    if report.kind ~= 'none' then
        -- the entry always goes: its swap is the commit point of the install
        local cmp = compareVersions(tostring(content.version), tostring(scriptVersion))
        local back = cmp == -1
        rows[#rows + 1] = {
            icon = getImGuiFontIcon(cmp == 0 and 'REDO' or (back and 'ARROW_UP' or 'ARROW_DOWN')),
            color = cmp == 0 and nil or (back and imguiRGBA['ORANGE'] or accent),
            path = scriptName .. '.lua',
            versions = cmp == 0 and (tostring(content.version) .. ' again')
                or (tostring(scriptVersion) .. '  ->  ' .. tostring(content.version)),
            tip = back and 'Going BACK to an older release. The script itself, installed last.'
                or 'The script itself. Always downloaded, and installed last.',
        }
        counts.fetch = 1
    end

    if report.kind == 'manifest' and report.plan then
        for _, row in ipairs(report.plan.rows or {}) do
            local r = {path = 'lib/' .. row.path}
            if row.action == 'keep' then
                counts.keep = counts.keep + 1
                r.icon, r.dim = getImGuiFontIcon('CHECK'), true
                r.versions = row.installed or 'present'
                r.tip = 'Already fine for every installed mod.\n' .. constraintText(row)
            elseif row.action == 'modified' then
                counts.modified = counts.modified + 1
                r.icon, r.color = getImGuiFontIcon('PEN'), imguiRGBA['YELLOW']
                r.versions = tostring(row.installed) .. '  modified here'
                r.tip = 'The version matches the release but the bytes do not: this copy was edited locally.\nAn update leaves it alone. Reinstall replaces it with the published copy.'
            elseif row.action == 'newer' then
                counts.keep = counts.keep + 1
                r.icon, r.color = getImGuiFontIcon('CHECK'), imguiRGBA['YELLOW']
                r.versions = tostring(row.installed) .. '  newer'
                r.tip = 'Newer than the release asks for, and it says it dropped something older copies had.\nAn update keeps it rather than going backwards. Reinstall replaces it with the published copy.\n' .. constraintText(row)
            elseif row.action == 'conflict' then
                counts.conflict = counts.conflict + 1
                r.icon, r.color = getImGuiFontIcon('EXCLAMATION_TRIANGLE'), red
                r.versions = (row.installed or 'missing') .. '  conflict'
                r.tip = 'No available copy satisfies every installed mod.\n' .. constraintText(row)
            else
                counts.fetch = counts.fetch + 1
                if row.action == 'install' then
                    r.icon, r.color, r.versions = getImGuiFontIcon('PLUS'), green, 'missing  ->  ' .. tostring(row.version)
                elseif row.action == 'downgrade' then
                    r.icon, r.color = getImGuiFontIcon('ARROW_UP'), imguiRGBA['ORANGE']
                    r.versions = tostring(row.installed) .. '  ->  ' .. tostring(row.version) .. ' (back)'
                elseif row.action == 'reinstall' then
                    r.icon, r.versions = getImGuiFontIcon('REDO'), tostring(row.version) .. ' again'
                else
                    r.icon, r.color, r.versions = getImGuiFontIcon('ARROW_DOWN'), accent,
                        tostring(row.installed) .. '  ->  ' .. tostring(row.version)
                end
                r.tip = ('Downloaded from the %s release.\n%s'):format(tostring(row.from), constraintText(row))
            end
            if not r.dim or confirmState.showAll[0] then rows[#rows + 1] = r end
        end
        --[[
            ASSETS - the atlases and icon sets under resource/. They are in the
            manifest with a hash now, so a REPUBLISHED one is an update rather
            than something only a fresh install would ever get. A `lazy` asset
            (the 19 MB skin atlas) is listed but not downloaded until the
            window that needs it is opened, and says so.
        ]]
        local okDeps, depsM = pcall(require, 'akacross.deps')
        if okDeps and type(depsM) == 'table' and depsM.planAssets and content.modules then
            local assets = depsM.planAssets(content.modules, {includeLazy = true})
            for _, a in ipairs(assets.rows) do
                local mb = a.size and (' (%.1f MB)'):format(a.size / 1048576) or ''
                local r = {path = 'resource/' .. a.path}
                if a.action == 'keep' then
                    counts.keep = counts.keep + 1
                    r.icon, r.dim, r.versions = getImGuiFontIcon('CHECK'), true, 'up to date' .. mb
                    r.tip = 'Asset, already the published copy.'
                else
                    counts.fetch = counts.fetch + 1
                    counts.bytes = (counts.bytes or 0) + (a.size or 0)
                    r.icon = getImGuiFontIcon(a.action == 'install' and 'PLUS' or 'ARROW_DOWN')
                    r.color = a.action == 'install' and green or accent
                    r.versions = (a.action == 'install' and 'missing' or 'republished') .. mb
                        .. (a.lazy and '  on first use' or '')
                    r.tip = a.lazy
                        and 'Asset, downloaded the first time the window that draws it is opened.'
                        or 'Asset, downloaded with the update.'
                end
                if not r.dim or confirmState.showAll[0] then rows[#rows + 1] = r end
            end
        end
        confirmState.note = nil
    elseif report.kind == 'legacy' then
        for _, path in ipairs(report.files or {}) do
            counts.fetch = counts.fetch + 1
            rows[#rows + 1] = {icon = getImGuiFontIcon('REDO'), path = 'lib/' .. tostring(path), versions = 'download again',
                tip = 'This release has no module manifest, so every listed file is downloaded again.'}
        end
        confirmState.note = 'This release has no module manifest: every listed file is downloaded again.'
    else
        confirmState.note = hasRelease and nil or 'Check for updates to see what a release would change.'
    end

    confirmState.rows, confirmState.counts = rows, counts
    return report
end

local function confirmDetail(label, value)
    imgui.TextDisabled('%s', label)
    imgui.SameLine(scaleM.f(CONFIRM_LABEL_W))
    imgui.Text('%s', tostring(value))
end

--- A footer button that can be disabled; the tooltip says why.
local function confirmButton(label, enabled, color, tooltip)
    local clicked
    if enabled then
        clicked = imgui_funcs.CustomButton(label, color, Windows.colors.hovered, Windows.colors.active, Windows.colors.text, confirmFooterBtn)
    else
        imgui_funcs.CustomButton(label, CONFIRM_DISABLED_BG, CONFIRM_DISABLED_BG, CONFIRM_DISABLED_BG, CONFIRM_DISABLED_TEXT, confirmFooterBtn)
    end
    imgui.PushFont(fontData.medium.ptr)
    imgui_funcs.CustomTooltip(tooltip)
    imgui.PopFont()
    return clicked and enabled
end

--[[
    The page itself. Same shape as the plan view - card, a row of actions, a
    scrolling body, a footer - so Back lands somewhere that already looks like
    where it came from.

    Every release is a collapsing header. What opens on first sight is the part
    that answers "what would Update give me": the installed release and
    everything published after it. Older ones are one click away, and ImGui
    remembers which the reader opened.
]]
local function renderChangelog()
    imgui.SetCursorPos(cursorMenuPos)
    local footerHeight = scaleM.f(44)
    if imgui.BeginChild("##changelog", imgui.ImVec2(0, math.max(1, imgui.GetContentRegionAvail().y - footerHeight)), false,
            imgui.WindowFlags.NoScrollbar + imgui.WindowFlags.NoScrollWithMouse) then
        imgui.PushFont(fontData.medium.ptr)

        sharedStyleM.card(CHANGELOG_CARD)

        if imgui.Button(getImGuiFontIcon('SYNC') .. ' Refresh') then
            changelogFetch(true)
        end
        imgui_funcs.CustomTooltip(('Fetch changelog.json from the %s branch again.'):format(getBranchFile()))

        local commitsUrl = changelogCommitsUrl()
        local gitLabel = getImGuiFontIcon('SEARCH_LOCATION') .. ' Commits on GitLab'
        imgui.SameLine()
        imgui.SetCursorPosX(imgui.GetWindowContentRegionWidth()
            - imgui.CalcTextSize(gitLabel).x - imgui.GetStyle().FramePadding.x * 2)
        if imgui.Button(gitLabel) then
            os.execute('start ' .. commitsUrl)
        end
        imgui_funcs.CustomTooltip(commitsUrl .. '\nThe commits behind these releases, in a browser.')

        sharedStyleM.section('History')

        if imgui.BeginChild('##changeloglist', imgui.ImVec2(0, 0), true) then
            local entries = changelogState.entries
            if changelogState.status == 'loading' or (changelogState.status == 'idle' and not entries) then
                imgui.TextDisabled('%s', 'Fetching...')
            elseif not entries then
                imgui.PushTextWrapPos(0)
                imgui.TextDisabled('%s', changelogState.note or 'No changelog loaded yet - press Refresh.')
                imgui.PopTextWrapPos()
            else
                for i, e in ipairs(entries) do
                    local tag = e.cmp == 0 and '   installed'
                        or (e.cmp == 1 and '   newer than yours' or '')
                    local label = ('%s%s%s##cl%d'):format(e.version,
                        e.date and ('   -   ' .. e.date) or '', tag, i)
                    imgui.SetNextItemOpen(e.cmp >= 0, imgui.Cond.FirstUseEver)
                    local mark = e.cmp == 0 and imguiRGBA['GREEN']
                        or (e.cmp == 1 and Windows.colors.main or nil)
                    if mark then imgui.PushStyleColor(imgui.Col.Text, mark) end
                    local open = imgui.CollapsingHeader(label)
                    if mark then imgui.PopStyleColor() end
                    if open then
                        if #e.changes == 0 then
                            imgui.TextDisabled('%s', 'No entries for this release.')
                        end
                        imgui.PushTextWrapPos(0)
                        for _, change in ipairs(e.changes) do
                            imgui.Bullet()
                            imgui.TextWrapped('%s', change)
                        end
                        imgui.PopTextWrapPos()
                        imgui.Spacing()
                    end
                end
            end
        end
        imgui.EndChild()

        imgui.PopFont()
    end
    imgui.EndChild()

    -- footer: Back to the plan, and the same Cancel the plan view ends with,
    -- so the window is still closable from here.
    imgui.PushFont(fontData.large.ptr)
    local room = imgui.GetContentRegionAvail().x - watermarkWidth()
    local half = math.max(1, (room - imgui.GetStyle().ItemSpacing.x) / 2)
    confirmFooterBtn.x, confirmFooterBtn.y = half, scaleM.f(32)

    if confirmButton(getImGuiFontIcon('ARROW_LEFT') .. '  Back', true, Windows.colors.main,
            'Back to the update plan.') then
        changelogState.open = false
    end
    imgui.SameLine()
    if confirmButton(getImGuiFontIcon('TIMES') .. '  Cancel', true, Windows.colors.mainAlt, 'Close the update window.') then
        changelogState.open = false
        menu.Confirm.update[0] = false
        menu.Confirm.window[0] = false
        if autoReboot_Script[0] then
            script.load(workingDir .. "\\AutoReboot.lua")
        end
    end
    imgui.PopFont()

    watermark()
end

local function renderConfirm()
    if not menu.Confirm.update[0] then
        changelogState.open = false
        imgui.PushFont(fontData.medium.ptr)
        if imgui.Button("Update") then
            menu.Confirm.update[0] = true
        end
        imgui.PopFont()
        return
    end

    if changelogState.open then
        renderChangelog()
        return
    end

    -- fetched per frame: core REASSIGNS these on every update check, so a
    -- load-time binding would go stale
    local content = coreM.getCurrentContent()
    local status = coreM.getUpdateStatus()
    local hasRelease = coreM.hasRelease()
    confirmHeader(content, status, hasRelease)
    local report = confirmRows(content, hasRelease)
    local counts = confirmState.counts

    imgui.SetCursorPos(cursorMenuPos)
    -- the ahead state adds the downgrade opt-in above the buttons
    local footerHeight = scaleM.f(status == 'ahead' and 68 or 44)
    if imgui.BeginChild("##confirm", imgui.ImVec2(0, math.max(1, imgui.GetContentRegionAvail().y - footerHeight)), false,
            imgui.WindowFlags.NoScrollbar + imgui.WindowFlags.NoScrollWithMouse) then
        imgui.PushFont(fontData.medium.ptr)

        sharedStyleM.card(CONFIRM_CARD)

        -- links on the right, Check again on the left of the same row
        renderConfirmLinks()
        if imgui.Button(getImGuiFontIcon('SYNC') .. ' Check again') then
            coreM.updateCheck()
            confirmState.key, confirmState.headKey = nil, nil
        end
        imgui_funcs.CustomTooltip(('Fetch update.json from the %s branch again.'):format(getBranchFile()))
        --[[
            The one-click way back out of the accident this state usually is:
            Beta off on a beta build answers with main, which is older than what
            is installed. Turning it back on re-runs the check, which puts the
            channel back on beta.
        ]]
        if status == 'ahead' and coreM.releaseKind and coreM.releaseKind() == 'beta_build'
            and not Settings.fetchBeta[0] then
            imgui.SameLine()
            if imgui_funcs.CustomButton(getImGuiFontIcon('SYNC') .. ' Turn Beta back on',
                    imguiRGBA['GREEN'], Windows.colors.hovered, Windows.colors.active, Windows.colors.text, nil) then
                Settings.fetchBeta[0] = true
                coreM.updateCheck()
                confirmState.key, confirmState.headKey = nil, nil
            end
            imgui_funcs.CustomTooltip('Beta publishes the version you are running. Switch back to the beta channel.')
        end

        imgui.Spacing()
        confirmDetail('Installed', scriptVersion)
        confirmDetail('Latest', hasRelease and content.version or 'unknown')
        confirmDetail('Stable', hasRelease and content.lastversion or 'unknown')
        --[[
            Whether this install still is what was published. A working copy
            reads "not verified", which is the honest answer for a build no
            branch ships - not a warning. An edited one is yellow, because it
            changes what a bug report from this build means and it is why
            remote error reporting goes quiet (errors.lua).
        ]]
        local integrity = coreM.integrity and coreM.integrity() or {state = 'unverified'}
        imgui.TextDisabled('%s', 'Integrity')
        imgui.SameLine(scaleM.f(CONFIRM_LABEL_W))
        if integrity.state == 'modified' then
            imgui_funcs.TextColoredRGB('{E8C547}' .. coreM.integritySummary())
            local names = {}
            for _, path in ipairs(integrity.own or {}) do names[#names + 1] = path end
            for _, path in ipairs(integrity.runtime or {}) do names[#names + 1] = path end
            imgui_funcs.CustomTooltip(('An update leaves these alone; Reinstall replaces them:\n%s')
                :format(table.concat(names, '\n')))
        else
            imgui.TextDisabled('%s', coreM.integritySummary and coreM.integritySummary() or 'unknown')
            imgui_funcs.CustomTooltip(integrity.state == 'clean'
                and 'Every file matches the sha256 the release manifest names.'
                or 'No release manifest matches this version, so there is nothing to check against.\nThat is what a working copy looks like.')
        end
        imgui.TextDisabled('%s', 'Source')
        imgui.SameLine(scaleM.f(CONFIRM_LABEL_W))
        imgui.TextDisabled('%s', Urls.update)
        imgui_funcs.CustomTooltip('Where the release information comes from. Every file URL is pinned to the release tag.')

        sharedStyleM.section('Files')
        local spacing = imgui.GetStyle().ItemSpacing.x
        local segW = scaleM.f(96)
        local function segment(label, view, tip)
            local active = confirmState.view == view
            confirmSegSize.x, confirmSegSize.y = segW, 0
            if imgui_funcs.CustomButton(label, active and Windows.colors.main or Windows.colors.mainAlt,
                    Windows.colors.hovered, Windows.colors.active, Windows.colors.text, confirmSegSize) and not active then
                confirmState.view = view
                confirmState.key = nil
            end
            imgui_funcs.CustomTooltip(tip)
        end
        segment('Update plan', 'update', 'What pressing Update downloads.')
        imgui.SameLine(0, spacing / 2)
        segment('Reinstall plan', 'reinstall', 'What pressing Reinstall downloads.')
        imgui.SameLine()
        if imgui.Checkbox('Show unchanged', confirmState.showAll) then confirmState.key = nil end
        imgui.SameLine()
        local summary = report.kind == 'none' and ''
            or ('%d to download%s, %d unchanged%s%s'):format(counts.fetch,
                (counts.bytes or 0) > 0 and (' (%.1f MB of assets)'):format(counts.bytes / 1048576) or '',
                counts.keep,
                counts.modified > 0 and (', ' .. counts.modified .. ' modified') or '',
                counts.conflict > 0 and (', ' .. counts.conflict .. ' conflict') or '')
        imgui.SetCursorPosX(imgui.GetWindowContentRegionWidth() - imgui.CalcTextSize(summary).x)
        if counts.conflict > 0 then
            imgui_funcs.TextColoredRGB('{FF6B6B}' .. summary)
        else
            imgui.TextDisabled('%s', summary)
        end

        if imgui.BeginChild('##confirmfiles', imgui.ImVec2(0, 0), true) then
            if confirmState.note then
                imgui.PushTextWrapPos(0)
                imgui.TextDisabled('%s', confirmState.note)
                imgui.PopTextWrapPos()
            end
            local width = imgui.GetContentRegionAvail().x
            local versionX = width * 0.58
            for i, row in ipairs(confirmState.rows or {}) do
                imgui.PushIDInt(i)
                imgui.BeginGroup()
                if row.color then imgui.PushStyleColor(imgui.Col.Text, row.color) end
                if row.dim then imgui.TextDisabled('%s', row.icon) else imgui.Text('%s', row.icon) end
                if row.color then imgui.PopStyleColor() end
                imgui.SameLine(scaleM.f(24))
                if row.dim then imgui.TextDisabled('%s', row.path) else imgui.Text('%s', row.path) end
                imgui.SameLine(versionX)
                if row.color then imgui.PushStyleColor(imgui.Col.Text, row.color) end
                if row.dim then imgui.TextDisabled('%s', row.versions) else imgui.Text('%s', row.versions) end
                if row.color then imgui.PopStyleColor() end
                imgui.EndGroup()
                imgui_funcs.CustomTooltip(row.tip)
                imgui.PopID()
            end
            if report.kind == 'manifest' and not confirmState.showAll[0] and counts.keep > 0 then
                imgui.TextDisabled('%s', ('%d unchanged file(s) hidden'):format(counts.keep))
            end
        end
        imgui.EndChild()

        imgui.PopFont()
    end
    imgui.EndChild()

    -- footer
    imgui.PushFont(fontData.large.ptr)
    local room = imgui.GetContentRegionAvail().x - watermarkWidth()
    local third = math.max(1, (room - imgui.GetStyle().ItemSpacing.x * 2) / 3)
    confirmFooterBtn.x, confirmFooterBtn.y = third, scaleM.f(32)

    local updatePlan = hasRelease and coreM.releasePlan(false) or nil
    local updateConflict = updatePlan and updatePlan.plan and not updatePlan.plan.ok
    --[[
        GOING BACK IS OPT-IN. In the `ahead` state the button would install an
        older entry over newer modules, which is never what someone running a
        development or beta build wants to do by reflex - so it says Downgrade,
        stays dead until the checkbox beside it is ticked, and installs that
        release's own files exactly (core plans it with deps.pinOwnFiles).
    ]]
    local back = status == 'ahead'
    if back then
        imgui.PushFont(fontData.medium.ptr)
        imgui.Checkbox('Allow downgrade', confirmState.allowBack)
        imgui_funcs.CustomTooltip(('Tick to enable going back to %s %s.'):format(getBranchFile(), tostring(content.version)))
        imgui.PopFont()
    elseif confirmState.allowBack[0] then
        confirmState.allowBack[0] = false
    end
    local canUpdate = hasRelease and not updateConflict and (not back or confirmState.allowBack[0])
    local updateTip = not hasRelease and 'No release found yet - press Check again. Update needs a release with a publish date.'
        or updateConflict and 'The update would break another installed mod - see the conflicts in Update plan.'
        or back and (confirmState.allowBack[0]
            and ('Replace %s with the older %s, and its own modules with that release\'s copies.'):format(tostring(scriptVersion), tostring(content.version))
            or ('You are running %s, which is newer than %s. Tick "Allow downgrade" to install it anyway.'):format(tostring(scriptVersion), tostring(content.version)))
        or ('Install %s.'):format(tostring(content.version))
    local updateClr = back and imguiRGBA['ORANGE']
        or ((status == 'new_version' or status == 'beta_version' or status == 'outdated') and imguiRGBA['GREEN'] or Windows.colors.main)
    if confirmButton(getImGuiFontIcon(back and 'ARROW_UP' or 'CHECK') .. (back and '  Downgrade' or '  Update'), canUpdate, updateClr, updateTip) then
        coreM.updateScript()
        menu.Confirm.update[0] = false
        menu.Confirm.window[0] = false
    end
    imgui.SameLine()

    local reinstallPlan = hasRelease and coreM.releasePlan(true) or nil
    local reinstallConflict = reinstallPlan and reinstallPlan.plan and not reinstallPlan.plan.ok
    local canReinstall = hasRelease and not reinstallConflict and (not back or confirmState.allowBack[0])
    local reinstallTip = not hasRelease and 'No release found yet - press Check again.'
        or reinstallConflict and 'A reinstall would break another installed mod - see Reinstall plan.'
        or back and ('Download %s again over your newer build. Tick "Allow downgrade" first.'):format(tostring(content.version))
        or ('Download %s again: the script and its own files. Shared libraries another mod needs newer are left alone.'):format(tostring(content.version))
    if confirmButton(getImGuiFontIcon('REDO') .. '  Reinstall', canReinstall, Windows.colors.mainAlt, reinstallTip) then
        coreM.reinstallScript()
        menu.Confirm.update[0] = false
        menu.Confirm.window[0] = false
    end
    imgui.SameLine()

    if confirmButton(getImGuiFontIcon('TIMES') .. '  Cancel', true, Windows.colors.mainAlt, 'Close the update window.') then
        menu.Confirm.update[0] = false
        menu.Confirm.window[0] = false
        if autoReboot_Script[0] then
            script.load(workingDir .. "\\AutoReboot.lua")
        end
    end
    imgui.PopFont()

    watermark()
end

--[[
    SKINS AND NAMES WINDOWS

    Both edit the logged-in username's profiles (autobind.skins and
    autobind.names, on akacross.profiles) with one editor. A sidebar lists the
    profiles - the highlighted one is what the vest check uses - and the panel
    beside it edits the selected profile: a URL profile fetches its list
    (read-only), a Manual profile is typed or picked. What differs between the
    two is the KIND table below: its words, how a list is drawn, and the picker
    (every skin, or the players online).

    Faction mode's Skins window shows the built-in skins of the factions being
    guarded instead, read-only, with a note saying exactly that.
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

-- Was its own truncate-and-copy; setBuffer (akacross.functions) is the same
-- clamp plus the zero-fill this one skipped, so the tail of a shortened
-- profile name no longer keeps the bytes of the longer one behind its NUL.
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
    local accent = imgui.GetColorU32Vec4(Windows.colors.main)
    for index, skinId in ipairs(ids) do
        local posX = startPos.x + ((index - 1) % columns) * stepX
        local posY = startPos.y + math.floor((index - 1) / columns) * stepY
        placeSkinCell(posX, posY)
        if imgui.IsRectVisible(skinImageSize) then
            if onToggle then
                local isSelected = selected[tostring(skinId)] == true
                imgui.PushIDInt(skinId)
                if imgui.InvisibleButton('##skincell', skinImageSize) then onToggle(skinId) end
                imgui.PopID()
                local hovered = imgui.IsItemHovered()
                imgui_funcs.CustomTooltip(('Skin %d - click to %s'):format(skinId, isSelected and 'remove' or 'add'))
                imgui.SetCursorPosX(posX)
                imgui.SetCursorPosY(posY)
                local tint = nil
                if not isSelected then tint = hovered and skinTintHover or skinTintDim end
                drawSkinImage(skinId, tint)
                if isSelected then
                    local a, b = imgui.GetItemRectMin(), imgui.GetItemRectMax()
                    skinCellMin.x, skinCellMin.y = a.x - 1, a.y - 1
                    skinCellMax.x, skinCellMax.y = b.x + 1, b.y + 1
                    dl:AddRect(skinCellMin, skinCellMax, accent, scaleM.f(4), 15, scaleM.f(2))
                end
            else
                drawSkinImage(skinId)
                imgui_funcs.CustomTooltip('Skin ' .. skinId)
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
        imgui.PushIDStr(name)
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
                imgui_funcs.CustomTooltip('Remove ' .. name)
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
    imgui_funcs.CustomTooltip(K.Words .. ' profiles are stored per username.\nThe one you are logged in as is marked (you).')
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
    imgui_funcs.CustomTooltip(('The highlighted profile is the list autobind uses while you play as %s.'):format(viewing))
    local rowH = scaleM.f(24)
    local width = imgui.GetContentRegionAvail().x
    for index, p in ipairs(user.profiles) do
        local isActive = index == user.active
        profFullSize.x, profFullSize.y = width, rowH
        imgui.PushIDInt(index)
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
    imgui_funcs.CustomTooltip(('Pick %s yourself. The current list is kept as the starting point.'):format(K.words))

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
    imgui_funcs.CustomTooltip('Copy the ' .. K.words)

    imgui.Separator()
    if imgui.BeginChild('##proflist', imgui.ImVec2(0, 0), false) then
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

    if imgui.BeginChild('##profsidebar', imgui.ImVec2(scaleM.f(PROFILE_SIDEBAR_W), 0), false) then
        renderProfileSidebar(K, user, viewing)
    end
    imgui.EndChild()
    imgui.SameLine()
    if imgui.BeginChild('##profeditor', imgui.ImVec2(0, 0), false, imgui.WindowFlags.NoScrollbar + imgui.WindowFlags.NoScrollWithMouse) then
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
    if imgui.BeginChild('##factionskins', imgui.ImVec2(0, 0), false) then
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
    if imgui.BeginChild('##skinsbody', imgui.ImVec2(0, 0), false, imgui.WindowFlags.NoScrollbar + imgui.WindowFlags.NoScrollWithMouse) then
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
    if imgui.BeginChild('##namesbody', imgui.ImVec2(0, 0), false, imgui.WindowFlags.NoScrollbar + imgui.WindowFlags.NoScrollWithMouse) then
        renderProfileWindow(namesKind)
        renderProfileConfirm(namesKind)
    end
    imgui.EndChild()
    watermark()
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
    local shown = imgui.BeginChild("##atm_content", atmChildSize, false,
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
