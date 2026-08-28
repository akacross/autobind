--[[
    autobind.ui.scale - compatibility re-export.

    The implementation moved to akacross.scale so every mimgui mod scales
    through one file instead of a copy each (docs/EXTRACTION.md). This shim
    exists so autobind's ~290 `scaleM.*` call sites keep resolving unchanged;
    it is not a wrapper and adds no behaviour - `require('autobind.ui.scale')`
    and `require('akacross.scale')` return the same table.

    New code should require akacross.scale directly. This file stays until
    autobind's own call sites are migrated, and must not grow logic: anything
    added here would be invisible to every other mod.
]]

return require('akacross.scale')
