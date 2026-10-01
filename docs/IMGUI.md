# mimgui and JSON configuration

The shared UI runtime has two deliberate compatibility boundaries:

- `akacross.mimgui` selects one versioned Dear ImGui binding for the current Lua state.
- `akacross.carbJsonConfig` keeps persisted cdata settings readable across those bindings.

This is a compatibility layer, not a second UI toolkit. Existing modules continue to use the 1.72-era mimgui API while the selector can load the newer 1.92.8 bundle when it has been validated in-game.

## Why mimgui is versioned

The stock `lib/mimgui/` bundle is retained for scripts that require `mimgui` directly. Akacross modules use `require('akacross.mimgui')`, which resolves through the selector and keeps the shared overlay host, window manager, and all participating producers on one binding.

The repository carries separate 1.72 and 1.92.8 Lua bindings and DX9 DLLs because ImGui's FFI declarations, metatypes, draw-data layout, and native ABI are coupled. Mixing bindings in one Lua state can redefine types or pass an `ImDrawData` pointer to code compiled for a different layout. The loader therefore:

1. selects the version before UI modules load;
2. claims the Lua state through `akacross.mimgui.guard`;
3. rejects stock or second-version bindings after a claim;
4. makes the overlay host compare `_IMGUI_VERSION` before accepting foreign draw data.

Different MoonLoader scripts have separate Lua states and may choose different versions. Within one script, reload after changing the selector; do not switch bindings while the process is running.

The default is `1.72`, the established and currently safer runtime. The 1.92.8 path is available for compatibility work and testing, but changing the default requires in-game validation of fonts, DX9 device behavior, draw lists, and every overlay producer.

## The compatibility bridge

`lib/akacross/mimgui/compat72.lua` preserves the names and call shapes used by the existing modules. It handles renamed cimgui symbols, old `_nonUDT2` return conventions, draw-list stroke argument order, legacy texture handles, and the deferred-rendering extensions used by the shared overlay host.

Name aliases do not overwrite names already provided by the selected bundle. Stroke and image adapters intentionally replace wrappers to correct argument handling and avoid per-image texture-probe exceptions. The compatibility test suite checks the aliases and these adapters. See [the skin performance investigation](MIMGUI_SKIN_PERFORMANCE.md) for measurements and migration notes.

Use the selector before loading any shared UI module:

```lua
local imgui = require('akacross.mimgui.loader').load('1.72')
local window = require('akacross.window')
```

The global setting lives in `lib/akacross/mimgui/settings.lua`. A direct selector call is useful for isolated tests; normal modules should continue to require `akacross.mimgui` so the repository-wide choice remains consistent.

## Why carbJsonConfig is forked

Stock `lib/carbJsonConfig.lua` remains available for unrelated scripts. Akacross modules use `lib/akacross/carbJsonConfig.lua`, a small compatibility fork.

The reason is persisted ImGui values. JSON configuration stores cdata values with their full struct tag. The 1.72 binding and the 1.92.8 bundle spell the vector tags differently (`ImVec2`/`ImVec4` versus upstream `_c` forms). Without normalization, a config written under one binding can fail to load under the other and silently fall back to defaults.

The akacross fork:

- accepts both known vector-tag spellings;
- writes canonical tags so future loads are stable;
- keeps existing `config/<mod>/` paths unchanged;
- marks a table unsafe to save when its load was incomplete, preventing missing fields from overwriting good values with defaults;
- allows explicit reset or a successful reload to re-enable saving.

This protects settings such as window positions, colors, vectors, scales, and font values while the selected ImGui backend changes. It does not make arbitrary cdata ABI-compatible; only the supported vector-tag normalization is promised.

## Files and ownership

| Path | Responsibility |
| --- | --- |
| `lib/mimgui/` | Unmodified stock binding for direct `mimgui` consumers |
| `lib/akacross/mimgui/loader.lua` | Select and cache the active version |
| `lib/akacross/mimgui/guard.lua` | Prevent mixed FFI bindings in one Lua state |
| `lib/akacross/mimgui/compat72.lua` | 1.72 API names and call-shape bridge |
| `lib/akacross/mimgui/v1_72/` | Akacross 1.72 Lua/DX9 bundle |
| `lib/akacross/mimgui/v1_92_8/` | Akacross 1.92.8 Lua/DX9 bundle |
| `lib/carbJsonConfig.lua` | Stock JSON config library |
| `lib/akacross/carbJsonConfig.lua` | Cross-version config fork used by akacross modules |
| `lib/akacross/mimgui/SOURCES.json` | Source and bundle provenance metadata |

The Lua files and matching native DLLs in each versioned bundle are one release unit. Update them together; do not replace a DLL while keeping generated cdefs or Lua wrappers from another version.

## Validation

Run the host checks from the repository root:

```sh
bash ./lib/autobind/test/check.sh
luajit lib/akacross/test/mimgui_compat72_test.lua
```

The native smoke tests are `lib/akacross/test/mimgui_native_test.lua` and
`lib/akacross/test/mimgui_config_switch_test.lua`; run them with 32-bit
Windows LuaJIT/Wine. They do not initialize DirectX. The config-switch test
must run in that environment and is expected to refuse a native Linux LuaJIT.
In-game validation is still required before changing the default backend,
because only the game can exercise the actual DX9 device, fonts, input, and
cross-mod compositing path.

For release provenance and dependency manifests, see [RELEASE.md](../RELEASE.md) and the package-level [mimgui README](../lib/akacross/mimgui/README.md).
