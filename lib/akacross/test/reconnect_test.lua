-- Host test for the akacross.functions reconnect system: stubs the MoonLoader
-- thread scheduler with a virtual clock, then drives the state machine through
-- the timing scenarios that mattered (banned/kicked/closed must NOT dial
-- instantly, retries back off, bursts cool down, events don't stack threads).
-- Run from anywhere:  luajit lib/akacross/test/reconnect_test.lua
local here = (debug.getinfo(1, 'S').source:sub(2):match('(.*[/\\])') or './')
local libRoot = here .. '../../'
package.path = libRoot .. '?.lua;' .. libRoot .. '?/init.lua;' .. package.path

-- ---- virtual scheduler ---------------------------------------------------
local now = 0
local threads = {}

lua_thread = {
    create = function(fn)
        local t = {co = coroutine.create(fn), wake = now}
        threads[#threads + 1] = t
        local ok, delay = coroutine.resume(t.co)
        if not ok then error(delay, 0) end
        if coroutine.status(t.co) == 'dead' then
            t.dead = true
        else
            t.wake = now + (delay or 0)
        end
        return t
    end
}

function wait(ms)
    coroutine.yield(ms)
end

local function tick(ms)
    local target = now + ms
    local guard = 0
    while now < target do
        guard = guard + 1
        if guard > 200000 then error("scheduler livelock", 0) end

        local nextWake = target
        for _, t in ipairs(threads) do
            if not t.dead and t.wake < nextWake then nextWake = t.wake end
        end
        now = nextWake

        for _, t in ipairs(threads) do
            if not t.dead and t.wake <= now then
                local ok, delay = coroutine.resume(t.co)
                if not ok then error(delay, 0) end
                if coroutine.status(t.co) == 'dead' then
                    t.dead = true
                else
                    t.wake = now + math.max(delay or 0, 1)
                end
            end
        end
    end
end

-- ---- SA-MP stubs ---------------------------------------------------------
local game = {
    gamestate = 5, -- GAMESTATE_DISCONNECTED
    ip = "51.79.53.36",
    port = 7777
}
local calls = {connect = {}, disconnect = {}}

sampGetGamestate = function() return game.gamestate end
sampGetCurrentServerAddress = function() return game.ip, game.port end
sampConnectToServer = function(ip, port)
    calls.connect[#calls.connect + 1] = {ip = ip, port = port, at = now}
    game.gamestate = 1 -- GAMESTATE_WAIT_CONNECT
end
sampDisconnectWithReason = function(timeout)
    calls.disconnect[#calls.disconnect + 1] = {timeout = timeout, at = now}
    game.gamestate = 5
end

local chat = {}
formattedAddChatMessage = function(msg) chat[#chat + 1] = {msg = msg, at = now} end

local log = {}
local realPrint = print
print = function(...)
    local parts = {}
    for i = 1, select('#', ...) do parts[i] = tostring((select(i, ...))) end
    log[#log + 1] = {msg = table.concat(parts, "\t"), at = now}
end

local funcs = require('akacross.functions')
funcs.install_globals(_G)
local state = funcs.reconnect.state

-- ---- harness -------------------------------------------------------------
local failures, checks = 0, 0
local function check(cond, fmt, ...)
    checks = checks + 1
    if not cond then
        failures = failures + 1
        realPrint(("  FAIL: " .. fmt):format(...))
    end
end

local function reset()
    -- drop every scheduled worker and start from a clean disconnect
    funcs.reconnect.state.generation = funcs.reconnect.state.generation + 1
    for _, t in ipairs(threads) do t.dead = true end
    threads = {}
    calls.connect, calls.disconnect = {}, {}
    chat, log = {}, {}
    game.gamestate = 5
    state.active, state.reason, state.label = false, nil, nil
    state.attempt, state.burst, state.overrides, state.thread = 0, 0, nil, nil
    state.selfDisconnect, state.dialed = false, false
end

local function scenario(name, fn)
    reset()
    realPrint("- " .. name)
    local ok, err = pcall(fn)
    if not ok then
        failures = failures + 1
        realPrint("  ERROR: " .. tostring(err))
    end
end

local function connectsBy(ms)
    local n = 0
    for _, c in ipairs(calls.connect) do if c.at <= ms then n = n + 1 end end
    return n
end

-- ---- scenarios -----------------------------------------------------------
realPrint("reconnect system")

scenario("closed: waits the profile delay instead of dialing instantly", function()
    local t0 = now
    reconnectToServer('closed', {label = 'Server closed the connection'})
    check(#calls.connect == 0, "dialed synchronously")
    tick(7000)
    check(#calls.connect == 0, "dialed after %dms, expected >= 11000 (delay 8000 + settle 3000)", now - t0)
    tick(5000) -- 12s total
    check(#calls.connect == 1, "no dial after 12s, got %d", #calls.connect)
    check(calls.connect[1].ip == game.ip and calls.connect[1].port == game.port, "wrong address")
end)

scenario("banned: backs off a full minute", function()
    reconnectToServer('banned')
    tick(60000)
    check(#calls.connect == 0, "dialed at %dms, banned must wait 60000 + settle", calls.connect[1] and calls.connect[1].at or -1)
    tick(6000)
    check(#calls.connect == 1, "no dial after 66s, got %d", #calls.connect)
end)

scenario("manual: quick but still not synchronous", function()
    reconnectToServer('manual')
    check(#calls.connect == 0, "dialed synchronously")
    tick(2000)
    check(#calls.connect == 1, "manual should dial by 1500ms, got %d", #calls.connect)
end)

scenario("manual while connected: restarts the client once", function()
    -- sampConnectToServer already shuts the netgame down; disconnecting first
    -- as well made the client print "The server is restarting.." twice
    game.gamestate = 3
    reconnectToServer('manual')
    tick(2000)
    check(#calls.disconnect == 0, "explicit disconnect issued (%d), connect already tears down", #calls.disconnect)
    check(#calls.connect == 1, "expected 1 connect, got %d", #calls.connect)
end)

scenario("success: reaching CONNECTED ends the run", function()
    reconnectToServer('lost')
    tick(7000)
    check(#calls.connect == 1, "no dial, got %d", #calls.connect)
    game.gamestate = 3
    tick(500)
    check(not isReconnecting(), "run still active after connecting")
    tick(120000)
    check(#calls.connect == 1, "kept dialing after success (%d calls)", #calls.connect)
end)

scenario("failure: retries with backoff", function()
    reconnectToServer('lost') -- delay 4000, settle 2000, connectTimeout 25000
    tick(7000)
    check(#calls.connect == 1, "first dial missing")
    local first = calls.connect[1].at
    -- attempt 1 times out after 25s, attempt 2 waits 4000 * 1.5 = 6000 + settle
    tick(25000)
    check(#calls.connect == 1, "dialed again before the connect timeout elapsed")
    tick(9000)
    check(#calls.connect == 2, "no second dial, got %d", #calls.connect)
    local gap = calls.connect[2].at - first
    check(gap > 25000 + 6000, "second dial too early (gap %dms)", gap)
end)

scenario("burst exhausted: cools down before the next burst", function()
    configureReconnect{reasons = {lost = {maxAttempts = 2, cooldown = 30000}}}
    reconnectToServer('lost')
    tick(200000)
    check(#calls.connect >= 3, "expected a third dial after the cooldown, got %d", #calls.connect)
    local gap = calls.connect[3].at - calls.connect[2].at
    check(gap >= 30000, "cooldown not honoured (gap %dms)", gap)
    check(state.burst >= 1, "burst counter not incremented")
    configureReconnect{reasons = {lost = {maxAttempts = nil, cooldown = nil}}}
end)

scenario("duplicate events: do not stack workers", function()
    reconnectToServer('closed')
    local first = state.generation
    reconnectToServer('closed')
    reconnectToServer('lost') -- shorter delay, must not take over
    check(state.generation == first, "a shorter-delay event restarted the run")
    check(state.reason == 'closed', "reason changed to %s", tostring(state.reason))
    tick(20000)
    check(#calls.connect == 1, "%d dials from stacked workers", #calls.connect)
end)

scenario("escalation: a ban mid-retry takes over", function()
    reconnectToServer('closed')
    tick(3000)
    reconnectToServer('banned')
    check(state.reason == 'banned', "ban did not take over (%s)", tostring(state.reason))
    -- the escalated run restarts at the ban profile's base delay, not at the
    -- backoff step the closed run had reached
    check(state.attempt == 1, "escalation did not start a fresh attempt (%d)", state.attempt)
    tick(20000)
    check(#calls.connect == 0, "dialed on the closed schedule after escalating to banned")
    tick(46000) -- 66s since the ban: delay 60000 + settle 5000
    check(#calls.connect == 1, "banned schedule never dialed")
end)

scenario("manual keybind: our own teardown does not take over the run", function()
    -- dialing over a live session makes the client tear it down, which raises
    -- closed/lost. That used to escalate the manual run onto the 8s closed
    -- schedule and announce the reconnect a second time.
    game.gamestate = 3
    reconnectToServer('manual')
    tick(2000)
    check(#calls.connect == 1, "no dial, got %d", #calls.connect)
    check(state.selfDisconnect, "teardown guard not armed while dialing")

    local gen, announced = state.generation, #chat
    reconnectToServer('closed', {label = 'Server closed the connection'})
    reconnectToServer('lost', {label = 'Lost connection to the server'})
    check(state.generation == gen, "self-inflicted event restarted the run")
    check(state.reason == 'manual', "reason changed to %s", tostring(state.reason))
    check(#chat == announced, "announced the reconnect again (%d new messages)", #chat - announced)

    tick(2000)
    check(#calls.connect == 1, "expected exactly 1 dial, got %d", #calls.connect)
end)

scenario("a real close after the dial still escalates", function()
    reconnectToServer('manual')
    tick(2000)
    check(#calls.connect == 1, "no dial")
    game.gamestate = 2 -- AWAIT_JOIN: the new session is progressing
    tick(500)
    check(not state.selfDisconnect, "guard not lifted once the session progressed")
    reconnectToServer('closed', {label = 'Server closed the connection'})
    check(state.reason == 'closed', "genuine close was swallowed (%s)", tostring(state.reason))
end)

scenario("double-tapping the keybind does not re-announce", function()
    reconnectToServer('manual')
    local gen, announced = state.generation, #chat
    reconnectToServer('manual')
    reconnectToServer('manual')
    check(state.generation == gen, "repeat press restarted the pending run")
    check(#chat == announced, "repeat press re-announced (%d new messages)", #chat - announced)
    tick(2000)
    check(#calls.connect == 1, "expected 1 dial, got %d", #calls.connect)

    -- once it has dialed, a fresh press is a real retry request
    reconnectToServer('manual')
    check(state.generation ~= gen, "press after dialing did not restart the run")
    tick(2000)
    check(#calls.connect == 2, "expected 2 dials, got %d", #calls.connect)
end)

scenario("manual always wins and resets the counter", function()
    reconnectToServer('banned')
    tick(1000)
    reconnectToServer('manual')
    check(state.reason == 'manual', "manual did not take over")
    check(state.attempt == 1, "manual did not restart the attempt counter (%d)", state.attempt)
    tick(2000)
    check(#calls.connect == 1, "manual takeover did not dial, got %d", #calls.connect)
end)

scenario("cancel stops a pending run", function()
    reconnectToServer('closed')
    tick(2000)
    check(cancelReconnect(), "cancelReconnect returned false while active")
    check(not isReconnecting(), "still active after cancel")
    tick(120000)
    check(#calls.connect == 0, "cancelled run still dialed %d times", #calls.connect)
    check(not cancelReconnect(), "cancelReconnect returned true while idle")
end)

scenario("reconnectSucceeded settles the run", function()
    reconnectToServer('closed')
    tick(1000)
    game.gamestate = 3
    check(reconnectSucceeded(), "reconnectSucceeded returned false while active")
    check(not isReconnecting(), "still active after success")
    tick(120000)
    check(#calls.connect == 0, "kept dialing after success")
end)

scenario("connected by other means: run stands down", function()
    reconnectToServer('closed')
    tick(2000)
    game.gamestate = 3 -- e.g. autologin dialled a different server
    tick(10000)
    check(#calls.connect == 0, "dialed while already connected")
    check(not isReconnecting(), "run still active while connected")
end)

scenario("no address: aborts instead of spinning", function()
    state.lastAddress = nil
    sampGetCurrentServerAddress = function() return "", 0 end
    reconnectToServer('lost')
    tick(20000)
    check(#calls.connect == 0, "dialed without an address")
    check(not isReconnecting(), "run still active without an address")
    sampGetCurrentServerAddress = function() return game.ip, game.port end
end)

scenario("stale address is reused after the session is gone", function()
    reconnectToServer('lost')
    sampGetCurrentServerAddress = function() return "", 0 end
    tick(7000)
    check(#calls.connect == 1, "did not fall back to the cached address")
    check(calls.connect[1].ip == game.ip, "cached address wrong: %s", tostring(calls.connect[1].ip))
    sampGetCurrentServerAddress = function() return game.ip, game.port end
end)

scenario("unknown reason falls back to manual", function()
    reconnectToServer('does-not-exist')
    check(state.reason == 'manual', "reason is %s", tostring(state.reason))
    tick(2000)
    check(#calls.connect == 1, "fallback did not dial")
end)

scenario("gamestate names", function()
    check(gamestateName(0) == 'none', "0 -> %s", gamestateName(0))
    check(gamestateName(3) == 'connected', "3 -> %s", gamestateName(3))
    check(gamestateName(5) == 'disconnected', "5 -> %s", gamestateName(5))
    check(gamestateName(9):find('unknown'), "9 -> %s", gamestateName(9))
end)

print = realPrint
realPrint(("\n%d checks, %d failures"):format(checks, failures))
os.exit(failures == 0 and 0 or 1)
