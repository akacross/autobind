--[[
    autobind.errors - autobind's side of akacross.errors (lib/akacross/errors.lua),
    the runtime's error capture and opt-in reporting to akacross.com.

    Kept so existing callers keep working: errors.init(core), update, shutdown,
    wrap, wrapSampEvents, getStats, sendTest, setEnabled, command, and the
    safeCall / captureError / safeThread globals. config/autobind/errors.json
    keeps the legacy Sentry DSN (used only when set) and the crash-scan marker;
    whether a player reports at all is config/akacross/errors.json, shared by
    every mod.
]]

local shared = require('akacross.errors')

local M = { _VERSION = '0.3.0' }

function M.init(core)
    shared.init{
        mod = 'autobind',
        version = core.scriptVersion,
        branch = core.getBranchFile,
        scriptName = core.scriptName,
        shortName = core.shortName,
        workingDir = core.workingDir,
        settingsDir = core.Paths.settings,
        logsDir = core.Paths.logsDir,
        integrity = core.integrity,
        legacyClient = 'autobind-lua',
    }
    return M
end

function M.update() return shared.update() end
function M.shutdown() return shared.shutdown() end
function M.wrap(component, fn) return shared.wrap(component, fn) end
function M.wrapSampEvents() return shared.wrapSampEvents() end
function M.getStats() return shared.getStats() end
function M.sendTest() return shared.sendTest() end
function M.setEnabled(state) return shared.setEnabled(state) end
function M.setReporting(on) return shared.setReporting(on) end
function M.isReporting() return shared.isReporting() end
function M.command(params, say, prefix) return shared.command(params, say, prefix) end

-- The globals autobind's files call, defined at load as 0.2.0 did.
function captureError(err, context) return shared.captureError(err, context) end
function safeCall(component, fn, ...) return shared.safeCall(component, fn, ...) end
function safeThread(component, fn, ...) return shared.safeThread(component, fn, ...) end

M.captureError = captureError
M.safeCall = safeCall
M.safeThread = safeThread

return M
