"""Import GameStart meshes, bake instance hierarchies and write HARFANG scenes."""
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from tempfile import TemporaryDirectory
import hashlib
import json
import math
import os
import re
import subprocess

from build import WORK, HG, copy, write
from import_legacy import SRC, ASSETS
from nms import items, params, read

NONE = 0xffffffff
REMAP = 'data/maps/diffuse_scratched_metal.jpg=graphics/bumped_metal_color.jpg'
IMPORTER = HG / 'install/gltf_importer/gltf_importer.exe'


def extractor():
    if 'GS_CONVERT' in os.environ:
        return Path(os.environ['GS_CONVERT'])
    source = Path(os.environ.get('GS_CONVERT_SOURCE', 'S:/works/engine-neogs/source/tools/gs-convert'))
    build = WORK / 'converter-x64'
    subprocess.run(['cmake', '-S', source, '-B', build,
                    '-A', 'x64', '-DGS_CONVERT_TESTS=OFF'], check=True)
    subprocess.run(['cmake', '--build', build, '--config', 'Release', '--parallel'], check=True)
    return build / 'Release/gs-convert.exe'


def serialize(value):
    """Emit Lua data tables with explicit string keys, including reserved words."""
    if isinstance(value, dict):
        return '{' + ','.join('[' + serialize(k) + ']=' + serialize(v) for k, v in value.items()
                              if v is not None) + '}'
    if isinstance(value, list):
        return '{' + ','.join(map(serialize, value)) + '}'
    return json.dumps(value, ensure_ascii=False, allow_nan=False)


def import_models(models):
    tool = extractor()
    # Invalidate GLBs on material and shader edits as well as mesh edits.
    fingerprint = hashlib.sha256()
    for path in [tool, IMPORTER, *sorted(SRC.rglob('*'))]:
        if path.is_file() and path.suffix.lower() in ('.nmg', '.nsa', '.nmm', '.jpg', '.png', '.tga', '.exe'):
            fingerprint.update(path.name.encode())
            fingerprint.update(path.read_bytes())
    version = fingerprint.hexdigest() + REMAP
    cache = WORK / 'models'
    cache.mkdir(exist_ok=True)
    def process(name):
        key = re.sub('[^a-z0-9_]+', '_', name.lower()[:-4])
        target = cache / (key + '.json')
        if target.exists():
            data = json.loads(target.read_bytes())
            if data['version'] == version and all((ASSETS / p).is_file() for p in data['outputs']):
                return data['scene']
        with TemporaryDirectory(dir=cache) as tmp:
            glb = Path(tmp) / 'model.glb'
            result = subprocess.run([tool, 'export', '--asset-root', SRC, '--input', name,
                                     '--output', glb, '--remap', REMAP], stdout=subprocess.PIPE, check=True)
            out = Path(tmp) / 'models' / key
            out.mkdir(parents=True)
            subprocess.run([IMPORTER, '-quiet', '-out', out, '-base-resource-path', tmp,
                            '-shader', 'core/shader/openpbr.hps', glb], stdout=subprocess.PIPE, check=True)
            scene = json.loads((out / 'model.scn').read_bytes())
            outputs = []
            for src in out.iterdir():
                if src.suffix not in ('.scn', '.mat'):
                    outputs.append(src.relative_to(tmp).as_posix())
                    copy(src, ASSETS / outputs[-1])
            write(cache / (key + '.report.json'), result.stdout.decode())
            write(target, json.dumps(dict(scene=scene, outputs=outputs, version=version)))
            return scene
    with ThreadPoolExecutor(6) as pool:
        return dict(zip(models, pool.map(process, models)))


def materialize(name, scene):
    obj, = scene['objects']
    for info, mat in zip(obj['material_infos'], obj['materials']):
        values = {v['name']: v['value'] for v in mat['values']}
        color = values['uBaseOpacityColor']
        emission = values['uSelfColor'][:3] + [75]
        mat['textures'] = [t for t in mat.get('textures', []) if t['name'] in ('uSelfMap', 'uBaseOpacityMap')]
        if mat['textures']:
            tex = mat['textures'][0]
            tex.update(name='uBaseOpacityMap', stage=0)
            mat['textures'] = [tex]
        key = name.lower()
        effect = 0
        threshold = 0
        metal = info['name'].endswith('_metal.nmm')
        if 'background' in key or '/back_' in key:
            color = [0.07, 0.13, 0.18, 1]
            effect = 2
        if 'blocks.nmm' in info['name']:
            effect = 3
        if 'crate' in key:
            color = [1, 0.6, 0.06, 1]
            emission = [1, 0.52, 0.02, 75]
        if 'thrust_flame' in key or 'lazerbeam' in key or 'particle_' in key or 'god_ray' in key or 'pod_shield' in key:
            mat.update(blend_mode='add', write_z=False, face_culling='disabled')
            emission = [0, 0, 0, 0]
            effect = 1
        if 'thrust_flame' in key:
            mat['blend_mode'] = 'alpha'
            effect = 4
        if 'god_ray' in key:
            mat['blend_mode'] = 'alpha'
            color[3] = 0.095
            effect = 5
        if 'bonus' in key or 'deadzone' in key:
            emission = [*color[:3], 40]
        if info['name'] in ('graphics/tree_mobile.nmm', 'graphics/pine_needles.nmm'):
            # Self illumination is the RGB of the same cutout texture, not an extra white light.
            threshold = 0.5 if 'tree_mobile' in info['name'] else 0.1
            effect = 6
            mat.update(blend_mode='opaque', face_culling='disabled', write_z=True)
            emission = [0, 0, 0, 0]
        mat['values'] = [dict(name='uOpenPBR' + k, type='vec4', value=v)
                         for k, v in dict(BaseColor=color, Base=[1, 0, 0.56 if metal else 0, 1],
                                          Specular=[0.85, 0.24, 1.5, effect] if metal else [0.35, 0.48, 1.5, effect],
                                          SpecularColor=[1, 1, 1, threshold], Emission=emission).items()]
    return obj


def playable(scene):
    return [i for i in items(scene) if i['active'] and not i['helper']
            and i['kind'] not in ('MConstraint', 'MLight') and i['name'] != 'shield_col']


def scene_data(source, objects):
    meta = params(source['ScriptUnit'])
    meta['nodes'] = []
    sky = source['Globals']
    def rgb(key):
        return [round(255 * c) for c in sky.vector(key)] + [255]
    scn = dict(nodes=[], transforms=[], objects=[], collisions=[], rigid_bodies=[], cameras=[],
               canvas=dict(clear_color=True, clear_z=True, color=rgb('FogColor')),
               environment=dict(ambient=rgb('AmbientColor'), fog_color=rgb('FogColor'),
                                fog_near=sky.get('FogNear', 100), fog_far=sky.get('FogFar', 250),
                                brdf_map='core/pbr/brdf.dds', probe=dict(type='sphere', parallax=0,
                                pos=[0]*3, rot=[0]*3, scl=[1]*3, irradiance_map='core/pbr/probe.hdr.irradiance',
                                radiance_map='core/pbr/probe.hdr.radiance')))
    def add(key, obj):
        scn[key].append(obj)
        return len(scn[key])-1

    def expand(scene, anchor=None, template=None):
        batch = playable(scene)
        base = len(scn['nodes'])
        lookup = {i['id']: base+n for n, i in enumerate(batch)}
        children = []
        for i in batch:
            idx = len(scn['nodes'])
            parent = lookup.get(i['parent'], anchor)
            role, model = i['name'], i['model']
            pos, rot, scale = i['pos'], i['rot'], i['scl']
            if role == 'player':
                # Bullet drives a world-space root. Preserve the spawn transform.
                pos = [a+b for a,b in zip(scn['transforms'][anchor]['pos'], pos)]
                parent = None
            if role == 'background Atmosphere Layer':
                # The original screen-space gradient is supplied by the sky pass.
                model = None
            if role == 'homing_mine':
                pos = scn['transforms'][anchor]['pos']
                parent = None
            tr = dict(parent=parent, pos=pos, rot=list(map(math.degrees, rot)), scl=scale)
            parts = [add('transforms', tr)] + [NONE]*5
            name = f'{idx}_{role}'
            hidden = role in ('flame_item_l', 'flame_item_m', 'flame_item_r', 'pod_body_wounded', 'shield_mesh')
            node = dict(idx=idx, name=name, components=parts, disabled=hidden)
            add('nodes', node)
            if model:
                parts[2] = add('objects', objects[model])
            if role == 'game_camera':
                parts[1] = add('cameras', dict(fov=2*math.atan(1/(i['zoom'] or 5.14)), ortho=False,
                                               size=1, zrange=dict(znear=4, zfar=420)))
                scn['environment']['current_camera'] = idx
            # The handler is a joint anchor. Its dummy box would trap the landing legs.
            # Use its co-located kinematic child as the physical platform and anchor.
            shapes = [] if role == 'elevator_handler' else i['shapes']
            if shapes:
                mode = i['mode'].lower()
                # The GameStart MobileRotary script changes the authored mode during setup.
                if i['script'] == 'MobileRotary' and i['params'].get('is_physic'):
                    mode = 'dynamic'
                parts[4] = add('rigid_bodies', dict(type=mode, linear_damping=0.1, angular_damping=0.12,
                                friction=0.68, restitution=0.1 if role=='player' else 0.45,
                                continuous_collision_detection=role=='player'))
                node['collisions'] = []
                for shape in shapes:
                    mesh = shape.get('Mesh')
                    path = Path(objects[mesh]['name']).with_suffix('.physics').as_posix() if mesh else ''
                    collision = dict(type={'Box':'cube', 'Sphere':'sphere', 'Mesh':'mesh', 'Convex':'mesh'}[shape.get('Type')],
                                    mass=shape.get('Mass', 1) if mode=='dynamic' else 0, path=path,
                                    pos=shape.vector('Position'), rot=shape.vector('Rotation'), scl=shape.vector('Dimensions'))
                    node['collisions'].append(dict(idx=add('collisions', collision)))
            meta['nodes'].append(dict(key=name, role=role, group=anchor, template=template, script=i['script'],
                                      link=parent, args=i['params'] or None, body=bool(shapes), model=model))
            if i['template']:
                children.append((read(SRC / i['template']), idx, Path(i['template']).stem))
        for child in children:
            expand(*child)
    expand(source)
    roles = [n['role'] for n in meta['nodes']]
    for required in ('player', 'homebase', 'game_camera', 'Artifact'):
        if required not in roles:
            raise ValueError(f'Missing {required} in {meta["level_name"]}')
    return scn, meta


def studio_files(scn, path):
    """Open the perspective viewport facing the landing pad, clear of the terrain."""
    player = next(n for n in scn['nodes'] if n['name'].endswith('_player'))
    x, y, _ = scn['transforms'][player['components'][0]]['pos']
    y = round(y + 8, 5)
    views = dict(scale=0.05, perspective_fov=math.radians(45), orthographic_size=40,
                 current_camera=0, perspective=[1,0,0,x, 0,1,0,y, 0,0,1,-45],
                 top=[1,0,0,x, 0,0,-1,y+60, 0,1,0,0],
                 bottom=[1,0,0,x, 0,0,1,y-60, 0,-1,0,0],
                 left=[0,0,1,x-60, 0,1,0,y, -1,0,0,0],
                 right=[0,0,-1,x+60, 0,1,0,y, 1,0,0,0],
                 front=[1,0,0,x, 0,1,0,y, 0,0,1,-60],
                 back=[-1,0,0,x, 0,1,0,y, 0,0,-1,60])
    write(path.with_suffix('.scn.editor'), json.dumps(dict(editor=dict(views=views)), indent=2) + '\n')
    config = dict(bloom_bias=0.41, bloom_intensity=0.68, bloom_threshold=0.61,
                  compositing_params0=[0.23,0.68,1.44,0], compositing_params1=[0.034,7.5,0.69,0],
                  compositing_params2=[0.33,0.12,0.67,0.28], compositing_params3=[0]*4,
                  exposure=1, gamma=1.94, max_distance=26, motion_blur=0.08,
                  sample_count=2, taa_weight=0.1, tone_mapping_operator='linear', z_thickness=0.08)
    write(path.with_suffix('.scn.aaa'), json.dumps(config, indent=2) + '\n')


def convert():
    project = dict(recent_files=['levels/level_0.scn'], run_lua_in_editor=False)
    # Studio saves this file without a trailing newline.
    write(ASSETS / 'project.prj', json.dumps(project, indent='\t'))
    levels = [read(SRC / f'levels/level_{i}.nms') for i in range(24)]
    templates = {i['template'] for s in levels for i in playable(s) if i['template']}
    nodes = [i for s in levels + [read(SRC/t) for t in sorted(templates)] for i in playable(s)]
    physics = {sh.get('Mesh') for i in nodes for sh in i['shapes'] if sh.get('Mesh')}
    models = sorted({i['model'] for i in nodes if i['model']} | physics)
    imported = import_models(models)
    objects = {k: materialize(k, v) for k, v in imported.items()}
    for name in sorted(physics):
        geo = objects[name]['name']
        collision = dict(type='tree', input=[dict(type='triangle', geometry=geo,
                         matrix=[1,0,0,0, 0,1,0,0, 0,0,1,0, 0,0,0,1])])
        write((ASSETS / geo).with_suffix('.physics'), json.dumps(dict(collision=collision)))
    for i, level in enumerate(levels):
        scn, meta = scene_data(level, objects)
        path = ASSETS / f'levels/level_{i}'
        write(path.with_suffix('.scn'), json.dumps(scn, indent=1))
        studio_files(scn, path)
        write(path.with_suffix('.lua'), 'return ' + serialize(meta) + '\n')
        print(f'Level {i}: {len(scn["nodes"])} nodes, {len(scn["collisions"])} shapes')
    print(f'{len(models)} models, {len(templates)} templates, {len(levels)} scenes')
