"""Build the Windows HARFANG port from the original GameStart project."""
import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / 'src'
WORK = ROOT / 'build'
ASSETS = WORK / 'assets'
OUT = WORK / 'assets_compiled'
HG = Path(os.environ.get('HARFANG_ROOT', 'C:/works/dev/harfang'))
SDK = HG / 'install/lua_bullet'


def copy(src, dest):
    if not dest.exists() or dest.read_bytes() != src.read_bytes():
        dest.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(src, dest)


def write(path, data):
    b = data.encode('utf8')
    if not path.exists() or path.read_bytes() != b:
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(b)


def core():
    base = HG / 'harfang3d/core-package/core'
    if not (base / 'shader/openpbr.hps').is_file():
        raise FileNotFoundError(f'HARFANG 4.0 core-package missing under {HG}')
    for src in base.rglob('*'):
        if not src.is_file() or src.name in ('default.hps', 'pbr.hps'):
            continue
        dest = ASSETS / 'core' / src.relative_to(base)
        if src.name == 'openpbr.hps':
            program = json.loads(src.read_bytes())
            program['features'] = ['OptionalBaseColorOpacityMap']
            write(dest, json.dumps(program, indent=2))
        elif src.name == 'openpbr_fs.sc':
            code = src.read_text('utf8')
            key = 'color = mix(color + emission, uFogColor.rgb, fog);'
            if key not in code:
                raise ValueError('Unexpected OpenPBR revision')
            # Keep AAA velocity, depth, indirect and specular. Soften the steps at grazing angles.
            write(dest, code.replace(key, """
    float lambert = dot(N, normalize(vec3(-0.4, 0.8, -0.5)));
    float bands = 0.32 + 0.34*smoothstep(-0.15, -0.07, lambert)
                       + 0.44*smoothstep(0.52, 0.60, lambert);
    color = mix(color, base.rgb * bands, 0.68);
    color = mix(color + emission, uFogColor.rgb, fog);"""))
        else:
            copy(src, dest)
    for folder in ('audio', 'ui'):
        for src in (SRC / folder).rglob('*'):
            if src.suffix.lower() in ('.png', '.jpg', '.ttf', '.ogg', '.wav'):
                copy(src, ASSETS / src.relative_to(SRC))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--core-only', action='store_true')
    parser.add_argument('--package', action='store_true')
    args = parser.parse_args()
    core()
    if not args.core_only:
        from convert import convert
        convert()
    subprocess.run([SDK/'assetc/assetc.exe', '-j', '8', '-q', ASSETS, OUT], check=True)
    if args.package:
        if args.core_only:
            parser.error('Packaging requires the scenes')
        package = ROOT / 'dist/Astrolander'
        package.mkdir(parents=True, exist_ok=False)
        shutil.copytree(OUT, package / 'assets_compiled')
        shutil.copytree(ROOT / 'game', package / 'game')
        for file in ('lua.exe', 'lua54.dll', 'harfang.dll', 'glfw3.dll'):
            copy(SDK / file, package / file)
        write(package / 'Astrolander.bat', '@echo off\ncd /d "%~dp0"\nlua.exe game/main.lua --assets=assets_compiled %*\n')


if __name__ == '__main__':
    main()
