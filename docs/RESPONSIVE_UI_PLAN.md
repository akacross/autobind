# Responsive / Resolution-Aware UI Plan

> Deliverable tracker for `autobind-planned-upgrades-ui.json` - make the mimgui
> UI resolution-independent while preserving the existing visual design.
> Status is per-phase below; Phase 0-1 shipped first, the inline sweep follows.

---

## 1. Design decisions (the "why")

**Anchor at the design resolution.** Every hardcoded pixel constant in the code
was tuned at **1920x1080** (Settings 588x410, fonts 8-18, etc.). The scale factor
is therefore **exactly 1.0 at 1920x1080**, so at that resolution the UI is
pixel-for-pixel identical to the pre-scaling build. This is the safety anchor:
the change is a no-op for anyone at 1080p and only alters behaviour where the UI
was already wrong (tiny at 4K, oversized on 1024x768).

**Uniform zoom, not coordinate math.** The plan's "do not simply multiply
coordinates" applies to *screen positions* - those must stay **relative**
(windows already center via `screenRes.x/2`, HUD elements via `screenRes/2+off`).
Everything that is a *size* - window sizes, child regions, padding, spacing,
font sizes, widget widths, column widths, icon sizes, title-bar chrome - scales
**uniformly by one factor** so proportions are preserved at every resolution.

**Grow-only + fit clamp.** Factor is clamped to `[1.0, 3.0]`:
- The 1080p design is compact and already fits smaller screens, so we never
  shrink below 1.0 (which would produce unreadable sub-8px fonts on 1024x768).
- Every window size is additionally clamped to <=95% of the screen
  (`scale.clampToScreen`) so nothing can render off-screen or overflow.
- `factor = clamp(min(w/1920, h/1080) * userMult, 1.0, 3.0)` - `min` of the two
  axes keeps ultrawide (32:9/21:9) from over-widening; the binding axis wins.

**DPI is deferred, not ignored.** `mimgui.GetDpiScale()` needs the renderer
(only valid after `OnInitialize`) and is ~1.0 for essentially all SA-MP setups.
Resolution captures ~all real-world variance and is available at load, so the
whole constant set scales consistently from one early value. DPI composition
(`finalScale = resolution x dpi`) is Phase 3, reconciled with mimgui's mode-3
`ScaleAllSizes` to avoid double-application.

**No per-frame allocation.** Per the UI optimization plan, render paths must not
allocate. `scale.f/i` are scalar (allocation-free, safe in renderers);
`scale.v2/size/spacing/padding` allocate an `ImVec2` and are for **load-time
constants and rebuilds only**. All existing file-scope constant vectors stay
file-scope; they are just computed *through* the scaler at definition.

---

## 2. The framework - `lib/autobind/ui/scale.lua`

Centralized `UIScale` manager. Leaf module (requires only `mimgui`), so it can be
required before every other autobind module without a cycle.

API:
- `scale.get()` -> current factor (lazy-computed, cached).
- `scale.f(v)` / `scale.i(v)` -> scaled float / scaled-and-rounded int (no alloc).
- `scale.v2(x,y)` -> **new** `ImVec2(x*s, y*s)` (load/rebuild only).
- Semantic aliases (intent, same math): `size`, `spacing`, `padding`, `pos`,
  `font`, `icon`, `width`.
- `scale.clampToScreen(vec, frac=0.95)` -> clamp a size vector to the screen.
- `scale.recompute(mult?)` -> recompute after a resolution change / slider move;
  bumps `scale.version()` for cache-busting.
- Tunables at the top of the file: `REF_W/REF_H`, `MIN_SCALE/MAX_SCALE`.

---

## 3. Phases

**Phase 0 - framework + doc.** `ui/scale.lua`, this document. [x]

**Phase 1 - global chrome (primary UI).** [x]
- Font atlas sizes (`fontData`) scaled at definition -> readable at 4K.
- `apply_custom_style` pixel constants (padding/spacing/scrollbar/grab/indent).
- Default window sizes scaled + `clampToScreen`; per-window `titlebarHeight`.
- Title-bar chrome (`titleTextPos`, `titleCloseBtnSize`, `titleChildSize`,
  `cursorMenuPos`) and the main-menu / Settings-pages / Confirm-window layout
  constants (`child_size*`, `mainButton*`, `confirm*`).

**Phase 2 - per-window inner panels (inline sweep).** [x] (maps deferred -> 2b)
Scaled the remaining file-scope constants (Skins grid, Names, Charges, Keybinds
editor, Wanted preview, ATM, font-menu columns/padding, locker buttons) and the
inline `SetCursorPos`/`PushItemWidth`/`SameLine`/`SetColumnWidth` literals in
`ui/menus.lua`, `ui/widgets.lua`, `wanted.lua`, `keybinds.lua`, `lockers.lua`.
Rule applied: scalar contexts use `scaleM.f()` (non-allocating, safe per-frame);
vector `SetCursorPos(vec)` already routed through the scaled hoisted constants;
counts/char-buffers/icons and texture-space values (`baseSize`) left as-is.
`scaleM` is top-required in each module (leaf -> no cycle) except the render-path
lazy binders already present. Grow-only factor keeps any partial coverage benign
(extra margin, never overlap).

**Phase 2b - FastMap / MiniMap overlays.** [x]
Confirmed the map overlays have **no fixed-pixel UI chrome** - the entire map is
a custom drawlist keyed off `baseSize` (256px tiles, texture-space) and the user
`zoom`/`IconScale`, so marker/tile geometry must NOT take the UI factor. The
only screen-space fixed sizes were the window sizes: `MiniMap` (350x350, was
tiny at 4K) is now in the scaled-window set, and `FastMap`'s screenRes-margin
(380) scales. `mapData.childSize` references the window size, so a larger
MiniMap simply shows a larger map region - validated at 1x and 2x (no drawlist
error, "Fast Map initialized").

**Phase 3 - DPI + user control.** [x]
- `scaleM` gained `dpi` + `userMult`, composed as `clamp(auto-userMult-dpi)`.
  `auto` stays grow-only `[1,3]`; the final factor is bounded `[0.5,3]` so the
  slider can also shrink the UI.
- OS DPI folded in at `OnInitialize` via `mimgui.GetDpiScale()`; `mimgui`'s own
  DPI scaling is disabled (`SetDpiScalingMode(0)`) so it can't double-apply.
  Fonts bake at resolution-userMult and DPI rides on `FontGlobalScale` (no atlas
  rebuild); constants get DPI through the rebuild that `setDpi` fires.
- **Live rebuild**: `scaleM.onRebuild` callbacks re-derive the scaled constants
  from base literals - `buildWindowSizes()` (captures each window's original
  size once -> never compounds) and `rebuildScaledConstants()` (all inner-panel
  constants; `topMenuButtonsPadding` mutated in place as it's held by reference).
- **Settings -> AutoBind -> "UI Scale" slider** (`Settings.uiScale`, persisted).
  Applied at load before the atlas bakes. At runtime the slider **stages** the
  value (dirty flag) and an **Apply** button commits it - one rebuild on Apply
  instead of one per drag frame - via `recompute` + `FontGlobalScale` + style
  re-apply. Unit-tested (factor/DPI/clamp/rebuild-firing) and verified under
  moondev (live sweep 1.5/2.0/0.7/1.0 with no compounding; Apply chat path).

**Phase 4 - matrix validation + robustness.** [x]
- **Matrix**: `moondev/tests/selftest.sh` boots autobind at every resolution in
  the testing_matrix (4:3, 16:9, 16:10, 21:9, 32:9 - 1024x768 -> 4K) and asserts
  per resolution the resolved grow-only factor (1.000 <=1080p, 1.333 at 1440p/
  ultrawide, 2.000 at 4K), **no errors**, and a **fit audit** - no default
  window exceeds 95% of the screen (nothing off-screen).
- **#1 Window-position clamp + reset.** Window positions are absolute px
  persisted across sessions, so one saved at a larger resolution (or a window
  scaled up) could strand a window off-screen with its titlebar unreachable.
  `clampWindowPositions()` clamps every window's (scaled) rect fully on-screen -
  at load, and as a rebuild callback so it re-runs on every UI-scale / resolution
  change (reuses the drag-clamp box math). A "Reset Windows" button recenters the
  openable menu windows (overlays keep their user-set HUD position).
- **#2 Live resolution change.** A 1 Hz `lua_thread` poll compares
  `getScreenResolution()` to `screenRes`; on a change it updates `screenRes`,
  `recompute`s (rebuilds sizes/constants + reclamps positions) and resyncs
  fonts/style - resolution-independent at runtime, not only at load.
- **#3 Font readability floor.** `scale.font` never bakes a glyph below
  `MIN_FONT_PX` (8px). Only bites below a 1.0x factor (a sub-1 user scale on a
  small screen); a no-op at the common factor >= 1.0.

All three unit-tested (`scale.font` floor) and/or covered by dedicated moondev
regressions (`autobind_clamp_res.lua`: off-screen clamp + a faked 1920->4K change
-> factor 2.0). Runs green.

**#4 Crisp live re-scale - SHIPPED (in-game DX9 validated).** On Apply /
resolution change the font atlas is re-baked at the new factor (crisp glyphs
instead of `FontGlobalScale`-upsampling). Two hard-won requirements, both found
via in-game DX9 crashes (moondev's GL3 masked them):
1. **Render thread only.** `CreateFontsTexture` is D3D device work; running it
   from a `lua_thread` crashes. So the slider/resolution-poll only set a
   `uiScaleDirty` flag; `commitUIScale` runs from the `OnFrame` before-frame hook
   (render thread, before `NewFrame`).
2. **Release before re-create.** `InvalidateFontsTexture()` must free the old D3D
   font texture *before* `CreateFontsTexture()` rebuilds it, or DX9 faults -
   startup works only because no texture exists yet.
All-or-nothing under `pcall`; on any failure it latches `fontRebuildDisabled` and
falls back to the soft `FontGlobalScale` delta. In-game log confirmed: at 1.5x,
`baked=1.51, FGS=1.000` and holds - crisp, no crash, no double-scale. (The
earlier "FGS reverts" was a self-inflicted double-write, not a backend quirk.)

**FastMap / MiniMap (this pass).** MiniMap size = a persisted base
(`FastMap.MiniMapSize`, slider-editable, range 100-1000) x UI factor, applied
live and no longer fighting `buildWindowSizes`. FastMap fills the whole screen
minus a configurable `FastMap.EdgePadding` (recomputed on resolution change).
The two map windows now have **separate, editable border-frame colors**
(`FastMap.BorderColor` / `FastMap.MiniMapBorderColor`, edited in the Fast Map
tab's Colors section). Scale ceiling raised 3.0 -> 5.0 (`AUTO_MAX`/`ABS_MAX` +
the UI-scale slider) for large displays; the font atlas grows with it (~8K
texels near the top). FastMap is exempt from the moondev fit-audit (fills by
design).

Deliberately a *boot* smoke, not a force-open one: force-opening every window in
moondev's mocked/dataless state can trip a **pre-existing** imgui Begin/End
imbalance in a data-dependent renderer (intermittent, `pairs()`-order dependent;
unrelated to scaling - no `Begin/End` call was touched). In-game those windows
are `conditions()`-gated on their data, so it is likely unreachable normally;
flagged for awareness.

**Still requires an in-game pass** (not possible headless): the slider at the
player's real resolution, a genuine high-DPI display, and the map overlays at
1440p/4K.

---

## 4. Testing matrix (from the plan)

Resolutions: 1024x768, 1280x720, 1366x768, 1600x900, 1920x1080, 2560x1440,
3440x1440, 3840x2160. Aspects: 4:3, 16:10, 16:9, 21:9, 32:9.

Verify: no overlapping controls, no clipped text/icons, consistent spacing &
alignment, no excessive whitespace, nothing off-screen, scrollbars behave.

**Cannot be validated on this dev host** (Linux, no SA-MP). Each phase is
verified by (a) `luajit` load/syntax on every touched file, (b) the scale=1.0
identity argument, and (c) required in-game passes across the matrix.

---

## 5. Risks / rollback

- **Missed inline literal (Phase 2):** at scale!=1 a sub-panel gets slightly wrong
  margins. Grow-only => extra whitespace, never overlap; non-1080p users are
  already on a broken UI, so it is a strict improvement, not a regression.
- **mimgui double-scale (Phase 3 only):** mode-3 `ScaleAllSizes(dpi)` runs once
  post-init; with `dpi=1.0` (~everyone) it is a no-op. Reconcile before folding
  DPI in.
- **Runtime `apply_custom_style` re-apply** (color change) already dropped
  mimgui's init-time DPI scale pre-change; our version re-applies the resolution
  factor itself, so it is equal-or-better.
- **Rollback:** the factor is one function; forcing `MIN_SCALE=MAX_SCALE=1.0`
  (or `recompute` returning 1.0) reverts the entire UI to the 1080p design.
