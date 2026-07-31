--[[
    autobind.camera - sticky camera view. Loaded with require() into the same
    Lua state as the main script.

    What it does: GTA re-derives the camera mode from TheCamera's zoom fields
    every frame in CCamera::CamControl, so pinning those fields holds the view
    against anything a server script or cutscene changes. Locking additionally
    patches the three "Change Camera" control readers to return 0, so the key
    itself stops cycling the view.

    De-globalized: all functions are module-local and exported on M. Config
    state (the entry's `Camera` table) lives in autobind.lua and is read at
    call time, like FastMap/Settings in the other modules.

    SAFETY: applyPatch writes to CODE addresses. Everything here is gated on
    MOONDEV (the headless dev runtime zero-fills these regions - a write there
    is fatal) and the patch MUST be reverted on script terminate, or the
    player's camera key stays dead until the game restarts. The entry's
    onScriptTerminate calls M.shutdown() for exactly that reason.
]]

local M = { _VERSION = '0.1.0' }

local mem = require('memory')

-- CCamera (TheCamera = 0xB6F028)
local CAR_ZOOM   = 0xB6F0DC -- int32  m_nCarZoom  0=bumper 1=near 2=mid 3=far (4 unused) 5=cinematic
local PED_ZOOM   = 0xB6F0F0 -- int32  m_nPedZoom  1=near 2=mid 3=far
local NO_1ST_CAR = 0xB6F06D -- bool   m_bDisableFirstPersonInCar

-- Readers of the "Change Camera" control, all called from CCamera::CamControl
-- (0x527FA0). 0x5404A0 is also used by CCam::Process_Cam_TwoPlayer (0x525E50,
-- splitscreen only); 0x540530 has exactly one caller in the whole exe.
--   0x5404A0  CPad::CycleCameraModeUpJustDown    -> steps the zoom down
--   0x5404F0  CPad::CycleCameraModeDownJustDown  -> steps the zoom up
--   0x540530  either-direction check, gates only the AE_FRONTEND_DISPLAY_INFO
--             click at 0x52B716 - the sound fires even when nothing changed
local CYCLE    = { 0x5404A0, 0x5404F0, 0x540530 }
local ORIGINAL = { 0x0F, 0xB7, 0x81 } -- movzx eax, word ptr [ecx+0x10A]
local BLOCKED  = { 0x31, 0xC0, 0xC3 } -- xor eax, eax / ret

-- Valid ranges, also used by the commands and the menu combos.
local CAR_VIEWS = {[0] = "Bumper", [1] = "Near", [2] = "Mid", [3] = "Far", [5] = "Cinematic"}
local PED_VIEWS = {[1] = "Near", [2] = "Mid", [3] = "Far"}

-- Tracks what we actually wrote, so shutdown only restores when we patched and
-- a redundant re-patch is skipped. Module-owned; never trust the config alone.
local patched = false

-- Every memory touch funnels through here. MOONDEV has no game process behind
-- these addresses, so a read/write faults the whole runtime.
local function memoryUsable()
    return not MOONDEV
end

local function applyPatch(block)
    if not memoryUsable() then return end
    if block == patched then return end
    local bytes = block and BLOCKED or ORIGINAL
    for _, addr in ipairs(CYCLE) do
        for i, b in ipairs(bytes) do
            mem.write(addr + i - 1, b, 1, true)
        end
    end
    patched = block
end

--- Push the configured views into the game.
local function applyViews()
    if not memoryUsable() then return end
    mem.write(CAR_ZOOM, Camera.car[0], 4, true)
    mem.write(PED_ZOOM, Camera.ped[0], 4, true)
end

--- Read the game's current views back into the config (what the player is
--- looking through right now), so locking freezes the live view.
local function syncFromGame()
    if not memoryUsable() then return end
    Camera.car[0] = mem.read(CAR_ZOOM, 4, true)
    Camera.ped[0] = mem.read(PED_ZOOM, 4, true)
end

--- Startup: match the game to the saved config.
local function applyState()
    if not memoryUsable() then return end
    applyPatch(Camera.locked[0])
    if Camera.locked[0] then
        applyViews()
    end
end

--- Per-tick body (features' functionsToRun). While locked, re-assert the zooms
--- because CamControl re-derives the mode from them every frame - this is what
--- also undoes a server script or cutscene changing the view. While unlocked,
--- track the player's current view so a later lock freezes what they see.
local function enforce()
    if not memoryUsable() then return end
    if Camera.locked[0] then
        if mem.read(CAR_ZOOM, 4, true) ~= Camera.car[0] then
            mem.write(CAR_ZOOM, Camera.car[0], 4, true)
        end
        if mem.read(PED_ZOOM, 4, true) ~= Camera.ped[0] then
            mem.write(PED_ZOOM, Camera.ped[0], 4, true)
        end
    else
        syncFromGame()
    end
end

--- Toggle the lock. Locking first captures the live view so the player keeps
--- whatever they were looking through. Returns the new state.
local function setLocked(state)
    if state and not Camera.locked[0] then
        syncFromGame()
    end
    Camera.locked[0] = state and true or false
    applyPatch(Camera.locked[0])
    return Camera.locked[0]
end

--- Set the vehicle view. 0 (bumper) needs the first-person-in-car block
--- cleared or the game refuses the mode. Returns false for an invalid value.
local function setCarView(v)
    if not CAR_VIEWS[v] then
        return false
    end
    if v == 0 and memoryUsable() then
        mem.write(NO_1ST_CAR, 0, 1, true)
    end
    Camera.car[0] = v
    if Camera.locked[0] then
        applyViews()
    end
    return true
end

--- Set the on-foot view. Returns false for an invalid value.
local function setPedView(v)
    if not PED_VIEWS[v] then
        return false
    end
    Camera.ped[0] = v
    if Camera.locked[0] then
        applyViews()
    end
    return true
end

--- Restore the original bytes. MUST run on script terminate/reload, otherwise
--- the camera key stays dead until the game restarts.
local function shutdown()
    applyPatch(false)
end

M.CAR_VIEWS  = CAR_VIEWS
M.PED_VIEWS  = PED_VIEWS
M.applyState = applyState
M.applyViews = applyViews
M.enforce    = enforce
M.setLocked  = setLocked
M.setCarView = setCarView
M.setPedView = setPedView
M.shutdown   = shutdown

return M
