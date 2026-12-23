"""Original driving effects and the finish gate (#742); --write regenerates, --check audits committed pixels and files."""
import argparse
import math
from pathlib import Path
import random

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

from landscape import clamp, mix, solid

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT/'main/effects'
SS = 4
SEED = 7420
GATE = (4.4, 4.6)  # m
PPM = 96
FONT = ROOT/'main/editor/web/fonts/baloo2-extrabold.ttf'


def puff():
    """A soft, lumpy cloud in near white; the effect tints it with the colour of the ground."""
    n, rng = 96, random.Random(SEED)
    mask = Image.new('L', (n, n), 0)
    for _ in range(26):
        a, d = rng.random()*math.tau, n*.31*math.sqrt(rng.random())
        r = n*rng.uniform(.07, .13)*(1.25-d/n*1.6)
        blob = Image.new('L', (n, n), 0)
        x, y = n/2+math.cos(a)*d, n/2+math.sin(a)*d
        ImageDraw.Draw(blob).ellipse((x-r, y-r, x+r, y+r), fill=rng.randrange(46, 96))
        mask = ImageChops.add(mask, blob.filter(ImageFilter.GaussianBlur(4)))
    mask = mask.point(lambda v: round(min(v, 215)))
    image = Image.new('RGBA', (n, n))
    alpha = mask.load()
    image.putdata([(*[round(205+50*clamp(1.15-(x+y*1.6)/(n*1.7)))]*3, alpha[x, y]) for y in range(n) for x in range(n)])
    return image


def clod():
    """A crumb of ground, also tinted."""
    n, rng = 32, random.Random(SEED+1)
    w = n*SS
    image = Image.new('RGBA', (w, w), (255, 255, 255, 0))
    points = [(w/2+math.cos(a)*w*.40*rng.uniform(.75, 1), w/2+math.sin(a)*w*.34*rng.uniform(.75, 1)) for a in (i/9*math.tau for i in range(9))]
    draw = ImageDraw.Draw(image)
    draw.polygon(points, fill=(150, 150, 150, 255))
    draw.polygon([(x*.72+w*.10, y*.62+w*.08) for x, y in points], fill=(236, 236, 236, 255))
    return image.resize((n, n), Image.LANCZOS)


def paper():
    """A strip of confetti."""
    image = Image.new('RGBA', (24, 16), (255, 255, 255, 0))
    draw = ImageDraw.Draw(image)
    draw.rectangle((2, 2, 21, 13), fill=(255, 255, 255, 255))
    draw.polygon([(2, 13), (21, 13), (21, 8)], fill=(206, 206, 206, 255))
    return image


def gate():
    """Two striped posts with a chequered FINISH banner; its base disappears behind the road."""
    w, h = round(GATE[0]*PPM)*SS, round(GATE[1]*PPM)*SS
    image = Image.new('RGBA', (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(image)
    post, red, white = w*.045, (214, 56, 48), (246, 242, 234)
    for x in (w*.06, w*.94-post):
        for i in range(9):
            y0, y1 = h*(.10+.10*i), h*(.10+.10*(i+1))
            colour = red if i % 2 else white
            for s in range(8):
                d.rectangle((x+post*s/8, y0, x+post*(s+1)/8, y1), fill=solid(mix(colour, (60, 40, 60), clamp(abs(s/7-.25)*.62))))
        d.ellipse((x-post*.25, h*.045, x+post*1.25, h*.045+post*1.5), fill=solid((186, 132, 28)))
        d.ellipse((x-post*.05, h*.050, x+post*.75, h*.045+post*.85), fill=solid((255, 216, 98)))
    left, right, top, bottom = w*.075, w*.925, h*.13, h*.37
    sag = lambda x: math.sin((x-left)/(right-left)*math.pi)*h*.018
    columns, cell = 24, (right-left)/24
    for c in range(columns):
        x0, x1 = left+cell*c, left+cell*(c+1)
        a, b = sag(x0), sag(x1)
        fold = .10+.10*math.sin(c*.9)
        for band, (v0, v1) in enumerate(((0, .13), (.13, .26), (.26, .74), (.74, .87), (.87, 1))):
            dark = (c+band) % 2 if band != 2 else 1
            colour = mix((30, 32, 40) if dark else (250, 250, 246), (90, 80, 110), fold)
            y0, y1 = top+(bottom-top)*v0, top+(bottom-top)*v1
            d.polygon([(x0, y0+a), (x1, y0+b), (x1, y1+b), (x0, y1+a)], fill=solid(colour))
    font = ImageFont.truetype(str(FONT), round((bottom-top)*.62), layout_engine=ImageFont.Layout.BASIC)
    word, gap = 'FINISH', w*.008
    widths = [d.textlength(c, font) for c in word]
    x, middle = (left+right)/2-(sum(widths)+gap*5)/2, (top+bottom)/2+(bottom-top)*.03
    for char, width in zip(word, widths):
        y = middle+sag(x+width/2)
        d.text((x, y+h*.006), char, font=font, anchor='lm', fill=solid((14, 14, 20)))
        d.text((x, y), char, font=font, anchor='lm', fill=solid((255, 196, 58)))
        x += width+gap
    for x in (left, right):
        d.ellipse((x-post*.35, top-post*.2, x+post*.35, top+post*.5), fill=solid((70, 66, 76)))
    return image.resize((w//SS, h//SS), Image.LANCZOS)


def hint():
    """The pill behind a pickup hint, three pixels per HUD unit (pickup_edges_hud.lua)."""
    w, h = 92*3*SS, 34*3*SS
    image = Image.new('RGBA', (w, h), (16, 18, 24, 0))
    d = ImageDraw.Draw(image)
    d.rounded_rectangle((0, SS*3, w-1, h-1), h*.42, fill=(16, 18, 24, 235))
    d.rounded_rectangle((SS*6, SS*6, w-1-SS*6, h-1-SS*14), h*.35, fill=(52, 56, 68, 235))
    d.rounded_rectangle((SS*6, SS*12, w-1-SS*6, h-1-SS*14), h*.33, fill=(40, 43, 53, 235))
    return image.resize((w//SS, h//SS), Image.LANCZOS)


def hint_arrow():
    """Points right; the HUD turns it towards the edge."""
    w, h = 30*SS, 42*SS
    image = Image.new('RGBA', (w, h), (255, 210, 63, 0))
    ImageDraw.Draw(image).line([(w*.25, h*.18), (w*.72, h*.5), (w*.25, h*.82)], fill=(255, 210, 63, 255), width=round(w*.30), joint='curve')
    return image.resize((30, 42), Image.LANCZOS)


IMAGES = {'puff': puff, 'clod': clod, 'paper': paper, 'finish': gate, 'hint': hint, 'hint-arrow': hint_arrow}


def curve(key, *points, kind='EMITTER', spread=None):
    """One property: a single value, or a curve through (time, value) points with matching tangents."""
    rows = []
    for i, p in enumerate(points):
        x, y = p if isinstance(p, tuple) else (0, p)
        before, after = points[max(0, i-1)], points[min(len(points)-1, i+1)]
        dx, dy = (after[0]-before[0], after[1]-before[1]) if isinstance(p, tuple) and len(points) > 1 else (1, 0)
        length = math.hypot(dx, dy) or 1
        rows.append(f'    points {{\n      x: {x:.3f}\n      y: {y:.3f}\n      t_x: {dx/length:.5f}\n      t_y: {dy/length:.5f}\n    }}\n')
    name = 'properties' if kind != 'PARTICLE' else 'particle_properties'
    return f'  {name} {{\n    key: {kind}_KEY_{key}\n'+''.join(rows)+(f'    spread: {spread:.3f}\n' if spread is not None else '')+'  }\n'


def push(kind, value, turned=False):
    """A modifier; an acceleration points along its own up axis, turned = downwards."""
    turn = '    rotation {\n      z: 1.0\n      w: 0.0\n    }\n' if turned else ''
    body = curve('MAGNITUDE', value, kind='MODIFIER', spread=0).replace('\n  ', '\n    ').replace('  properties', '    properties', 1).rstrip(' ')
    return f'  modifiers {{\n    type: MODIFIER_TYPE_{kind}\n    use_direction: 0\n{turn}{body}  }}\n'


def emitter(name, image, mode, duration, count, rate, width, life, speed, size, grow, fade, modifiers='', colour=None, spin=0, cone=24):
    rgb = colour or (1, 1, 1)
    return (f'emitters {{\n  id: "{name}"\n  mode: PLAY_MODE_{mode}\n  duration: {duration}\n  space: EMISSION_SPACE_WORLD\n'
            '  position {\n  }\n  rotation {\n    w: 1.0\n  }\n'
            f'  tile_source: "/main/effects/effects.atlas"\n  animation: "{image}"\n  material: "/builtins/materials/particlefx.material"\n'
            f'  blend_mode: BLEND_MODE_ALPHA\n  max_particle_count: {count}\n  type: EMITTER_TYPE_2DCONE\n'
            + curve('SPAWN_RATE', rate) + curve('SIZE_X', width) + curve('SIZE_Y', cone)
            + curve('PARTICLE_LIFE_TIME', life[0], spread=life[1]) + curve('PARTICLE_SPEED', speed[0], spread=speed[1])
            + curve('PARTICLE_SIZE', size[0], spread=size[1])
            + curve('PARTICLE_RED', rgb[0]) + curve('PARTICLE_GREEN', rgb[1]) + curve('PARTICLE_BLUE', rgb[2]) + curve('PARTICLE_ALPHA', 1)
            + curve('PARTICLE_ROTATION', 0, spread=180) + curve('PARTICLE_ANGULAR_VELOCITY', 0, spread=spin)
            + ''.join(curve(c, 1, kind='PARTICLE') for c in ('RED', 'GREEN', 'BLUE'))
            + curve('SCALE', *grow, kind='PARTICLE') + curve('ALPHA', *fade, kind='PARTICLE')
            + modifiers+'}\n')


CLOUD, CRUMB = dict(grow=((0, .45), (1, 1.6)), fade=((0, .0), (.12, .62), (1, 0))), dict(grow=((0, 1), (1, .7)), fade=((0, 1), (.7, 1), (1, 0)))
FALL = push('ACCELERATION', 700, True)
FILES = {
    'effects.atlas': lambda: ''.join(f'images {{\n  image: "/main/effects/{n}.png"\n}}\n' for n in IMAGES)+'margin: 0\nextrude_borders: 2\ninner_padding: 0\n',
    # Behind a driven wheel: a low cloud and a few crumbs.
    'dust.particlefx': lambda: emitter('cloud', 'puff', 'LOOP', 1.0, 40, 30, 30, (.85, .25), (45, 30), (58, 20), spin=60, modifiers=push('ACCELERATION', 45), **CLOUD)
    + emitter('crumbs', 'clod', 'LOOP', 1.0, 16, 12, 40, (.42, .14), (230, 90), (8, 4), spin=400, modifiers=FALL, **CRUMB),
    # A landing: everything at once, wide and flat.
    'land.particlefx': lambda: emitter('cloud', 'puff', 'ONCE', .08, 24, 220, 190, (.9, .25), (60, 45), (78, 26), spin=60, modifiers=push('DRAG', 1.5), **CLOUD)
    + emitter('crumbs', 'clod', 'ONCE', .06, 18, 260, 170, (.5, .15), (300, 110), (10, 5), spin=400, modifiers=FALL, **CRUMB),
    'confetti.particlefx': lambda: ''.join(emitter(name, 'paper', 'ONCE', .5, 40, 70, 360, (2.4, .7), (420, 170), (15, 4), spin=520, colour=colour, cone=40,
                                                   modifiers=push('ACCELERATION', 330, True)+push('DRAG', .9), **CRUMB)
                                           for name, colour in (('gold', (1, .80, .22)), ('red', (.95, .30, .27)), ('blue', (.30, .62, .98)), ('white', (1, 1, 1)))),
    'finish.sprite': lambda: 'default_animation: "finish"\nmaterial: "/main/decorations/behind.material"\ntextures {\n  sampler: "texture_sampler"\n  texture: "/main/effects/effects.atlas"\n}\n',
    'finish.go': lambda: 'components {\n  id: "sprite"\n  component: "/main/effects/finish.sprite"\n}\ncomponents {\n  id: "confetti"\n  component: "/main/effects/confetti.particlefx"\n}\n',
    'wheel.go': lambda: 'components {\n  id: "dust"\n  component: "/main/effects/dust.particlefx"\n}\ncomponents {\n  id: "land"\n  component: "/main/effects/land.particlefx"\n}\n',
    'finish.factory': lambda: 'prototype: "/main/effects/finish.go"\n',
    'wheel.factory': lambda: 'prototype: "/main/effects/wheel.go"\n',
}


def write(out=OUT):
    out.mkdir(parents=True, exist_ok=True)
    for name, draw in IMAGES.items():
        draw().save(out/f'{name}.png')
    for name, text in FILES.items():
        (out/name).write_text(text())


def check(out=OUT):
    errors = []
    for name, draw in IMAGES.items():
        image = Image.open(out/f'{name}.png')
        if image.mode != 'RGBA' or image.tobytes() != draw().tobytes():
            errors.append(f'{name}: pixels differ')
    errors += [f'{name}: text differs' for name, text in FILES.items() if (out/name).read_text() != text()]
    return errors


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--write', action='store_true')
    parser.add_argument('--check', action='store_true')
    args = parser.parse_args()
    if args.write:
        write()
    if args.check:
        problems = check()
        print('effects: '+('; '.join(problems) if problems else 'PASS'))
        raise SystemExit(bool(problems))
