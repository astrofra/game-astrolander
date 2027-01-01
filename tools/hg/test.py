"""Check the game with the installed Lua host or the local Bullet build."""
import argparse
import json
import os
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory
from zipfile import ZipFile

from build import ARCHIVE, INSTALLER, ROOT, WORK, runtime
from bevel import edge_masks, normal


def check_edges():
    a, b, c = (0, 0, 0), (1, 0, 0), (0, 1, 0)
    for d, wanted in [((0, 0, -1), [4, 4]), ((0, 0, 1), [0, 0]), ((0, -1, 0), [0, 0])]:
        faces = [(a, b, c), (b, a, d)]
        if edge_masks(faces, [normal(*face) for face in faces]) != wanted:
            raise RuntimeError(f'Incorrect edge mask for {faces}')
    print('Passed convex, concave and coplanar edge selection')


def check(label, command, marker, cwd=ROOT, env=None):
    log = WORK / f'test-{label}.log'
    with log.open('wb') as out:
        run = subprocess.run(command, cwd=cwd, stdout=out, stderr=subprocess.STDOUT, env=env, timeout=120)
    data = log.read_text('utf8', errors='replace')
    if run.returncode or marker not in data:
        raise RuntimeError(f'{label} failed, see {log}\n{data[-1200:]}')
    print(f'Passed {label} ({log.name})')
    return data


def screenshot(name, dest):
    out = ROOT / 'img/harfang' / (dest + '.png')
    out.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run(['ffmpeg', '-v', 'error', '-y', '-i', WORK / (name + '.tga'),
                    '-frames:v', '1', '-pix_fmt', 'rgb24', out], check=True)


def changed_pixels(before, after, threshold, crop=None):
    def luminance(name):
        area = ['-vf', 'crop=' + crop] if crop else []
        return subprocess.check_output(['ffmpeg', '-v', 'error', '-i', WORK / (name + '.tga'),
                                        *area, '-frames:v', '1', '-pix_fmt', 'gray', '-f', 'rawvideo', '-'])
    return sum(abs(a - b) >= threshold for a, b in zip(luminance(before), luminance(after), strict=True))


def check_lighting(game):
    for label, before, after, threshold in [('SSR', 'probe', 'reflected', 12), ('Surface', 'aoonly', 'shaded', 12),
                                            ('Chamfer', 'nobevel', 'shaded', 6),
                                            ('Scattering', 'noscatter', 'shaded', 3), ('Stone grain', 'nograin', 'shaded', 3),
                                            ('Stone relief', 'flatgrain', 'shaded', 3)]:
        changed = changed_pixels(before, after, threshold)
        if changed < 1000:
            raise RuntimeError(f'{label} made too little difference ({changed} pixels)')
        print(f'Passed {label} comparison ({changed} pixels)')

    # Equal-sized patches immediately below the level 7 launch pad and
    # farther down its flat face. Only normal and roughness detail differs.
    polished = changed_pixels('flatgrain', 'shaded', 3, '280:12:500:430')
    flat = changed_pixels('flatgrain', 'shaded', 3, '280:12:500:488')
    if flat < 50 or polished > flat // 4:
        raise RuntimeError(f'Unexpected stone relief ({polished} edge, {flat} face)')
    print(f'Passed curvature polish ({polished} edge, {flat} face)')

    # Fixed sky patch, clear of the HUD, geometry and silhouettes. The same
    # blue noise tile should return after 64 submissions.
    for frame in (136, 137, 200):
        check(f'grain{frame}', game + ['--level=7', '--fixed', f'--frames={frame}', f'--capture=build/grain{frame}'],
              f'Astrolander frames\t{frame}')
    sky = '100:96:432:220'
    adjacent = changed_pixels('grain136', 'grain137', 3, sky)
    repeat = changed_pixels('grain136', 'grain200', 3, sky)
    if adjacent < 2000 or repeat > adjacent // 5:
        raise RuntimeError(f'Unexpected blue noise sequence ({adjacent} changed, {repeat} on repeat)')
    print(f'Passed animated blue noise ({adjacent} changed, {repeat} on repeat)')
    screenshot('grain136', 'finish')


def check_foliage(game):
    def capture(level, mode, frames=136):
        name = f'plants-{level}-{mode}-{frames}'
        check(name, game + [f'--level={level}', '--fixed', f'--frames={frames}', f'--lighting={mode}',
                            '--capture=build/' + name], f'Astrolander frames\t{frames}')
        return name

    # Compare identical camera and simulation ticks. The tree silhouettes in
    # the distance have much lower contrast than the foreground cutouts.
    bush = capture(0, 'shaded')
    crown = '140:72:760:342'
    moved = changed_pixels(bush, capture(0, 'still'), 6, crown)
    later = changed_pixels(bush, capture(0, 'shaded', 196), 6, crown)
    trees = changed_pixels('reflected', capture(2, 'still'), 3, '320:80:310:0')
    water, still = capture(19, 'shaded'), capture(19, 'still')
    tips = changed_pixels(water, still, 6, '140:32:330:406')
    roots = changed_pixels(water, still, 6, '140:16:330:552')
    if min(moved, later, tips) < 200 or trees < 40 or roots > tips // 4:
        raise RuntimeError(f'Unexpected foliage movement ({moved}, {later}, {trees}, {tips}, {roots})')
    print(f'Passed foliage motion (bush {moved}, later {later}, trees {trees}, tips {tips}, roots {roots})')


def check_native(folder):
    """Run the no-console host with a finite frame count in an isolated copy."""
    config = folder / 'data/bootstrap.json'
    original = config.read_bytes()
    bootstrap = json.loads(original)
    bootstrap['args'] += ['--level=0', '--fixed', '--mute', '--frames=38', '--capture=check-native']
    try:
        config.write_text(json.dumps(bootstrap), encoding='utf8')
        subprocess.run([folder / 'Astrolander.exe'], cwd=folder, check=True, timeout=60)
        if (folder / 'check-native.tga').stat().st_size < 4096:
            raise RuntimeError('No frame captured by the GUI launcher')
    finally:
        config.write_bytes(original)
    print('Passed GUI launcher')


def check_installer():
    import winreg
    uninstall = r'Software\Microsoft\Windows\CurrentVersion\Uninstall\Astrofra.Astrolander.Harfang_is1'
    for view in (winreg.KEY_WOW64_32KEY, winreg.KEY_WOW64_64KEY):
        try:
            with winreg.OpenKey(winreg.HKEY_CURRENT_USER, uninstall, 0, winreg.KEY_READ | view):
                raise RuntimeError('Run the installer check on a machine without an existing Astrolander install')
        except FileNotFoundError:
            pass
    silent = ['/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART']
    with TemporaryDirectory(prefix='setup check ', dir=WORK) as tmp:
        folder = Path(tmp) / 'Astrolander'
        subprocess.run([INSTALLER, *silent, '/NOICONS', '/TASKS=', '/LANG=fr', f'/DIR={folder}',
                        f'/LOG={WORK / "test-setup.log"}'], check=True, timeout=180)
        save = folder / 'save/pilot.txt'
        try:
            save.parent.mkdir(exist_ok=True)
            save.write_text('name=SetupTest\n', encoding='utf8')
            check_native(folder)
        finally:
            subprocess.run([folder / 'unins000.exe', *silent, f'/LOG={WORK / "test-uninstall.log"}'],
                           check=True, timeout=120)
        if (folder / 'Astrolander.exe').exists() or save.read_text(encoding='utf8') != 'name=SetupTest\n':
            raise RuntimeError('Uninstall failed or changed the pilot save')
        print('Passed Inno Setup installation, uninstall and save preservation')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--shots', action='store_true', help='Refresh documentation images using FFmpeg')
    parser.add_argument('--archive', action='store_true', help='Also extract and run the Windows ZIP')
    parser.add_argument('--installer', action='store_true', help='Install, launch and uninstall the Windows build')
    parser.add_argument('--audio', action='store_true', help='Enable audio during the UI and campaign runs')
    args = parser.parse_args()
    WORK.mkdir(exist_ok=True)
    check_edges()
    lua = runtime()
    print(f'Using {lua}')
    with TemporaryDirectory(dir=WORK) as tmp:
        check('save', [lua, ROOT / 'tools/hg/save_test.lua'], 'VERIFIED save', tmp,
              dict(os.environ, LUA_PATH=str(ROOT / 'src/?.lua') + ';;'))
    # Keep reference captures independent of the desktop and pilot preferences.
    game = [lua, 'src/main.lua', '--windowed'] + ([] if args.audio else ['--mute'])
    check('campaign', game + ['--verify'], 'VERIFIED campaign')
    check('menus', game + ['--ui_test'] + (['--shots'] if args.shots else []), 'VERIFIED interface')
    if args.shots:
        for name in ('title', 'flight', 'story', 'select', 'paused'):
            screenshot(name + '-en', name)
        screenshot('options-jp', 'options')
        check('underwater', game + ['--level=19', '--fixed', '--frames=160', '--capture=build/deep'],
              'Astrolander frames\t160')
        screenshot('deep', 'underwater')
        for level, lighting in [(7, 'unbaked'), (7, 'shaded'), (7, 'ao'), (7, 'aoonly'), (7, 'noscatter'),
                                (7, 'nograin'), (7, 'flatgrain'), (7, 'nobevel'), (7, 'curvature'), (7, 'thickness'),
                                (2, 'ssgi'), (2, 'ssr'),
                                (2, 'shadows'), (2, 'probe'), (2, 'shaded')]:
            name = 'reflected' if (level, lighting) == (2, 'shaded') else lighting
            log = check(name, game + [f'--level={level}', '--fixed', '--frames=136', '--lighting=' + lighting,
                                      '--capture=build/' + name], 'Astrolander frames\t136')
            # Variant 5 combines base color (bit 0) with the UV1 map (bit 2).
            if level == 7 and ('openpbr_var-5_pipe' in log) != (lighting != 'unbaked'):
                raise RuntimeError(f'Unexpected OpenPBR ambient variant for {lighting}')
            if name not in ('nograin', 'flatgrain', 'noscatter'):
                screenshot(name, name)
        check_lighting(game)
        check_foliage(game)
    if args.archive:
        # Only extract the archive generated by build.py. Keep all tests away from the pilot save.
        with TemporaryDirectory(prefix='package check ', dir=WORK) as tmp:
            with ZipFile(ARCHIVE) as z:
                z.extractall(tmp)
            folder = Path(tmp) / 'Astrolander'
            check_native(folder)
            launcher = folder / 'Astrolander.bat'
            pilot = folder / 'save/pilot.txt'
            title = [launcher, '--title', '--mute', '--frames=40']
            check('archive-title', title, 'Display borderless ', tmp)
            original = pilot.read_text(encoding='utf8')
            if 'fullscreen=true' not in original:
                raise RuntimeError('Missing default display preference')
            pilot.write_text(original.replace('fullscreen=true', 'fullscreen=false'), encoding='utf8')
            check('archive-window', title, 'Display windowed 1280x720', tmp)
            check('archive-override', title + ['--fullscreen'], 'Display borderless ', tmp)
            data = check('archive-tour', [launcher, '--tour'], 'Level\t23\tnodes', tmp)
            if 'Display windowed 1280x720' not in data:
                raise RuntimeError('A temporary override changed the pilot preference')
            if data.count('Level\t') != 24 or 'Astrolander frames' not in data:
                raise RuntimeError('Packaged campaign did not load exactly 24 scenes')
    if args.installer:
        check_installer()


if __name__ == '__main__':
    main()
