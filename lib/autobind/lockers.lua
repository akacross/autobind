--[[
    autobind.lockers — Black Market / Faction Locker subsystem split out of
    autobind.lua. Loaded with require() into the same Lua state.

    De-globalized: every function here is module-local; consumers reach the
    public surface through the returned M table (entry: handleLockerDialog,
    renderLockers; keybinds: handleLocker; features/chat:
    createFarmerDialog, resetLockerProcessing). Shared state (`lockers`
    runtime table, Lockers config, maxLockerKits, currentLockerType) still
    lives in autobind.lua as globals and is read at call time — never bind
    this module to a local named `lockers` (shadowing hazard).
    Note: updateLockersPrices currently has no callers (dead, preserved).
]]

local M = { _VERSION = '0.3.0' }

-- autobind.features loads after this module in the entry sequence, so it
-- can't be top-required here; resolved on first use (a cache hit — every
-- caller runs long after all modules are loaded)
local featuresM
local function features()
    featuresM = featuresM or require('autobind.features')
    return featuresM
end

-- ui/widgets + ui/style also load after this module; likewise keybinds
-- top-requires THIS module (so we must not top-require it back — Lua 5.1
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
        debugMessage("Invalid locker name.", true, true)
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
-- substring hit. Replaces the old Lua-pattern cfg strings — "[LSPD|FBI|ARES]"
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

local function renderLockers()
    bindUiLibs()
    local lockerTypes = {"BlackMarket", "FactionLocker"}
    if imgui_funcs.CustomButton("Black Market", currentLockerType[0] == 1 and imguiRGBA["ALTRED"] or imguiRGBA["DARKGREY"], imguiRGBA["ALTRED"], imguiRGBA["RED"], imguiRGBA["WHITE"], imgui.ImVec2(100, 0)) then
        currentLockerType[0] = 1
    end
    imgui.SameLine()
    if imgui_funcs.CustomButton("Faction Locker", currentLockerType[0] == 2 and imguiRGBA["ALTRED"] or imguiRGBA["DARKGREY"], imguiRGBA["ALTRED"], imguiRGBA["RED"], imguiRGBA["WHITE"], imgui.ImVec2(100, 0)) then
        currentLockerType[0] = 2
    end

    local lockerType = lockerTypes[currentLockerType[0]]
    if lockerType then
        createLockerMenu(lockerType)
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

local function createMenu(title, items, tbl, exclusiveGroups, maxSelections, options)
    options = options or {}
    local combineGroups = options.combineGroups or {}

    imgui.Text(title)
    local handledIndices = {}
    
    for _, group in ipairs(combineGroups) do
        for i, index in ipairs(group) do
            local item = items[index]
            if item then
                createCheckbox(item.label, index, tbl, exclusiveGroups, maxSelections)
                imgui_funcs.CustomTooltip(string.format("Price: %s", item.price and "$" .. formatNumber(item.price) or "Free"))
                if i < #group then
                    imgui.SameLine()
                end
                table.insert(handledIndices, index)
            end
        end
    end

    for index, item in ipairs(items) do
        if not table.contains(handledIndices, index) then
            createCheckbox(item.label, index, tbl, exclusiveGroups, maxSelections)
            imgui_funcs.CustomTooltip(string.format("Price: %s", item.price and "$" .. formatNumber(item.price) or "Free"))
        end
    end
end

function createLockerMenu(name) -- assigns the forward-declared local above
    bindUiLibs()
    local pageId = lockers[name].currentKit or 1
    local totalPrice = calculateTotalKitPrice(Lockers[name]["Kit" .. pageId], lockers[name].Items) or 0
    local kits = {}
    for i = 1, Lockers[name].maxKits[0] do
        kits[i] = {key = name .. i, menu = Lockers[name]["Kit" .. i]}
    end

    for id, kit in pairs(kits) do
        if pageId == id then
            keyEditor("Keybind", kit.key, nil)

            imgui.SameLine()
            imgui.BeginGroup()
            imgui.PushItemWidth(82)
            if imgui.BeginCombo("##" .. name .. "_preview", getImGuiFontIcon("SHOPPING_CART") .. " Kit " .. id) then
                for i = 1, Lockers[name].maxKits[0] do
                    if imgui.Selectable(getImGuiFontIcon("SHOPPING_CART") .. " Kit " .. i .. (i == id and ' [x]' or ''), pageId == i) then
                        lockers[name].currentKit = i
                    end
                end
                imgui.EndCombo()
            end
            imgui.PopItemWidth()

            if imgui.Button("Add New Kit", lockerAddBtnSize) then
                if Lockers[name].maxKits[0] < maxLockerKits then
                    Lockers[name].maxKits[0] = Lockers[name].maxKits[0] + 1
                    Lockers[name]["Kit" .. Lockers[name].maxKits[0]] = {1, 2, 10, 11}

                    lockers[name].currentKit = Lockers[name].maxKits[0]

                    Keybinds[name .. Lockers[name].maxKits[0]] = {Toggle = new.bool(false), Keys = {VK_MENU, VK_V}, Types = {'KeyDown', 'KeyPressed'}}
                end
            end
            imgui.EndGroup()

            local selectionTitle = string.format("Selection: [%d/%d]", #Lockers[name]["Kit" .. pageId], lockers[name].maxSelections)
            createMenu(selectionTitle, lockers[name].Items, kit.menu, lockers[name].ExclusiveGroups, lockers[name].maxSelections, {combineGroups = lockers[name].combineGroups})
        end
    end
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