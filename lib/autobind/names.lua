--[[
    autobind.names - per-username name profiles for the "Use Names" vest rule.

    Same machinery as autobind.skins (akacross.profiles): every SA-MP nickname
    owns its own profile list and active profile, a profile is URL (fetched,
    read-only) or Manual (typed, or picked from the players online). Persisted
    in config/autobind/nameprofiles.json; profiles keep their set under `names`.

    Names are matched exactly as SA-MP reports them, the same as the old
    AutoVest.names table was.

    A new username gets two profiles: "My names" (Manual, empty) and "Shared
    list" (URL, the release branch's names.json, auto-fetch off). There is no
    akacross.com names API, so unlike skins there are no numbered sets.
]]

local profiles = require('akacross.profiles')

local MAX_NAME = 24
-- The characters SA-MP accepts in a nickname.
local NAME_PATTERN = '^[%w_%[%]%(%)%$@%.=]+$'
-- The pre-profile defaults, used to tell an untouched legacy config from one
-- worth migrating.
local LEGACY_DEFAULT_NAMES = {Cross_Lynch = true, Allen_Lynch = true}

local defaultUrl = 'https://gitlab.com/akacross/autobind/-/raw/beta/names.json'

local function normalize(name)
    if type(name) ~= 'string' then return nil end
    name = name:gsub('^%s+', ''):gsub('%s+$', '')
    -- At least one letter or digit: a stray "]" from a pasted array is not a name.
    if #name > MAX_NAME or not name:find(NAME_PATTERN) or not name:find('%w') then return nil end
    return name
end

--- A bare array of names (names.json), or {status, names|namelist = [...]}.
local function parseResponse(data)
    if type(data) ~= 'table' then return nil end
    if data.status ~= nil and data.status ~= 'success' then return nil end
    local list = data.names or data.namelist
    if list == nil then
        if data.status ~= nil then return nil end
        list = data
    end
    if type(list) ~= 'table' then return nil end
    local set, entries, count = {}, 0, 0
    for key, value in pairs(list) do
        local name = normalize(value)
        if type(key) ~= 'number' or key < 1 or key % 1 ~= 0 or not name then return nil end
        entries = entries + 1
        if not set[name] then count = count + 1 end
        set[name] = true
    end
    for i = 1, entries do if list[i] == nil then return nil end end
    return set, count, {version = tonumber(data.version) or 0}
end

--- Names separated by commas, spaces, semicolons or new lines. Brackets and
--- quotes around the whole paste (a JSON array) are ignored.
local function parseText(text)
    local set, count, invalid = {}, 0, {}
    local cleaned = tostring(text or ''):gsub('^%s*%[', ' '):gsub('%]%s*$', ' '):gsub('"', ' ')
    for token in cleaned:gmatch('[^,;%s]+') do
        local name = normalize(token)
        if token:find('^[%[%]{}]+$') then
            -- leftover JSON punctuation, not an attempt at a name
        elseif name then
            if not set[name] then set[name] = true; count = count + 1 end
        else
            invalid[#invalid + 1] = token
        end
    end
    return set, count, invalid
end

local function sorted(set)
    local list = {}
    for name in pairs(set or {}) do list[#list + 1] = name end
    table.sort(list, function(a, b)
        local la, lb = a:lower(), b:lower()
        if la == lb then return a < b end
        return la < lb
    end)
    return list
end

local N = profiles.new({
    field = 'names',
    normalize = normalize,
    parseResponse = parseResponse,
    parseText = parseText,
    sorted = sorted,
    defaultProfiles = function(new)
        local shared = new('Shared list', 'url', defaultUrl)
        shared.autoFetch = false
        return {new('My names', 'manual'), shared}
    end,
    -- The old single list goes into "My names" (auto-fetched names were merged
    -- into it, so nothing is lost by keeping it active); a custom URL and the
    -- auto-fetch flag go to "Shared list".
    migrate = function(user, old)
        local names = old.names or {}
        local untouched = not old.autoFetch and (old.url == '' or tostring(old.url):find('/names%.json$') ~= nil)
        if untouched then
            for name in pairs(names) do
                if not LEGACY_DEFAULT_NAMES[name] then untouched = false break end
            end
            for name in pairs(LEGACY_DEFAULT_NAMES) do
                if not names[name] then untouched = false break end
            end
        end
        if untouched then return end
        for name in pairs(names) do
            local key = normalize(name)
            if key then user.profiles[1].names[key] = true end
        end
        local shared = user.profiles[2]
        if old.url and old.url ~= '' then shared.url = old.url end
        shared.autoFetch = old.autoFetch == true
    end,
})

N._VERSION = '0.1.0'

-- The profile API, bound by name. profiles.new() builds these fields at runtime;
-- spelling them out keeps this module's surface readable here and visible to
-- the static export audit (lib/akacross/test/exports.lua).
N.init = N.init
N.poll = N.poll
N.currentUser = N.currentUser
N.user = N.user
N.userNames = N.userNames
N.removeUser = N.removeUser
N.copyUser = N.copyUser
N.activeProfile = N.activeProfile
N.setActive = N.setActive
N.has = N.has
N.items = N.items
N.addProfile = N.addProfile
N.removeProfile = N.removeProfile
N.renameProfile = N.renameProfile
N.setSource = N.setSource
N.setUrl = N.setUrl
N.setAutoFetch = N.setAutoFetch
N.setItems = N.setItems
N.toggle = N.toggle
N.add = N.add
N.remove = N.remove
N.isFetching = N.isFetching
N.lastError = N.lastError
N.fetch = N.fetch
N.autoFetch = N.autoFetch
N.parseResponse = N.parseResponse
N.parseText = N.parseText
N.sorted = N.sorted
N.normalize = N.normalize
N.newProfile = N.newProfile
N.DEFAULT_USER = N.DEFAULT_USER

N.MAX_NAME = MAX_NAME

--- The release branch's names.json; set by the entry before init().
function N.setDefaultUrl(url)
    if type(url) == 'string' and url ~= '' then defaultUrl = url end
end
function N.defaultUrl() return defaultUrl end

return N
