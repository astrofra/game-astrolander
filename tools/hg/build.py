"""Build the Windows HARFANG port from the original GameStart project."""
import argparse
from array import array
import io
import wave
import json
import os
import re
from pathlib import Path
import shutil
import subprocess
from tempfile import TemporaryDirectory
from zipfile import ZipFile, ZIP_DEFLATED

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / 'src'
WORK = ROOT / 'build'
ASSETS = WORK / 'assets'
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


def sound(src, dest):
    """Linear PCM interpolation for the source 16 kHz and 22.05 kHz effects."""
    with wave.open(str(src), 'rb') as f:
        rate, channels = f.getframerate(), f.getnchannels()
        if rate in (44100, 48000):
            return copy(src, dest)
        if f.getsampwidth() != 2 or rate not in (16000, 22050):
            raise ValueError(f'Unsupported source sound {src}')
        data = array('h', f.readframes(f.getnframes()))
    factor = 48000 // rate if rate == 16000 else 2
    pcm = array('h')
    data.extend(data[-channels:])
    for i in range(0, len(data)-channels, channels):
        for j in range(factor):
            for k in range(i, i + channels):
                pcm.append((data[k]*(factor-j) + data[k+channels]*j) // factor)
    stream = io.BytesIO()
    with wave.open(stream, 'wb') as out:
        out.setparams((channels, 2, rate * factor, 0, 'NONE', ''))
        out.writeframes(pcm.tobytes())
    dest.parent.mkdir(parents=True, exist_ok=True)
    if not dest.exists() or dest.read_bytes() != stream.getvalue():
        dest.write_bytes(stream.getvalue())


def substitute(code, marker, replacement):
    if code.count(marker) != 1:
        raise ValueError(f'Unexpected shader revision at {marker!r}')
    return code.replace(marker, replacement)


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
        elif src.name == 'compositing_fs.sc':
            code = src.read_text('utf8')
            code = substitute(code, 'vec3 color = in_sample.xyz;\n\tfloat alpha = in_sample.w;\n#else',
                              'vec3 color = in_sample.xyz;\n\tfloat alpha = in_sample.w;\n'
                              + (ROOT / 'game/shaders/edge_blur.sc').read_text('utf8') + '\n#else')
            marker = 'color = ApplyVignette(color, v_texcoord0);'
            write(dest, substitute(code, marker, marker + '\n'
                                   + (ROOT / 'game/shaders/grain.sc').read_text('utf8')))
        elif src.name == 'openpbr_vs.sc':
            # Carry the atlas coordinates into the depth-only variant too.
            code = src.read_text('utf8')
            write(dest, substitute(code, 'void main() {', '''void main() {
#if DEPTH_ONLY == 1 && USE_BASE_COLOR_OPACITY_MAP
    vTexCoord0 = a_texcoord0;
#endif'''))
        elif src.name == 'openpbr_fs.sc':
            code = src.read_text('utf8')
            code = substitute(code, 'void main() {', '''void main() {
#if USE_BASE_COLOR_OPACITY_MAP
    // Clip before depth, velocity and normal output, not just the visible pass.
    if (uOpenPBRSpecular.w == 6.0 && texture2D(uBaseOpacityMap, vTexCoord0).a < fract(uOpenPBRSpecularColor.w))
        discard;
#endif''')
            key = 'color = mix(color + emission, uFogColor.rgb, fog);'
            if key not in code:
                raise ValueError('Unexpected OpenPBR revision')
            # Keep AAA velocity, depth, indirect and specular. Soften the steps at grazing angles.
            write(dest, code.replace(key, """
    float lambert = dot(N, normalize(vec3(-0.4, 0.8, -0.5)));
    float bands = 0.32 + 0.34*smoothstep(-0.15, -0.07, lambert)
                       + 0.44*smoothstep(0.52, 0.60, lambert);
    color = mix(color, base.rgb * bands, mix(0.76, 0.36, m.metalness));
    color = max(vec3_splat(0.0), (color - vec3_splat(0.045)) * 1.15);
    color *= mix(vec3(0.68,0.78,1.0),vec3(1.04,0.95,0.84),uAmbientColor.r);
    vec3 sky = pow(uFogColor.rgb, vec3_splat(1.94));
    if (uOpenPBRSpecular.w == 1.0) {
        color = base.rgb * base.a * 2.0;
    } else if (uOpenPBRSpecular.w == 2.0) {
        color = sky * vec3(0.20,0.27,0.44);
    } else if (uOpenPBRSpecular.w == 3.0) {
        vec3 rock = base.rgb * (0.32 + bands * 0.73) * uAmbientColor.rgb * 1.55;
        color = mix(rock, color, 0.18);
    } else if (uOpenPBRSpecular.w == 4.0) {
        if (base.a < 0.12) discard;
        color = base.rgb * 1.7;
    } else if (uOpenPBRSpecular.w == 5.0) {
        color = vec3(0.65, 0.95, 1.0);
    } else if (uOpenPBRSpecular.w == 6.0) {
        color = base.rgb;
        base.a = 1.0;
    }
    color = mix(color + emission, sky, fog);
#if FORWARD_PIPELINE_AAA
    if (floor(uOpenPBRSpecularColor.w) == 2.0) color = irradiance;
    if (floor(uOpenPBRSpecularColor.w) == 3.0) color = vec3_splat(ssr.a);
#endif"""))
        else:
            copy(src, dest)
    shaders = ASSETS / 'core/shader'
    for suffix in ('vs.sc', 'varying.def'):
        copy(base / f'shader/font_{suffix}', shaders / f'sprite_{suffix}')
    copy(ROOT / 'game/shaders/sprite_fs.sc', shaders / 'sprite_fs.sc')
    for file in ('smoke.tga', 'solid_bubble_color.png', 'glow_additive.tga'):
        copy(SRC / 'graphics' / file, ASSETS / 'ui' / file)
    for folder in ('audio', 'ui'):
        for src in (SRC / folder).rglob('*'):
            if src.suffix.lower() == '.wav':
                sound(src, ASSETS / src.relative_to(SRC))
            elif src.suffix.lower() in ('.png', '.jpg', '.ttf', '.ogg'):
                copy(src, ASSETS / src.relative_to(SRC))


def locales():
    from convert import serialize
    languages = {}
    for code in ('en', 'fr', 'es', 'it', 'jp'):
        data = (SRC / f'scripts/locale_{code}.nut').read_text('utf-8-sig')
        pairs = re.findall(r'^\s*(\w+)\s*=\s*"([^"]*)"', data, re.M)
        languages[code] = {k: re.sub(r'~~Size\(\d+\)', '', v.replace('\\n', '\n')) for k,v in pairs}
        # Keep the original localized credits, including array-valued contributor names.
        for i, block in enumerate(re.findall(r'\{\s*desc\s*=([^}]+)\}', data)):
            desc, *names = re.findall(r'"([^"]*)"', block.split('note')[0])
            languages[code][f'credit_role_{i}'] = desc
            languages[code][f'credit_names_{i}'] = '   /   '.join(names)
            note = re.search(r'note\s*=\s*"([^"]+)"', block)
            if note:
                languages[code]['credit_note'] = note[1]
    write(ASSETS / 'locale.lua', 'return ' + serialize(languages) + '\n')


def package():
    """Stage a new archive without modifying unpacked games or player data."""
    ARCHIVE.parent.mkdir(parents=True, exist_ok=True)
    lua = runtime()
    with TemporaryDirectory(dir=ARCHIVE.parent) as tmp:
        stage = Path(tmp) / 'Astrolander'
        shutil.copytree(OUT, stage / 'assets_compiled', ignore=shutil.ignore_patterns('assetc.cab'))
        shutil.copytree(ROOT / 'game', stage / 'game', ignore=shutil.ignore_patterns('shaders'))
        copy(lua, stage / 'lua.exe')
        for file in ('lua54.dll', 'harfang.dll', 'glfw3.dll'):
            copy(lua.parent / file, stage / file)
        copy(ROOT / 'LICENSE', stage / 'LICENSE')
        for file in ('LICENSE', 'LICENSE-3RD-PARTIES', 'LICENSE.GPL3', 'LICENSE-HARFANG-COMMERCIAL'):
            copy(HG / 'harfang3d' / file, stage / 'licenses/harfang' / file)
        copy(ROOT / 'PORTING.md', stage / 'PORTING.md')
        for image in (ROOT / 'img/harfang').glob('*.png'):
            copy(image, stage / 'img/harfang' / image.name)
        write(stage / 'Astrolander.bat', '@echo off\r\nsetlocal\r\ncd /d "%~dp0"\r\n'
              '"%~dp0lua.exe" game/main.lua --assets=assets_compiled %*\r\nexit /b %errorlevel%\r\n')
        archive = Path(tmp) / ARCHIVE.name
        with ZipFile(archive, 'w', compression=ZIP_DEFLATED, compresslevel=5) as z:
            for path in sorted(stage.rglob('*')):
                if path.is_file():
                    z.write(path, path.relative_to(tmp))
        archive.replace(ARCHIVE)
    print(f'Packaged {ARCHIVE} using {lua}')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--core-only', action='store_true')
    parser.add_argument('--package', action='store_true')
    args = parser.parse_args()
    if args.package and args.core_only:
        parser.error('Packaging requires the scenes')
    core()
    locales()
    if not args.core_only:
        from convert import convert
        convert()
    subprocess.run([SDK/'assetc/assetc.exe', '-j', '8', '-q', ASSETS, OUT], check=True)
    if args.package:
        package()


if __name__ == '__main__':
    main()
