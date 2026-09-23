--[[
    autobind.skins - per-username skin profiles for Family/Civilian vesting.

    The profile machinery (users, sources, fetching, persistence) is the shared
    akacross.profiles; this file is what makes the list a list of SKINS.

    The default five profiles point at the akacross.com skin editor's five
    lists (entry_number 1-5), each stored as its OWN full URL, so any one can be
    swapped for a user's own share URL without touching the rest. Persisted in
    config/autobind/skinprofiles.json; profiles keep their set under `skins`.
]]

local profiles = require('akacross.profiles')

local MIN_SKIN, MAX_SKIN = 0, 311
local SET_COUNT = 5
local DEFAULT_ACCOUNT = '3e8289af-7728-465f-aad6-0e1a4d2ee9f7'
local URL_FORMAT = 'https://akacross.com/api/skins?user_id=%s&entry_number=%d&format=json'
-- The pre-profile default list, used to tell an untouched legacy config from
-- one worth migrating.
local LEGACY_DEFAULT_SKINS = {['123'] = true, ['124'] = true}

local function defaultUrl(entry)
    return URL_FORMAT:format(DEFAULT_ACCOUNT, entry)
end

local function normalize(id)
    id = tonumber(id)
    if not id or id % 1 ~= 0 or id < MIN_SKIN or id > MAX_SKIN then return nil end
    return tostring(id)
end

--- Validate an API response (or a legacy bare array).
local function parseResponse(data)
    if type(data) ~= 'table' then return nil end
    if data.status ~= nil and data.status ~= 'success' then return nil end
    local list = data.skinlist
    if list == nil then
        if data.status ~= nil then return nil end
        list = data -- legacy bare array
    end
    if type(list) ~= 'table' then return nil end
    local set, entries, count = {}, 0, 0
    for key, id in pairs(list) do
        if type(key) ~= 'number' or key < 1 or key % 1 ~= 0
            or type(id) ~= 'number' or not normalize(id) then
            return nil
        end
        entries = entries + 1
        local skin = tostring(id)
        if not set[skin] then count = count + 1 end
        set[skin] = true
    end
    for i = 1, entries do if list[i] == nil then return nil end end
    return set, count, {version = tonumber(data.version) or 0}
end

--- "1, 2 5-9;300". Brackets and quotes from a pasted JSON export are ignored.
local function parseText(text)
    local set, count, invalid = {}, 0, {}
    local function add(id)
        local key = tostring(id)
        if not set[key] then set[key] = true; count = count + 1 end
    end
    local cleaned = tostring(text or ''):gsub('[%[%]{}"]', ' ')
    for token in cleaned:gmatch('[^,;%s]+') do
        local a, b = token:match('^(%d+)%-(%d+)$')
        local single = token:match('^%d+$')
        if a then
            a, b = tonumber(a), tonumber(b)
            if a > b then a, b = b, a end
            if a < MIN_SKIN or b > MAX_SKIN then
                invalid[#invalid + 1] = token
            else
                for id = a, b do add(id) end
            end
        elseif single and tonumber(single) <= MAX_SKIN then
            add(tonumber(single))
        else
            invalid[#invalid + 1] = token
        end
    end
    return set, count, invalid
end

local function sorted(set)
    local list = {}
    for key in pairs(set or {}) do
        local id = tonumber(key)
        if id then list[#list + 1] = id end
    end
    table.sort(list)
    return list
end

local S = profiles.new({
    field = 'skins',
    normalize = normalize,
    parseResponse = parseResponse,
    parseText = parseText,
    sorted = sorted,
    defaultProfiles = function(new)
        local list = {}
        for i = 1, SET_COUNT do list[i] = new('Set ' .. i, 'url', defaultUrl(i)) end
        return list
    end,
    -- Into Set 1, unless it is still the untouched default.
    migrate = function(user, old)
        local untouched = old.url == defaultUrl(1) or old.url == ''
        local skins = old.skins or {}
        if untouched then
            for key in pairs(skins) do
                if not LEGACY_DEFAULT_SKINS[key] then untouched = false break end
            end
            for key in pairs(LEGACY_DEFAULT_SKINS) do
                if not skins[key] then untouched = false break end
            end
        end
        if untouched then return end
        local set1 = user.profiles[1]
        if old.url ~= '' then set1.url = old.url end
        set1.autoFetch = old.autoFetch ~= false
        for key in pairs(skins) do
            if normalize(key) then set1.skins[normalize(key)] = true end
        end
    end,
})

S._VERSION = '0.2.0'

-- The profile API, bound by name. profiles.new() builds these fields at runtime;
-- spelling them out keeps this module's surface readable here and visible to
-- the static export audit (lib/akacross/test/exports.lua).
S.init = S.init
S.poll = S.poll
S.currentUser = S.currentUser
S.user = S.user
S.userNames = S.userNames
S.removeUser = S.removeUser
S.copyUser = S.copyUser
S.activeProfile = S.activeProfile
S.setActive = S.setActive
S.has = S.has
S.items = S.items
S.addProfile = S.addProfile
S.removeProfile = S.removeProfile
S.renameProfile = S.renameProfile
S.setSource = S.setSource
S.setUrl = S.setUrl
S.setAutoFetch = S.setAutoFetch
S.setItems = S.setItems
S.toggle = S.toggle
S.add = S.add
S.remove = S.remove
S.isFetching = S.isFetching
S.lastError = S.lastError
S.fetch = S.fetch
S.autoFetch = S.autoFetch
S.parseResponse = S.parseResponse
S.parseText = S.parseText
S.sorted = S.sorted
S.normalize = S.normalize
S.newProfile = S.newProfile
S.DEFAULT_USER = S.DEFAULT_USER

S.MAX_SKIN = MAX_SKIN
S.SET_COUNT = SET_COUNT
S.DEFAULT_ACCOUNT = DEFAULT_ACCOUNT
S.URL_FORMAT = URL_FORMAT
S.defaultUrl = defaultUrl

-- Skin-named aliases, kept for the vest check and the tests.
S.parseIdText = parseText
S.sortedIds = sorted
S.setSkins = S.setItems
function S.hasSkin(id) return S.has(normalize(id)) end
function S.toggleSkin(p, id) return S.toggle(p, id) end

return S
