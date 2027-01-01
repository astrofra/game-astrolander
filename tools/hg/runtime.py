"""Build the Bullet runtime and optional offline baker without altering the installed SDK."""
import argparse
from pathlib import Path
import subprocess
import sys
from build import HG, WORK, copy


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source', type=Path, help='HARFANG 4.1.1 checkout with submodules initialized')
    parser.add_argument('--build', type=Path, default=WORK / 'runtime-build')
    parser.add_argument('--with-ao', action='store_true', help='Build and stage the HARFANG 4.1 geo_ao tool')
    args = parser.parse_args()
    source, binary = args.source.resolve(), args.build.resolve()
    if not (source / 'physics-qa/point_constraints.lua').is_file():
        parser.error('This checkout lacks the Bullet constraint tests')
    if args.with_ao and not (source / 'tools/geo_ao/CMakeLists.txt').is_file():
        parser.error('Use a HARFANG checkout with tools/geo_ao')
    subprocess.run(['cmake', '-S', source, '-B', binary, '-A', 'x64',
                    f'-DHG_FABGEN_PATH={HG / "FABGen"}', f'-DPython3_EXECUTABLE={sys.executable}',
                    '-DHG_BUILD_HG_LUA=ON', '-DHG_BUILD_ASSETC=OFF', '-DHG_SCENE_PHYSICS_BACKEND=bullet',
                    '-DHG_BUILD_ASSIMP_CONVERTER=OFF', '-DHG_BUILD_FBX_CONVERTER=OFF',
                    '-DHG_BUILD_GLTF_IMPORTER=OFF', '-DHG_BUILD_GLTF_EXPORTER=OFF',
                    '-DHG_BUILD_GEO_AO=' + ('ON' if args.with_ao else 'OFF'),
                    '-DHG_BUILD_LEGACY_ARCHIVE=OFF'], check=True)
    subprocess.run(['cmake', '--build', binary, '--config', 'Release',
                    '--target', 'hg_lua', 'lua', 'launcher_noconsole', '--', '/m:4'], check=True)
    stage(binary, source)
    if args.with_ao:
        subprocess.run(['cmake', '--build', binary, '--config', 'Release',
                        '--target', 'geo_ao', '--', '/m:4'], check=True)
        subprocess.run(['cmake', '--install', binary, '--config', 'Release',
                        '--component', 'geo_ao', '--prefix', WORK / 'sdk'], check=True)


def stage(binary, source):
    dest = WORK / 'runtime'
    for name in ('extern/lua/Release/lua.exe', 'extern/lua/Release/lua54.dll',
                 'extern/glfw/src/Release/glfw3.dll', 'languages/hg_lua/Release/harfang.dll',
                 'languages/hg_lua/Release/launcher_noconsole.exe'):
        copy(binary / name, dest / Path(name).name)
    subprocess.run([dest / 'lua.exe', source / 'physics-qa/point_constraints.lua'], cwd=dest, check=True)


if __name__ == '__main__':
    main()
