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
INSTALLER = ROOT / 'dist/Astrolander-Setup-x64.exe'
WINDOWS = ROOT / 'packaging/windows'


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


def inno_compiler():
    if 'ISCC' in os.environ:
        return Path(os.environ['ISCC']).resolve()
    if shutil.which('ISCC.exe'):
        return Path(shutil.which('ISCC.exe'))
    candidates = [WORK / 'inno/ISCC.exe']
    for var in ('LOCALAPPDATA', 'ProgramFiles(x86)', 'ProgramFiles'):
        if var in os.environ:
            path = Path(os.environ[var])
            if var == 'LOCALAPPDATA':
                path /= 'Programs'
            candidates.extend(path / f'Inno Setup {v}/ISCC.exe' for v in (6, 7))
    for path in candidates:
        if path.is_file():
            return path
    raise FileNotFoundError('Install Inno Setup or set ISCC to the full path of ISCC.exe')


def package(make_zip, installer):
    """Build the archive and installer from the same fresh staging directory."""
    ARCHIVE.parent.mkdir(parents=True, exist_ok=True)
    lua = runtime()
    with TemporaryDirectory(dir=ARCHIVE.parent) as tmp:
        stage = Path(tmp) / 'Astrolander'
        shutil.copytree(OUT, stage / 'assets_compiled',
                        ignore=shutil.ignore_patterns('assetc.cab', '_meta', '*.editor', '*.prj'))
        shutil.copytree(ROOT / 'src', stage / 'src')
        shutil.copytree(WINDOWS / 'data', stage / 'data')
        copy(WINDOWS / 'Astrolander.ico', stage / 'Astrolander.ico')
        launcher = lua.parent / 'launcher_noconsole.exe'
        if not launcher.exists() and lua.parent == SDK:
            launcher = SDK / 'hg_lua/launcher_noconsole.exe'
        if not launcher.is_file():
            raise FileNotFoundError('Missing launcher_noconsole.exe. Rebuild the runtime with tools/hg/runtime.py.')
        copy(launcher, stage / 'Astrolander.exe')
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
        if installer:
            subprocess.run([inno_compiler(), '/Qp', f'/DPayload={stage}', f'/O{tmp}',
                            WINDOWS / 'Astrolander.iss'], check=True)
            (Path(tmp) / INSTALLER.name).replace(INSTALLER)
            print(f'Packaged {INSTALLER} using {lua}')
        if make_zip:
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
    parser.add_argument('--installer', action='store_true')
    args = parser.parse_args()
    WORK.mkdir(exist_ok=True)
    subprocess.run([SDK/'assetc/assetc.exe', '-j', '8', '-q', ASSETS, OUT], check=True)
    if args.package or args.installer:
        package(args.package, args.installer)


if __name__ == '__main__':
    main()
