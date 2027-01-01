# Astrolander on HARFANG

This Windows x64 port runs the 24 original missions on [HARFANG 4.1.1](https://github.com/astrofra/harfang3d/commit/47a104d1b4f245b007314ad222555918adab1ba6), Lua 5.4 and Bullet. The checked-in resources include ambient occlusion, curvature and thickness for the scenery.

![First Flight. Both side jets lift the ship toward the first artifact.](img/harfang/flight.png)

## Play

**Windows installer** — Run `Astrolander-Setup-x64.exe`. The per-user installer defaults to `%LOCALAPPDATA%\Programs\Astrolander`, adds a Start menu shortcut and offers an optional desktop shortcut. The uninstaller preserves your pilot save.

**Windows ZIP** — Extract the entire archive to a writable folder and run `Astrolander.exe`. Both packages contain the Lua host, DLLs and compiled assets. The GUI launcher reads `data/bootstrap.json` and starts the game without a console window. Use `Astrolander.bat` for command-line switches and console output.

**Source checkout** — Run `start.bat` after installing the [build dependencies](#build-from-source). It calls `play-hg.bat` and compiles the assets on the first launch. To compare with the original Win32 release, run `legacy\start.bat`.

Collect all the artifacts, fly home and settle on the pad. The minimap shows the ship in green, the landing pad in red, the artifacts in yellow and available fuel pickups. Use `--compass` for an optional direction arrow. Each mission unlocks the next one. Enter the options menu to change the language, pilot name, volume, difficulty or nozzle direction. With reverse controls enabled, the left nozzle pushes the ship right.

| Action | Input |
| --- | --- |
| Navigate, confirm or go back | Arrow keys, Enter, Escape or mouse |
| Select a mission | Click a numbered tile, then Start, or use the arrow keys and Enter |
| Fire one jet | Left or Right, A or D, or the corresponding mouse button |
| Climb | Both jets together, Up or Space |
| Pause and resume | P or Escape |
| Help | Open the pause menu and select Help |
| Restart | R |
| Show position, speed and simulation state | F3 |

| Title screen | Options in Japanese |
| --- | --- |
| ![Title artwork and menu](img/harfang/title.png) | ![Language, controls, speed, volume and pilot name](img/harfang/options.png) |
| ![Four-mission selection grid and map preview](img/harfang/select.png) | ![Resume, help, restart and quit buttons](img/harfang/paused.png) |

The game keeps preferences and local records in `save/pilot.txt`, with the previous save in `save/pilot.prev`. Each score starts at 150 plus 50 per zero-based level index. Each life point above 50 adds 10 points and each fuel unit above 25 adds 5. The total is the sum of each level's best score. Best time, life and fuel are tracked independently. The PHP leaderboard is disabled. Saves use a new plain-text format.

### Display mode

The game starts in a borderless window covering the primary monitor at its current desktop resolution. HARFANG uses `WV_Undecorated` and leaves the desktop display mode unchanged.

Close the game, edit `save/pilot.txt` in the game folder, then relaunch. The first regular launch adds the setting to an existing pilot file or creates a new file.

| Pilot setting | Result |
| --- | --- |
| `fullscreen=true` | Borderless desktop window, the default |
| `fullscreen=false` | Standard 1280 × 720 window |

For one launch, use `.\start.bat --windowed` or `.\start.bat --fullscreen`. In a packaged build use `Astrolander.bat` with the same switches. Neither override changes the saved preference. Direct level launches read the display setting and keep progress temporary.

![Borderless gameplay at the native 1920 × 1200 desktop resolution](img/harfang/desktop.png)

## Build from source

For a normal build, install Python 3.12 and the HARFANG Lua/Bullet SDK with assetc. Use the [4.1.1 runtime](#harfang-411-runtime-and-offline-baker) for the animated blue noise sampler in the AAA composite. The Lua source lives in `src/`. The uncompiled models, scenes, materials, audio, interface and shaders live in `assets/`. These are the editable sources used by the game. The GameStart project, original Win32 binaries and historical documentation live under `legacy/`.

The game build uses only Python's standard library. FFmpeg is optional for PNG screenshots. Run these commands in PowerShell from the repository.

```powershell
$env:HARFANG_ROOT = 'C:\works\dev\harfang'
python tools/hg/build.py
.\start.bat
```

Run the build command again after editing `assets/`. Lua edits take effect on the next launch. Only the optional legacy import needs NeoGS and the glTF importer. The HARFANG source checkout supplies OpenPBR for that import and the optional offline baker. Building the tools requires Git, CMake and Visual Studio with the x64 C++ tools.

| Input | Tested location or revision |
| --- | --- |
| [NeoGS](https://github.com/astrofra/engine-neogs/tree/0fc178e0df0fe464b03bd8eff4371907c8cb3798/source/tools/gs-convert) | `GS_CONVERT_SOURCE` in the NeoGS checkout, or set `GS_CONVERT` to an existing gs-convert 0.3.0 executable |
| [HARFANG 4.1.1 sources](https://github.com/astrofra/harfang3d/tree/47a104d1b4f245b007314ad222555918adab1ba6) | Set `HARFANG_SOURCE` to the checkout or use `HARFANG_ROOT\astlan-hg` |
| UV1 and surface baker | `build\sdk\geo_ao\geo_ao.exe` after the build below, or set `HARFANG_GEO_AO` to the executable |
| Lua host and Bullet module | `install\lua_bullet` or `install\lua_bullet\hg_lua` under `HARFANG_ROOT` |
| Asset compiler and its tools | `install\lua_bullet\assetc\assetc.exe` under `HARFANG_ROOT` |
| glTF importer | `install\gltf_importer\gltf_importer.exe` under `HARFANG_ROOT` |

### Editing levels in HARFANG Studio

Open [assets/project.prj](assets/project.prj) in Studio and select `levels/level_0.scn`. The project disables node scripts in the editor because Lua runs the game loop separately. Every scene includes a `.scn.editor` view facing the launch pad. The `.scn.aaa` file next to it supplies the game's lighting and compositing parameters. Select the AAA pipeline in the viewport to preview the post-processing.

![Level 7 with baked occlusion in HARFANG Studio](img/harfang/studio.png)

Move props and pickups or edit materials in Studio. Keep the existing node names, since their companion `levels/level_N.lua` table uses these names to bind gameplay roles. New decorative nodes need no scripting. To add an interactive object, update the corresponding Lua table too. Preserve its zero-based group and parent indices. Save the scene and run the following from the repository root.

```powershell
python tools/hg/build.py
.\start.bat --level=0
```

The CLI compiles into `build/assets_compiled` independently of Studio's user cache. Studio keeps local importer settings in `assets/_meta/`. Review changes to camera views, recent files and rendering settings alongside the scene.

### Preparing a new SDK directory

Skip this section if the SDK and NeoGS source are already installed. Use fresh directories for the following commands. The HARFANG Lua build uses [FABGen](https://github.com/astrofra/FABGen/tree/bbfd5594a238b399068c6344d306e0ffca79116a) to generate bindings. Building the glTF importer separately avoids the FBX SDK dependency.

```powershell
$hg = $env:HARFANG_ROOT
git clone https://github.com/astrofra/engine-neogs.git S:\works\engine-neogs
git -C S:\works\engine-neogs checkout 0fc178e0df0fe464b03bd8eff4371907c8cb3798
git clone https://github.com/astrofra/FABGen.git "$hg\FABGen"
git -C "$hg\FABGen" checkout bbfd5594a238b399068c6344d306e0ffca79116a
python -m pip install pyPEG2==2.15.2 PyYAML==6.0.2
git clone https://github.com/astrofra/harfang3d.git "$hg\harfang3d"
git -C "$hg\harfang3d" checkout 441964f90fa4ec9eed700c9165ae25a2723647c7
git -C "$hg\harfang3d" submodule update --init --recursive
& "$hg\harfang3d\rebuild_hg_lua_bullet.bat" Release
cmake -S "$hg\harfang3d" -B "$hg\build\astlan-import" -A x64 `
    -DHG_BUILD_GLTF_IMPORTER=ON -DHG_BUILD_GLTF_EXPORTER=OFF -DHG_BUILD_ASSETC=OFF `
    -DHG_BUILD_ASSIMP_CONVERTER=OFF -DHG_BUILD_FBX_CONVERTER=OFF
cmake --build "$hg\build\astlan-import" --config Release --target gltf_importer
cmake --install "$hg\build\astlan-import" --config Release --component gltf_importer --prefix "$hg\install"
```

### HARFANG 4.1.1 runtime and offline baker

The engine patch adds detachable Bullet point constraints, removes joints when their bodies disappear and fixes removal of 6DoF constraints. Use a separate source directory so the stock SDK remains available for comparisons.

```powershell
$hg = $env:HARFANG_ROOT
git clone --branch hg-version https://github.com/astrofra/harfang3d.git "$hg\astlan-hg"
git -C "$hg\astlan-hg" checkout 47a104d1b4f245b007314ad222555918adab1ba6
git -C "$hg\astlan-hg" submodule update --init --recursive
python tools/hg/runtime.py "$hg\astlan-hg" --with-ao
```

This builds the host and GUI launcher, stages the DLLs in `build/runtime` and runs the engine's [constraint regression test](https://github.com/astrofra/harfang3d/blob/47a104d1b4f245b007314ad222555918adab1ba6/physics-qa/point_constraints.lua). The launcher, tests and packager prefer this runtime when present. To override their choice set `HARFANG_LUA` to the absolute path of a compatible `lua.exe` alongside its DLLs and `launcher_noconsole.exe`.

The `--with-ao` switch also stages [geo_ao](https://github.com/astrofra/harfang3d/tree/47a104d1b4f245b007314ad222555918adab1ba6/tools/geo_ao) under `build/sdk`. The tool includes the xatlas unwrapper and the SDF Ride Editor CPU baker. No separate editor checkout is required. Omit the switch when building only the runtime.

## How the port works

### Models and scenes

To reproduce the conversion and the static lighting, run both steps in a separate tree. This preserves manual edits in `assets/`. The default NeoGS converter source is `S:\works\engine-neogs\source\tools\gs-convert`. The importer includes the shader adaptations under `tools/hg/shaders/`.

```powershell
python tools/hg/import_legacy.py
python tools/hg/bake_ao.py --assets build/imported
git diff --no-index --stat -- assets/models build/imported/models
git diff --no-index --stat -- assets/levels build/imported/levels
```

1. `tools/hg/nms.py` reads ordered GameStart tags, including repeated shape and link records. `convert.py` resolves the 46 instance templates referenced by the numbered scenes.
2. CMake builds gs-convert from the NeoGS source. It exports 187 model dependencies to GLB. The HARFANG glTF importer supplies geometry, materials and textures. Cached imports and conversion reports live in `build/models`. The original lamp refers to a missing scratched metal image. The converter remaps it to the project's bumped metal texture.
3. The converter expands the hierarchies into SCN files with camera, object, rigid body and collision components. It converts transform rotations to degrees, keeps collision rotations in radians and exports the four slope meshes through the Bullet compiler. A Lua table per scene pairs stable node keys with script roles, parameters and owning instances.
4. The importer keeps the original OGG streams and resamples 16 and 22.05 kHz effect WAVs to 48 and 44.1 kHz. The regular `build.py` compiles the checked-in assets with assetc. The game mounts only `build/assets_compiled`.

The campaign ends at index 23 in `legacy/src/scripts/screen_level_end.nut`. The extra `level_generated.nms` is an authoring scene that references an absent `level_6.psd`. Inactive objects and editor helpers are excluded. The isolated `figures/trigger.nmg` icon has no campaign references and fails gs-convert's polygon validation.

### Game loop and physics

`src/main.lua` owns the window, frame clock and rendering. Lua classes in `src/` replace the Squirrel callbacks. The Project coordinates menus, progression, saves, sound and the active Level. Each Level creates a World, Camera, Lander and mobile object handlers. There is no dependency on embedded project or scene scripts. The original source remains in `legacy/src/` for conversion and reference.

A fixed 60 Hz simulation consumes capped wall time. The ship uses eight authored shapes, XY translation, Z rotation and thrust at its nozzles. A compensating force brings gravity from −9.81 to −4 m/s². Steering assist opposes tilt and spin. Fuel burns at 2.5 units per second of thrust at normal speed. The pickup radius is 2.5 m. The ship must stop for half a second within 3 m of home. A shield follows the player and suppresses damage in Lua. The disabled GameStart shield collider and its four joints are omitted.

The mobile handlers drive gates, gears, lasers, mines, underwater props and elevators. The motorized rotors use Bullet torque and locked translation. On 4.0.0 an elevator matches the passenger's velocity to the moving platform. On 4.0.1 and later it attaches the lander with two Bullet point constraints. Firing releases the anchors, inherits platform velocity and prevents reattachment for 250 ms. Only the visible platform has collision shapes because the old handler box catches the landing legs in Bullet.

### Stone surfaces

| Without the UV1 map | Ambient occlusion only | Finished material |
| --- | --- | --- |
| ![Level 7 without the ambient texture](img/harfang/unbaked.png) | ![Contact shadows below the raised blocks](img/harfang/aoonly.png) | ![Textured stone and polished edges on the launch platform](img/harfang/shaded.png) |

Look below the raised square on the ceiling and around the block at the lower right. Run `start.bat --level=7 --lighting=shaded` and substitute `unbaked` or `aoonly` to compare these views. The unbaked view unbinds the texture and selects the original OpenPBR variant. Lighting diagnostics hide the HUD and film effects.

| Ambient visibility `ao` | Signed curvature `curvature` | Thickness `thickness` |
| --- | --- | --- |
| ![Dark contact areas](img/harfang/ao.png) | ![Light ridges, grey faces and dark recesses](img/harfang/curvature.png) | ![Thin edges are darker than solid blocks](img/harfang/thickness.png) |

To update the editable source assets after changing geometry, close Studio and run the first two commands below. The third command is an optional repeatability test. It bakes to temporary files and fails if any bytes differ from the checked-in outputs.

```powershell
python tools/hg/bake_ao.py
python tools/hg/build.py
python tools/hg/bake_ao.py --check
```

The batch finds the block, Greek column and Egyptian column materials in all 24 scenes. It processes each of 110 unique meshes once, updates 1,057 material bindings and stages the full batch before copying changed files. Three Egyptian column imports have an unused UV1. The script recognizes their original file hashes before replacing that channel. Repeated bakes use the existing ambient binding to identify generated UVs. Keep custom unwraps and custom AO paths separate from this batch.

The batch runs `geo_ao --surface` with 256, 512 or 1024 pixels per side and three pixels of chart padding. Each covered texel uses up to 48 AO rays, eight pairs of grazing rays for curvature and five inward rays for thickness. All distances are in model units. Only triangles in the same model participate. Foliage and transparent effects are excluded.

| Mesh | AO distance | Curvature radius | Thickness range |
| --- | --- | --- | --- |
| Blocks | 7 | 1.45 | 5.5 |
| Greek and Egyptian columns | 1.4 | 0.22 | 1.4 |

The `.geo` stores UV1 per triangle corner. The scene binds one linear BC7 texture to `uAmbientMap` at stage 6. Red multiplies indirect occlusion, including ORM red on UV0 and the painted ambient fill. Green stores a signed edge mask with flat surfaces at byte 128. Blue holds normalized thickness. An open ray counts as fully thick. Intersecting shells can introduce local errors in this estimate.

OpenPBR uses `uOpenPBRSurface.xy` to control curvature contrast and light scattered through thin areas. The game warms this contribution using the directional sun. This approximates subsurface scattering without tracing light through the volume at runtime. Use `--lighting=noscatter` to isolate its contribution by comparison with `shaded`.

The block shader mixes two layers of blue noise 50/50. The fine layer uses a different channel of `core/noise/LDR_RGBA_0.png` on each projection plane and repeats 2.5 times as often. Both layers use scaled object coordinates so the grain moves with the mesh. The mix changes colour and roughness. The shader also projects the noise vector onto the surface to perturb the normal in both the AAA prepass and the colour pass. This keeps reflections consistent with the lighting.

The stone starts at 0.55 roughness and about 0.30 on top faces. Convex edges lose up to 93 percent of the colour grain and 32 percent of the base roughness. Normal and roughness variations fade with the square of the remaining unpolished area. They disappear completely on the flat part of the chamfer, even where the curvature atlas misses a narrow edge. The Stone controls in `openpbr.hps` expose grain strength, polish, tile frequency and chamfer angle through `uStoneFinish`. Compare `--lighting=shaded` with `--lighting=flatgrain` to isolate the normal and roughness changes. Use `--lighting=nograin` to disable both noise layers entirely.

#### Thin chamfers

| Original face normals `--lighting=nobevel` | 45° chamfer `--lighting=shaded` |
| --- | --- |
| ![Original normals along the square blocks](img/harfang/nobevel.png) | ![Fine light-catching facets along the raised blocks](img/harfang/shaded.png) |

`tools/hg/bevel.py` matches triangle edges across UV seams on the 104 block meshes. It marks convex joins and excludes coplanar diagonals and concave corners. UV2 stores the triangle corner index and a tagged three-bit mask. The batch refuses to overwrite an unrelated UV2 channel. OpenPBR reconstructs barycentric coordinates and uses screen derivatives to keep the simulated facet 2.8 pixels wide on average per visible face. The same two noise layers vary this width by up to 0.75 pixels before the polish attenuates the grain. The normal turns by 45 degrees with a one-pixel transition. This changes lighting and reflections while preserving the original silhouettes and Bullet collision meshes.

### Rendering and interface

The AAA forward pipeline uses half-resolution screen-space reflections (SSR) and global illumination (SSGI), mild bloom and motion blur. The directional sun casts parallel-split shadow maps (PSSM) with four cascades ending at 45, 70, 90 and 144 metres. The painted lighting bands take on a cooler tint in shadow. The tree atlas supplies both colour and opacity. Bushes discard fragments below 0.5 alpha in the depth, normal, velocity and colour passes so a transparent texel cannot occlude the background or leave a white fringe.

#### Foliage motion

The OpenPBR vertex shader bends bushes, individual trees and marine plants above their pivots. The bend grows with local height along Y for trees and shrubs and Z for sea plants. Vertices at or below the root stay fixed. Two waves use the pivot's world position to offset their phases. Distant trees sway less and underwater plants follow a slower current. The original underwater scale animation still runs. Trees baked into a single background mesh stay fixed because the mesh has no individual pivots.

`src/world.lua` selects the sway strength for each plant family and supplies `uFoliageMotion`. The simulation clock stops on pause. The depth, shadow and colour passes share the same deformation. The AAA velocity pass bends both the current and previous positions at their respective frame times. Compare `start.bat --level=0 --lighting=shaded` with `--lighting=still` to see the effect on the bushes. Try level 19 for the marine plants. Edit `tools/hg/shaders/foliage.sc` when changing the shader for future imports.

#### Reflections and lighting

Run `start.bat --level=2 --lighting=probe`, then repeat with `--lighting=shaded`. Look at the sky and the bases of the columns reflected on the launch platform. These views use the same camera and omit the HUD and film effects.

| Environment probe only | Environment probe with SSR |
| --- | --- |
| ![Warm stone platform lit by the environment probe](img/harfang/probe.png) | ![Sky and columns reflected on the launch platform](img/harfang/reflected.png) |

The OpenPBR variant adds reflected light after mixing the painted bands so the cartoon shading preserves the reflections. Ambient occlusion still attenuates them. The game's SSR shader rejects invalid hits and back faces and uses motion vectors to sample the previous frame. The environment probe supplies the missing light when a ray leaves the frame or loses confidence. The per-level AAA files set the depth thickness to 0.08 metres.

| Irradiance `--lighting=ssgi` | SSR confidence `--lighting=ssr` | Sun visibility `--lighting=shadows` |
| --- | --- | --- |
| ![Screen-space irradiance on Three Parter](img/harfang/ssgi.png) | ![White areas indicate reliable screen-space reflections](img/harfang/ssr.png) | ![The lander and columns cast shadows on the platform](img/harfang/shadows.png) |

The camera orbits its follow point at a nominal distance of 60 metres, with clipping planes at 4 and 420 metres. Pitch depends on the ship's distance in the flight plane to the nearer of `start` and `homebase`. Five missions use the home pad for both. The target angle is 10 degrees within 3 metres and falls smoothly to zero at 8 metres. Two smoothing stages ease the transition. For a sudden 10-degree change in target pitch, the camera covers 90 percent of the turn in 0.87 seconds on departure and 1.30 seconds on approach. Terrain, ceilings and moving obstacles have no influence on pitch. Speed still controls zoom and lateral roll. Use `--pitch=0` for a fixed side view or `--pitch=8` for a fixed downward angle.

![Meet the Lasers with the final composite and the HUD](img/harfang/finish.png)

The final composite precedes the 2D interface. A 21-sample blur reaches a 7.5-pixel radius in the corners. The kernel weights red and blue towards opposite sides for subtle chromatic dispersion. Its inner region leaves the flight area sharp. The AAA bloom threshold is 0.61, with a soft knee of 0.41 and intensity of 0.68.

In each `.scn.aaa`, the first three components of `compositing_params1` set grain amplitude, corner radius in pixels and dispersion. The first three components of `compositing_params2` set the violet vignette colour and the fourth sets the tint strength. The AAA composite uses a different 64 × 64 blue noise tile each frame, repeating after 64 frames. Use `--clean` to disable animated grain, vignette, blur, dispersion and bloom. The stone retains its own stationary grain.

The HUD uses the original Aerial and ProFont typefaces, two 100-stroke gauges, a 75 percent opacity map and the original marker sprites. The renderer fills the framebuffer. Menus scale uniformly around the centre of a 1280 × 720 reference canvas. The gauges, map and pause control follow the physical screen edges. Mouse coordinates map from the window client area back to the same canvas, including on displays with different client and framebuffer sizes.

The `.png.meta` files in `assets/ui/minimaps` tell AssetC to copy each cached GameStart map at its original dimensions. For example, Elevator Action must stay 512 × 288 pixels. The original map generator rounded each axis separately. The HUD projects each marker through the padded world bounds independently on both axes and skips markers outside the map. Collecting an artifact or bonus removes its marker, stops its animation and disables the entire mesh hierarchy, including nested parts.

| The Sunken Galeon | Story panel after four missions |
| --- | --- |
| ![Underwater landing pad with swaying plants](img/harfang/underwater.png) | ![The first illustrated interlude](img/harfang/story.png) |

English, French, Spanish, Italian and Japanese strings come from the original locale files, with English fallback. Every fourth mission reveals an illustrated story panel. The ending scrolls the credits and alternates the original photo pairs. The interface and lighting were adapted for the new renderer. The current build targets Windows only.

## Test and package

The ZIP requires the Lua SDK's GUI launcher. To also build the installer, install [Inno Setup](https://jrsoftware.org/inno-setup/downloads) with the English, French, Spanish, Italian and Japanese message files. This project was tested with Inno Setup 6.7.3. Set `ISCC` to the full path of `ISCC.exe` if it is outside the standard installation folders or the executable search path. A portable compiler at `build/inno/ISCC.exe` works too. The installer recipe and launcher configuration live in `packaging/windows/`. The icon is a 128 × 128 ICO conversion of `assets/ui/title_hero.png`.

```powershell
python tools/hg/test.py --audio
python tools/hg/test.py --shots
python tools/hg/build.py --package --installer
python tools/hg/test.py --archive --installer
```

- The save test runs in a temporary directory. It checks display defaults, migration from an older pilot file, settings, independent records, scoring thresholds and the total. The archive test starts both display modes and verifies that a command-line override leaves the preference intact. Reference captures use `--windowed` for consistent 1280 × 720 comparisons. To reproduce the desktop view, run `.\start.bat --fullscreen --level=7 --fixed --frames=140 --capture=build/desktop`.
- The campaign test flies the first mission from launch to pickup and landing using only the two thruster inputs. For missions 2–24 it launches normally, then places the ship at bonuses, artifacts and the landing site. It checks motor speed in scene 10 and rides and leaves a moving elevator in scene 16. These tests do not check every route between pickups.
- The campaign also checks every minimap's dimensions and marker projection, pickup visibility and camera pitch at both pads and in flight. It tests horizontal and vertical departures, the transition back to the side view and the fixed pitch override.
- The interface test exercises the menu states, languages, level lock, flight, loss, pause, help, results and credits. It checks that foliage velocity drops to zero on pause.
- `--shots` refreshes the documentation images using the renderer's TGA captures and FFmpeg. It compares SSR, the packed surface, scattering, grain and chamfer switches at a fixed frame. It checks normal and roughness detail on a block face and its polished rim, compares moving foliage against the same scenes with vertex sway disabled and checks for less motion at the roots. It also checks that the blue noise in a patch of open sky changes on the next frame and returns after 64 frames. Test logs are written to `build/test-*.log`.
- Packaging writes `dist/Astrolander-Windows-x64.zip` and `dist/Astrolander-Setup-x64.exe` from the same fresh staging directory. The switches also work individually. The archive test extracts the ZIP, launches the GUI executable, starts the title screen and loads every mission through its batch launcher. Developer scripts, Studio workspace data and pilot saves stay outside the package.
- The optional installer test performs a real, silent, per-user installation into a temporary directory, captures a frame through the native launcher, uninstalls the game and checks that a test pilot file survived. It stops before installation if this edition is already registered for the current user. The build does not sign the installer.

For a specific scene, run `.\start.bat --level=19`. Indices range from 0 to 23 and use temporary progress. Add `--fixed --frames=160 --capture=build/deep` for a repeatable frame count. Use `--mute` for silent operation or `--tour` for a quick pass through all the scenes.
