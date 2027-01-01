# Astrolander on HARFANG

The Windows target uses HARFANG 4.0.0, Lua 5.4 and Bullet. The Lua host owns the frame loop and game state. No embedded scene VM is required.

Set `HARFANG_ROOT` to the directory containing the `harfang3d` checkout and `install`. It defaults to `C:\works\dev\harfang`. The tested revision is `441964f90fa4ec9eed700c9165ae25a2723647c7`.

## Build and run

Use Python 3.12, CMake 3.24 or newer and Visual Studio with the x64 C++ build tools. The build uses the local NeoGS checkout (tested at `0fc178e0df0fe464b03bd8eff4371907c8cb3798`). Set `GS_CONVERT_SOURCE` to override `S:\works\engine-neogs\source\tools\gs-convert` or set `GS_CONVERT` to a built gs-convert 0.3.0 executable. The converter builds independently of the GameStart runtime.

```powershell
python tools/hg/build.py
.\play-hg.bat
.\play-hg.bat --tour
```

The script builds gs-convert with CMake, exports the models referenced by the campaign as GLB and uses HARFANG's installed gltf_importer for geometry and textures. It stages the modified OpenPBR program, core resources and original interface and sound assets under `build/assets`. Only `build/assets_compiled` is mounted in the game. Conversion reports and cached importer results live in `build/models`. A new checkout needs both external tools, including the HARFANG source package, to rebuild.

## Converting scenes

`tools/hg/nms.py` reads ordered GameStart tags, including repeated shape and link records. `convert.py` expands 46 instance templates across the 24 numbered scenes and extracts 187 model dependencies. It converts transform rotations to degrees for SCN, keeps collision rotations in radians and exports the four slope meshes through assetc's Bullet compiler. The original lamp material points to a missing scratched metal image. It uses the project's bumped metal texture instead.

The SCN stores object, camera, rigid body and collision components. A companion Lua data table links stable node keys to script roles, parameters and owning instances. The host resolves these once during loading. The shield follows the player as a child. This avoids recreating the four point constraints of the disabled shield collider. Editor helpers and inactive objects are excluded. The isolated `figures/trigger.nmg` editor icon fails gs-convert's polygon validation and has no campaign references. The source `level_generated.nms` is a level authoring utility referencing an absent `level_6.psd`. The shipped story ends at index 23 as defined by `screen_level_end.nut`.

## Simulation

`game/main.lua` owns the window and clock. The Lua Project owns an active Level. Each level creates a World, Camera, Lander and a set of mobile handlers. A fixed 60 Hz simulation consumes capped wall time. The ship uses the eight authored shapes, XY translation, Z rotation and thrust applied at the nozzle positions. A compensating force brings Bullet gravity from -9.81 to -4 m/s². The steering assist opposes tilt and spin. Fuel burns at 2.5 units per second of thrust. Collect every artifact within 2.5 m, then stop for half a second within 3 m of home.

The portable Lua layer drives doors, rotors, lasers, mines, underwater props and elevators. On stock 4.0.0 an elevator matches the passenger's velocity to the moving platform while the engines are idle. On 4.0.1 it attaches the lander with two Bullet point constraints. Firing releases both anchors, inherits the platform velocity and prevents reattachment for 250 ms. Only the visible platform has collision shapes. The original invisible handler box catches the landing legs in Bullet.

### Optional HARFANG 4.0.1 runtime

[The engine patch](https://github.com/astrofra/harfang3d/commit/6fec14b3af7b577165bc2d945eb233ef7287995c) adds detachable point constraints and fixes removal of 6DoF constraints. From PowerShell with a Visual Studio C++ toolchain and CMake installed, use a separate engine checkout with its submodules. This example uses the existing FABGen checkout in `C:\works\dev\harfang\FABGen` (tested at `bbfd5594a238b399068c6344d306e0ffca79116a`).

```powershell
git clone --branch hg-version https://github.com/astrofra/harfang3d.git C:\works\dev\harfang\astlan-hg
git -C C:\works\dev\harfang\astlan-hg checkout 6fec14b3
git -C C:\works\dev\harfang\astlan-hg submodule update --init --recursive
python tools/hg/runtime.py C:\works\dev\harfang\astlan-hg
```

The script builds Lua and the Bullet module, puts them in `build/runtime` and runs the engine's constraint regression test. The launcher prefers that directory. Set `HARFANG_LUA` to an absolute path to `lua.exe` to override it.

Run `play-hg.bat --verify --mute` for the renderer and Bullet test. A feedback controller flies the first mission from the launch pad to the artifact and home exclusively through the two thruster inputs. For missions 2–24 the test launches normally, then places the ship at the pickups and the landing site to check collection and completion. It also rides and leaves a moving elevator in scene 16. These tests do not check every route between pickups. Run `play-hg.bat --ui_test --shots` to exercise the interface and capture screens in `build`.

## Controls and progression

| Action | Input |
| --- | --- |
| Select, confirm, go back | Arrow keys, Enter, Escape or mouse |
| Fire one side jet | Left or Right, A or D, or the corresponding mouse button |
| Climb | Both jets together, Up or Space |
| Pause, help and resume | P or Escape, then select an action |
| Restart | R |
| Show position, speed and simulation state | F3 |

With the original reverse setting on, a left nozzle push moves the ship right. Change direction, difficulty, pilot name, language or volume under Options. The five original active languages are English, French, Spanish, Italian and Japanese. Local records and preferences are stored as plain data in `save/pilot.txt`. A successful mission unlocks the next one. Every fourth mission reveals a story panel. The total is the sum of the best scores, with separate records for remaining fuel, life and time. There is no PHP connection.

Use `--level=0` through `--level=23` to start a specific mission with temporary progress. `--fixed` advances exactly one sixtieth of a second per display frame. The audio stage keeps the original OGG streams and resamples 16 and 22.05 kHz effect WAVs for HARFANG's 48 and 44.1 kHz loaders.
