--[[
    autobind.lockers - Black Market / Faction Locker subsystem split out of
    autobind.lua. Loaded with require() into the same Lua state.

    De-globalized: every function here is module-local; consumers reach the
    public surface through the returned M table (entry: handleLockerDialog,
    renderLockers; keybinds: handleLocker; features/chat:
    createFarmerDialog, resetLockerProcessing). Shared state (`lockers`
    runtime table, Lockers config, maxLockerKits, currentLockerType) still
    lives in autobind.lua as globals and is read at call time - never bind
    this module to a local named `lockers` (shadowing hazard).
    Note: updateLockersPrices currently has no callers (dead, preserved).
]]

local M = { _VERSION = '0.4.1' }

local logM = require('akacross.log')
local logLockers = logM.scope('lockers')

local scaleM = require('autobind.ui.scale') -- leaf module: safe to top-require regardless of entry load order

-- autobind.features loads after this module in the entry sequence, so it
-- can't be top-required here; resolved on first use (a cache hit - every
-- caller runs long after all modules are loaded)
local featuresM
local function features()
    featuresM = featuresM or require('autobind.features')
    return featuresM
end

-- ui/widgets + ui/style also load after this module; likewise keybinds
-- top-requires THIS module (so we must not top-require it back - Lua 5.1
-- has no require cycle detection). All bound on first render, a cache hit.
local getImGuiFontIcon, imguiRGBA, keyEditor
local function bindUiLibs()
    if not getImGuiFontIcon then
        getImGuiFontIcon = require('autobind.ui.widgets').getImGuiFontIcon
        imguiRGBA = require('autobind.ui.style').imguiRGBA
        keyEditor = require('autobind.keybinds').keyEditor
    end
end

-- injected from autobind.lua via M.init (values come from core.setup)
local shortName

function M.init(core)
    shortName = core.shortName
end

local function calculateTotalKitPrice(kit, items)
    local totalPrice = 0
    for _, index in ipairs(kit) do
        local item = items[index]
        if item and item.price then
            totalPrice = totalPrice + item.price
        end
    end
    return totalPrice
end

local function updateLockersPrices(reset)
    local aresPriceMapping = {
        ["SPAS-12"] = 3200,
        ["MP5"]    = 250,
        ["M4"]     = 2100,
        ["AK-47"]  = 2100,
        ["Sniper"] = 5500
    }

    for i, item in ipairs(lockers.FactionLocker.Items) do
        if aresPriceMapping[item.label] then
            item.price = aresPriceMapping[item.label]
        end
    end
end

local function createFarmerDialog()
    local dialogText = "You have arrived at your designated farming spot.\nAuto-Typing /harvest to harvest some crops.\n\nWarning: Pressing disable will turn off auto farming."
    sampShowDialog(features().dialogIds.farmer.id, ("{%06x}%s{%06x} - Auto Farming"):format(clr_GREY, shortName:upper(), clr_WHITE), dialogText, "Close", "Disable", 0)
    features().markDialogForResponse()
end

local function isPlayerInLocation(locations)
    local zTopLimit = 0.7 
    local zBottomLimit = -0.7 
    local playerX, playerY, playerZ = getCharCoordinates(ped)

    for _, location in pairs(locations) do
        local distance = getDistanceBetweenCoords3d(playerX, playerY, playerZ, location.x, location.y, location.z)
        local zDifference = playerZ - location.z
        if distance <= location.radius and zDifference <= zTopLimit and zDifference >= zBottomLimit then
            return true
        end
    end
    return false
end

local function playerHasItem(item)
    if item.weapon then
        return hasCharGotWeapon(ped, item.weapon)
    elseif item.label == 'Baton/Mace' then
        return hasCharGotWeapon(ped, 3) and hasCharGotWeapon(ped, 41)
    elseif item.label == 'Health' then
        return getCharHealth(ped) - hzrpHealth[0] == 100
    elseif item.label == 'Armor' then
        return getCharArmour(ped) == 100
    elseif item.label == 'Health/Armor' then
        local health = getCharHealth(ped) - hzrpHealth[0]
        local armor = getCharArmour(ped)
        return health == 100 and armor == 100
    end
    return false
end

local function canObtainItem(item, items)
    if playerHasItem(item) then
        return false
    end

    if item.weapon and item.group and item.priority then
        for _, value in pairs(items) do
            if item.group == value.group and item.priority <= value.priority then
                if hasCharGotWeapon(ped, value.weapon) then
                    return false
                end
            end
        end
    end

    return true
end

local function resetLocker(name)
    lockers[name].getItemFrom = 0
    lockers[name].gettingItem = false
    lockers[name].currentKey = nil
    lockers[name].obtainedItems = {}
end

local function resetLockerProcessing(name, locations)
    if lockers[name].isProcessing and not isPlayerInLocation(locations) then
        lockers[name].isProcessing = false
        lockers[name].isBindActive = false
        resetLocker(name)
        formattedAddChatMessage(string.format("You left the %s area while getting items. You can retrieve items again.", lockers[name].name:lower()))

        if lockers[name].thread then
            lockers[name].thread:terminate()
        end
    end
end

local function handleLocker(kitNumber, name, label)
    if not Lockers[name] then
        logLockers.warn("no locker named %s", tostring(name))
        return false
    end

    local kitItems = Lockers[name]["Kit" .. kitNumber]
    if not kitItems then
        formattedAddChatMessage("Invalid kit number.", clr_RED)
        return false
    end

    if lockers[name].isBindActive then
        return false
    end

    lockers[name].isBindActive = true

    if name == "FactionLocker" then
        if _str(Settings.mode) ~= "Faction" then
            lockers[name].isBindActive = false -- was leaking: bind stayed jammed until relog
            return false
        end
    end

    if lockers[name].isProcessing then
        formattedAddChatMessage(("You are already getting items from %s, please wait."):format(label), clr_YELLOW)
        lockers[name].isBindActive = false
        return false
    end

    if checkTimer(timers.Muted) then
        formattedAddChatMessage("You have been muted for spamming, please wait.", clr_YELLOW)
        lockers[name].isBindActive = false
        return false
    end

    if not isPlayerInLocation(Lockers[name].Locations) then
        formattedAddChatMessage(("You are not at the %s!"):format(label), clr_GREY)
        lockers[name].isBindActive = false
        return false
    end

    if not isPlayerControlOn(h) then
        formattedAddChatMessage("You cannot get items while frozen, please wait.", clr_YELLOW)
        lockers[name].isBindActive = false
        return false
    end

    if checkTimer(timers.Heal) then
        local timeLeft = math.ceil(timers.Heal.timer - (os.clock() - timers.Heal.last))
        formattedAddChatMessage(string.format("You must wait %d seconds before getting items.", timeLeft > 1 and timeLeft or 1))
        lockers[name].isBindActive = false
        return false
    end

    resetLocker(name)

    if lockers[name].thread then
        lockers[name].thread:terminate()
    end

    lockers[name].isProcessing = true
    lockers[name].getItemFrom = kitNumber

    lockers[name].thread = safeThread("thread:lockers:1", function()
        local neededItems = {}
        local skippedItems = {}
        local neededIds = {}
        for _, itemIndex in ipairs(kitItems) do
            local item = lockers[name].Items[itemIndex]
            if item then
                if canObtainItem(item, lockers[name].Items) then
                    table.insert(neededItems, item)
                    table.insert(neededIds, itemIndex)
                else
                    table.insert(skippedItems, item.label)
                end
            end
        end

        local money = getPlayerMoney() or 0
        local totalPrice = calculateTotalKitPrice(neededIds, lockers[name].Items) or 0
        if totalPrice and money < totalPrice and totalPrice ~= 0 then
            formattedAddChatMessage(("You do not have enough money to buy this kit, you need $%s more. Total price: $%s."):format(
                formatNumber(totalPrice - money), 
                formatNumber(totalPrice)), 
            clr_YELLOW)
            lockers[name].thread:terminate()
            return
        end

        for i, item in ipairs(neededItems) do
            if not lockers[name].isProcessing then
                break
            end

            if i == 1 then
                formattedAddChatMessage(string.format(
                    "Getting items from %s (Kit #%d). {%06x}Please stop moving and do not use any other commands.",
                    label,
                    kitNumber,
                    clr_YELLOW
                ), clr_WHITE)
            end

            lockers[name].currentKey = item.index
            lockers[name].gettingItem = true
            sampSendChat(lockers[name].command)
            
            repeat wait(0) until not lockers[name].gettingItem
            
            table.insert(lockers[name].obtainedItems, item.label)

            if (i % 3 == 0) and (i < #neededItems) then
                local waitTime = math.random(1500, 1750)
                
                local stillNeeded = {}
                for j = i + 1, #neededItems do
                    table.insert(stillNeeded, neededItems[j].label)
                end

                formattedAddChatMessage(string.format(
                    "You are still getting %d items from %s, please wait %0.1f seconds.",
                    (#neededItems - i),
                    label:lower(),
                    waitTime / 1000
                ), clr_YELLOW)

                formattedAddChatMessage(string.format("Items left: {%06x}%s", clr_WHITE, table.concat(stillNeeded, ", ")), clr_YELLOW)
                
                wait(waitTime)
            end
            wait(200)
        end

        if #lockers[name].obtainedItems > 0 then
            formattedAddChatMessage(string.format("Obtained items: {%06x}%s.", clr_WHITE, table.concat(lockers[name].obtainedItems, ", ")), clr_YELLOW)
        end
        
        if #skippedItems > 0 then
            if #lockers[name].obtainedItems == 0 then
                formattedAddChatMessage("You have skipped all items in kit #" .. kitNumber .. ".", clr_YELLOW)
            else
                formattedAddChatMessage(string.format("Skipped items: {%06x}%s.", clr_WHITE, table.concat(skippedItems, ", ")), clr_REALRED)
            end
        end

        wait(200)

        local notObtained = {}
        for _, item in ipairs(neededItems) do
            if canObtainItem(item, lockers[name].Items) then
                table.insert(notObtained, item.label)
            end
        end

        if #notObtained > 0 then
            formattedAddChatMessage(("The following items were not successfully fetched (due to lag or other issues): {%06x}%s"):format(
                clr_REALRED,
                table.concat(notObtained, ", ")
            ), clr_YELLOW)
        end

        lockers[name].isProcessing = false
        lockers[name].isBindActive = false
        resetLocker(name)

        lockers[name].thread:terminate()
        return
    end)

    lockers[name].isBindActive = false
    return false
end

-- Word-group title matching: every group must contribute at least one plain
-- substring hit. Replaces the old Lua-pattern cfg strings - "[LSPD|FBI|ARES]"
-- was a single-CHARACTER class, which matched real titles by coincidence but
-- also false-positived (e.g. "FBI Warrant" has 'I'+' '+'W') and could
-- auto-respond to an unrelated dialog mid-processing.
local function titleHasWords(title, groups)
    if not groups then return false end
    for _, group in ipairs(groups) do
        local found = false
        for _, word in ipairs(group) do
            if title:find(word, 1, true) then
                found = true
                break
            end
        end
        if not found then return false end
    end
    return true
end

local function handleLockerDialog(id, title, locker, cfg)
    if locker.getItemFrom > 0 then
        if cfg.intermediateWords and titleHasWords(title, cfg.intermediateWords) then
            sampSendDialogResponse(id, 1, cfg.intermediateMenuIndex or 1, "")
            return false
        end

        if not titleHasWords(title, cfg.mainWords) then
            locker.getItemFrom = 0 
            locker.gettingItem = false
            locker.currentKey = nil
            return false 
        end

        sampSendDialogResponse(id, 1, locker.currentKey or -1, "")
        locker.gettingItem = false
        return false
    end
end

local createLockerMenu -- forward declaration: renderLockers calls it, defined below
local renderWipLocker  -- forward declaration: renderLockers calls it for `wip` tabs

-- Scaled locker-menu sizes. scaleM.v2 allocates an ImVec2, so these are built
-- once at load and rebuilt only when the UI scale changes (never per frame).
-- Kept module-local (de-globalization pass) rather than in the entry script.
local lockerTabHeight, lockerKitComboWidth, lockerEdgePad, lockerTopGap, lockerColGap
local function rebuildLockerSizes()
    lockerTabHeight     = scaleM.f(24)
    lockerKitComboWidth = scaleM.f(90)
    lockerEdgePad       = scaleM.f(8)   -- right/bottom margin from the panel edge
    lockerTopGap        = scaleM.f(4)   -- gap above the weapon panel
    lockerColGap        = scaleM.f(8)   -- gap between the weapon panel and reserved panel
end
rebuildLockerSizes()
scaleM.onRebuild(rebuildLockerSizes)

-- Tab widths are computed per frame to fill the row, so their size can't be a
-- fixed constant. Reuse two scratch ImVec2s instead of allocating every frame.
local tabSizeScratch, weaponChildSize

-- Display metadata for the lockers we know about (tab order, icon, hint). Any
-- other locker present in the runtime `lockers` table still gets a tab - a
-- default icon, sorted after the known ones - so future lockers are automatic.
-- `wip` tabs have no runtime `lockers` data yet - they still appear (mocked up)
-- so the layout for planned lockers can be designed ahead of the data.
local LOCKER_TAB_META = {
    BlackMarket   = {order = 1, icon = "STORE",       hint = "Buy weapons, ammo and armor."},
    FactionLocker = {order = 2, icon = "USER_SHIELD", hint = "Faction-issued gear (requires Faction mode)."},
    House         = {order = 3, icon = "HOME",        hint = "House stash kits - work in progress.", wip = true, label = "House"},
}
local DEFAULT_LOCKER_ICON = "SHOPPING_CART"

-- Ordered tab list, rebuilt only when the number of lockers changes - so adding
-- a locker to the config makes a new tab appear on its own, at no per-frame cost.
-- Known `wip` metas are appended even without runtime data (mock-up tabs).
local tabList, tabListCount
local function lockerTabs()
    local n = 0
    for _ in pairs(lockers) do n = n + 1 end
    if tabList and tabListCount == n then return tabList end

    local list, seen = {}, {}
    for key, cfg in pairs(lockers) do
        local meta = LOCKER_TAB_META[key] or {}
        list[#list + 1] = {
            key = key,
            label = cfg.name or key,
            command = cfg.command or "?",
            icon = meta.icon or DEFAULT_LOCKER_ICON,
            hint = meta.hint or ("Weapon kits (" .. (cfg.command or "?") .. ")."),
            order = meta.order or math.huge,
            wip = false,
        }
        seen[key] = true
    end
    for key, meta in pairs(LOCKER_TAB_META) do
        if meta.wip and not seen[key] then
            list[#list + 1] = {
                key = key,
                label = meta.label or key,
                command = meta.command,
                icon = meta.icon or DEFAULT_LOCKER_ICON,
                hint = meta.hint,
                order = meta.order or math.huge,
                wip = true,
            }
        end
    end
    table.sort(list, function(a, b)
        if a.order ~= b.order then return a.order < b.order end
        return a.label < b.label
    end)

    tabList, tabListCount = list, n
    return list
end

-- "$1,234" for a priced item, "Free" for a nil/zero price.
local function priceLabel(price)
    if price and price > 0 then
        return "$" .. formatNumber(price)
    end
    return "Free"
end

local function renderLockers()
    bindUiLibs()

    local tabs = lockerTabs()
    local count = #tabs
    if count == 0 then return end

    -- keep the selected index in range (e.g. if a locker is ever removed)
    if currentLockerType[0] < 1 or currentLockerType[0] > count then
        currentLockerType[0] = 1
    end

    -- Tab row: equal-width buttons that together fill the panel width (less a
    -- right margin), however many lockers there are.
    tabSizeScratch = tabSizeScratch or imgui.ImVec2(0, 0)
    local spacing = imgui.GetStyle().ItemSpacing.x
    local avail = imgui.GetContentRegionAvail().x - lockerEdgePad
    tabSizeScratch.x = (avail - spacing * (count - 1)) / count
    tabSizeScratch.y = lockerTabHeight

    for i, tab in ipairs(tabs) do
        if i > 1 then imgui.SameLine() end
        local active = currentLockerType[0] == i
        local label = getImGuiFontIcon(tab.icon) .. " " .. tab.label .. (tab.wip and "  [WIP]" or "")
        if imgui_funcs.CustomButton(label,
            active and imguiRGBA["ALTRED"] or imguiRGBA["DARKGREY"],
            imguiRGBA["ALTRED"], imguiRGBA["RED"], tab.wip and imguiRGBA["GREY"] or imguiRGBA["WHITE"], tabSizeScratch) then
            currentLockerType[0] = i
        end
        if tab.wip then
            imgui_funcs.CustomTooltip(string.format("%s {%06x}[work in progress]{%06x}\n%s",
                tab.label, clr_YELLOW, clr_WHITE, tab.hint or ""))
        else
            imgui_funcs.CustomTooltip(string.format("%s weapon kits {%06x}(%s){%06x}\n%s",
                tab.label, clr_GREY, tab.command, clr_WHITE, tab.hint))
        end
    end

    imgui.Separator()

    local tab = tabs[currentLockerType[0]]
    if tab then
        if tab.wip then
            renderWipLocker(tab)
        else
            createLockerMenu(tab.key)
        end
    end
end

local function createCheckbox(label, index, tbl, exclusiveGroups, maxSelections)
    local isChecked = table.contains(tbl, index)
    if imgui.Checkbox(label, new.bool(isChecked)) then
        if isChecked then
            for i, v in ipairs(tbl) do
                if v == index then
                    table.remove(tbl, i)
                    break
                end
            end
        else
            if #tbl < maxSelections then
                if exclusiveGroups then
                    for _, group in pairs(exclusiveGroups) do
                        if table.contains(group, index) then
                            for i = #tbl, 1, -1 do
                                if table.contains(group, tbl[i]) and tbl[i] ~= index then
                                    table.remove(tbl, i)
                                end
                            end
                            break
                        end
                    end
                end
                table.insert(tbl, index)
            else
                notification.Notification("Lockers", "Maximum selection limit reached.", "error", 6.0)
            end
        end
    end
end

local WEAPON_GRID_COLUMNS = 2

-- Display order for the grid: follow the combineGroups sequence first (keeps
-- related weapons adjacent as the list flows down the columns), then append
-- anything not placed by a group. Cached per item table (the config is static).
local orderCache = setmetatable({}, {__mode = "k"})
local function orderedItemIndices(items, combineGroups)
    local cached = orderCache[items]
    if cached then return cached end

    local order, seen = {}, {}
    for _, group in ipairs(combineGroups or {}) do
        for _, index in ipairs(group) do
            if items[index] and not seen[index] then
                order[#order + 1] = index
                seen[index] = true
            end
        end
    end
    for index = 1, #items do
        if not seen[index] then
            order[#order + 1] = index
            seen[index] = true
        end
    end

    orderCache[items] = order
    return order
end

-- Weapon selection as an aligned multi-column list: each row is a checkbox with
-- its price right-aligned in the column (green for a cost, grey for free gear).
-- Filled column-major (top-to-bottom, then next column) so the grouped display
-- order stays contiguous down each column. Exclusive-group rules are enforced in
-- createCheckbox regardless of layout.
local function renderWeaponGrid(items, tbl, exclusiveGroups, maxSelections, combineGroups)
    local order = orderedItemIndices(items, combineGroups)
    local cols = WEAPON_GRID_COLUMNS
    local rows = math.ceil(#order / cols) 

    imgui.Columns(cols, "##locker_weapons", false)
    for c = 0, cols - 1 do
        for r = 1, rows do
            local index = order[c * rows + r]
            if index then
                imgui.SetCursorPosY(imgui.GetCursorPosY() + scaleM.f(4)) -- small vertical gap between rows
                local item = items[index]
                createCheckbox(item.label, index, tbl, exclusiveGroups, maxSelections)

                -- price, right-aligned to the column edge
                local priceStr = priceLabel(item.price)
                imgui.SameLine()
                local avail = imgui.GetContentRegionAvail().x
                local priceW = imgui_funcs.calcTextSize(priceStr).x
                if avail > priceW then
                    imgui.SetCursorPosX(imgui.GetCursorPosX() + (avail - priceW))
                end
                imgui_funcs.TextColoredRGB(string.format("{%06x}%s",
                    item.price and clr_REALGREEN or clr_LIGHTGREY, priceStr))
            end
        end
        imgui.NextColumn()
    end
    imgui.Columns(1)
end

-- Per-item price breakdown for the Kit Total tooltip. Built lazily (only while
-- hovered) and kept plain - no {colour} tokens - so it renders as clean
-- multi-line text through CustomTooltip's fast path.
local function kitBreakdown(kit, items, totalPrice)
    local lines = {}
    for _, index in ipairs(kit) do
        local item = items[index]
        if item then
            lines[#lines + 1] = string.format("%s: %s", item.label, priceLabel(item.price))
        end
    end
    if #lines == 0 then
        return "This kit is empty.\nTick items below to add them."
    end
    lines[#lines + 1] = "-----------------------------"
    lines[#lines + 1] = string.format("Total: $%s", formatNumber(totalPrice))
    lines[#lines + 1] = "(free gear isn't counted)"
    return table.concat(lines, "\n")
end

-- Selection count (left) + kit total (right) on one line, above the grid.
-- rightInset lines the total's right edge up with the weapon price column below.
local function renderKitSummary(kit, items, maxSelections, totalPrice, rightInset)
    imgui.AlignTextToFramePadding()
    local selected = #kit
    imgui_funcs.TextColoredRGB(string.format("{%06x}Selection: {%06x}%d{%06x}/%d",
        clr_GREY, selected >= maxSelections and clr_YELLOW or clr_WHITE, selected, clr_GREY, maxSelections))

    -- right-align the total on the same line
    local totalStr = string.format("{%06x}%s Kit Total: {%06x}$%s",
        clr_GREY, getImGuiFontIcon("COINS"), clr_REALGREEN, formatNumber(totalPrice))
    imgui.SameLine()
    local avail = imgui.GetContentRegionAvail().x - (rightInset or 0)
    local totalW = imgui_funcs.calcTextSize(totalStr).x
    if avail > totalW then
        imgui.SetCursorPosX(imgui.GetCursorPosX() + (avail - totalW))
    end
    -- group the label so the WHOLE "Kit Total: $x" is one hover target, not
    -- just the trailing price segment.
    imgui.BeginGroup()
    imgui_funcs.TextColoredRGB(totalStr)
    imgui.EndGroup()
    if imgui.IsItemHovered() then
        imgui_funcs.CustomTooltip(kitBreakdown(kit, items, totalPrice))
    end
end

-- Draw a line of grey text centred horizontally in a `w`-wide region.
local function centeredGreyLine(text, w)
    local tw = imgui_funcs.calcTextSize(text).x
    imgui.SetCursorPosX(imgui.GetCursorPosX() + math.max((w - tw) * 0.5, 0))
    imgui_funcs.TextColoredRGB(string.format("{%06x}%s", clr_GREY, text))
end

-- Reserved panel to the right of the weapon grid: a faint placeholder holding
-- space for planned per-locker features (Black Market spawn-inside automation,
-- house-kit tools, ...). Purely cosmetic until those land.
local reservedChildSize
local function renderReservedPanel(name, w, h)
    reservedChildSize = reservedChildSize or imgui.ImVec2(0, 0)
    reservedChildSize.x = w
    reservedChildSize.y = h

    imgui.PushStyleColor(imgui.Col.ChildBg, imgui.ImVec4(1, 1, 1, 0.03))
    imgui.PushStyleVarFloat(imgui.StyleVar.ChildRounding, scaleM.f(6))
    if imgui.BeginChild("##locker_reserved_" .. name, reservedChildSize, true) then
        local innerW = w - imgui.GetStyle().WindowPadding.x * 2
        local heading = name == "BlackMarket" and "Spawn-inside" or "More features"
        imgui.SetCursorPosY(imgui.GetCursorPosY() + math.max((h - scaleM.f(52)) * 0.5, 0))
        centeredGreyLine(getImGuiFontIcon("COGS"), innerW)
        centeredGreyLine(heading, innerW)
        centeredGreyLine("coming soon", innerW)
    end
    imgui.EndChild()
    imgui.PopStyleVar()
    imgui.PopStyleColor()
    imgui_funcs.CustomTooltip("Reserved for upcoming " ..
        (name == "BlackMarket" and "Black Market spawn-inside features." or "kit features."))
end

function createLockerMenu(name) -- assigns the forward-declared local above
    bindUiLibs()
    local locker = lockers[name]
    local cfg = Lockers[name]
    local pageId = locker.currentKit or 1
    local kit = cfg["Kit" .. pageId]
    if not kit then
        -- stale currentKit (e.g. persisted beyond maxKits): fall back to Kit 1,
        -- which always exists, so downstream ipairs(kit) can't error.
        pageId, kit = 1, cfg.Kit1
        locker.currentKit = 1
    end
    local totalPrice = calculateTotalKitPrice(kit, locker.Items) or 0

    -- Kit selector row: which kit to configure + add a new one.
    imgui.PushItemWidth(lockerKitComboWidth)
    if imgui.BeginCombo("##" .. name .. "_preview", getImGuiFontIcon("SHOPPING_CART") .. " Kit " .. pageId) then
        for i = 1, cfg.maxKits[0] do
            if imgui.Selectable(getImGuiFontIcon("SHOPPING_CART") .. " Kit " .. i .. (i == pageId and ' [x]' or ''), pageId == i) then
                locker.currentKit = i
            end
        end
        imgui.EndCombo()
    end
    imgui.PopItemWidth()
    imgui_funcs.CustomTooltip("Choose which kit to configure and bind.")

    imgui.SameLine()
    if imgui.Button(getImGuiFontIcon("PLUS") .. " Add New Kit", lockerAddBtnSize) then
        if cfg.maxKits[0] < maxLockerKits then
            cfg.maxKits[0] = cfg.maxKits[0] + 1
            cfg["Kit" .. cfg.maxKits[0]] = {1, 2, 10, 11}

            locker.currentKit = cfg.maxKits[0]

            Keybinds[name .. cfg.maxKits[0]] = {Toggle = new.bool(false), Keys = {VK_MENU, VK_V}, Types = {'KeyDown', 'KeyPressed'}}
        end
    end
    imgui_funcs.CustomTooltip(string.format("Add another kit {%06x}(up to %d total).", clr_GREY, maxLockerKits))

    -- Kit keybind as a wide horizontal bar that fills the toolbar width.
    keyEditor("Kit Keybind", name .. pageId,
        "Bind a key to instantly buy this kit while standing at the locker.",
        {horizontal = true, width = imgui.GetContentRegionAvail().x - lockerEdgePad})

    imgui.Separator()

    -- Two columns below: weapon selection (left) and a reserved panel (right)
    -- held for planned per-locker features (Black Market spawn-inside, etc.).
    local totalW    = imgui.GetContentRegionAvail().x - lockerEdgePad
    local reservedW = math.floor(totalW * 0.30)
    local weaponW   = totalW - reservedW - lockerColGap

    imgui.SetCursorPosY(imgui.GetCursorPosY() + lockerTopGap)

    -- summary spans the weapon column; align its Kit Total with the price column
    local innerPad = imgui.GetStyle().WindowPadding.x
    renderKitSummary(kit, locker.Items, locker.maxSelections, totalPrice, (totalW - weaponW) + innerPad)

    -- panel height hugs the weapon rows (capped to the room available, else scrolls)
    local rows = math.ceil(#orderedItemIndices(locker.Items, locker.combineGroups) / WEAPON_GRID_COLUMNS)
    local contentH = rows * imgui.GetFrameHeightWithSpacing() + imgui.GetStyle().WindowPadding.y * 2
    local panelH = math.min(contentH, imgui.GetContentRegionAvail().y - lockerEdgePad + lockerTopGap)

    weaponChildSize = weaponChildSize or imgui.ImVec2(0, 0)
    weaponChildSize.x = weaponW
    weaponChildSize.y = panelH
    if imgui.BeginChild("##locker_weapon_panel", weaponChildSize, false) then
        renderWeaponGrid(locker.Items, kit, locker.ExclusiveGroups, locker.maxSelections, locker.combineGroups)
    end
    imgui.EndChild()

    imgui.SameLine(0, lockerColGap)
    renderReservedPanel(name, reservedW, panelH)
end

local wipChildSize
function renderWipLocker(tab) -- assigns the forward-declared local above
    wipChildSize = wipChildSize or imgui.ImVec2(0, 0)
    wipChildSize.x = imgui.GetContentRegionAvail().x - lockerEdgePad
    wipChildSize.y = imgui.GetContentRegionAvail().y - lockerEdgePad

    imgui.PushStyleColor(imgui.Col.ChildBg, imgui.ImVec4(1, 1, 1, 0.03))
    imgui.PushStyleVarFloat(imgui.StyleVar.ChildRounding, scaleM.f(6))
    if imgui.BeginChild("##locker_wip_" .. tab.key, wipChildSize, true) then
        local innerW = wipChildSize.x - imgui.GetStyle().WindowPadding.x * 2
        imgui.SetCursorPosY(imgui.GetCursorPosY() + math.max((wipChildSize.y - scaleM.f(90)) * 0.5, 0))

        imgui.PushFont(fontData.large.ptr)
        centeredGreyLine(getImGuiFontIcon(tab.icon), innerW)
        imgui.PopFont()

        centeredGreyLine(tab.label .. " Kits", innerW)

        local wipText = "Work in progress"
        local tw = imgui_funcs.calcTextSize(wipText).x
        imgui.SetCursorPosX(imgui.GetCursorPosX() + math.max((innerW - tw) * 0.5, 0))
        imgui_funcs.TextColoredRGB(string.format("{%06x}%s", clr_YELLOW, wipText))

        centeredGreyLine("No data yet - this tab is mocked up.", innerW)
        centeredGreyLine("Houses use a similar kit system to the lockers.", innerW)
    end
    imgui.EndChild()
    imgui.PopStyleVar()
    imgui.PopStyleColor()
end


-- Entry-facing wiring points.
M.calculateTotalKitPrice = calculateTotalKitPrice
M.updateLockersPrices = updateLockersPrices
M.createFarmerDialog = createFarmerDialog
M.isPlayerInLocation = isPlayerInLocation
M.playerHasItem = playerHasItem
M.canObtainItem = canObtainItem
M.resetLocker = resetLocker
M.resetLockerProcessing = resetLockerProcessing
M.handleLocker = handleLocker
M.handleLockerDialog = handleLockerDialog
M.renderLockers = renderLockers
M.createLockerMenu = createLockerMenu

return M