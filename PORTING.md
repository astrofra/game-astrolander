# Astrolander on HARFANG

The Windows target uses HARFANG 4.0.0, Lua 5.4 and Bullet. The Lua host owns the frame loop and game state. No embedded scene VM is required.

Set `HARFANG_ROOT` to the directory containing the `harfang3d` checkout and `install`. It defaults to `C:\works\dev\harfang`. The tested revision is `441964f90fa4ec9eed700c9165ae25a2723647c7`.

## Build and run

Use Python 3.12, CMake 3.24 or newer and Visual Studio with the x64 C++ build tools. The build uses the local NeoGS checkout (tested at `0fc178e0df0fe464b03bd8eff4371907c8cb3798`). Set `GS_CONVERT_SOURCE` to override `S:\works\engine-neogs\source\tools\gs-convert` or set `GS_CONVERT` to a built gs-convert 0.3.0 executable. The converter builds independently of the GameStart runtime.

```powershell
python tools/hg/build.py
.\play-hg.bat --level=0
.\play-hg.bat --tour
```

The script builds gs-convert with CMake, exports the models referenced by the campaign as GLB and uses HARFANG's installed gltf_importer for geometry and textures. It stages the modified OpenPBR program, core resources and original interface and sound assets under `build/assets`. Only `build/assets_compiled` is mounted in the game. Conversion reports and cached importer results live in `build/models`. A new checkout needs both external tools, including the HARFANG source package, to rebuild.

## Converting scenes

`tools/hg/nms.py` reads ordered GameStart tags, including repeated shape and link records. `convert.py` expands 46 instance templates across the 24 numbered scenes and extracts 187 model dependencies. It converts transform rotations to degrees for SCN, keeps collision rotations in radians and exports the four slope meshes through assetc's Bullet compiler. The original lamp material points to a missing scratched metal image. It uses the project's bumped metal texture instead.

The SCN stores object, camera, rigid body and collision components. A companion Lua data table links stable node keys to script roles, parameters and owning instances. The host resolves these once during loading. The shield follows the player as a child. This avoids recreating the four point constraints of the disabled shield collider. Editor helpers and inactive objects are excluded. The isolated `figures/trigger.nmg` editor icon fails gs-convert's polygon validation and has no campaign references. The source `level_generated.nms` is a level authoring utility referencing an absent `level_6.psd`. The shipped story ends at index 23 as defined by `screen_level_end.nut`.
