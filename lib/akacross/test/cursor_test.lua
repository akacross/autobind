-- Host test for akacross.cursor: stubs mimgui + the MoonLoader globals the
-- module touches, then drives update() through the acceptance scenarios.
-- Run from anywhere:  luajit lib/akacross/test/cursor_test.lua
local here = (debug.getinfo(1, 'S').source:sub(2):match('(.*[/\\])') or './')
local libRoot = here .. '../../'
package.path = libRoot .. '?.lua;' .. libRoot .. '?/init.lua;' .. package.path

local bit = require 'bit'

-- ---- stubs ---------------------------------------------------------------
local NO_CURSOR_CHANGE = 32 -- ImGuiConfigFlags_NoMouseCursorChange (1 << 5)
local fakeIO = { MouseDrawCursor = false, ConfigFlags = 0, MouseDown = {}, KeysDown = {} }
local fakeImgui = {
    DisableInput = false,
    ConfigFlags = { NoMouseCursorChange = NO_CURSOR_CHANGE },
}
function fakeImgui.IsInitialized() return true end
function fakeImgui.SwitchContext() end
function fakeImgui.GetIO() return fakeIO end
package.preload['mimgui'] = function() return fakeImgui end

local gameState = {
    chat = false, dialog = false, pause = false, scoreboard = false,
    console = false, sampCursor = false, spawned = true, playing = true,
    sampUp = true,
}
sampIsChatInputActive      = function() return gameState.chat end
sampIsDialogActive         = function() return gameState.dialog end
sampIsScoreboardOpen       = function() return gameState.scoreboard end
sampIsCursorActive         = function() return gameState.sampCursor end
sampIsLocalPlayerSpawned   = function() return gameState.spawned end
isSampfuncsConsoleActive   = function() return gameState.console end
isPauseMenuActive          = function() return gameState.pause end
isPlayerPlaying            = function() return gameState.playing end
isSampLoaded               = function() return true end
isSampAvailable            = function() return gameState.sampUp end
playerHandle               = 1

local calls = { showCursor = {}, lockPlayerControl = {} }
showCursor        = function(a, b) calls.showCursor[#calls.showCursor + 1] = { a, b } end
lockPlayerControl = function(a) calls.lockPlayerControl[#calls.lockPlayerControl + 1] = a end

lua_thread = { create = function(fn) return { work_in_pause = false, _fn = fn } end }
script = { this = {} }
local handlers = {}
addEventHandler = function(name, fn) handlers[name] = handlers[name] or {}; table.insert(handlers[name], fn) end

-- ---- helpers -------------------------------------------------------------
local cursorM = require('akacross.cursor')

local function newSub()
    return { Condition = function() return true end, HideCursor = false, LockPlayer = false }
end

local failures = 0
local function check(label, got, want)
    if got ~= want then
        failures = failures + 1
        print(('FAIL  %-58s got=%s want=%s'):format(label, tostring(got), tostring(want)))
    else
        print(('ok    %-58s %s'):format(label, tostring(got)))
    end
end

-- ---- wire it up like a script would -------------------------------------
local sub = newSub()
cursorM.setup({ debug = false })
cursorM.attach(sub)

local winA, winB, overlay = { open = false }, { open = false }, { open = true }
cursorM.register('A', { condition = function() return winA.open end, cursor = true, input = true })
cursorM.register('B', { condition = function() return winB.open end, cursor = true, input = true })
-- an always-rendering overlay: wants input (imgui drag) but never a cursor
cursorM.register('overlay', { condition = function() return overlay.open end, cursor = false, input = true })

print('\n== acceptance: refcount ==')
cursorM.update()
check('nothing open -> cursor off', cursorM.cursorWanted(), false)
check('overlay alone -> input on', cursorM.inputWanted(), true)
check('overlay alone -> HideCursor', sub.HideCursor, true)
check('overlay alone -> DisableInput', fakeImgui.DisableInput, false)

winA.open = true
cursorM.update()
check('one window open -> cursor on', cursorM.cursorWanted(), true)
check('one window open -> HideCursor false', sub.HideCursor, false)
check('cursor refcount', cursorM.count('cursor'), 1)

winB.open = true
cursorM.update()
check('two windows open -> refcount 2', cursorM.count('cursor'), 2)

winB.open = false
cursorM.update()
check('closed one of two -> cursor STILL on', cursorM.cursorWanted(), true)
check('closed one of two -> refcount 1', cursorM.count('cursor'), 1)

winA.open = false
cursorM.update()
check('closed both -> cursor off', cursorM.cursorWanted(), false)
check('closed both -> refcount 0', cursorM.count('cursor'), 0)
check('overlay keeps input', cursorM.inputWanted(), true)

print('\n== acceptance: guards ==')
winA.open = true
cursorM.update()
check('baseline cursor on', cursorM.cursorWanted(), true)

gameState.chat = true
cursorM.update()
check('chat input -> cursor suppressed', cursorM.cursorWanted(), false)
check('chat input -> input still live', cursorM.inputWanted(), true)
check('chat input -> DisableInput false', fakeImgui.DisableInput, false)
check('blockedBy reported', cursorM.get('A'):blockedBy(), 'chatInput')
gameState.chat = false

gameState.pause = true
cursorM.update()
check('pause menu -> cursor suppressed', cursorM.cursorWanted(), false)
check('pause menu -> input suppressed too', cursorM.inputWanted(), false)
gameState.pause = false

print('\n== "someone else owns a pointer": cursor only, menus stay usable ==')
-- The SAMPFUNCS console, a SA-MP dialog and the scoreboard all draw their own
-- pointer. Ours must get out of the way so there is nothing to flicker between,
-- but the windows have to stay clickable.
for _, case in ipairs({ 'console', 'dialog', 'scoreboard' }) do
    gameState[case] = true
    cursorM.update()
    check(case .. ' -> our cursor off', cursorM.cursorWanted(), false)
    check(case .. ' -> input still on', cursorM.inputWanted(), true)
    check(case .. ' -> imgui still forwarding', fakeImgui.DisableInput, false)
    check(case .. ' -> named as the cursor blocker', cursorM.get('A'):blockedBy(), case)
    check(case .. ' -> not an input blocker', cursorM.get('A'):inputBlockedBy(), nil)
    gameState[case] = false
end
cursorM.update()
check('all clear -> cursor back', cursorM.cursorWanted(), true)

print('\n== sampCursor cannot suppress its own reflection ==')
-- showCursor() routes through SA-MP's cursor on ML 026, so sampIsCursorActive()
-- reads true *because ours is up*. The guard must ignore that, or it flickers
-- the cursor at frame rate / kills it outright.
gameState.sampCursor = true
cursorM.update()
check('ours already up -> reading is ignored', cursorM.cursorWanted(), true)
cursorM.update()
check('  ... and stays up (no oscillation)', cursorM.cursorWanted(), true)
cursorM.update()
check('  ... frame 3 too', cursorM.cursorWanted(), true)

-- but a SA-MP cursor that was up BEFORE ours does suppress it
winA.open = false
cursorM.update()
check('our cursor released', cursorM.cursorWanted(), false)
winA.open = true
cursorM.update()
check('samp cursor already owned -> ours stays off', cursorM.cursorWanted(), false)
check('  ... blocked by sampCursor', cursorM.get('A'):blockedBy(), 'sampCursor')
check('  ... but the menu still takes input', cursorM.inputWanted(), true)
gameState.sampCursor = false
cursorM.update()
check('samp cursor gone -> ours returns', cursorM.cursorWanted(), true)

gameState.spawned = false
cursorM.update()
check('not spawned -> suppressed', cursorM.cursorWanted(), false)

print('\n== regression: cursor-less overlays stay clickable ==')
-- VehicleStorage-shaped consumer: never asks for a cursor (allowCursor = false),
-- exists to be clicked with whatever cursor is already on screen. When SA-MP
-- chat input brought up SA-MP's pointer, suppressing input here silently killed
-- its lock/unlock, spawn/unspawn and enter/exit buttons.
local spawnedWas = gameState.spawned
gameState.spawned = true -- this section is about the pointer owner, not spawn state
cursorM.register('VehicleStorage', {
    condition = function() return true end,
    cursor = false,
    input  = true,
})
for _, owner in ipairs({ 'chat', 'dialog', 'console', 'scoreboard' }) do
    gameState[owner] = true
    cursorM.update()
    check(owner .. ' owns the pointer -> overlay input alive', cursorM.inputWanted(), true)
    check('  ... imgui still forwarding', fakeImgui.DisableInput, false)
    check('  ... overlay not input-blocked', cursorM.get('VehicleStorage'):inputBlockedBy(), nil)
    check('  ... and we add no second cursor', cursorM.cursorWanted(), false)
    gameState[owner] = false
end
-- the states where the game is not interactive either still take everything
for _, dead in ipairs({ 'pause' }) do
    gameState[dead] = true
    cursorM.update()
    check(dead .. ' -> input off (game is not interactive)', cursorM.inputWanted(), false)
    check('  ... overlay reports the input blocker',
        cursorM.get('VehicleStorage'):inputBlockedBy(), dead)
    gameState[dead] = false
end
cursorM.unregister('VehicleStorage')
gameState.spawned = spawnedWas
cursorM.update()

print('\n== per-consumer guard relaxation (autologin case) ==')
cursorM.register('login', {
    condition = function() return true end,
    cursor = true, input = true,
    guards = { spawned = false, playing = false }
})
cursorM.update()
check('relaxed consumer still granted while unspawned', cursorM.cursorWanted(), true)
check('strict consumer A still blocked', cursorM.get('A'):blockedBy(), 'spawned')
cursorM.unregister('login')
gameState.spawned = true

print('\n== guards that need SA-MP are skipped when it is down ==')
gameState.sampUp = false
gameState.chat = true -- would suppress, but sampIsChatInputActive must not be consulted
cursorM.update()
check('samp down -> samp guards inert', cursorM.cursorWanted(), true)
gameState.sampUp, gameState.chat = true, false

print('\n== focus latch self-heals ==')
-- an unpaired WM_KILLFOCUS must not suppress the cursor for the rest of the
-- session; any focus-only input message has to bring it back
local onMsg = handlers['onWindowMessage'][1]
winA.open = true
cursorM.update()
check('focused to start with', cursorM.cursorWanted(), true)
onMsg(0x0008, 0, 0) -- WM_KILLFOCUS
cursorM.update()
check('killfocus -> suppressed', cursorM.cursorWanted(), false)
check('  ... by the focus guard', cursorM.get('A'):blockedBy(), 'focus')
onMsg(0x0100, 0x41, 0) -- WM_KEYDOWN, which only a focused window receives
cursorM.update()
check('keydown heals the stuck latch', cursorM.cursorWanted(), true)
onMsg(0x001C, 0, 0) -- WM_ACTIVATEAPP(FALSE)
cursorM.update()
check('activateapp(false) -> suppressed', cursorM.cursorWanted(), false)
onMsg(0x0201, 0, 0) -- WM_LBUTTONDOWN
cursorM.update()
check('buttondown heals it too', cursorM.cursorWanted(), true)

print('\n== suppression is reported once per reason ==')
local logged = {}
cursorM.setup({ log = function(m) logged[#logged + 1] = m end })
gameState.chat = true
cursorM.update()
cursorM.update()
cursorM.update()
check('reported exactly once for a sustained block', #logged, 1)
check('names the guard', (logged[1] or ''):find('chatInput', 1, true) ~= nil, true)
gameState.pause = true
gameState.chat = false
cursorM.update()
check('a different reason reports again', #logged, 2)
check('names the new guard', (logged[2] or ''):find('pause', 1, true) ~= nil, true)
gameState.pause = false
cursorM.update()
check('unblocked -> cursor back, no extra log', #logged, 2)
check('cursor restored', cursorM.cursorWanted(), true)
cursorM.setup({ log = print })

print('\n== imperative tag consumers ==')
winA.open = false
cursorM.update()
check('no windows -> off', cursorM.cursorWanted(), false)
cursorM.request('dragmode', { cursor = true, input = true, lock = true })
cursorM.update()
check('tag request -> cursor on', cursorM.cursorWanted(), true)
check('tag request -> lock on', cursorM.lockWanted(), true)
check('lock reaches the mimgui sub', sub.LockPlayer, true)
cursorM.request('dragmode', { cursor = true, input = true, lock = true }) -- idempotent
cursorM.update()
check('duplicate request does not double-count', cursorM.count('lock'), 1)
cursorM.releaseTag('dragmode')
cursorM.update()
check('tag release -> lock off', cursorM.lockWanted(), false)
check('sub.LockPlayer cleared', sub.LockPlayer, false)

print('\n== the OS cursor is handed to the game, exactly one pointer ==')
-- ImGui's backend and GTA both write the OS cursor shape every frame, which is
-- what made the pointer flicker. NoMouseCursorChange takes ImGui out of that
-- fight. MoonLoader already draws a pointer, so ImGui must NOT draw a second
-- one -- that produced a white cursor trailing the ImGui one.
winA.open = false
cursorM.update()
check('no cursor -> backend may set the OS cursor',
    bit.band(fakeIO.ConfigFlags, NO_CURSOR_CHANGE), 0)

winA.open = true
cursorM.update()
check('cursor wanted -> backend stops touching the OS cursor',
    bit.band(fakeIO.ConfigFlags, NO_CURSOR_CHANGE), NO_CURSOR_CHANGE)
check('cursor wanted -> imgui does NOT draw a second one', fakeIO.MouseDrawCursor, false)
check('reported by snapshot', cursorM.snapshot().drawnBy, 'moonloader (os cursor)')

gameState.chat = true
cursorM.update()
check('suppressed -> OS cursor handed back',
    bit.band(fakeIO.ConfigFlags, NO_CURSOR_CHANGE), 0)
gameState.chat = false
cursorM.update()

cursorM.setup({ softwareCursor = true })
cursorM.update()
check('softwareCursor=true opt-in draws one', fakeIO.MouseDrawCursor, true)
check('  ... reported as software', cursorM.snapshot().drawnBy, 'imgui (software)')
cursorM.setup({ softwareCursor = false })
cursorM.update()
check('back to the OS cursor', fakeIO.MouseDrawCursor, false)

print('\n== snapshot contract (/ab cursor reads all of this) ==')
-- 0.2.0 built the consumer rows and then forgot to return them, so /ab cursor
-- died on ipairs(nil). Pin every field the command touches.
winA.open = true
gameState.spawned = true
cursorM.update()
local snap = cursorM.snapshot()
for _, field in ipairs({ 'counts', 'effective', 'guards', 'consumers' }) do
    check('snapshot.' .. field .. ' is a table', type(snap[field]), 'table')
end
check('snapshot.focused is a boolean', type(snap.focused), 'boolean')
check('snapshot.drawnBy is a string', type(snap.drawnBy), 'string')
check('snapshot.inputHeld is a boolean', type(snap.inputHeld), 'boolean')
check('consumers is an array', #snap.consumers > 0, true)
local row = snap.consumers[1]
for _, field in ipairs({ 'name', 'requested', 'cursor', 'input', 'lock' }) do
    check('  row.' .. field .. ' present', row[field] ~= nil, true)
end
-- every registered consumer must appear, requested or not
local names = {}
for _, r in ipairs(snap.consumers) do names[r.name] = true end
check('  includes a closed window too', names['B'], true)

print('\n== teardown ==')
winA.open = true
cursorM.update()
check('reacquired before teardown', cursorM.cursorWanted(), true)
cursorM.shutdown()
check('shutdown -> HideCursor', sub.HideCursor, true)
check('shutdown -> LockPlayer false', sub.LockPlayer, false)
check('shutdown -> DisableInput restored', fakeImgui.DisableInput, false)
check('shutdown -> no software cursor left on', fakeIO.MouseDrawCursor, false)
check('shutdown -> OS cursor handed back to the game',
    bit.band(fakeIO.ConfigFlags, NO_CURSOR_CHANGE), 0)
check('shutdown -> showCursor(false,false) called', #calls.showCursor, 1)
check('  ... with show=false', calls.showCursor[1][1], false)
check('  ... and lockControls=false (concerns kept apart)', calls.showCursor[1][2], false)
check('shutdown -> lockPlayerControl(false) called', #calls.lockPlayerControl, 1)
check('  ... with lock=false', calls.lockPlayerControl[1], false)
cursorM.update()
check('update after shutdown is inert', cursorM.cursorWanted(), false)
check('windows still open, but nothing reacquires', sub.HideCursor, true)

print('\n== terminate handler is registered on the event, not the global ==')
check('onScriptTerminate handler count', #(handlers['onScriptTerminate'] or {}), 1)
check('onExitScript handler count', #(handlers['onExitScript'] or {}), 1)
check('onWindowMessage handler count', #(handlers['onWindowMessage'] or {}), 1)

print(('\n%s (%d failure(s))'):format(failures == 0 and 'ALL PASS' or 'FAILURES', failures))
os.exit(failures == 0 and 0 or 1)
