"""Original periodic environment art; --write regenerates, --check audits committed pixels.

landscape.py paints the layers; this file owns the inventory, the manifest and the integrity checks.
"""
import argparse
import hashlib
import json
from pathlib import Path

from concurrent.futures import ProcessPoolExecutor

from PIL import Image

import landscape

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / 'main/background_presets'
LICENSE = 'Original work generated for Rider; no third-party input.'
SIZE = (1024, 512)
LARGE = (2048, 1024)
THUMB = (256, 128)
FILES = [f'layer{i}' for i in range(1, 6)] + ['foreground', 'thumb']
PRESETS = {'meadow': (5471, 'Meadow'), 'quarry': (5472, 'Quarry'), 'city': (5473, 'City'), 'volcano': (5474, 'Volcano')}


def size_of(filename):
    """The sky and the optional foreground are soft and stay small; the four landscape layers are drawn large."""
    return THUMB if filename == 'thumb' else SIZE if filename in ('layer1', 'foreground') else LARGE


def thumbnail(layers):
    """The card shows the world as the player sees it: without the foreground, which hides the road."""
    result = layers[0].resize(LARGE, Image.Resampling.BICUBIC)
    for layer in layers[1:5]:
        result.alpha_composite(layer)
    return result.resize(THUMB, Image.Resampling.LANCZOS)


def compact(image):
    """Colours in steps of four and soft edges in steps of eight: no visible difference, a third less to
    download. The sky keeps every value, because its long gradients would show bands."""
    colour = [min(255, (v+2)//4*4) for v in range(256)]
    alpha = [min(254, max(1, (v+4)//8*8)) if 0 < v < 255 else v for v in range(256)]
    rounded = image.point(colour*3+alpha)
    empty = Image.new('RGBA', image.size)
    return Image.composite(rounded, empty, rounded.getchannel('A').point([0]+[255]*255))


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def generator():
    """One hash over both source files, so changed painting code cannot pass with old pixels."""
    source = Path(__file__)
    return hashlib.sha256(source.read_bytes()+source.with_name('landscape.py').read_bytes()).hexdigest()


def paint(job):
    preset, slot = job
    return landscape.paint(preset, slot, PRESETS[preset][0], size_of(FILES[slot]))


def write():
    OUT.mkdir(parents=True, exist_ok=True)
    presets = []
    jobs = [(preset, slot) for preset in PRESETS for slot in range(6)]
    with ProcessPoolExecutor(6) as pool:
        painted = dict(zip(jobs, pool.map(paint, jobs)))
    for preset, (seed, name) in PRESETS.items():
        folder = OUT/preset
        folder.mkdir(exist_ok=True)
        layers = [painted[preset, slot] for slot in range(6)]
        layers = layers[:1]+[compact(layer) for layer in layers[1:]]
        images = layers+[thumbnail(layers)]
        entries = {}
        for filename, image in zip(FILES, images):
            path = folder/f'{filename}.png'
            image.save(path, optimize=True)
            entries[filename] = {'sha256':digest(path), 'rgba_sha256':hashlib.sha256(image.tobytes()).hexdigest()}
        presets.append({'id':preset, 'name':name, 'seed':seed, 'files':entries})
    manifest = {'version':1, 'license':LICENSE, 'generator':'tools/art/background_presets.py + landscape.py',
                'generator_sha256':generator(), 'size':list(SIZE), 'large_size':list(LARGE), 'thumbnail_size':list(THUMB),
                'presets':presets}
    (OUT/'manifest.json').write_text(json.dumps(manifest, indent=2)+'\n', encoding='utf-8')


def check(out=OUT):
    errors = []
    try:
        manifest = json.loads((out/'manifest.json').read_text(encoding='utf-8'))
        if manifest.get('license') != LICENSE or (out/'License.txt').read_text().strip() != LICENSE:
            errors.append('license differs')
        if manifest.get('generator_sha256') != generator():
            errors.append('generator differs')
        if manifest.get('version') != 1 or manifest.get('size') != list(SIZE) or manifest.get('large_size') != list(LARGE) or manifest.get('thumbnail_size') != list(THUMB):
            errors.append('layout differs')
        if [p['id'] for p in manifest['presets']] != list(PRESETS):
            errors.append('preset inventory differs')
        expected = {'manifest.json','PROVENANCE.md','License.txt'} | set(PRESETS)
        if {p.name for p in out.iterdir()} != expected:
            errors.append('unexpected root files')
        for preset in manifest['presets']:
            folder = out/preset['id']
            if set(preset['files']) != set(FILES) or {p.name for p in folder.iterdir()} != {f'{n}.png' for n in FILES}:
                errors.append('file inventory differs')
                continue
            images = []
            for filename in FILES:
                path = folder/f'{filename}.png'
                image = Image.open(path)
                if image.mode != 'RGBA' or image.size != size_of(filename):
                    errors.append(f'{preset["id"]}/{filename}: dimensions or mode differ')
                    continue
                images.append(image)
                actual = {'sha256':digest(path),'rgba_sha256':hashlib.sha256(image.tobytes()).hexdigest()}
                if preset['files'][filename] != actual:
                    errors.append(f'{preset["id"]}/{filename}: pixels differ')
                if filename == 'layer1' and image.crop((0, 0, image.width, 1)).getcolors(1) is None:
                    errors.append(f'{preset["id"]}/{filename}: the upper edge is not one colour')
                if filename != 'thumb':
                    if image.crop((0, 0, 1, image.height)).tobytes() != image.crop((image.width-1, 0, image.width, image.height)).tobytes():
                        errors.append(f'{preset["id"]}/{filename}: repeat seam')
                    alpha = image.getchannel('A')
                    if filename == 'layer1':
                        if alpha.getextrema() != (255,255):
                            errors.append('sky is not opaque')
                    elif alpha.crop((0, 0, image.width, 1)).getextrema() != (0,0) or alpha.getextrema() != (0,255):
                        errors.append('overlay alpha differs')
            if len(images) == 7 and images[-1].tobytes() != thumbnail(images[:6]).tobytes():
                errors.append('thumbnail differs from layers')
    except (OSError, ValueError, KeyError, TypeError) as exc:
        errors.append(str(exc))
    return errors


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--write', action='store_true')
    parser.add_argument('--check', action='store_true')
    args = parser.parse_args()
    if args.write:
        write()
    if args.check:
        failures = check()
        print('\n'.join(failures) if failures else 'background presets: PASS')
        raise SystemExit(bool(failures))
