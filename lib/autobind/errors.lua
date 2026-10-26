--[[
    autobind.errors - error capture, local crash logs, and optional reporting
    to a Sentry-compatible API (/api/<project>/envelope/).

      - safeCall/wrap: full traceback to logs/autobind/errors-YYYY-MM-DD.log;
        duplicates are counted, not re-reported; with a DSN, events are POSTed
        from a lanes worker so the game thread never blocks.
      - Unsent events persist to errors_pending.json and retry next start.
      - init scans moonloader.log for a hard crash of this script, reported once.

    Config: config/autobind/errors.json
      { "enabled": true, "dsn": "", "includeNickname": false, "maxPerSession": 20 }

    lanes is required lazily: the plain-luajit require smoke has no lanes.core,
    and akacross.downloads must make the first lanes.configure() call.
]]

local M = { _VERSION = '0.1.4' }

-- Public DSN; config/autobind/errors.json overrides it per install.
local DEFAULT_DSN = ""

local core
local cfg = {
    enabled = true,
    dsn = DEFAULT_DSN,
    includeNickname = false,
    maxPerSession = 20,
    -- report from a locally edited build (see the integrity block below)
    reportModified = false,
    lastCrashHash = ""
}

local sessionStart = os.clock()
local seen = {}          -- dedup: key -> count
local queue = {}         -- events awaiting send
local inFlight = {}      -- id -> event (sent, awaiting worker result)
local sentCount = 0
local nextPump = 0
local lastResult = nil   -- {code, err, when} of the most recent delivery attempt
local dsnInfo = nil
local lanes = nil        -- lazy; see header

local function configPath()  return core.Paths.settings .. "errors.json" end
local function pendingPath() return core.Paths.settings .. "errors_pending.json" end

-- ---------------------------------------------------------------- utility

local function readFile(path)
    local f = io.open(path, "r")
    if not f then return nil end
    local content = f:read("*a")
    f:close()
    return content
end

local function writeFile(path, content)
    local f = io.open(path, "w")
    if not f then return false end
    f:write(content)
    f:close()
    return true
end

local function jsonDecode(text)
    -- CJSON logs an "(exception) ... T_END" line for empty input even under
    -- pcall, and on first run the config/pending files don't exist yet.
    if type(text) ~= "string" or text:match("^%s*$") then return nil end
    local ok, decoded = pcall(decodeJson, text)
    if ok and type(decoded) == "table" then return decoded end
    return nil
end

local function jsonEncode(tbl)
    local ok, encoded = pcall(encodeJson, tbl)
    if ok and type(encoded) == "string" then return encoded end
    return nil
end

local function saveConfig()
    local encoded = jsonEncode(cfg)
    if encoded then writeFile(configPath(), encoded) end
end

-- Persists the queue and in-flight events, so a dead lane or a hard crash
-- doesn't lose them.
local function savePending()
    local capped = {}
    for _, event in pairs(inFlight) do
        if #capped >= 20 then break end
        table.insert(capped, event)
    end
    for i = 1, #queue do
        if #capped >= 20 then break end
        table.insert(capped, queue[i])
    end
    if #capped == 0 then
        os.remove(pendingPath())
        return
    end
    local encoded = jsonEncode(capped)
    if encoded then writeFile(pendingPath(), encoded) end
end

-- djb2; stable across sessions (used for dedup and the crash-scan marker)
local function hash(text)
    local h = 5381
    for i = 1, #text do
        h = (h * 33 + text:byte(i)) % 4294967296
    end
    return string.format("%08x", h)
end

local function newEventId()
    local id = ""
    for _ = 1, 32 do
        id = id .. string.format("%x", math.random(0, 15))
    end
    return id
end

-- DSN: https://<public_key>@<host>/<project_id>. A legacy public:secret DSN
-- still parses; the secret is ignored.
local function parseDsn(dsn)
    if type(dsn) ~= "string" or dsn == "" then return nil end
    local scheme, key, host, rest = dsn:match("^(https?)://([^:@]+):?[^@]*@([^/]+)/(.+)$")
    if not scheme then return nil end
    local prefix, project = rest:match("^(.+)/([^/]+)$")
    if not project then prefix, project = nil, rest end
    local base = scheme .. "://" .. host .. "/" .. (prefix and (prefix .. "/") or "")
    return {
        envelopeUrl = base .. "api/" .. project .. "/envelope/",
        auth = ("Sentry sentry_version=7, sentry_client=autobind-lua/%s, sentry_key=%s")
            :format(M._VERSION, key)
    }
end

-- Envelope wrapper: header line, item header, event JSON (newline-joined).
local function buildEnvelope(event, eventJson)
    local header = jsonEncode({
        event_id = event.event_id,
        sent_at = os.date("!%Y-%m-%dT%H:%M:%SZ")
    })
    local itemHeader = jsonEncode({ type = "event", length = #eventJson })
    if not header or not itemHeader then return nil end
    return header .. "\n" .. itemHeader .. "\n" .. eventJson
end

-- ------------------------------------------------------------- local log

local function logError(component, message, traceback)
    local file = io.open(core.Paths.logsDir .. "errors-" .. os.date("%Y-%m-%d") .. ".log", "a")
    if not file then return end
    file:write(string.format("[%s] [%s] %s\n", os.date("%Y-%m-%d %H:%M:%S"), component, message))
    if traceback and traceback:sub(1, #message) ~= message then
        file:write(traceback .. "\n")
    elseif traceback then
        local rest = traceback:match("\n(.*)$")
        if rest then file:write(rest .. "\n") end
    end
    file:write("----\n")
    file:close()
end

-- --------------------------------------------------------- event building

-- Lua tracebacks are innermost-first; Sentry wants oldest-first.
local function parseTracebackFrames(traceback)
    local frames = {}
    for line in traceback:gmatch("[^\n]+") do
        local src, lineno, where = line:match("^%s*(.-):(%d+): in (.+)$")
        if src and not src:find("^%[C%]") then
            table.insert(frames, 1, {
                filename = src:match("([^\\/]+)$") or src,
                abs_path = src,
                lineno = tonumber(lineno),
                ["function"] = where
            })
        end
    end
    if #frames > 0 then return frames end
    return nil
end

--[[
    A modified build does not report. core.integrity() compares this install
    with its release manifest: "modified" means a file at the release's
    version with different bytes, so its tracebacks describe unpublished code.
    "unverified" (a working copy) reports. Local logging is unaffected.

    Tamper evidence, not tamper-proofing. reportModified = true in errors.json
    reports anyway; the event is tagged either way. Primed from the pump, not
    an error handler, because the first pass hashes every manifest file.
]]
local integrity  -- {state, own, runtime} from core.integrity(), once

local function integrityState()
    if not integrity then
        local ok, result = pcall(function() return core.integrity and core.integrity() end)
        integrity = (ok and type(result) == "table") and result
            or {state = "unverified", own = {}, runtime = {}}
    end
    return integrity
end

--- "unverified" / "clean" / "own" / "runtime" / "own+runtime" (one Sentry tag)
local function integrityTag()
    local r = integrityState()
    if r.state ~= "modified" then return r.state end
    local parts = {}
    if #(r.own or {}) > 0 then parts[#parts + 1] = "own" end
    if #(r.runtime or {}) > 0 then parts[#parts + 1] = "runtime" end
    return table.concat(parts, "+")
end

local function gameContext()
    local tags = {
        moonloader = tostring(getMoonloaderVersion and getMoonloaderVersion() or "?"),
        branch = core.getBranchFile and core.getBranchFile() or "?",
        -- an edited build's reports are a separate population
        integrity = integrityTag()
    }
    local okAvail, avail = pcall(isSampAvailable)
    if okAvail and avail then
        local okVer, ver = pcall(getSampVersion)
        if okVer then tags.samp = tostring(ver) end
        local okName, server = pcall(sampGetCurrentServerName)   -- shown: a tag on the error report
        if okName and server then tags.server = server end
    end
    return tags
end

local function buildEvent(component, message, traceback, level)
    local event = {
        event_id = newEventId(),
        timestamp = os.date("!%Y-%m-%dT%H:%M:%S"),
        platform = "other",
        level = level or "error",
        logger = component,
        release = ("autobind@%s"):format(core.scriptVersion),
        environment = core.getBranchFile and core.getBranchFile() or "unknown",
        tags = gameContext(),
        extra = {
            uptime_seconds = math.floor(os.clock() - sessionStart),
            raw_traceback = traceback
        },
        exception = { values = { {
            type = "LuaError",
            value = message,
            stacktrace = traceback and { frames = parseTracebackFrames(traceback) } or nil
        } } }
    }
    if event.exception.values[1].stacktrace and not event.exception.values[1].stacktrace.frames then
        event.exception.values[1].stacktrace = nil
    end
    local edited = integrityState()
    if edited.state == "modified" then
        event.extra.modified_own = table.concat(edited.own or {}, ", ")
        event.extra.modified_runtime = table.concat(edited.runtime or {}, ", ")
    end
    if cfg.includeNickname then
        local ok, name = pcall(function() return _str(CurrentPlayerInfo.name) end)
        if ok and name and name ~= "" then
            event.user = { username = name }
        end
    end
    return event
end

-- ------------------------------------------------------ background worker

local function ensureWorker()
    if _G['lanes.error_reporter'] then return _G['lanes.error_reporter'] end

    local okLanes, lanesMod = pcall(require, 'lanes')
    if not okLanes then return nil end
    lanes = lanesMod
    if lanes.configure then pcall(lanes.configure) end

    local okLinda, linda = pcall(lanes.linda)
    if not okLinda then return nil end

    local reporter_gen = lanes.gen('*', {
        package = {
            path = package.path,
            cpath = package.cpath,
        },
    },
    function(linda)
        local http = require('socket.http')
        local https = require('ssl.https')
        local ltn12 = require('ltn12')
        -- a hung POST must never block the lane forever: shutdown joins it
        http.TIMEOUT = 10
        https.TIMEOUT = 10
        while true do
            local key, val = linda:receive(0.5, 'report', 'shutdown')
            if key == 'shutdown' then break end
            if key == 'report' and val then
                local request = (val.url:find("^https") and https or http).request
                local response = {}
                -- luasocket: returns (1, code, headers, status) or (nil, errmsg)
                local okReq, res, code = pcall(request, {
                    url = val.url,
                    method = "POST",
                    headers = {
                        ["Content-Type"] = "application/x-sentry-envelope",
                        ["Content-Length"] = tostring(#val.body),
                        ["X-Sentry-Auth"] = val.auth
                    },
                    source = ltn12.source.string(val.body),
                    sink = ltn12.sink.table(response)
                })
                local numCode = okReq and tonumber(code) or nil
                local errText = nil
                if not okReq then
                    errText = tostring(res)
                elseif not res then
                    errText = tostring(code) -- request-level failure (dns, tls, timeout)
                end
                linda:send('report_result', {
                    id = val.id,
                    code = numCode or -1,
                    err = errText,
                    body = table.concat(response):sub(1, 300)
                })
            end
        end
    end)

    local ok, laneOrErr = pcall(reporter_gen, linda)
    if not ok then return nil end
    _G['lanes.error_reporter'] = { lane = laneOrErr, linda = linda }
    return _G['lanes.error_reporter']
end

local function remoteReady()
    if not (cfg.enabled and dsnInfo ~= nil) then return false end
    if not cfg.reportModified and integrityState().state == "modified" then return false end
    return true
end

-- ---------------------------------------------------------------- capture

-- Never throws: it runs inside error handlers.
function captureError(err, context)
    pcall(function()
        context = type(context) == "table" and context or { component = tostring(context or "unknown") }
        local component = context.component or "unknown"
        local message = tostring(err):gsub("^%s+", ""):match("^[^\n]*") or tostring(err)
        local traceback = context.traceback

        logError(component, message, traceback)

        local key = component .. "|" .. hash(message:gsub("%d+", "#"))
        if seen[key] then
            seen[key] = seen[key] + 1
            return
        end
        seen[key] = 1

        -- One file-only line in logs\akacross.log the first time; call sites
        -- tell the player themselves.
        local okLog, logM = pcall(require, 'akacross.log')
        if okLog and logM.get then
            local logger = logM.get()
            if logger.record then
                logger.record('error', 'errors', '%s: %s (traceback in logs\\autobind\\errors-%s.log)',
                    component, message, os.date("%Y-%m-%d"))
            end
        end

        if not remoteReady() or (sentCount + #queue) >= cfg.maxPerSession then return end
        table.insert(queue, buildEvent(component, message, traceback, context.level))
        savePending()
    end)
end

-- pcall-compatible: returns ok, err (the traceback goes to the log and the
-- report). Handlers are memoized per component, since safeCall runs per frame
-- and the component set is bounded.
local handlerCache = {}
local function handlerFor(component)
    local handler = handlerCache[component]
    if not handler then
        handler = function(err)
            captureError(err, { component = component, traceback = debug.traceback(tostring(err), 2) })
            return tostring(err)
        end
        handlerCache[component] = handler
    end
    return handler
end

function safeCall(component, fn, ...)
    return xpcall(fn, handlerFor(component), ...)
end

-- lua_thread.create with a protected body: an unhandled thread error would end
-- the script. Same args and return value; wait() works (LuaJIT yields across xpcall).
-- The body holds the creating coroutine: MoonLoader unrefs through its
-- lua_State when the thread object is collected (see deps.thread).
function safeThread(component, fn, ...)
    local creator = coroutine.running()
    return lua_thread.create(function(...)
        local _ = creator
        safeCall(component, fn, ...)
    end, ...)
end

function M.wrap(component, fn)
    local function passthrough(ok, ...)
        if ok then return ... end
    end
    return function(...)
        return passthrough(safeCall(component, fn, ...))
    end
end

-- Wraps every installed samp.events handler. Call once, after all handlers
-- are assigned.
function M.wrapSampEvents()
    local ok, sampev = pcall(require, 'samp.events')
    if not ok then return end
    for name, fn in pairs(sampev) do
        if type(fn) == "function" and name:find("^on") then
            sampev[name] = M.wrap("sampev." .. name, fn)
        end
    end
end

-- ------------------------------------------------------------- crash scan

-- A hard crash appears only in moonloader.log; report the latest one once.
local function scanMoonloaderLog()
    -- tail only: the log can grow to many MB with verbose scripts
    local f = io.open(core.workingDir .. "\\moonloader.log", "r")
    if not f then return end
    local size = f:seek("end")
    f:seek("set", math.max(0, size - 262144))
    local content = f:read("*a")
    f:close()
    if not content then return end

    local lastBlock = nil
    for line in content:gmatch("[^\n]+") do
        if line:find(core.scriptName .. "%.lua") and line:lower():find("error") then
            lastBlock = (lastBlock and lastBlock .. "\n" or "") .. line
        elseif lastBlock and line:find("^%s") then
            lastBlock = lastBlock .. "\n" .. line
        end
    end
    if not lastBlock then return end

    local crashHash = hash(lastBlock:gsub("%d+", "#"))
    if crashHash == cfg.lastCrashHash then return end
    cfg.lastCrashHash = crashHash
    saveConfig()

    captureError(lastBlock:match("^[^\n]*"), {
        component = "hard-crash",
        traceback = lastBlock,
        level = "fatal"
    })
end

-- ------------------------------------------------------------------ pump

-- Called from the entry main loop; throttles itself.
function M.update()
    local now = os.clock()
    if now < nextPump then return end
    nextPump = now + 1

    integrityState() -- first tick pays for the hashing; every later one is free

    local worker = _G['lanes.error_reporter']

    -- drain results
    if worker then
        while true do
            local ok, key, val = pcall(worker.linda.receive, worker.linda, 0, 'report_result')
            if not ok or not key or not val then break end
            local event = inFlight[val.id]
            inFlight[val.id] = nil
            lastResult = { code = val.code, err = val.err, when = os.date("%H:%M:%S") }
            local detail = val.err or (val.body ~= "" and val.body) or ""
            logError("delivery", string.format("event %s -> %s%s",
                tostring(val.id):sub(1, 8),
                val.code == -1 and ("FAILED: " .. tostring(val.err)) or ("HTTP " .. val.code),
                (val.code >= 300 and detail ~= "") and (" | " .. detail) or ""))
            -- 2xx delivered, 4xx permanent: drop. Network error or 5xx: retry next session.
            if event and (val.code < 200 or val.code >= 500) then
                table.insert(queue, event)
            end
            savePending()
        end
    end

    -- send one event per tick
    if #queue > 0 and remoteReady() and sentCount < cfg.maxPerSession then
        worker = worker or ensureWorker()
        if worker then
            local event = table.remove(queue, 1)
            local eventJson = jsonEncode(event)
            local body = eventJson and buildEnvelope(event, eventJson)
            if body then
                inFlight[event.event_id] = event
                sentCount = sentCount + 1
                worker.linda:send('report', {
                    id = event.event_id,
                    url = dsnInfo.envelopeUrl,
                    auth = dsnInfo.auth,
                    body = body
                })
            end
            savePending()
        end
    end
end

function M.shutdown()
    savePending()
    local worker = _G['lanes.error_reporter']
    if worker then
        pcall(function() worker.linda:send('shutdown', true) end)
        if worker.lane and type(worker.lane.join) == "function" then
            pcall(function() worker.lane:join(2) end) -- bounded: never hang script unload on a stuck request
        end
        _G['lanes.error_reporter'] = nil
    end
end

-- ------------------------------------------------------------------ setup

function M.setEnabled(state)
    cfg.enabled = state and true or false
    saveConfig()
end

function M.getStats()
    local unique, total = 0, 0
    for _, count in pairs(seen) do
        unique = unique + 1
        total = total + count
    end
    local edited = integrityState()
    return {
        enabled = cfg.enabled,
        remote = remoteReady(),
        unique = unique,
        total = total,
        queued = #queue,
        sent = sentCount,
        lastResult = lastResult,
        integrity = edited.state,
        -- why `remote` is false with a DSN set, so /ab errors doesn't read as broken
        heldBack = edited.state == "modified" and not cfg.reportModified,
        modifiedCount = #(edited.own or {}) + #(edited.runtime or {})
    }
end

-- Queues a timestamped test event (bypasses dedup), sent on the next pump.
function M.sendTest()
    if not remoteReady() then
        if integrityState().state == "modified" and not cfg.reportModified then
            return false, "this build's code has been edited locally - reports are held back"
        end
        return false, "no DSN configured or reporting disabled"
    end
    table.insert(queue, buildEvent("test", ("test event from /%s errors test (%s)")
        :format(core.shortName, os.date("%Y-%m-%d %H:%M:%S")), nil, "info"))
    savePending()
    nextPump = 0
    return true
end

function M.init(coreModule)
    core = coreModule

    local saved = jsonDecode(readFile(configPath()))
    if saved then
        for key, value in pairs(saved) do
            if cfg[key] ~= nil then cfg[key] = value end
        end
    else
        saveConfig()
    end
    dsnInfo = parseDsn(cfg.dsn)

    math.randomseed(os.time() + math.floor(os.clock() * 1000))

    -- re-queue events that never made it out last session
    local pending = jsonDecode(readFile(pendingPath()))
    if pending then
        for _, event in ipairs(pending) do
            table.insert(queue, event)
        end
    end

    pcall(scanMoonloaderLog)
end

M.captureError = captureError
M.safeCall = safeCall
M.safeThread = safeThread

return M
