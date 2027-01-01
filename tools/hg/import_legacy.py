"""Recreate the original HARFANG import in build/imported for review."""
from array import array
import io
import json
import os
from pathlib import Path
import re
import wave

from build import HG, ROOT, WORK, copy, write

SRC = ROOT / 'legacy/src'
ASSETS = WORK / 'imported'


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
    source = Path(os.environ.get('HARFANG_SOURCE', HG / 'astlan-hg'))
    base = source / 'core-package/core'
    if not (base / 'shader/openpbr.hps').is_file():
        raise FileNotFoundError(f'HARFANG 4.1 core-package missing under {source}. Set HARFANG_SOURCE.')
    for src in base.rglob('*'):
        if not src.is_file() or src.name in ('default.hps', 'pbr.hps'):
            continue
        dest = ASSETS / 'core' / src.relative_to(base)
        if src.name == 'openpbr.hps':
            program = json.loads(src.read_bytes())
            if not any(v['name'] == 'uOpenPBRSurface' for v in program['uniforms']):
                raise ValueError('The import requires HARFANG 4.1.1 OpenPBR')
            program['features'] = ['OptionalBaseColorOpacityMap', 'OptionalOcclusionRoughnessMetalnessMap',
                                   'OptionalAmbientMap']
            program['uniforms'].extend([
                dict(name='uStoneNoise', type='Sampler', channel=3, value='core/noise/LDR_RGBA_0.png'),
                dict(name='uFoliageMotion', type='Vec4', value=[0, 0, 0, 0]),
                dict(name='uStoneFinish', type='Vec4', value=[0.58, 0.32, 0.19, 45],
                     ui=dict(group='Stone', fields=[
                         dict(channel='x', label='Grain', min=0, max=1),
                         dict(channel='y', label='Edge polish', min=0, max=1),
                         dict(channel='z', label='Noise tiles per metre', min=0, max=1),
                         dict(channel='w', label='Chamfer angle', unit='deg', min=0, max=60)]))
            ])
            write(dest, json.dumps(program, indent=2))
        elif src.name == 'compositing_fs.sc':
            code = src.read_text('utf8')
            code = substitute(code, 'vec3 color = in_sample.xyz;\n\tfloat alpha = in_sample.w;\n#else',
                              'vec3 color = in_sample.xyz;\n\tfloat alpha = in_sample.w;\n'
                              + (ROOT / 'tools/hg/shaders/edge_blur.sc').read_text('utf8') + '\n#else')
            marker = 'color = ApplyVignette(color, v_texcoord0);'
            code = substitute(code, 'return color * mix(1.0, mask, strength);',
                              'vec4 tint = uCompositingParams[2];\n'
                              '\treturn mix(color, tint.rgb * tint.w, strength * (1.0 - mask));')
            write(dest, substitute(code, marker, marker + '\n'
                                   + (ROOT / 'tools/hg/shaders/grain.sc').read_text('utf8')))
        elif src.name == 'ssr_fs.sc':
            header, marker, _ = src.read_text('utf8').partition('void main() {')
            if not marker:
                raise ValueError('Unexpected SSR revision')
            write(dest, header + (ROOT / 'tools/hg/shaders/ssr_body.sc').read_text('utf8'))
        elif src.name == 'openpbr.sh':
            # Keep the Fresnel/BRDF response separate from the painted diffuse bands.
            code = substitute(src.read_text('utf8'), 'vec2 brdf, float specularScale) {',
                              'vec2 brdf, float specularScale, out vec3 reflection) {')
            write(dest, substitute(code,
                  'return (irradiance + ambient) * diffuse + specularScale * (radiance * first + irradiance * multiple);',
                  'reflection = specularScale * radiance * first;\n'
                  '\treturn (irradiance + ambient) * diffuse + specularScale * irradiance * multiple;'))
        elif src.name == 'openpbr_varying.def':
            write(dest, src.read_text('utf8') + '\nvec3 vStonePosition : TEXCOORD9;\nvec3 vStoneWeights : TEXCOORD10;\n'
                  'vec3 vStoneEdge : TEXCOORD11;\nvec2 a_texcoord2 : TEXCOORD2;\n')
        elif src.name == 'openpbr_vs.sc':
            # Carry the atlas coordinates into the depth-only variant too.
            code = substitute(src.read_text('utf8'), 'a_texcoord1,', 'a_texcoord1, a_texcoord2,')
            code = substitute(code, 'vWorldPos, vNormal,', 'vWorldPos, vNormal, vStonePosition, vStoneWeights, vStoneEdge,')
            code = substitute(code, 'mul(model, position)', 'FoliageWorld(model, position, uFoliageMotion.x)')
            code = substitute(code, 'mul(previous, position)', 'FoliageWorld(previous, position, uFoliageMotion.y)')
            code = substitute(code, 'void main() {', (ROOT / 'tools/hg/shaders/foliage.sc').read_text('utf8') + '\nvoid main() {')
            code = substitute(code, 'vTexCoord1 = a_texcoord1;', '''vTexCoord1 = a_texcoord1;
    // Scale object coordinates to metres. Moving platforms carry the grain with them.
    vStonePosition = a_position * vec3(length(x), length(y), length(z));
    vStoneWeights = (n*n) * (n*n);
    // UV2 holds the triangle corner index and tagged convex edge bits.
    // Inactive edges get a constant coordinate with zero derivatives.
    vec3 corner = 1.0 - step(vec3_splat(0.5), abs(vec3_splat(a_texcoord2.x) - vec3(0.0, 1.0, 2.0)));
    vec3 mask = mod(floor(max(a_texcoord2.y - 8.0, 0.0) / vec3(1.0, 2.0, 4.0)), vec3_splat(2.0));
    vStoneEdge = mix(vec3_splat(1.0), corner, mask);''')
            write(dest, substitute(code, 'void main() {', '''void main() {
#if DEPTH_ONLY == 1 && USE_BASE_COLOR_OPACITY_MAP
    vTexCoord0 = a_texcoord0;
#endif'''))
        elif src.name == 'openpbr_fs.sc':
            code = substitute(src.read_text('utf8'), 'vWorldPos, vNormal,', 'vWorldPos, vNormal, vStonePosition, vStoneWeights, vStoneEdge,')
            code = substitute(code, 'SAMPLER2D(uAmbientMap, 6);',
                              'SAMPLER2D(uAmbientMap, 6);\nSAMPLER2D(uStoneNoise, 3);\nuniform vec4 uStoneFinish;')
            # Share the atlas sample between roughness, AO and the painted lighting.
            code = substitute(code, 'vec3 surfaceAtlas = texture2D(uAmbientMap, vTexCoord1).rgb;\n\torm.r', 'orm.r')
            code = substitute(code, 'radiance = mix(radiance, ssr.rgb, ssr.a);',
                              'if (floor(uOpenPBRSpecularColor.w) != 6.0)\n'
                              '\t\tradiance = radiance * (1.0 - saturate(ssr.a)) + ssr.rgb;')
            marker = 'orm = clamp(orm, vec3_splat(0.0), vec3_splat(1.0));'
            code = substitute(code, marker, marker + '''
    // Smooth the tops of the landing surfaces in both the SSR and color passes.
    if (uOpenPBRSpecular.w == 3.0)
        orm.g *= mix(1.0, 0.55, smoothstep(0.67, 0.98, N.y));
''' + (ROOT / 'tools/hg/shaders/stone.sc').read_text('utf8'))
            code = substitute(code, 'color += orm.r * OpenPBRIndirect(',
                              'vec3 reflection;\n\tcolor += orm.r * OpenPBRIndirect(')
            code = substitute(code, 'radiance, brdf, specularScale);',
                              'radiance, brdf, specularScale, reflection);\n\treflection *= orm.r;')
            code = substitute(code, 'void main() {', '''void main() {
#if USE_BASE_COLOR_OPACITY_MAP
    // Clip before depth, velocity and normal output, not just the visible pass.
    if (uOpenPBRSpecular.w == 6.0 && texture2D(uBaseOpacityMap, vTexCoord0).a < fract(uOpenPBRSpecularColor.w))
        discard;
#endif''')
            key = '''#if USE_AMBIENT_MAP
	color = OpenPBRBakedSurface(m, color, surfaceAtlas, uOpenPBRSurface.xy, dot(N, -uLightDir[0].xyz), uLightDiffuse[0].rgb, visibility);
#endif
	color = mix(color + emission, uFogColor.rgb, fog);'''
            # Keep AAA velocity, depth, indirect and specular. Soften the steps at grazing angles.
            write(dest, substitute(code, key, """
    float lambert = dot(N, normalize(vec3(-0.4, 0.8, -0.5)));
    float bands = 0.32 + 0.34*smoothstep(-0.15, -0.07, lambert)
                       + 0.44*smoothstep(0.52, 0.60, lambert);
    // Occlude the ambient part of the painted lighting as well as OpenPBR indirect light.
    float fill = mix(1.0, orm.r, 0.78);
    vec3 shade = mix(vec3(0.50, 0.61, 0.78), vec3_splat(1.0), visibility);
    color = mix(color, base.rgb * bands * fill * shade, mix(0.76, 0.36, m.metalness));
    color = max(vec3_splat(0.0), (color - vec3_splat(0.045)) * 1.15);
    color *= mix(vec3(0.68,0.78,1.0),vec3(1.04,0.95,0.84),uAmbientColor.r);
    vec3 sky = pow(uFogColor.rgb, vec3_splat(1.94));
    if (uOpenPBRSpecular.w == 1.0) {
        color = base.rgb * base.a * 2.0;
    } else if (uOpenPBRSpecular.w == 2.0) {
        color = sky * vec3(0.20,0.27,0.44);
    } else if (uOpenPBRSpecular.w == 3.0) {
        vec3 rock = base.rgb * (0.32 + bands * 0.73) * uAmbientColor.rgb * 1.55;
        color = mix(rock * fill * shade, color, 0.28);
    } else if (uOpenPBRSpecular.w == 4.0) {
        if (base.a < 0.12) discard;
        color = base.rgb * 1.7;
    } else if (uOpenPBRSpecular.w == 5.0) {
        color = vec3(0.65, 0.95, 1.0);
    } else if (uOpenPBRSpecular.w == 6.0) {
        color = base.rgb;
        base.a = 1.0;
    }
#if USE_AMBIENT_MAP
    // Apply the baked response to the painted stone before adding the reflection.
    color *= 1.0 + stoneGrain;
    vec3 warmSun = uLightDiffuse[0].rgb * vec3(1.85, 1.0, 0.44);
    vec2 response = uOpenPBRSurface.xy;
    if (floor(uOpenPBRSpecularColor.w) == 9.0) response.y = 0.0;
    color = OpenPBRBakedSurface(m, color, surfaceAtlas, response, dot(N, -uLightDir[0].xyz), warmSun, visibility);
#endif
    // Keep reflected radiance in linear space through the AAA composite.
    if (uOpenPBRSpecular.w == 3.0)
        reflection *= 1.0 + 1.15 * smoothstep(0.55, 1.0, N.y);
    if (uOpenPBRSpecular.w == 0.0 || uOpenPBRSpecular.w == 3.0)
        color += reflection;
    color = mix(color + emission, sky, fog);
#if FORWARD_PIPELINE_AAA
    if (floor(uOpenPBRSpecularColor.w) == 2.0) color = irradiance;
    if (floor(uOpenPBRSpecularColor.w) == 3.0) color = vec3_splat(ssr.a);
    if (floor(uOpenPBRSpecularColor.w) == 4.0) color = vec3_splat(orm.r);
    if (floor(uOpenPBRSpecularColor.w) == 5.0) color = vec3_splat(visibility);
    if (floor(uOpenPBRSpecularColor.w) == 7.0 || floor(uOpenPBRSpecularColor.w) == 8.0) {
        color = vec3_splat(0.0);
#if USE_AMBIENT_MAP
        float channel = floor(uOpenPBRSpecularColor.w) == 7.0 ? surfaceAtlas.g : surfaceAtlas.b;
        color = vec3_splat(pow(channel, 1.0 / max(uAAAParams[1].y, 0.001)));
#endif
    }
#endif"""))
        else:
            copy(src, dest)
    shaders = ASSETS / 'core/shader'
    for suffix in ('vs.sc', 'varying.def'):
        copy(base / f'shader/font_{suffix}', shaders / f'sprite_{suffix}')
    copy(ROOT / 'tools/hg/shaders/sprite_fs.sc', shaders / 'sprite_fs.sc')
    for file in ('smoke.tga', 'solid_bubble_color.png', 'glow_additive.tga'):
        copy(SRC / 'graphics' / file, ASSETS / 'ui' / file)
    for folder in ('audio', 'ui'):
        for src in (SRC / folder).rglob('*'):
            if src.suffix.lower() == '.wav':
                sound(src, ASSETS / src.relative_to(SRC))
            elif src.suffix.lower() in ('.png', '.jpg', '.ttf', '.ogg'):
                copy(src, ASSETS / src.relative_to(SRC))
                if src.parent == SRC / 'ui/minimaps' and src.suffix.lower() == '.png':
                    # Preserve the cached map's exact aspect ratio in the HUD and level picker.
                    write(ASSETS / (src.relative_to(SRC).as_posix() + '.meta'),
                          json.dumps({'profiles': {'default': {'type': 'Copy'}}}) + '\n')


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


def main():
    from convert import convert
    core()
    locales()
    convert()
    print(f'Compare {ASSETS} with {ROOT / "assets"} before incorporating changes.')


if __name__ == '__main__':
    main()
