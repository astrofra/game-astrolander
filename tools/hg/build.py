"""Build the Windows HARFANG port from the checked-in assets."""
import argparse
import os
from pathlib import Path
import shutil
import subprocess
from tempfile import TemporaryDirectory
from zipfile import ZipFile, ZIP_DEFLATED

ROOT = Path(__file__).resolve().parents[2]
WORK = ROOT / 'build'
ASSETS = ROOT / 'assets'
OUT = WORK / 'assets_compiled'
HG = Path(os.environ.get('HARFANG_ROOT', 'C:/works/dev/harfang'))
SDK = HG / 'install/lua_bullet'
ARCHIVE = ROOT / 'dist/Astrolander-Windows-x64.zip'


def runtime():
    if 'HARFANG_LUA' in os.environ:
        return Path(os.environ['HARFANG_LUA']).resolve()
    for lua in (WORK / 'runtime/lua.exe', SDK / 'lua.exe', SDK / 'hg_lua/lua.exe'):
        if lua.is_file():
            return lua
    raise FileNotFoundError(f'No Lua host in {SDK}. Install HARFANG Lua with Bullet or set HARFANG_LUA.')


def copy(src, dest):
    if not dest.exists() or dest.read_bytes() != src.read_bytes():
        dest.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(src, dest)


def write(path, data):
    b = data.encode('utf8')
    if not path.exists() or path.read_bytes() != b:
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(b)


def package():
    """Stage a new archive without modifying unpacked games or player data."""
    ARCHIVE.parent.mkdir(parents=True, exist_ok=True)
    lua = runtime()
    with TemporaryDirectory(dir=ARCHIVE.parent) as tmp:
        stage = Path(tmp) / 'Astrolander'
        shutil.copytree(OUT, stage / 'assets_compiled', ignore=shutil.ignore_patterns('assetc.cab'))
        shutil.copytree(ROOT / 'src', stage / 'src')
        copy(lua, stage / 'lua.exe')
        for file in ('lua54.dll', 'harfang.dll', 'glfw3.dll'):
            copy(lua.parent / file, stage / file)
        copy(ROOT / 'LICENSE', stage / 'LICENSE')
        for file in ('LICENSE', 'LICENSE-3RD-PARTIES', 'LICENSE.GPL3', 'LICENSE-HARFANG-COMMERCIAL'):
            copy(ROOT / 'licenses/harfang' / file, stage / 'licenses/harfang' / file)
        copy(ROOT / 'PORTING.md', stage / 'PORTING.md')
        for image in (ROOT / 'img/harfang').glob('*.png'):
            copy(image, stage / 'img/harfang' / image.name)
        write(stage / 'Astrolander.bat', '@echo off\r\nsetlocal\r\ncd /d "%~dp0"\r\n'
              '"%~dp0lua.exe" src/main.lua --assets=assets_compiled %*\r\nexit /b %errorlevel%\r\n')
        archive = Path(tmp) / ARCHIVE.name
        with ZipFile(archive, 'w', compression=ZIP_DEFLATED, compresslevel=5) as z:
            for path in sorted(stage.rglob('*')):
                if path.is_file():
                    z.write(path, path.relative_to(tmp))
        archive.replace(ARCHIVE)
    print(f'Packaged {ARCHIVE} using {lua}')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--package', action='store_true')
    args = parser.parse_args()
    WORK.mkdir(exist_ok=True)
    subprocess.run([SDK/'assetc/assetc.exe', '-j', '8', '-q', ASSETS, OUT], check=True)
    if args.package:
        package()


if __name__ == '__main__':
    main()
