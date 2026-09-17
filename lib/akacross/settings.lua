--[[
    akacross.settings - the rest of gta_sa.set: everything CMenuManager writes
    after the key bindings.

    akacross.controls owns the first 2836 bytes (the version dword and the four
    59-action binding blocks). This owns the 64 that follow, which is the whole
    of the Audio, Display, Advanced Display and gamepad option screens.

    LAYOUT SOURCE
    -------------
    CMenuManager::SaveSettings (0x57C660) writes the tail as a flat run of
    fields with no ids, no padding and no length, so the layout IS the write
    order and a single wrong size shifts everything after it. The order below
    was taken from that function's disassembly, where every field arrives as a
    `lea` off `this` (FrontEndMenuManager, 0xBA6748) or an absolute address,
    immediately before the CFileMgr::Write call that emits it:

        lea eax,[edi+0x4f]  push 1   ->  m_nSfxVolume, one byte
        lea edx,[edi+0x3c]  push 4   ->  m_PrefsBrightness, four
        push 0xba6745       push 1   ->  bInvertMouseY, not a member at all

    Three literal bytes are written into the run as checkpoints - 'T' (0x54),
    GS (0x1D) and '_' (0x5F). CMenuManager::LoadSettings (0x57C8F0) reads them
    back and throws the ENTIRE file away, bindings included, if any one of them
    is not where it expects. They are the reason this module reproduces the
    layout exactly rather than approximately: a tail that is one byte short
    does not degrade, it resets every control the player has.

    The layout is self-checking because of them. Decoding this author's real
    gta_sa.set puts all three markers exactly on their expected offsets and
    lands the final byte on the last byte of the file, which is only possible
    if all 36 preceding sizes are right.

    LIVE VERSUS SAVED
    -----------------
    Writing a field's memory does not always do anything. The game polls some
    of these every frame and caches others at load, so this module labels each
    one:

        applies = 'live'     the game re-reads it, or this module calls the
                             verified setter that the options menu calls
        applies = 'restart'  read once at startup, or needs a setter this
                             module does not call (brightness needs
                             SetBrightness to rebuild the palette and the
                             video mode needs a device reset). Editing these
                             writes the file, and they take effect the next
                             time the game starts.

    Nothing here calls CMenuManager::SaveSettings. That would rewrite the
    binding blocks too, from memory, discarding anything akacross.controls has
    staged but not yet written.
]]

local ffi = require 'ffi'

local M = { _VERSION = '0.2.0' }

-- CMenuManager, 0xBA6748. Every offset below came out of SaveSettings.
local MENU = 0xBA6748

--[[
    The tail, in write order. Offsets into the tail are DERIVED from the sizes
    below rather than written out, so a size correction cannot leave a stale
    offset behind next to it.

    kind   f32 i32 u32 i8 u8 bool marker
    live   absolute address, or nil when the field has no direct backing store
    applies 'live' or 'restart' (see the header)
]]
local FIELDS = {
    {name = 'mouseSensitivity', kind = 'f32',  live = 0xB6EC1C, applies = 'live',
     label = 'Mouse sensitivity'},
    {name = 'invertMouseY',     kind = 'bool', live = 0xBA6745, applies = 'live',
     label = 'Invert mouse Y'},
    {name = 'mouseSteering',    kind = 'bool', live = 0xC1CC02, applies = 'live',
     label = 'Mouse steering'},
    {name = 'mouseFlying',      kind = 'bool', live = 0xC1CC03, applies = 'live',
     label = 'Mouse flying'},

    {name = 'sfxVolume',        kind = 'i8',   live = MENU + 0x4F, applies = 'live',
     label = 'SFX volume', min = 0, max = 64},
    {name = 'radioVolume',      kind = 'i8',   live = MENU + 0x50, applies = 'live',
     label = 'Radio volume', min = 0, max = 64},
    {name = 'radioStation',     kind = 'i8',   live = MENU + 0x52, applies = 'restart',
     label = 'Radio station'},
    {name = 'radioAutoSelect',  kind = 'bool', live = MENU + 0x4D, applies = 'restart',
     label = 'Radio auto-tune'},
    {name = 'radioEq',          kind = 'bool', live = MENU + 0x51, applies = 'restart',
     label = 'Radio EQ'},

    {name = 'brightness',       kind = 'i32',  live = MENU + 0x3C, applies = 'restart',
     label = 'Brightness', min = 0, max = 512},
    {name = 'mipMapping',       kind = 'bool', live = MENU + 0xC4, applies = 'restart',
     label = 'Mip mapping'},
    {name = 'tracksAutoScan',   kind = 'bool', live = MENU + 0xC5, applies = 'restart',
     label = 'Scan user tracks'},
    {name = 'antialiasing',     kind = 'i32',  live = MENU + 0xC8, applies = 'restart',
     label = 'Antialiasing', min = 1, max = 4},
    {name = 'fxQuality',        kind = 'i32',  live = nil,         applies = 'restart',
     label = 'Visual FX quality', min = 0, max = 3},

    {name = '_markerT',         kind = 'marker', value = 84},

    {name = 'drawDistance',     kind = 'f32',  live = MENU + 0x40, applies = 'live',
     label = 'Draw distance', min = 0.925, max = 1.8},
    {name = 'showSubtitles',    kind = 'bool', live = MENU + 0x44, applies = 'live',
     label = 'Subtitles'},
    {name = 'widescreen',       kind = 'bool', live = MENU + 0x4B, applies = 'live',
     label = 'Widescreen'},
    {name = 'frameLimiter',     kind = 'bool', live = MENU + 0x4C, applies = 'live',
     label = 'Frame limiter'},
    {name = 'videoMode',        kind = 'i32',  live = MENU + 0xD4, applies = 'restart',
     label = 'Video mode'},
    {name = 'controlMethod',    kind = 'i8',   live = MENU + 0xD0, applies = 'restart',
     label = 'Control setup'},
    {name = 'language',         kind = 'u8',   live = MENU + 0x84, applies = 'restart',
     label = 'Language'},
    {name = 'hudOn',            kind = 'bool', live = MENU + 0x21, applies = 'live',
     label = 'HUD'},
    {name = 'radarMode',        kind = 'i32',  live = MENU + 0x24, applies = 'live',
     label = 'Radar mode', min = 0, max = 2},
    {name = 'radioMode',        kind = 'i8',   live = MENU + 0xB0, applies = 'restart',
     label = 'Radio mode'},
    {name = 'savePhotos',       kind = 'bool', live = MENU + 0xE8, applies = 'restart',
     label = 'Save photos'},

    {name = '_markerGS',        kind = 'marker', value = 29},

    {name = 'invertPadX1',      kind = 'bool', live = MENU + 0xB1, applies = 'live',
     label = 'Invert pad X1'},
    {name = 'invertPadY1',      kind = 'bool', live = MENU + 0xB2, applies = 'live',
     label = 'Invert pad Y1'},
    {name = 'invertPadX2',      kind = 'bool', live = MENU + 0xB3, applies = 'live',
     label = 'Invert pad X2'},
    {name = 'invertPadY2',      kind = 'bool', live = MENU + 0xB4, applies = 'live',
     label = 'Invert pad Y2'},
    {name = 'swapPadAxis1',     kind = 'bool', live = MENU + 0xB5, applies = 'live',
     label = 'Swap pad axis 1'},
    {name = 'swapPadAxis2',     kind = 'bool', live = MENU + 0xB6, applies = 'live',
     label = 'Swap pad axis 2'},
    {name = 'mapLegend',        kind = 'bool', live = MENU + 0x4A, applies = 'live',
     label = 'Map legend'},
    {name = 'userTrackIndex',   kind = 'u32',  live = MENU + 0xAC, applies = 'restart',
     label = 'User track index'},
    {name = 'rwSubSystem',      kind = 'i32',  live = nil,         applies = 'restart',
     label = 'Render subsystem'},

    {name = '_markerUnderscore', kind = 'marker', value = 95},
}

local SIZE = {f32 = 4, i32 = 4, u32 = 4, i8 = 1, u8 = 1, bool = 1, marker = 1}
local CTYPE = {f32 = 'float*', i32 = 'int32_t*', u32 = 'uint32_t*',
               i8 = 'int8_t*', u8 = 'uint8_t*', bool = 'uint8_t*'}

-- Derive every offset from the sizes, once.
local BY_NAME = {}
do
    local off = 0
    for _, f in ipairs(FIELDS) do
        f.size = SIZE[f.kind] or error('unknown kind ' .. tostring(f.kind))
        f.offset = off
        off = off + f.size
        BY_NAME[f.name] = f
    end
    M.TAIL_SIZE = off
end

M.FIELDS  = FIELDS
M.BY_NAME = BY_NAME

-- Where the tail starts: the version dword plus the four binding blocks.
M.TAIL_START = 4 + 4 * 59 * 12

--- The field descriptor for a name, or nil.
function M.field(name) return BY_NAME[name] end

--- Every editable field, markers excluded.
function M.editable()
    local out = {}
    for _, f in ipairs(FIELDS) do
        if f.kind ~= 'marker' then out[#out + 1] = f end
    end
    return out
end

-- ---------------------------------------------------------------- file side

local byte = string.byte

local function u32at(s, off)
    local a, b, c, d = byte(s, off + 1, off + 4)
    if not d then return nil end
    return a + b * 0x100 + c * 0x10000 + d * 0x1000000
end

local function le32(v)
    v = math.floor(v) % 0x100000000
    return string.char(v % 256, math.floor(v / 256) % 256,
                       math.floor(v / 65536) % 256, math.floor(v / 16777216) % 256)
end

-- Reinterpret between a float and its four bytes. A union rather than string
-- arithmetic: the exponent handling is the game's, not something to reimplement.
local fbuf = ffi.new('union { float f; uint32_t u; }')
local function f32FromBits(bits) fbuf.u = bits; return fbuf.f end
local function bitsFromF32(v)    fbuf.f = v;    return fbuf.u end

local function decode(kind, s, off)
    if kind == 'f32' then return f32FromBits(u32at(s, off)) end
    if kind == 'i32' then
        local v = u32at(s, off)
        return v >= 0x80000000 and v - 0x100000000 or v
    end
    if kind == 'u32' then return u32at(s, off) end
    local b = byte(s, off + 1)
    if kind == 'bool' then return b ~= 0 end
    if kind == 'i8' then return b >= 128 and b - 256 or b end
    return b
end

local function encode(kind, v)
    if kind == 'f32' then return le32(tonumber(bitsFromF32(v or 0))) end
    if kind == 'i32' or kind == 'u32' then return le32(tonumber(v) or 0) end
    if kind == 'bool' then return string.char(v and 1 or 0) end
    return string.char(math.floor(tonumber(v) or 0) % 256)
end

--- Parse the settings tail of a gta_sa.set.
---
--- Fails rather than guessing when a marker is out of place: those three bytes
--- are exactly what LoadSettings checks, so a file that fails here is one the
--- game would also refuse - and it would refuse the bindings along with it.
---@param path string
---@return table|nil values name -> value
---@return string|nil err
function M.readFile(path)
    local file, ferr = io.open(path, 'rb')
    if not file then return nil, ferr or ('cannot open ' .. path) end
    local data = file:read('*a')
    file:close()
    if not data then return nil, 'empty file' end

    local need = M.TAIL_START + M.TAIL_SIZE
    if #data < need then
        return nil, ('file is %d bytes, the settings tail needs %d'):format(#data, need)
    end

    local out = {}
    for _, f in ipairs(FIELDS) do
        local off = M.TAIL_START + f.offset
        if f.kind == 'marker' then
            local got = byte(data, off + 1)
            if got ~= f.value then
                return nil, ('%s: expected %d at 0x%X, found %d')
                    :format(f.name, f.value, off, got)
            end
        else
            out[f.name] = decode(f.kind, data, off)
        end
    end
    return out
end

--- Write settings values back into the tail of an existing gta_sa.set.
---
--- Patches in place: the binding blocks ahead of the tail belong to
--- akacross.controls and are not touched, and the markers are re-emitted from
--- the field table rather than copied, so a file that round-trips through here
--- is one LoadSettings will accept.
---@param path string
---@param values table name -> value; anything absent keeps its current value
---@return boolean ok
---@return string|nil err
function M.writeFile(path, values)
    local current, cerr = M.readFile(path)
    if not current then return false, cerr end

    local file = io.open(path, 'rb')
    if not file then return false, 'cannot reopen ' .. path end
    local data = file:read('*a')
    file:close()

    local parts = {}
    for _, f in ipairs(FIELDS) do
        if f.kind == 'marker' then
            parts[#parts + 1] = string.char(f.value)
        else
            local v = values[f.name]
            if v == nil then v = current[f.name] end
            parts[#parts + 1] = encode(f.kind, v)
        end
    end
    local blob = table.concat(parts)
    if #blob ~= M.TAIL_SIZE then
        return false, ('encoded %d bytes, expected %d'):format(#blob, M.TAIL_SIZE)
    end

    local rebuilt = data:sub(1, M.TAIL_START) .. blob
                    .. data:sub(M.TAIL_START + M.TAIL_SIZE + 1)
    if #rebuilt ~= #data then return false, 'rebuilt file changed length' end

    local out, oerr = io.open(path, 'wb')
    if not out then return false, oerr or ('cannot write ' .. path) end
    out:write(rebuilt)
    out:close()
    return true
end

-- ---------------------------------------------------------------- live side

local ptrCache = {}
local function pointer(f)
    if not f.live then return nil end
    local p = ptrCache[f.name]
    if not p then
        p = ffi.cast(CTYPE[f.kind], f.live)
        ptrCache[f.name] = p
    end
    return p
end

-- The normal audio menu writes its volume byte and immediately calls these
-- two CAudioEngine methods with that same 0..64 value:
--
--   CMenuManager::CheckSliderMovement (0x573440)
--   CAudioEngine::SetMusicMasterVolume   (0x506DE0)
--   CAudioEngine::SetEffectsMasterVolume (0x506E10)
--
-- Both methods divide by 64 and forward to CAEAudioHardware. Calling the same
-- entry points keeps this panel's sliders on the game's own volume path rather
-- than duplicating the scaling or reaching into the audio hardware object.
local AUDIO_ENGINE = ffi.cast('void*', 0xB6BC90)
local AUDIO_SETTER = {
    sfxVolume = ffi.cast('void (__thiscall *)(void*, int8_t)', 0x506E10),
    radioVolume = ffi.cast('void (__thiscall *)(void*, int8_t)', 0x506DE0),
}

--- Read one setting out of the game rather than the file.
---@param name string
---@return any|nil value, nil when the field has no live backing store
function M.getLive(name)
    local f = BY_NAME[name]
    if not f or f.kind == 'marker' then return nil end
    local p = pointer(f)
    if not p then return nil end
    if f.kind == 'bool' then return p[0] ~= 0 end
    return tonumber(p[0])
end

--- Write one setting into the game. Fields with a verified setter run it after
--- the backing value is updated, in the same order as the game's options menu.
--- A field marked applies == 'restart' is still only staged by the UI; callers
--- should read f.applies before using this function.
---@param name string
---@param value any
---@return boolean ok
---@return string|nil err
function M.setLive(name, value)
    local f = BY_NAME[name]
    if not f or f.kind == 'marker' then return false, 'no such setting' end
    local p = pointer(f)
    if not p then return false, 'no live address for ' .. name end
    local written = value
    if f.kind == 'bool' then
        p[0] = value and 1 or 0
        written = value and 1 or 0
    else
        local n = tonumber(value)
        if not n then return false, 'not a number' end
        if f.min and n < f.min then n = f.min end
        if f.max and n > f.max then n = f.max end
        p[0] = n
        written = n
    end
    local setter = AUDIO_SETTER[name]
    if setter then setter(AUDIO_ENGINE, written) end
    return true
end

--- Every live-readable setting, as a plain table. The snapshot a panel diffs
--- against to know whether anything is unsaved.
---@return table
function M.snapshotLive()
    local out = {}
    for _, f in ipairs(FIELDS) do
        if f.kind ~= 'marker' and f.live then out[f.name] = M.getLive(f.name) end
    end
    return out
end

return M
