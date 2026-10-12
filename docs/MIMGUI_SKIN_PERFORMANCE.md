# Skin images on mimgui 1.92.8

The confirmed CPU/allocation regression is the Lua texture compatibility
wrapper in the installed 1.92.8 bundle. The shared `compat72.lua` now bypasses
that wrapper for `Image` and `ImageWithBg`, using the real by-value C ABI.
The native DLL, texture asset and grid layout are unchanged. The local selector
was set to 1.72 when the investigation began; it is now set to 1.92.8 for the fix.

**GTA FPS and live DX9 upload/buffer events have not been measured here.** The
measurements below use the installed Windows DLLs in a standalone LuaJIT
process under Wine, without a D3D device. They establish the wrapper regression
and its fix; they are not a claim that the entire in-game frame is now faster
than 1.72. In-game acceptance remains outstanding.

## Evidence

`lib/autobind/ui/menus.lua:drawSkinImage` calls `imgui.Image` with an opaque
`IDirect3DTexture9*`, a reusable size vector, and two reusable UV vectors.
The generated bundle follows this path:

```text
Image -> _coerce_tex -> _is_tex_ref -> pcall(function() return tex[0] end)
                    -> TextureRefFrom -> _is_tex_ref -> the same pcall
                                      -> two casts + ffi.new(ImTextureRef)
```

An opaque DX9 pointer cannot be indexed this way. Both probes throw and catch
an error. They also construct closures. The resulting cost scales with the
number of submitted images, even with all GPU work removed. The previous
compatibility adapter fixed draw-list `AddImage`/`AddImageQuad`, but the skin
window uses the separate `Image` widget and therefore missed that fix.

Measured on an i7-11700K, 32-bit Windows LuaJIT 2.1.1788856981 under Wine, with
JIT enabled, a 1920x1080 display, 50x80 image cells, and 32 columns. Each row
below is the median of three separate processes. Each process warms up 100
frames per case, samples heap growth over 300 frames with GC paused, then
times 300 frames with GC enabled using QueryPerformanceCounter. Error probes
are counted in a separate untimed frame. Images use the skin grid's usual
omitted tint/border arguments. Full results, including equivalent `Dummy`
layouts with images disabled, are in [the CSV](benchmarks/mimgui_skin_images.csv).

| Images | 1.72 ms/frame | 1.92.8 before ms/frame | 1.92.8 fixed ms/frame | Before Lua bytes/frame | Fixed Lua bytes/frame | Before failed probes/frame |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 0 | 0.005024 | 0.003982 | 0.004070 | 88 | 88 | 0 |
| 1 | 0.005635 | 0.031801 | 0.004240 | 236.35 | 89.05 | 2 |
| 32 | 0.023431 | 0.781768 | 0.014274 | 4,824.35 | 88 | 64 |
| 128 | 0.080611 | 3.156363 | 0.043708 | 19,032.56 | 88 | 256 |
| 312 | 0.184277 | 7.721202 | 0.103586 | 46,264.56 | 88 | 624 |

All fixed cases have zero failed probes. The 88-byte floor includes the
harness's emulation of font-texture acknowledgements and is also present
with images disabled. The small one-image excess is warm-up/JIT noise; there
is no longer a linear allocation cost. For reference, 1.72 allocates 14,992
bytes/frame for 312 images in this test, largely from omitted color defaults.
These Lua heap measurements do not count the native heap or VRAM.

Before and after the fix, 312 images produce **2 draw commands, 1,348 vertices,
and 2,058 indices** on 1.92.8. The native preflight compares vertex/index
buffers and texture IDs with the original wrapper. Untinted output is
identical. It also checks numeric/64-bit handles, reference values, arrays,
pointers, and mutation of a reference between frames.

There was an additional migration defect: generated `Image` accepts only
four arguments and silently ignores the skin selection tint. The adapter
now sends that tint through `igImageWithBg`. Tests verify all four native
image vertices receive the requested color, restoring 1.72's dimmed/hovered
skins. No atlas coordinates, dimensions, spacing, selection borders, or
clipping rules changed.

## Other hypotheses

| Suspected cost | Finding |
| --- | --- |
| Repeated skin texture upload | `akacross.textures:want` queues only unloaded textures. The existing handle is reused. Raw external IDs have `_TexData = nil`; wrapping them does not register an `ImTextureData` upload. No DX9 upload trace was collected. |
| Texture-reference construction | Confirmed: two failed probes plus temporary closures/cdata per image. Replaced with typed checks and a private scratch value, with a one-handle cache to avoid repeat pointer casts. C copies the value; it does not retain the scratch address. |
| UV/vector/table creation | Size/UV vectors are already reused. `computeAtlasRect` still creates a small Lua table per visible cell, equally on both versions; it was not changed in this fix. |
| Dynamic fonts | The CPU benchmark emulates successful font-texture acknowledgements. It does not prove the live renderer stays at `OK`. New diagnostics expose pending and post-presentation texture states. |
| Missing clipper | The loop visits all skin slots, but calls `IsRectVisible` before drawing images. Invisible images are already skipped. A row clipper could reduce layout calls on both versions but is unnecessary to remove this regression. |
| Draw-list or DX9 buffer growth | Identical draw counts before/after; benchmark buffers warmed before sampling. Native DX9 source grows buffers only when absent/too small. Actual in-game buffer recreation remains unmeasured. |

The [1.92.8 DX9 backend](https://github.com/ocornut/imgui/blob/v1.92.8/backends/imgui_impl_dx9.cpp)
processes non-OK texture statuses, sets successful creates/updates to `OK`,
and checks vertex/index capacities before creating buffers. This source
audit is consistent with the CPU-only diagnosis, not a measurement of the
installed DLL's driver interactions. Bundle provenance remains in
[`SOURCES.json`](../lib/akacross/mimgui/SOURCES.json).

## Reproduce and finish the in-game comparison

From `moonloader/`, using 32-bit **Windows** LuaJIT in separate processes:

```text
luajit.exe lib/akacross/test/mimgui_image_bench.lua 1.72 bundle
luajit.exe lib/akacross/test/mimgui_image_bench.lua 1.92.8 bundle
luajit.exe lib/akacross/test/mimgui_image_bench.lua 1.92.8 fixed
```

`bundle` deliberately omits the shared adapter to reproduce the original
image wrapper; it does not modify settings. Zero images is an empty benchmark
window, not a measurement of closing the actual Skins window. Fake texture
handles are never submitted to a renderer. Timing reciprocal is deliberately
not reported as FPS.

For the game, reload the affected scripts (including the overlay host) to pick
up the 1.92.8 selector and fix, and use the existing `/ab perf` toggle. At the same resolution,
camera, UI scale, tab and scroll position, let each case settle for several
seconds, then run `/ab perf report`:

1. Skins closed.
2. Skins open with `/ab perf images 0`.
3. `/ab perf images 1`.
4. `/ab perf images 32`, then `/ab perf images all`.
5. Scroll through the grid and return to the same position; close it again.

The limit affects only skin images while profiling is enabled; suppressed
images use `Dummy` to preserve item bounds and selection layout. Restore
`images all` and toggle profiling off afterward. Reports go to chat and
`moonloader.log` with a `[skinperf]` prefix. Historical 1.72 and unpatched
1.92.8 in-game captures are still needed for an actual FPS comparison.

Reports include backend wall-clock frame time/FPS, UI/Skins submission time,
signed Lua heap delta, GC-drop samples, image count, completed-frame draw
commands/vertices/indices and draw-list capacities. Texture status counts
are sampled before `Render` and before the next `NewFrame` (after the prior
presentation). They are snapshots, not a complete event trace. Stable text
should settle to `OK`; persistent pending states merit a DX9-level capture.
Draw-list capacities are not the DX9 vertex/index buffer capacities, and
draw commands are not measured GPU draw calls.

The previous `/ab perf` heap reading sampled from the end of one UI callback
to the start of the next, excluding the UI submission under investigation.
It now spans the callback. With the collector running, signed heap delta
still means net heap change, not total allocation volume; only the bounded
standalone benchmark pauses GC. The game profiler never stops GC.

The perf window also registers through `windowM.addContent` at the passive
overlay layer. Without this registration, the compositor discarded its frame
whenever all menus were closed: metrics and draw commands existed, but the
overlay never reached the renderer. The supplied game log showed this case
with two draw commands and a font texture remaining at `WantUpdates`. Pending
statuses in a discarded frame alone do not establish a texture-upload defect.
The compositor regression test covers enabling/disabling perf with menus
closed and local rendering when the host refuses the frame.

## Migration notes

- Use `require('akacross.mimgui')` so the loader applies the adapter. Direct
  imports of the vendored bundle retain its original wrappers.
- `Image`/`ImageWithBg` accept raw handles and live `ImTextureRef` values,
  pointers or one-element arrays. Do not convert a dynamic font reference to
  a permanently cached numeric ID; its texture can change.
- The adapter caches default UV/color vectors. Reuse explicit UV and size
  vectors as the skin grid already does. Keep texture creation/release outside
  drawing and replace any caller-owned cached reference when its texture changes.
- `Image` supports the old fifth tint argument. `ImageWithBg` takes background
  first, then tint. An omitted `Image` border keeps 1.92's style-controlled
  border; an explicit sixth border argument follows the native obsolete
  overload. The default skin style has no image border.
- This patch does not replace `ImageButton` or every other image API. For the
  new `ImageButton`, use a string ID and prepare a stable reference once with
  `TextureRefFrom(handle)`; do not do that conversion inside every draw call.
  The legacy `ImageButton` overload still has its own conversion overhead.
- Versioned generated bindings and their DLLs remain untouched and matched.

Validation: native buffer/tint/texture-ID checks pass; the new profiler tests
pass for both draw-data layouts. The compatibility suite reports 302 passed
and 11 failures in existing `hitinformer` font-field accesses. Running the
original HEAD adapter and original tests reproduces those same 11 failures
(272 passed). Autobind's syntax, globals, exports, release-manifest and other
host tests passed; its aggregate check remains red for that existing audit.
