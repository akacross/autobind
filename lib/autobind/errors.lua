--[[
    autobind.errors - centralized error capture, local crash logs, and
    optional remote reporting to a Sentry-compatible API (Sentry, GlitchTip,
    or anything speaking the /api/<project>/envelope/ ingestion protocol).

    What it does:
      - safeCall/wrap route errors through one place: full traceback is
        written to logs/autobind/errors-YYYY-MM-DD.log, duplicates are
        counted (not re-reported), and - when a DSN is configured - an
        event is queued and POSTed from a background lanes worker so the
        game thread never blocks on HTTP.
      - Unsent events persist to errors_pending.json and are retried on
        the next script start (survives hard crashes and offline play).
      - On init, moonloader.log is scanned for a hard crash of this script
        (errors that escaped every handler) and reports it once.

    Config: config/autobind/errors.json
      { "enabled": true, "dsn": "", "includeNickname": false,
        "maxPerSession": 20 }
      Reporting is a no-op until a DSN is set (either in the config file
      or the DEFAULT_DSN constant below). Local logging always happens.

    Self-sufficient at load time; lanes is required lazily at runtime so
    the require-chain smoke (plain luajit, no lanes.core dll) still works
    and so akacross.downloads keeps the first lanes.configure() call.
]]

local M = { _VERSION = '0.1.3' }  -- 0.1.3: the server-name read is tagged display-only (CO-4)

-- Distribution default: set your project's public DSN here (or per-install
-- in config/autobind/errors.json). Example:
-- "https://publickey@o12345.ingest.sentry.io/67890"
local DEFAULT_DSN = ""

local core
local cfg = {
    enabled = true,
    dsn = DEFAULT_DSN,
    includeNickname = false,
    maxPerSession = 20,
    -- Hold back remote reports from a published build whose code has been
    -- edited locally. See the integrity block below for what that is worth.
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
    -- CJSON logs a moonloader "(exception) ... T_END at character 1" line
    -- for empty input even under pcall - never hand it empty/blank text
    -- (first run: the config/pending files don't exist yet)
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

-- persists queue AND in-flight events: if the lane dies or the game hard
-- crashes mid-send, the event must survive to the next session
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

-- DSN format: https://<public_key>@<host>/<project_id> (the CURRENT one on
-- Sentry's Client Keys page - not the "Deprecated DSN", which embeds a
-- secret key; protocol v7 needs only the public key). A legacy
-- public:secret DSN still parses here; the secret is simply ignored.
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
    A MODIFIED BUILD DOES NOT REPORT.

    core.integrity() compares this install against the release manifest that
    shipped with it: "modified" means a file whose version is exactly what the
    release names has different bytes, which is somebody editing code in place
    (this repo is also a game folder). A traceback from that build describes
    code that was never published - line numbers that match nothing, a stack
    through a function that does not exist upstream - so it is noise at best
    and a wrong bug report at worst. Local logging is untouched: the person
    doing the editing still gets their full traceback in logs/autobind/.

    A working copy reports "unverified" and is NOT held back: a development
    build is the author's own, and its reports are wanted.

    WHAT THIS IS AND IS NOT. It is tamper EVIDENCE - it catches a half-applied
    hand edit, a stale hand-copied library, someone patching a file and then
    reporting a bug that is not the author's. It is not tamper-proofing, and
    it cannot be: hash.lua, deps.lua, the manifest and this check are all
    plaintext Lua in the user's own folder, and anyone willing to edit core
    code is one line from deleting the gate. Set reportModified = true in
    errors.json to report anyway - the event is tagged either way, so a report
    that does arrive from an edited build says so.

    Primed from the pump rather than from an error handler: the first pass
    hashes every file in the manifest, and that belongs on an ordinary frame,
    not inside the handler for the error someone is already having. It is one
    stat per file on every launch after the first (deps caches hashes against
    size and mtime).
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

--- "unverified" / "clean" / "own" / "runtime" / "own+runtime" - one string,
--- because a Sentry tag is one string and the two scopes are different
--- arguments about a build.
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
        -- searchable in Sentry: a report from an edited build is a different
        -- population from a report about the published one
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

-- capture never throws: it runs inside error handlers, so a bug here must
-- not replace the original error.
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

        -- One line in logs\akacross.log the first time, pointing at the full
        -- traceback. File only: most call sites report their own failure to
        -- the player, and this must not say it twice.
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

-- pcall-compatible: returns ok, err-message (traceback goes to the log and
-- the remote report, not to the caller - call sites put err in chat).
-- Handlers are memoized per component: safeCall runs in per-frame paths
-- (listenToFunctions, drawElements, render), so it must not allocate a
-- fresh closure on every call. The component set is bounded (loop:*,
-- render:*, cmd:*, sampev.*, dialog:*, init:*), so the cache is too.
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

-- lua_thread.create with a protected body: an unhandled error inside a
-- MoonLoader thread otherwise terminates the whole script. Drop-in
-- compatible (same arg forwarding, returns the thread handle, works with
-- wait() - LuaJIT allows yielding across xpcall).
function safeThread(component, fn, ...)
    return lua_thread.create(function(...)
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

-- Wrap every installed samp.events handler (entry + modules) so a handler
-- error is captured instead of killing the script. Call once, after every
-- module and the entry have assigned their handlers.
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

-- A hard crash (error that escaped every handler) ends up only in
-- moonloader.log. Report the most recent one once per unique crash.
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
            -- 2xx = delivered, 4xx = permanent (bad DSN/payload) - drop both;
            -- anything else (network error, 5xx) is retried next session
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
        -- the reason `remote` is false when a DSN IS configured and reporting
        -- IS enabled, so /ab errors never reads as "silently broken"
        heldBack = edited.state == "modified" and not cfg.reportModified,
        modifiedCount = #(edited.own or {}) + #(edited.runtime or {})
    }
end

-- Queue a uniquely-tagged test event and send it on the next pump tick
-- (bypasses dedup via the timestamp in the message).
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
