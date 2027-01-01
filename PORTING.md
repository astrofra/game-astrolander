# Astrolander on HARFANG

The Windows target uses HARFANG 4.0.0, Lua 5.4 and Bullet. The Lua host owns the frame loop and game state. No embedded scene VM is required.

Set `HARFANG_ROOT` to the directory containing the `harfang3d` checkout and `install`. It defaults to `C:\works\dev\harfang`. The tested revision is `441964f90fa4ec9eed700c9165ae25a2723647c7`.

Run `python tools/hg/build.py --core-only` for the renderer probe and `play-hg.bat --frames=60` for a bounded run. The build stages the OpenPBR variant, core resources and original interface and sound assets under `build/assets`. Only `build/assets_compiled` is mounted in the game. Keep both generated directories out of version control.
