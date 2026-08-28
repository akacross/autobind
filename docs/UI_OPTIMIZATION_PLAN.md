# UI / mimgui Optimization Plan

> **RESULTS (Phase E, measured after implementation - 2026-07-15):**
> All phases shipped in 1.8.32b21-b23. In-game `/ab perf` with six windows
> open simultaneously: whole UI ~ 0.5-1.2 ms/frame, 1-4 KB/frame allocated,
> 255-377 fps; largest single item is the MiniMap drawlist at 0.47-0.89 ms
> (the area deliberately left un-pooled - data confirms that call).
> Author-measured end result: minimap-only, unconnected, **300-400 fps
> before -> 700-800 fps after** (~1.5-2 ms of per-frame CPU removed).

Audit of autobind's mimgui rendering pipeline (per `autobind-planned-upgrades.json`).
Planning deliverable - no code changed yet. Findings are from static analysis of the
actual render paths; every claim carries a file:line reference. State as of 1.8.32b20.

---

## 1. Architecture Audit

**Flow per frame** (one `imgui.OnFrame` in the entry, autobind.lua:2848):

```
OnFrame prelude: escape handling, cursor state, per-window open/close edge detection
  \- for each open window in pairs(menu):
       push window chrome styles (branch per window: VehicleStorage/Wanted/generic)
       setupWindowDraggingAndSize(name)          [ui/style.lua:192]
       imgui.Begin
         customTitleBar(name, menu[name].title()) [ui/style.lua:204 - non-overlay only]
         safeCall("render:"..name, renderFunctions[name].renderMenu, unpack(parameters))
       imgui.End + pops
```

- Window registry: `menu` table (entry) - per-window cdata state, flags, `title()` closures,
  `conditions()` gates. Render dispatch: `renderFunctions` (entry:2834) -> renderers in
  ui/menus.lua (tabs of the Settings window route through `topMenuButtons[n].render`).
- Widget helpers: `imgui_funcs` (akacross lib: CustomButton/CustomTooltip/TextColoredRGB/
  calculateWindowSize), `ui/widgets.lua` (font-menu rows, icons), `ui/style.lua` (chrome).
- Overlays (Wanted, VehicleStorage, FastMap, MiniMap) render on the same path with
  overlay flags; FastMap/MiniMap draw through fastmap.lua drawlist passes.
- Outside imgui but per-frame: hud.lua `drawElements` (renderFontDrawText HUD),
  onD3DPresent. Both already safeCall-protected.

**Structural observations**
- Good: push/pop balance verified across all renderers (b16 audit); render functions are
  already per-window and per-tab; sideMenuButtons icons precomputed at load (entry:2659+);
  static ImVec2/ImVec4 constants hoisted at entry load (entry:2620-2645); tooltips only
  evaluate their body when hovered (imgui_funcs.lua:177).
- Bad: text rendering funnels through one expensive helper (below); several windows rebuild
  their data model every frame; `menus.lua`/`widgets.lua` use the **global** `imgui`
  (style.lua localizes it - the two biggest UI files don't).

---

## 2. Performance Findings (ranked, highest impact first)

**F1 - `imgui_funcs.TextColoredRGB` is the systemic hot path.** (imgui_funcs.lua:82-158)
Called for every colored label and by every `CustomTooltip` (65 uses in menus.lua alone,
plus titlebars). Per call, per frame: one closure allocation (`designText`, :87), a `gsub`
over the text (:105) even when no color codes exist, `find`/`sub` loop allocations, a fresh
`ImVec4` per color token (:144), and - worst - `sampGetChatDisplayMode()` (a native call)
inside `designText` per text SEGMENT (:89); in chat display mode 2 every segment is drawn
5x with 4 `ImVec2` allocations for the outline (:91-98). Most rendered strings are
identical frame-to-frame, so nearly all of this work is redundant.

**F2 - global lookups in the hottest files.** menus.lua (1240 lines, all renderers) and
widgets.lua resolve `imgui`, `imgui_funcs`, `string.format`, `_str`, `getImGuiFontIcon`,
config tables etc. as globals on every use; only style.lua does `local imgui =
require('mimgui')` (style.lua:10). Hundreds of GGET hash lookups per frame; also blocks
some LuaJIT trace optimizations.

**F3 - per-frame data-model rebuilds while a window is open:**
- Skins window: rebuilds `skinList` (+`tonumber` each id), sorts it, `table.concat`s and
  `copy()`s into cdata **every frame** (menus.lua:781-790); Names window repeats the
  pattern (menus.lua:886-890).
- Wanted overlay: rebuilds `textLines` via `formatWantedString` per suspect (allocs +
  `sampGetPlayerPing` native call each) and runs `calculateWindowSize` - a `gsub` +
  `CalcTextSize` per line - every frame (entry:2852-2869, imgui_funcs.lua:60-80).
- Guard tab: rebuilds `factionColors` + formats + concat per frame (menus.lua:154-160).
- VehicleStorage window title: `pairs` scan over the vehicle table per frame (entry:~1330).
- HUD elements (non-imgui but per-frame): `string.format` x2-3 + `removeHexBrackets` gsub
  + `renderGetFontDrawTextLength` per element per frame (hud.lua:120-139) for text that
  changes at most once per second (integer countdowns).

**F4 - window chrome per window per frame** (style.lua:204-228): `"##titlebar_"..label`
concat, `ImVec2` alloc, `string.format("%s", getImGuiFontIcon("WINDOW_CLOSE"))` (a
constant), plus `menu[name].title()` closure -> `titleBar()` format (entry:1228) for
titles that are static.

**F5 - `createFontMenuElement`** (widgets.lua:19+, one call per HUD element row in the
elements tab): `alignments` table constructed per row per frame (:41), `_str(element.align)`
x2 (u8 conversion + ffi.string alloc), `string.format`/concat widget ids per row (:38,:43).

**F6 - `getImGuiFontIcon`** (widgets.lua:15): `"ICON_FA_"..icon` concat + table lookup per
call. Cheap individually (interned), but called from render paths; a memo table makes it free.

**F7 - minor**: update-window strings reformat per frame while open (menus.lua:530-640,
rarely open, includes the commits-URL format added in b14); `calcTextSize` gsub per call
(imgui_funcs.lua:60); fastmap per-frame `ImVec2` temporaries (deliberately deferred -
LuaJIT allocation sinking likely elides them; do not touch without profiling proof).

**Functional bug found during audit** (fix regardless): menus.lua:145+147 -
`AutoVest.guardFeatures and "Enabled" or "Disabled"` tests the **cdata object** (always
truthy) instead of `[0]`: both checkbox labels permanently read "Enabled".

---

## 3. Optimization Plan (step-by-step)

**Phase A - measure first (no behavior change)**
1. `/ab perf` toggle: wraps the dispatcher's per-window `renderMenu` call (entry:2879,
   already isolated) with `os.clock()` deltas; tracks `collectgarbage("count")` delta per
   frame; overlays ms/window + KB/frame + FPS. This is the baseline every later step is
   judged against (per the plan's "no premature optimization" rule).

**Phase B - systemic, low risk**
2. F2: localize hot globals at the top of menus.lua, widgets.lua, style.lua (already done),
   hud.lua, and locals inside the entry OnFrame (`local imgui = imgui` pattern at module
   top; mechanical, no behavior change).
3. F1: rewrite `TextColoredRGB`:
   - fast path: `if not text:find('{', 1, true)` -> single `TextColored` with default color;
   - hoist `designText` to file scope (pass cursor pos);
   - read `sampGetChatDisplayMode()` **once per frame** (frame-stamped cache);
   - segment cache: `parsed[text] = {{str,ImVec4}, ...}` keyed by the exact input string
     (correct by construction; bounded LRU ~256 entries, cleared on style change);
   - scratch ImVec2 pool for the outline path.
4. F6: icon memo table in widgets.lua.

**Phase C - dirty-flag the per-frame rebuilds (F3)**
5. Skins/Names lists: rebuild only when `AutoVest.skins/names` change (set a dirty flag at
   the 6 mutation sites: add/remove/clear/fetch callbacks) - cache sorted list + concat.
6. Wanted overlay: rebuild `textLines`+size at most 4x/s (timer) or when `Wanted.List`
   version counter bumps; ping display still updates at 4 Hz (imperceptible).
7. Guard tab factionColors: rebuild on `updateFaction` calls only (version counter).
8. VehicleStorage title + Charges title: cache string, dirty on vehicle table mutation
   (populate/spawn handlers) / charge updates.
9. HUD `drawElements`: cache per-element formatted string + measured width; recompute on a
   250 ms timer (all displayed values are integer seconds/IDs) or value-hash change.
   **Done in hud 0.2.1 (the timer) and finished in 0.3.0**, which removed the rest of the
   per-frame work this item only half-covered: the alignment factor (an `_str` u8
   conversion plus an ffi.string allocation per element per frame), the `pairs` walk over
   the config table, and the two native key polls `dragElements` ran PER ELEMENT. The
   value-hash half landed too - the width is re-measured only when the string actually
   changes, so a steady countdown costs one `string.format` per second and nothing else.
   Fonts moved to `akacross.render`, which also closes the D3D font leak the settings menu
   had (one per keystroke in the font box); see
   [API.md](API.md#akacrossrender-requireakacrossrender).

**Phase D - chrome + rows (F4, F5)**
10. Precompute per-window: titlebar child id, close-button label (constant), static titles;
    dynamic titles (VehicleStorage) go through the Phase C caches. Scratch ImVec2 reuse in
    customTitleBar/setupWindowDraggingAndSize.
11. `createFontMenuElement`: hoist `alignments`/flag tables to file scope; precompute per
    element-name id strings (`title.."_toggle"` etc.) in a memo keyed by title.

**Phase E - re-measure + document**
12. `/ab perf` before/after table into CHANGELOG; drop any change that did not measure.

**Estimated impact** (Settings window open, mode-2 chat): Phase B is the bulk - F1 alone
removes hundreds of allocations + dozens of native calls per frame; expect the largest FPS
delta there. Phase C mainly kills GC churn spikes (sorts/concats) and the Wanted overlay's
steady drain. Phases D/E are polish. Honest caveat: absolute FPS numbers can't be promised
from static analysis; that is what Phase A exists for.

---

## 4. Refactoring Plan

- Extract a `ui/text.lua` (or extend widgets.lua) owning TextColoredRGB + caches - one
  home for the text pipeline instead of a lib function with hidden costs. Keep the
  `imgui_funcs.TextColoredRGB` name as a thin alias (backwards compatible).
- Introduce `uiCache` helper: `uiCache.text(key, builderFn)` + `uiCache.dirty(key)` -
  one idiom for every Phase C site instead of five ad-hoc flags.
- Move the Wanted textLines building out of the entry OnFrame into wanted.lua (it is
  business logic living inside the render dispatcher; wanted.lua already owns formatting).
- Naming: render functions are consistent (`renderX`); keep. No module moves required.
- Non-goals: no widget-count reduction, no BeginChild restructuring, no clipper adoption
  yet - current lists are small (skins grid uses an atlas image, not per-item widgets);
  ImGuiListClipper only if a future list measurably hurts.

## 5. Risk Assessment

- **Segment cache staleness (F1)**: keyed by exact string -> cannot render stale text; the
  only real risk is unbounded growth from high-cardinality dynamic strings (timers in
  tooltips) -> bounded LRU + eviction, and the fast path skips caching plain strings.
- **Dirty-flag misses (Phase C)**: a missed mutation site = stale UI until next dirty.
  Mitigation: version counters incremented in the data-owning module (single choke point:
  e.g. wanted.lua already funnels all list mutations through update/remove helpers).
- **Chat-mode-2 outline**: caching display mode per frame changes nothing user-visible
  (mode can't change mid-frame).
- **HUD 250 ms refresh**: countdown text updates 4x/s instead of 60x/s - values are whole
  seconds; imperceptible, but flag it in the changelog.
- **Wine**: no new native surface at all (pure Lua changes) - no compatibility risk.
- **Rollback**: each phase is an independent commit on beta; channel system keeps main safe.

## 6. Validation Checklist (after every phase)

- [ ] `luajit -e "assert(loadfile(...))"` on every touched file
- [ ] full require-chain smoke + channel/downloads/thread smokes (scratchpad suite)
- [ ] GGET forward audit (no entry-local captures)
- [ ] imgui push/pop balance analyzer re-run on touched renderers
- [ ] in-game: open every window (Settings all tabs, Skins, Names, Charges, ATM, Wanted,
      VehicleStorage, FastMap, MiniMap, update window, keybind editor, font menu) - visual
      parity + no errors in `/ab errors`
- [ ] `/ab perf` numbers recorded before/after; change reverted if no measurable gain
- [ ] chat display mode 2 outline text still renders correctly (F1 touch)
- [ ] skins/names add/remove/fetch/clear immediately refresh their lists (Phase C)

## 7. Implementation Priority (ROI order)

1. Phase A `/ab perf` instrumentation (prerequisite for honesty)
2. F1 TextColoredRGB rewrite (biggest single win, contained in one function)
3. F2 global localization (mechanical, zero risk, everywhere)
4. Menus label bug fix (`guardFeatures[0]`) - correctness, free
5. F3 skins/names dirty-flag caches (GC spikes while those windows open)
6. F3 Wanted overlay 4 Hz rebuild (steady overlay cost - overlay is on by default for lawyers)
7. F3 HUD element text cache (always-on cost, non-imgui)
8. F4 chrome precompute + F6 icon memo
9. F5 font-menu row hoists (elements tab only)
10. F7 leftovers only if `/ab perf` still shows them
