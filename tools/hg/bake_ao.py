"""Bake AO, signed curvature and thickness for the scenery on UV1."""
import argparse
from collections import defaultdict
import hashlib
import json
import os
from pathlib import Path
import shutil
import struct
import subprocess
from tempfile import TemporaryDirectory

from build import ASSETS, HG, WORK, copy, write
from bevel import mark_edges

# Local distances, independent of the per-instance transforms in the scene.
# AO distance, curvature radius, thickness range.
SCENERY = {'graphics/blocks.nmm': (7, 1.45, 5.5),
           'graphics/greece_column.nmm': (1.4, 0.22, 1.4),
           'graphics/egypt.nmm': (1.4, 0.22, 1.4)}
# These three pristine imports contain an unused second UV set. Keep the
# original data in legacy/ and never silently replace a new Studio unwrap.
LEGACY_UV1 = {
    'e6a1c60a2043e6a7d9375454828f398a49f1c252172c5171ed3b0f9db3993d33',
    '3bd1b315723e1977d4219d577832d58d05a2be82027e4832685b4e1cb0a19f35',
    '6982af2834a0617e04eacbcb872c88399f9a4efb9280a907f8a6299ef32853c9',
}


def collect(root):
    jobs = defaultdict(set)
    baked = set()
    materials = {}
    scenes = {}
    for path in sorted((root / 'levels').glob('level_*.scn')):
        scene = json.loads(path.read_bytes())
        for obj in scene['objects']:
            for info, mat in zip(obj['material_infos'], obj['materials'], strict=True):
                if info['name'] not in SCENERY or mat['program'] != 'core/shader/openpbr.hps':
                    continue
                model = Path(obj['name'])
                if model.is_absolute() or '..' in model.parts or model.suffix != '.geo':
                    raise ValueError(f'Unexpected model path {model}')
                ambient = model.with_suffix('.ao.png').as_posix()
                for tex in mat.get('textures', []):
                    if tex['name'] == 'uAmbientMap':
                        if tex['path'] != ambient:
                            raise ValueError(f'Custom ambient map for {model} in {path}')
                        baked.add(model)
                jobs[model].add(path.relative_to(root))
                materials[model] = info['name']
                scenes[path.relative_to(root)] = scene
                spec = next(v['value'] for v in mat['values'] if v['name'] == 'uOpenPBRSpecular')
                if spec[:2] == [0.35, 0.48]:
                    spec[:2] = [0.68, 0.55]
    if not jobs:
        raise ValueError(f'No static scenery in {root}')
    return jobs, materials, scenes, baked


def atlas_size(geo, distance):
    # UV1 increases file size on a rebake. Use the source polygon count.
    with geo.open('rb') as f:
        magic, version, vertices = struct.unpack('<5sII', f.read(13))
        if magic != b'HGFF ' or version != 2:
            raise ValueError(f'Expected HARFANG source geometry v2 in {geo}')
        f.seek(12 * vertices, 1)
        polygons, = struct.unpack('<I', f.read(4))
    if distance < 2 or polygons <= 100:
        return 256
    return 1024 if polygons > 1500 else 512


def bake(tool, root, check=False):
    jobs, materials, scenes, baked = collect(root)
    WORK.mkdir(exist_ok=True)
    with TemporaryDirectory(dir=WORK) as tmp:
        stage = Path(tmp)
        for path, scene in scenes.items():
            write(stage / path, json.dumps(scene, indent=1))

        # Let the native tool handle all scene references, including instances
        # of the same prop across multiple levels. Stage the entire batch first.
        outputs = []
        for i, model in enumerate(sorted(jobs), 1):
            geo = stage / model
            copy(root / model, geo)
            png = model.with_suffix('.ao.png')
            distance, radius, thickness = SCENERY[materials[model]]
            size = atlas_size(geo, distance)
            cmd = [tool, geo, '--output', geo, '--asset-root', stage,
                   '--size', str(size), '--distance', str(distance), '--padding', '3', '--samples', '48',
                   '--surface', '--curvature-radius', str(radius), '--thickness-distance', str(thickness)]
            # The legacy importer can reuse a previously baked mesh from its
            # model cache while regenerating the scene without texture bindings.
            cached = root == (WORK / 'imported').resolve() and (root / png).is_file()
            if model in baked or cached or hashlib.sha256(geo.read_bytes()).hexdigest() in LEGACY_UV1:
                cmd.append('--replace-uv1')
            for path in sorted(jobs[model]):
                cmd.extend(['--scene', stage / path])
            print(f'[{i}/{len(jobs)}] {model.name} ({size})', flush=True)
            subprocess.run(cmd, check=True)
            if materials[model] == 'graphics/blocks.nmm':
                mark_edges(geo)
            outputs.extend([model, png, png.with_suffix('.png.meta')])

        for path in scenes:
            # Keep the same JSON formatting as convert.py.
            write(stage / path, json.dumps(json.loads((stage / path).read_bytes()), indent=1))
            outputs.append(path)
        changed = [p for p in outputs if not (root / p).is_file() or
                   (root / p).read_bytes() != (stage / p).read_bytes()]
        if check and changed:
            raise RuntimeError('Stale AO outputs\n' + '\n'.join(map(str, changed)))
        for path in changed:
            copy(stage / path, root / path)
        print(f'{len(jobs)} models, {len(scenes)} scenes, {len(changed)} files updated')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--assets', type=Path, default=ASSETS)
    local = WORK / 'sdk/geo_ao/geo_ao.exe'
    parser.add_argument('--tool', type=Path, default=os.environ.get('HARFANG_GEO_AO') or
                        (local if local.exists() else shutil.which('geo_ao') or HG / 'install/geo_ao/geo_ao.exe'))
    parser.add_argument('--check', action='store_true', help='Rebake in a temporary directory and compare bytes')
    args = parser.parse_args()
    if not args.tool.is_file():
        parser.error('Build the HARFANG 4.1.1 geo_ao target and pass --tool or set HARFANG_GEO_AO')
    bake(args.tool.resolve(), args.assets.resolve(), args.check)


if __name__ == '__main__':
    main()
