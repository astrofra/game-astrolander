"""Build the optional Bullet constraint runtime without altering the installed SDK."""
import argparse
from pathlib import Path
import subprocess
import sys
from build import HG, WORK, copy


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source', type=Path, help='HARFANG 4.0.1 checkout with submodules initialized')
    parser.add_argument('--build', type=Path, default=WORK / 'runtime-build')
    args = parser.parse_args()
    source, binary = args.source.resolve(), args.build.resolve()
    if not (source / 'physics-qa/point_constraints.lua').is_file():
        parser.error('This checkout lacks the Bullet constraint tests')
    subprocess.run(['cmake', '-S', source, '-B', binary, '-A', 'x64',
                    f'-DHG_FABGEN_PATH={HG / "FABGen"}', f'-DPython3_EXECUTABLE={sys.executable}',
                    '-DHG_BUILD_HG_LUA=ON', '-DHG_BUILD_ASSETC=OFF', '-DHG_SCENE_PHYSICS_BACKEND=bullet',
                    '-DHG_BUILD_ASSIMP_CONVERTER=OFF', '-DHG_BUILD_FBX_CONVERTER=OFF',
                    '-DHG_BUILD_GLTF_IMPORTER=OFF', '-DHG_BUILD_GLTF_EXPORTER=OFF',
                    '-DHG_BUILD_LEGACY_ARCHIVE=OFF'], check=True)
    subprocess.run(['cmake', '--build', binary, '--config', 'Release',
                    '--target', 'hg_lua', 'lua', 'launcher_noconsole', '--', '/m:4'], check=True)
    stage(binary, source)


def stage(binary, source):
    dest = WORK / 'runtime'
    for name in ('extern/lua/Release/lua.exe', 'extern/lua/Release/lua54.dll',
                 'extern/glfw/src/Release/glfw3.dll', 'languages/hg_lua/Release/harfang.dll',
                 'languages/hg_lua/Release/launcher_noconsole.exe'):
        copy(binary / name, dest / Path(name).name)
    subprocess.run([dest / 'lua.exe', source / 'physics-qa/point_constraints.lua'], cwd=dest, check=True)


if __name__ == '__main__':
    main()
