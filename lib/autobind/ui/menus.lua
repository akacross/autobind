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
local editColor, comparePivots, findPivotIndex = styleM.editColor, styleM.comparePivots, styleM.findPivotIndex
local setDonorGuardTime = require('autobind.vest').setDonorGuardTime -- cached (entry loads vest earlier)
--[[
    akacross.style, for its status card ONLY.

    Deliberately not `styleM` and never `.apply()`: this script has its own
    theme (autobind.ui.style) and applying the shared one would repaint every
    window in the mod. `card` reads the shared accent and paints onto the
    window draw list; it touches nothing else.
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

    imgui.Text(string.format('%s:', scriptName:upperFirst()))
    imgui.Indent()
    imgui.Checkbox(string.format('Auto Repair (/%s)', clientCommands.repairnear.cmd), Automation.autoRepair)
    imgui_funcs.CustomTooltip('Auto Repair will automatically accept repair requests.')

    imgui.Unindent()

    imgui.Text("Frisk:")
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

    imgui.Text("Peds:")
    imgui.Indent()
    createFontMenuElement("PedsCount", "Peds", Elements.PedsCount, false)
    imgui.Unindent()

    imgui.Text("Auto Find:")
    imgui.Indent()

    imgui.Checkbox(string.format("Autofind %s", Automation.autoFind[0] and "Enabled" or "Disabled"), Automation.autoFind)
    imgui_funcs.CustomTooltip("When this is disabled all features related to auto finding will be disabled.")

    createFontMenuElement("AutoFind", "Auto Find", Elements.AutoFind, false)
    imgui.Unindent()

    imgui.Text("Display:")
    imgui.Indent()
    imgui.PushItemWidth(scaleM.f(160))
    -- UI-scale slider (Phase 3/4): a multiplier on top of the automatic
    -- resolution scaling. Changes are STAGED (applyUIScale) and committed by the
    -- Apply button, so the constants rebuild once on Apply rather than on every
    -- drag frame. Persisted via Settings.uiScale (saved on exit).
    if imgui.SliderFloat("UI Scale", Settings.uiScale, 0.5, 5.0, "%.2fx") then
        applyUIScale = true
    end
    imgui.PopItemWidth()
    imgui_funcs.CustomTooltip("Multiplier on top of automatic resolution scaling.\n1.00x = auto only, higher = larger. Click Apply to commit (saved on exit).")

    imgui.SameLine()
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
    imgui.Unindent()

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

    imgui.Text("Offered To:")
    imgui.Indent()
    createFontMenuElement("OfferedTo", "Vest To", Elements.OfferedTo, false)
    imgui.Unindent()
    imgui.Text("Offered From:")
    imgui.Indent()
    createFontMenuElement("OfferedFrom", "Vest From", Elements.OfferedFrom, false)
    imgui.Unindent()

    imgui.PopFont()
end

local function renderGroups(mode)
    if mode == "Faction" then
        imgui.Text("Settings:")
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

        imgui.Text('Radio Chat:')
        imgui.Indent()
        imgui.Checkbox('Modify [WIP]', Faction.modifyRadioChat)
        imgui_funcs.CustomTooltip("Modify the radio chat to your liking.")
        imgui.Unindent()

        imgui.Text("Last Backup:")
        imgui.Indent()
        createFontMenuElement("LastBackup", "Last Backup", Elements.LastBackup, false)
        imgui.Unindent()

        imgui.Text("Badge:")
        imgui.Indent()
        createFontMenuElement("FactionBadge", "Badge", Elements.FactionBadge, true)
        imgui.Unindent()
    elseif mode == "Family" or mode == "Civilian" then
        imgui.Text("Families:")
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

local function renderMainSettings()
    imgui.SetCursorPosY(scaleM.f(30))
    sharedStyleM.card(CARD)

    imgui.PushFont(fontData.medium.ptr)
    if imgui.BeginChild("##SideButtons", child_size1, false) then
        for i, button in ipairs(sideMenuButtons) do
            if button.font then
                imgui.SetCursorPosY(cursor_positions_y_buttons1[i])
                imgui.PushFont(fontData[button.font].ptr)
                local icon = button.icon
                if type(icon) == "function" then
                    icon = icon()
                end
                if imgui_funcs.CustomButton(icon, button.color, button.hoveredColor, button.activeColor, button.textColor, button_size_small) then
                    local ok, result = pcall(button.action)
                    if not ok then
                        logToFile("Error in side menu action function: " .. removeScriptPath(result), "error")
                    end
                end
                imgui.PopFont()
                imgui_funcs.CustomTooltip(button.tooltip)
            end
        end
    end
    imgui.EndChild()
    imgui.PopFont()

    imgui.SetCursorPos(mainPagesCursorPos)
    imgui.PushFont(fontData.medium.ptr)
    if imgui.BeginChild("##Pages", child_size2, false) then
        for i, button in ipairs(topMenuButtons) do
            if button.id == 1 then
                imgui.BeginGroup()
            elseif button.id == mainNumColumns[0] + 1 then
                imgui.SetCursorPosY(mainButtonSize.y + mainHeightSpacing[0])
                imgui.BeginGroup()
            elseif button.id == mainNumColumns[0] * 2 + 1 then
                imgui.SetCursorPosY(mainButtonSize.y * 2 + mainHeightSpacing[0] * 2)
                imgui.BeginGroup()
            end

            local isActive = menu.Settings.pageId == button.id
            local selectedColor = isActive and Windows.colors.main or Windows.colors.mainAlt
            
            local icon = type(button.icon) == "function" and button.icon(_str(Settings.mode)) or button.icon
            if imgui_funcs.CustomButton(icon, selectedColor, Windows.colors.hovered, Windows.colors.active, Windows.colors.text, mainButtonSize) then
                menu.Settings.pageId = button.id
            end
            
            if not isActive then
                if type(button.tooltip) == "function" then
                    imgui_funcs.CustomTooltip(button.tooltip(_str(Settings.mode)))
                else
                    imgui_funcs.CustomTooltip(button.tooltip)
                end
            end

            if (button.id == mainNumColumns[0] or button.id == mainNumColumns[0] * 2) or button.id == #topMenuButtons then
                imgui.EndGroup()
            end

            if (i % mainNumColumns[0]) ~= 0 then
                imgui.SameLine(nil, mainWidthSpacing[0])
            end
        end
    end
    imgui.EndChild()
    imgui.PopFont()

    imgui.SetCursorPos(mainPageRendersCursorPos)
    if imgui.BeginChild("##PageRenders", child_size_pages, false) then
        for _, button in ipairs(topMenuButtons) do
            if button.id == menu.Settings.pageId and button.render then
                imgui.SetCursorPos(button.padding)
                imgui.PushFont(fontData.medium.ptr)
                imgui.BeginGroup()
                local ok, result = pcall(button.render, _str(Settings.mode))
                if not ok then
                    logToFile("Error in render page function: " .. removeScriptPath(result), "error")
                end
                imgui.EndGroup()
                imgui.PopFont()
                break
            end
        end
    end
    imgui.EndChild()

    imgui.SetCursorPos(mainBottomCursorPos)
    if imgui.BeginChild("##BottomSettings", child_size_bottom, false) then
        local mode = _str(Settings.mode) or "N/A"

        imgui.PushFont(fontData.medium.ptr)
        if imgui.Button(mode) then
            if mode == "Civilian" then
                copy(Settings.mode, "Faction")
            elseif mode == "Faction" then
                copy(Settings.mode, "Family")
            elseif mode == "Family" then
                copy(Settings.mode, "Civilian")
            end
        end
        imgui_funcs.CustomTooltip("Changes the mode of autobind")

        imgui.PopFont()
    end
    imgui.EndChild()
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

local function renderATM()
    imgui.PushFont(fontData.large.ptr)
    if imgui.BeginChild("##atm_content", imgui.ImVec2(menu.ATM.size.x, menu.ATM.size.y - scaleM.f(35)), false) then
        imgui.SetCursorPos(imgui.ImVec2(0, 0))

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

        imgui.SetCursorPosY(imgui.GetCursorPosY() + scaleM.f(30))
        imgui.SetCursorPosX((menu.ATM.size.x - scaleM.f(300)) / 2)
        if imgui_funcs.CustomButton("Deposit", atmDepositColor, atmDepositHoverClr, atmDepositActClr, imguiRGBA["WHITE"], atmBtnSize) then
            local ammount = tonumber(_str(menu.ATM.inputAmount))
            if ammount > 0 then
                sampSendChat("/adeposit " .. ammount)
            end
        end
        imgui.SameLine(nil, atmBtnSpacing[0])
        if imgui_funcs.CustomButton("Withdraw", atmWithdrawColor, atmWithdrawHoverClr, atmWithdrawActClr, imguiRGBA["WHITE"], atmBtnSize) then
            local ammount = tonumber(_str(menu.ATM.inputAmount))
            if ammount > 0 then
                sampSendChat("/awithdraw " .. ammount)
            end
        end
        imgui.SameLine(nil, atmBtnSpacing[0])
        if imgui_funcs.CustomButton("Transfer", atmTransferColor, atmTransferHoverClr, atmTransferActClr, imguiRGBA["WHITE"], atmBtnSize) then
            local ammount = tonumber(_str(menu.ATM.inputAmount))
            if ammount > 0 then
                sampSendChat("/atransfer " .. ammount)
            end
        end
        imgui.EndChild()
        imgui.PopFont()
    end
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
        imgui.SetMouseCursor(imgui.MouseCursor.TextInput)
        if imgui.InputText("##atm_target", menu.ATM.inputTarget, 32) then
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
            local found = false
            for i = 0, 500 do
                if sampIsPlayerConnected(i) then
                    local name = sampGetPlayerNickname(i)
                    if name and name:lower():gsub("_", " ") == input_str:lower():gsub("_", " ") then
                        imgui.TextColored(imgui.ImVec4(0, 1, 0, 1), string.format("ID %d: %s", i, name:gsub("_", " ")))
                        found = true
                        break
                    end
                end
            end
            if not found then
                imgui.TextColored(imgui.ImVec4(1, 0, 0, 1), "Invalid ID/Name.")
            end
        end
    end
end

-- Entry-facing wiring points (renderFunctions / settings tabs).
-- renderATMTargetInput is internal-only, not exported.
M.renderAutoBind = renderAutoBind
M.renderGuard = renderGuard
M.renderGroups = renderGroups
M.renderMainSettings = renderMainSettings
M.renderConfirm = renderConfirm
M.renderSkins = renderSkins
M.renderNames = renderNames
M.renderATM = renderATM

return M
