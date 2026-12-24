"""Original pictures of the course objects (#689-#693); --write regenerates, --check audits committed pixels, --contact OUT previews."""
import argparse
import json
import math
from pathlib import Path
import random

from PIL import Image, ImageDraw

from decorations import BARK, STONE, shade_box
from landscape import clamp, mix, solid

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT/'main/gadgets'
SS = 4
SEED = 6890
INK = (43, 34, 48)
RUBBER = ((150, 34, 44), (232, 74, 66), (255, 168, 128))
WOOD = ((104, 66, 40), (190, 130, 76), (236, 188, 122))
METAL = ((62, 74, 92), (138, 156, 176), (224, 234, 240))
# The corners of gadget_kinds.lua's BOULDER; tests/bootstrap/test_gadget_art.py compares both.
BOULDER = ((1, .08), (.74, .66), (.12, .96), (-.58, .82), (-.98, .22), (-.86, -.46), (-.2, -.95), (.62, -.8))


def canvas(w, h):
    image = Image.new('RGBA', (w*SS, h*SS), (0, 0, 0, 0))
    return image, ImageDraw.Draw(image), w*SS, h*SS


def done(image, w, h):
    return image.resize((w, h), Image.Resampling.LANCZOS)


def sphere(d, cx, cy, r, tones, steps=26):
    """A lit ball: rings that shrink towards the light in the upper left."""
    d.ellipse((cx-r, cy-r, cx+r, cy+r), fill=solid(INK))
    r *= .955
    for i in range(steps):
        t = i/(steps-1)
        k = 1-t*.93
        x, y = cx-r*.34*t, cy-r*.38*t
        tone = mix(tones[0], tones[1], clamp(t*2)) if t < .5 else mix(tones[1], tones[2], clamp(t*2-1)*.85)
        d.ellipse((x-r*k, y-r*k, x+r*k, y+r*k), fill=solid(tone))


def ball(material):
    image, d, w, _ = canvas(192, 192)
    rng = random.Random(SEED+len(material))
    c, r = w/2, w/2-SS
    if material == 'rubber':
        # A beach ball: six bent panels, two colours, lit once over all of them.
        sphere(d, c, c, r, RUBBER)
        light = Image.new('RGBA', image.size, (0, 0, 0, 0))
        ld = ImageDraw.Draw(light)
        sphere(ld, c, c, r, ((170, 158, 150), (246, 238, 222), (255, 255, 248)))
        mask = Image.new('L', image.size, 0)
        md = ImageDraw.Draw(mask)
        for k in range(3):
            points = [(c, c)]
            for side in (0, 1):
                arc = [(c+math.cos(a+u*.55)*r*u, c+math.sin(a+u*.55)*r*u) for a in ((k*2+side)*math.pi/3,) for u in (i/14 for i in range(1, 15))]
                if side:
                    rim = [(c+math.cos((k*2+j/8)*math.pi/3+.55)*r, c+math.sin((k*2+j/8)*math.pi/3+.55)*r) for j in range(9)]
                    points += rim+arc[::-1]
                else:
                    points += arc
            md.polygon(points, fill=255)
        rim = Image.new('L', image.size, 0)
        ImageDraw.Draw(rim).ellipse((c-r*.955, c-r*.955, c+r*.955, c+r*.955), fill=255)
        image.paste(light, (0, 0), Image.composite(mask, Image.new('L', image.size, 0), rim))
        d.ellipse((c-r*.13, c-r*.13, c+r*.13, c+r*.13), fill=solid((246, 190, 70)))
        d.ellipse((c-r*.10, c-r*.11, c+r*.05, c+r*.03), fill=solid((255, 226, 140)))
    elif material == 'metal':
        sphere(d, c, c, r, METAL)
        d.arc((c-r*.80, c-r*.80, c+r*.80, c+r*.80), 20, 100, fill=solid((178, 196, 214)), width=round(r*.05))
        d.ellipse((c-r*.56, c-r*.64, c-r*.18, c-r*.36), fill=solid((250, 253, 255)))
        for k in range(8):  # rivets make the rolling visible
            a = k*math.tau/8+.2
            x, y = c+math.cos(a)*r*.68, c+math.sin(a)*r*.68
            d.ellipse((x-r*.065, y-r*.065, x+r*.065, y+r*.065), fill=solid((60, 70, 88)))
            d.ellipse((x-r*.05, y-r*.055, x+r*.03, y+r*.025), fill=solid((214, 226, 236)))
    elif material == 'wood':
        sphere(d, c, c, r, WOOD)
        for k in range(1, 6):
            q = r*(.16*k-.03)
            d.ellipse((c-q*1.03+r*.05, c-q, c+q*1.03+r*.05, c+q), outline=solid(mix(WOOD[0], WOOD[1], .45)), width=round(r*.025))
        d.line((c+r*.05, c, c+r*.86, c+r*.22), fill=solid(WOOD[0]), width=round(r*.03))
    else:
        facets(d, c, c, [(math.cos(i/14*math.tau)*r, math.sin(i/14*math.tau)*r) for i in range(14)], rng)
    return done(image, 192, 192)


def facets(d, cx, cy, rim, rng, rings=4, dark=STONE[0], lite=STONE[1]):
    """Flat stone facets inside a convex rim, lit from the upper left, with an ink edge."""
    n = len(rim)
    d.polygon([(cx+x, cy+y) for x, y in rim], fill=solid(INK))
    reach = max(math.hypot(x, y) for x, y in rim)
    sub = 2 if n < 12 else 1
    edge = []
    for i in range(n):
        a, b = rim[i], rim[(i+1) % n]
        edge += [(a[0]+(b[0]-a[0])*k/sub, a[1]+(b[1]-a[1])*k/sub) for k in range(sub)]
    m = len(edge)
    rows = []
    for k in range(rings+1):
        u = k/rings*.955
        rows.append([(x*u*(1 if k in (0, rings) else rng.uniform(.88, 1.10))-reach*.06*(1-u), y*u*(1 if k in (0, rings) else rng.uniform(.88, 1.10))-reach*.08*(1-u)) for x, y in edge])
    for inner, outer in zip(rows, rows[1:]):
        for i in range(m):
            j = (i+1) % m
            for tri in ((inner[i], outer[i], outer[j]), (inner[i], inner[j], outer[j])):
                mx, my = sum(p[0] for p in tri)/3/reach, sum(p[1] for p in tri)/3/reach
                t = clamp(.55-mx*.30-my*.40+rng.uniform(-.08, .08))
                d.polygon([(cx+x, cy+y) for x, y in tri], fill=solid(mix(dark, lite, t)))


def boulder():
    image, d, w, _ = canvas(256, 256)
    rng = random.Random(SEED+9)
    r = w/2
    facets(d, r, r, [(x*r, -y*r) for x, y in BOULDER], rng, 4, (92, 84, 82), (222, 208, 188))
    for path in (((-.5, -.2), (-.2, .1), (-.3, .45)), ((.25, -.55), (.4, -.2), (.7, -.05)), ((.1, .3), (.35, .5))):
        d.line([(r+x*r, r+y*r) for x, y in path], fill=solid((84, 74, 74)), width=round(r*.022), joint='curve')
        d.line([(r+x*r+r*.018, r+y*r+r*.02) for x, y in path], fill=solid((232, 220, 202)), width=round(r*.010), joint='curve')
    return done(image, 256, 256)


def barrel():
    """The round end of an oil drum; the stripe shows that it rolls."""
    image, d, w, _ = canvas(192, 192)
    c, r = w/2, w/2-SS
    sphere(d, c, c, r, ((150, 62, 28), (232, 118, 44), (250, 176, 92)), 14)
    d.ellipse((c-r*.80, c-r*.80, c+r*.80, c+r*.80), fill=solid((116, 48, 26)))
    d.ellipse((c-r*.75, c-r*.76, c+r*.75, c+r*.74), fill=solid((214, 98, 38)))
    d.rectangle((c-r*.70, c-r*.17, c+r*.70, c+r*.17), fill=solid((250, 240, 214)))
    for k in range(-3, 4):
        x = c+k*r*.21
        d.polygon([(x-r*.02, c+r*.17), (x+r*.08, c+r*.17), (x+r*.16, c-r*.17), (x+r*.06, c-r*.17)], fill=solid((62, 50, 56)))
    d.ellipse((c+r*.18, c-r*.60, c+r*.46, c-r*.32), fill=solid((92, 40, 26)))
    d.ellipse((c+r*.20, c-r*.60, c+r*.42, c-r*.38), fill=solid((252, 194, 120)))
    d.arc((c-r*.70, c-r*.72, c+r*.70, c+r*.68), 190, 262, fill=solid((255, 190, 120)), width=round(r*.05))
    return done(image, 192, 192)


def slab(material, w, h):
    """A box or a long beam, lit from above, with an ink edge as wide as on every other object."""
    image, d, W, H = canvas(w, h)
    rng = random.Random(SEED+w+len(material))
    e = 3*SS
    d.rounded_rectangle((0, 0, W-1, H-1), radius=e*2, fill=solid(INK))
    box = (e, e, W-e-1, H-e-1)
    if material == 'wood':
        long, rows = w > h*2, 2 if w > h*2 else 4
        shade_box(d, box, WOOD[1], mix(WOOD[1], WOOD[0], .5), vertical=True)
        for i in range(rows):
            y0, y1 = e+(H-2*e)*i/rows, e+(H-2*e)*(i+1)/rows
            d.rectangle((e, y0, W-e-1, y1), fill=solid(mix(WOOD[1], WOOD[2] if i % 2 == 0 else WOOD[0], rng.uniform(.12, .30))))
            d.rectangle((e, y0, W-e-1, y0+SS*1.5), fill=solid(WOOD[2]))
            d.rectangle((e, y1-SS*1.5, W-e-1, y1), fill=solid(mix(WOOD[0], INK, .3)))
            for _ in range(9 if long else 4):
                x, y, run = rng.uniform(e, W*.85), rng.uniform(y0+(y1-y0)*.25, y1-(y1-y0)*.25), rng.uniform(.06, .2)*W
                d.line((x, y, min(W-e*2, x+run), y), fill=solid(mix(WOOD[0], WOOD[1], .4)), width=SS)
        band = W*.05 if long else W*.13
        if not long:
            for (ax, ay), (bx, by) in (((e+band*.6, e+band*.6), (W-e-band*.6, H-e-band*.6)), ((e+band*.6, H-e-band*.6), (W-e-band*.6, e+band*.6))):
                d.line((ax, ay, bx, by), fill=solid(INK), width=round(band*1.15))
                d.line((ax, ay, bx, by), fill=solid(mix(WOOD[1], WOOD[2], .55)), width=round(band*.85))
            for b in ((e, e, W-e-1, e+band), (e, H-e-band, W-e-1, H-e-1)):
                d.rectangle(b, fill=solid(mix(WOOD[1], WOOD[2], .75)), outline=solid(INK), width=SS)
        for b in ((e, e, e+band, H-e-1), (W-e-band, e, W-e-1, H-e-1)):
            d.rectangle(b, fill=solid(mix(WOOD[1], WOOD[2], .6)), outline=solid(INK), width=SS)
        for x in (e+band/2, W-e-band/2):
            for y in ((H*.3, H*.7) if long else (e+band/2, H-e-band/2)):
                q = 2.4*SS
                d.ellipse((x-q, y-q, x+q, y+q), fill=solid((74, 58, 52)))
                d.ellipse((x-q*.7, y-q*.8, x+q*.2, y+q*.1), fill=solid((230, 214, 190)))
    elif material == 'metal':
        shade_box(d, box, METAL[2], METAL[0], 14, True)
        shade_box(d, (e+6*SS, e+6*SS, W-e-6*SS, H-e-6*SS), mix(METAL[1], METAL[2], .5), mix(METAL[1], METAL[0], .45), 12, True)
        for x in range(e+30*SS, W-e-14*SS, 34*SS) if w > h*2 else (W*.5,):
            d.line((x, e+7*SS, x, H-e-7*SS), fill=solid(mix(METAL[0], METAL[1], .4)), width=SS*2)
            d.line((x+SS*2, e+7*SS, x+SS*2, H-e-7*SS), fill=solid(METAL[2]), width=SS)
        for x in (e+12*SS, W-e-12*SS):
            for y in (e+12*SS, H-e-12*SS):
                q = 3.4*SS
                d.ellipse((x-q, y-q, x+q, y+q), fill=solid(METAL[0]))
                d.ellipse((x-q*.7, y-q*.8, x+q*.3, y+q*.2), fill=solid((240, 246, 250)))
        if w <= h*2:  # a hazard strip tells the heavy box from the wooden one at a glance
            y0, y1 = H*.42, H*.60
            d.rectangle((e, y0, W-e-1, y1), fill=solid((246, 194, 62)))
            for k in range(-1, 7):
                x = k*W/6
                d.polygon([(max(e, min(W-e-1, x+a)), b) for a, b in ((0, y1), (W/12, y1), (W/12+H*.18, y0), (H*.18, y0))], fill=solid((56, 48, 56)))
    elif material == 'stone':
        shade_box(d, box, STONE[1], mix(STONE[0], STONE[1], .45), 10, True)
        cols, rows = (6, 1) if w > h*2 else (2, 2)
        for r in range(rows):
            for k in range(cols+1):
                shift = .5*(r % 2)
                x0, x1 = max(0, (k-shift)/cols), min(1, (k+1-shift)/cols)
                if x1 <= x0:
                    continue
                b = (e+(W-2*e)*x0+SS, e+(H-2*e)*r/rows+SS, e+(W-2*e)*x1-SS, e+(H-2*e)*(r+1)/rows-SS)
                t = rng.uniform(.52, .80)
                d.rounded_rectangle(b, radius=4*SS, fill=solid(mix(*STONE, t-.28)))
                d.rounded_rectangle((b[0], b[1], b[2]-2*SS, b[3]-3*SS), radius=4*SS, fill=solid(mix(*STONE, t)))
                d.line((b[0]+4*SS, b[1]+SS*1.5, b[2]-6*SS, b[1]+SS*1.5), fill=solid(mix(*STONE, min(1, t+.25))), width=SS*2)
                for _ in range(5):
                    x, y, q = rng.uniform(b[0]+6*SS, b[2]-6*SS), rng.uniform(b[1]+6*SS, b[3]-6*SS), rng.uniform(.8, 2.2)*SS
                    d.ellipse((x-q, y-q*.7, x+q, y+q*.7), fill=solid(mix(*STONE, t-.22)))
    elif material == 'glass':
        image, d, W, H = canvas(w, h)
        d.rounded_rectangle((0, 0, W-1, H-1), radius=e*1.5, fill=(74, 128, 156, 255))
        d.rounded_rectangle((e, e, W-e-1, H-e-1), radius=e, fill=(170, 226, 244, 150))
        for x, q in ((.12, .10), (.27, .035), (.62, .07), (.74, .03)):
            d.polygon([(W*x+H*.22, e), (W*(x+q)+H*.22, e), (W*(x+q)-H*.22, H-e-1), (W*x-H*.22, H-e-1)], fill=(236, 252, 255, 190))
        d.line((e*2, e*1.4, W-e*2, e*1.4), fill=(255, 255, 255, 235), width=SS*2)
        clip = Image.new('L', image.size, 0)
        ImageDraw.Draw(clip).rounded_rectangle((0, 0, W-1, H-1), radius=e*1.5, fill=255)
        image.putalpha(Image.composite(image.getchannel('A'), Image.new('L', image.size, 0), clip))
    else:
        shade_box(d, box, RUBBER[2], RUBBER[0], 12, True)
        shade_box(d, (e+5*SS, e+5*SS, W-e-5*SS, H-e-5*SS), mix(RUBBER[1], RUBBER[2], .25), mix(RUBBER[1], RUBBER[0], .35), 12, True)
        d.rounded_rectangle((e+9*SS, e+8*SS, W*.45, e+12*SS), radius=2*SS, fill=solid((255, 214, 186)))
        if w <= h*2:
            d.ellipse((W*.30, H*.32, W*.70, H*.72), fill=solid((252, 238, 216)))
            d.ellipse((W*.38, H*.40, W*.62, H*.64), fill=solid(RUBBER[1]))
    return done(image, w, h)


def weak(image, seed):
    """The same picture with cracks: this one breaks."""
    w, h = image.size
    layer, d, W, H = canvas(w, h)
    rng = random.Random(SEED+seed)
    dark = (58, 40, 44, 235)
    for k in range(max(2, round(w/h))+1):
        x, y = W*(k+.5+rng.uniform(-.2, .2))/(max(2, round(w/h))+1), 0
        while y < H:
            nx, ny = x+rng.uniform(-.16, .16)*H, y+rng.uniform(.14, .26)*H
            d.line((x, y, nx, ny), fill=dark, width=round(2.6*SS))
            d.line((x+SS*1.5, y, nx+SS*1.5, ny), fill=(255, 244, 224, 120), width=SS)
            if rng.random() < .55:
                d.line((nx, ny, nx+rng.choice((-1, 1))*rng.uniform(.12, .26)*H, ny+rng.uniform(.0, .14)*H), fill=dark, width=round(1.8*SS))
            x, y = nx, ny
    layer = done(layer, w, h)
    layer.putalpha(Image.composite(layer.getchannel('A'), Image.new('L', layer.size, 0), image.getchannel('A').point(lambda v: 255 if v > 60 else 0)))
    out = image.copy()
    out.alpha_composite(layer)
    return out


def shard(material):
    """One splinter of something that broke."""
    image, d, w, h = canvas(64, 64)
    tones = {'wood': WOOD, 'metal': METAL, 'rubber': RUBBER, 'stone': (STONE[0], mix(*STONE, .6), STONE[1]), 'glass': ((74, 128, 156), (170, 226, 244), (240, 253, 255))}[material]
    shape = {'wood': [(.04, .40), (.62, .22), (.97, .42), (.70, .62), (.30, .76), (.10, .62)], 'glass': [(.10, .80), (.42, .06), (.94, .66)]}.get(
        material, [(.12, .36), (.48, .08), (.92, .32), (.84, .78), (.36, .94), (.06, .68)])
    d.polygon([(w*x, h*y) for x, y in shape], fill=solid(INK if material != 'glass' else tones[0]))
    cx, cy = sum(p[0] for p in shape)/len(shape), sum(p[1] for p in shape)/len(shape)
    inner = [(cx+(x-cx)*.84, cy+(y-cy)*.84) for x, y in shape]
    d.polygon([(w*x, h*y) for x, y in inner], fill=solid(tones[1]))
    d.polygon([(w*x, h*y) for x, y in (inner[0], inner[1], (cx, cy))], fill=solid(tones[2]))
    d.polygon([(w*x, h*y) for x, y in (inner[-1], inner[-2], (cx, cy))], fill=solid(mix(tones[0], tones[1], .4)))
    return done(image, 64, 64)


def bridge():
    """One plank with its piece of the hand rope; the middle of the picture is the middle of the plank."""
    image, d, w, h = canvas(128, 256)
    m, t = h/2, h*.09/2.2
    rope, lit = (120, 84, 48), (214, 170, 104)
    top = h*(.5-.86/2.2)
    for x in (0, w):  # each neighbour draws the other half of the hanger
        d.line((x, top, x, m), fill=solid(INK), width=9*SS)
        d.line((x, top, x, m), fill=solid(rope), width=6*SS)
    d.line((0, top, w, top), fill=solid(INK), width=9*SS)
    d.line((0, top, w, top), fill=solid(rope), width=6*SS)
    for k in range(9):
        x = w*k/8
        d.line((x-2*SS, top+2*SS, x+3*SS, top-2*SS), fill=solid(lit), width=2*SS)
    d.rounded_rectangle((SS, m-t, w-SS, m+t), radius=3*SS, fill=solid(INK))
    d.rounded_rectangle((3*SS, m-t+2*SS, w-3*SS, m+t-2*SS), radius=2*SS, fill=solid(WOOD[1]))
    d.rectangle((4*SS, m-t+2*SS, w-4*SS, m-t+5*SS), fill=solid(WOOD[2]))
    d.rectangle((4*SS, m+t-5*SS, w-4*SS, m+t-2*SS), fill=solid(mix(WOOD[0], WOOD[1], .3)))
    for x in (12*SS, w-12*SS):
        d.ellipse((x-2.4*SS, m-2.4*SS, x+2.4*SS, m+2.4*SS), fill=solid((74, 58, 52)))
    return done(image, 128, 256)


def weak_bridge():
    whole = bridge()
    plank_only = whole.crop((0, 116, 128, 140))
    out = whole.copy()
    out.paste(weak(plank_only, 77), (0, 116))
    return out


def post():
    image, d, w, h = canvas(48, 224)
    d.rounded_rectangle((w*.12, 0, w*.88, h-1), radius=6*SS, fill=solid(INK))
    shade_box(d, (w*.12+3*SS, 4*SS, w*.88-3*SS, h-4*SS), WOOD[2], WOOD[0], 10)
    for y in (.16, .24):
        d.rectangle((w*.08, h*y, w*.92, h*(y+.045)), fill=solid(INK))
        d.rectangle((w*.08+2*SS, h*y+2*SS, w*.92-2*SS, h*(y+.045)-2*SS), fill=solid((214, 170, 104)))
    return done(image, 48, 224)


def chain():
    """One repeat of the chain: a link seen from the front and one from the side."""
    image, d, w, h = canvas(48, 112)
    d.rounded_rectangle((w*.36, h*.46, w*.64, h*1.04), radius=6*SS, fill=solid(INK))
    d.rounded_rectangle((w*.42, h*.48, w*.58, h*1.02), radius=4*SS, fill=solid(METAL[1]))
    d.rounded_rectangle((w*.36, -h*.04, w*.64, h*.06), radius=6*SS, fill=solid(INK))
    d.rounded_rectangle((w*.12, 0, w*.88, h*.60), radius=15*SS, outline=solid(INK), width=12*SS)
    d.rounded_rectangle((w*.12+2.5*SS, 2.5*SS, w*.88-2.5*SS, h*.60-2.5*SS), radius=13*SS, outline=solid(METAL[1]), width=7*SS)
    d.arc((w*.12+3*SS, 3*SS, w*.88-3*SS, h*.42), 180, 280, fill=solid(METAL[2]), width=3*SS)
    return done(image, 48, 112)


def hook():
    image, d, w, h = canvas(96, 96)
    d.ellipse((w*.06, h*.06, w*.94, h*.94), fill=solid(INK))
    d.ellipse((w*.11, h*.11, w*.89, h*.89), fill=solid(METAL[0]))
    d.ellipse((w*.13, h*.11, w*.83, h*.81), fill=solid(METAL[1]))
    d.ellipse((w*.30, h*.30, w*.70, h*.70), fill=solid(INK))
    d.ellipse((w*.36, h*.34, w*.66, h*.64), fill=solid((246, 194, 62)))
    return done(image, 96, 96)


def chevron():
    """A plump arrow head in white; the look tints it per zone."""
    image, d, w, h = canvas(64, 80)
    d.polygon([(w*.06, h*.04), (w*.44, h*.04), (w*.96, h*.5), (w*.44, h*.96), (w*.06, h*.96), (w*.54, h*.5)], fill=(255, 255, 255, 255))
    return done(image, 64, 80)


def zone():
    """A soft glass pane with a bright rim; drawn with slice-9, so the rim stays the same at every size."""
    n = 96
    image, d, w, _ = canvas(n, n)
    for i in range(12):
        k = i*SS*1.4
        d.rounded_rectangle((k, k, w-1-k, w-1-k), radius=max(SS, 13*SS-k), fill=(255, 255, 255, round(78-4.6*i)))
    d.rounded_rectangle((SS, SS, w-1-SS, w-1-SS), radius=12*SS, outline=(255, 255, 255, 235), width=round(2.6*SS))
    return done(image, n, n)


def spring_pad():
    image, d, w, h = canvas(256, 24)
    d.rounded_rectangle((0, 0, w-1, h-1), radius=8*SS, fill=solid(INK))
    shade_box(d, (3*SS, 3*SS, w-3*SS, h-4*SS), (255, 226, 112), (226, 122, 36), 8, True)
    for k in range(0, 9):
        x = 8*SS+k*(w-16*SS)/8
        d.polygon([(x, h-4*SS), (x+10*SS, h-4*SS), (x+18*SS, 3*SS), (x+8*SS, 3*SS)] if x+18*SS < w-3*SS else [(0, 0), (0, 0), (0, 0)], fill=solid((74, 54, 58)))
    d.line((8*SS, 4*SS, w-8*SS, 4*SS), fill=solid((255, 246, 196)), width=SS)
    return done(image, 256, 24)


def spring_coil():
    """Three coils between two plates; stretched upwards while the pad flies out."""
    image, d, w, h = canvas(256, 64)
    for k in range(4):
        cx = w*(.14+.24*k)
        for i in range(3, -1, -1):
            y = h*(.10+.25*i)
            d.line((cx-w*.055, y+h*.13, cx+w*.055, y), fill=solid((70, 78, 96)), width=round(5.5*SS))
            d.line((cx-w*.055, y+h*.12, cx+w*.055, y-h*.01), fill=solid((206, 218, 230)), width=round(3*SS))
    return done(image, 256, 64)


def belt():
    """One repeat of the conveyor: rubber top, steel side and two rollers."""
    image, d, w, h = canvas(256, 36)
    d.rectangle((0, 0, w, h), fill=solid(INK))
    shade_box(d, (0, 11*SS, w, h-3*SS), METAL[1], METAL[0], 8, True)
    d.rectangle((0, 2*SS, w, 10*SS), fill=solid((78, 72, 86)))
    d.rectangle((0, 2*SS, w, 4*SS), fill=solid((124, 116, 130)))
    for x in (w*.25, w*.75):
        r = 9*SS
        y = 22*SS
        d.ellipse((x-r, y-r, x+r, y+r), fill=solid(INK))
        d.ellipse((x-r*.78, y-r*.78, x+r*.78, y+r*.78), fill=solid(METAL[2]))
        d.ellipse((x-r*.5, y-r*.42, x+r*.62, y+r*.7), fill=solid(METAL[1]))
        d.ellipse((x-r*.2, y-r*.2, x+r*.2, y+r*.2), fill=solid(INK))
    return done(image, 256, 36)


def plank():
    """The seesaw's plank: striped steel that thins out at both ends (a fifth of the length, as its body)."""
    image, d, w, h = canvas(512, 24)
    d.polygon([(0, 0), (w-1, 0), (w*.80, h-1), (w*.20, h-1)], fill=solid(INK))
    inner = [(w*.03, 3*SS), (w*.97, 3*SS), (w*.795, h-3*SS), (w*.205, h-3*SS)]
    d.polygon(inner, fill=solid(mix(METAL[1], METAL[0], .3)))
    d.rectangle((w*.03, 3*SS, w*.97, 9*SS), fill=solid((246, 194, 62)))
    for k in range(-1, 21):
        x = w*.03+k*w*.047
        points = [(x, 9*SS), (x+w*.022, 9*SS), (x+w*.022+6*SS, 3*SS), (x+6*SS, 3*SS)]
        d.polygon([(max(w*.03, min(w*.97, a)), b) for a, b in points], fill=solid((56, 48, 56)))
    d.rectangle((w*.03, 3*SS, w*.97, 4*SS), fill=solid((255, 236, 170)))
    return done(image, 512, 24)


def pivot():
    """The stand of a seesaw: a riveted steel foot."""
    image, d, w, h = canvas(128, 128)
    d.polygon([(w*.5, 0), (w*.98, h-1), (w*.02, h-1)], fill=solid(INK))
    d.polygon([(w*.5, h*.09), (w*.90, h*.96), (w*.10, h*.96)], fill=solid(METAL[0]))
    d.polygon([(w*.5, h*.09), (w*.62, h*.96), (w*.10, h*.96)], fill=solid(METAL[1]))
    d.polygon([(w*.5, h*.09), (w*.28, h*.96), (w*.10, h*.96)], fill=solid(METAL[2]))
    d.polygon([(w*.5, h*.44), (w*.66, h*.80), (w*.34, h*.80)], fill=solid(INK))
    r = w*.13
    d.ellipse((w*.5-r, h*.02, w*.5+r, h*.02+2*r), fill=solid(INK))
    d.ellipse((w*.5-r*.75, h*.02+r*.25, w*.5+r*.75, h*.02+r*1.75), fill=solid((246, 194, 62)))
    return done(image, 128, 128)


def bolt(crossed):
    """The motor sign: a lightning bolt in white, struck through for off."""
    image, d, w, h = canvas(96, 96)
    d.ellipse((SS, SS, w-SS, h-SS), fill=(255, 255, 255, 255))
    ink = (44, 36, 54, 255)
    d.polygon([(w*.56, h*.12), (w*.24, h*.56), (w*.46, h*.56), (w*.40, h*.88), (w*.75, h*.42), (w*.52, h*.42)], fill=ink)
    if crossed:
        d.line((w*.17, h*.17, w*.83, h*.83), fill=(255, 255, 255, 255), width=round(w*.17))
        d.line((w*.17, h*.17, w*.83, h*.83), fill=(214, 52, 56, 255), width=round(w*.09))
    return done(image, 96, 96)


def plate():
    """A pressure plate with a lamp strip; the runtime tints it green while it is pressed."""
    image, d, w, h = canvas(384, 22)
    d.rounded_rectangle((0, 0, w-1, h-1), radius=6*SS, fill=solid(INK))
    shade_box(d, (3*SS, 3*SS, w-3*SS, h-4*SS), (196, 236, 246), (70, 134, 164), 8, True)
    d.rounded_rectangle((w*.12, 6*SS, w*.88, 11*SS), radius=2*SS, fill=solid((255, 255, 255)), outline=solid((60, 96, 122)), width=SS)
    return done(image, 384, 22)


def gate():
    """A steel shutter with a hazard edge at its foot."""
    image, d, w, h = canvas(64, 320)
    d.rounded_rectangle((0, 0, w-1, h-1), radius=5*SS, fill=solid(INK))
    shade_box(d, (3*SS, 3*SS, w-3*SS, h-3*SS), METAL[2], METAL[0], 10)
    for k in range(1, 9):
        y = h*k/10
        d.rectangle((3*SS, y, w-3*SS, y+2*SS), fill=solid(mix(METAL[0], INK, .4)))
        d.rectangle((3*SS, y+2*SS, w-3*SS, y+4*SS), fill=solid(METAL[2]))
    y0 = h*.86
    d.rectangle((3*SS, y0, w-3*SS, h-3*SS), fill=solid((246, 194, 62)))
    for k in range(-2, 5):
        x = k*w*.28
        points = [(x, h-3*SS), (x+w*.14, h-3*SS), (x+w*.14+(h-y0)*.6, y0), (x+(h-y0)*.6, y0)]
        d.polygon([(max(3*SS, min(w-3*SS, a)), b) for a, b in points], fill=solid((56, 48, 56)))
    return done(image, 64, 320)


# The pictures of particles in the order of course_effects.lua's SHAPE, eight in a row; white, the course gives the color.
SHAPES = ('puff', 'glow', 'dot', 'spark', 'drop', 'star', 'leaf', 'flake', 'bubble', 'paper', 'flame', 'ring')
PARTICLES = 200


def shape(name):
    """One particle, 64 pixels; what flies along its way points to the right."""
    image, d, w, h = canvas(64, 64)
    c = w/2
    white, light, grey = (255, 255, 255, 255), (226, 228, 238, 255), (190, 194, 212, 255)

    def disc(x, y, r, fill):
        d.ellipse((c+(x-r)*c, c+(y-r)*c, c+(x+r)*c, c+(y+r)*c), fill=fill)

    def poly(points, fill):
        d.polygon([(c+x*c, c+y*c) for x, y in points], fill=fill)

    def soft(inner):
        """Full up to inner, then fading to nothing at the rim."""
        for i in range(48):
            r = .96-(.96-inner)*i/47
            disc(0, 0, r, (255, 255, 255, round(255*((i+1)/48)**1.8)))

    if name == 'puff':
        lumps = ((-.36, .2, .5), (.34, .24, .46), (0, .34, .5), (-.2, -.26, .52), (.28, -.2, .5), (0, 0, .6))
        for x, y, r in lumps:
            disc(x, y+.05, r, grey)
        for x, y, r in lumps:
            disc(x-.03, y-.04, r*.9, light)
        for x, y, r in lumps[3:]:
            disc(x-.07, y-.12, r*.72, white)
    elif name == 'glow':
        soft(.12)
        disc(0, 0, .22, white)
    elif name == 'dot':
        disc(0, 0, .92, light)
        disc(-.06, -.08, .78, white)
    elif name == 'spark':
        poly(((.98, 0), (.5, -.15), (-.98, 0), (.5, .15)), light)
        poly(((.94, 0), (.5, -.09), (-.5, 0), (.5, .09)), white)
    elif name == 'drop':
        disc(.52, 0, .4, light)
        poly(((-.96, 0), (.4, -.38), (.4, .38)), light)
        disc(.56, -.06, .26, white)
    elif name == 'star':
        points = [(r*math.sin(i*math.pi/5), -r*math.cos(i*math.pi/5)+.04) for i, r in enumerate((.96, .44)*5)]
        poly(points, white)
        for i in range(1, 10, 2):
            poly((points[i], points[(i+1) % 10], (0, .04)), light)
    elif name == 'leaf':
        rim = [(-.94+1.88*i/24, -.46*math.sin(math.pi*i/24)**.8) for i in range(25)]
        poly(rim+[(x, -y) for x, y in reversed(rim)], light)
        poly(rim+[(.94, 0), (-.94, 0)], white)
        d.line((c-.9*c, c, c+.9*c, c), fill=grey, width=round(.07*c))
    elif name == 'flake':
        for i in range(6):
            a = i*math.pi/3
            x, y = math.cos(a), math.sin(a)
            d.line((c, c, c+x*.9*c, c+y*.9*c), fill=white, width=round(.16*c))
            disc(x*.88, y*.88, .08, white)
            for turn in (-.7, .7):
                u, v = x*.5, y*.5
                d.line((c+u*c, c+v*c, c+(u+.32*math.cos(a+turn))*c, c+(v+.32*math.sin(a+turn))*c), fill=white, width=round(.13*c))
        disc(0, 0, .2, white)
    elif name == 'bubble':
        disc(0, 0, .94, (255, 255, 255, 235))
        disc(0, 0, .82, (255, 255, 255, 70))
        d.arc((c-.66*c, c-.66*c, c+.66*c, c+.66*c), 195, 265, fill=white, width=round(.16*c))
        disc(.38, .4, .09, white)
    elif name == 'paper':
        poly(((-.8, -.5), (.72, -.6), (.8, .5), (-.72, .6)), light)
        poly(((-.8, -.5), (.72, -.6), (.2, .1), (-.75, .2)), white)
    elif name == 'flame':
        def tongue(size, y0):
            """A drop with its tip up, leaning a little."""
            turn = [i*math.pi/24 for i in range(48)]
            return [(size*(1.1*math.sin(a)*abs(math.sin(a/2))**1.4+.08*math.sin(a/2)), y0-size-size*1.02*math.cos(a)) for a in turn]
        poly(tongue(.9, .92), light)
        poly(tongue(.55, .84), white)
    else:
        disc(0, 0, .94, white)
        disc(0, 0, .7, (255, 255, 255, 0))
    return done(image, 64, 64)


def shapes():
    sheet = Image.new('RGBA', (512, 128), (255, 255, 255, 0))
    for i, name in enumerate(SHAPES):
        sheet.paste(shape(name), (i % 8*64, i//8*64))
    # White under what is clear, so no dark rim shows between two pixels.
    r, g, b, a = sheet.split()
    clear = a.point(lambda v: 255 if v == 0 else 0)
    for band in (r, g, b):
        band.paste(255, mask=clear)
    return Image.merge('RGBA', (r, g, b, a))


def quads():
    """The one mesh of all effects: two triangles per particle, whose number is the third value (effect.vp)."""
    data = [v for i in range(PARTICLES) for x, y in ((-1, -1), (1, -1), (1, 1), (-1, -1), (1, 1), (-1, 1)) for v in (x*10000, y*10000, i)]
    return json.dumps([{'name': 'position', 'type': 'float32', 'count': 3, 'data': data}], separators=(',', ':'))+'\n'


# What a library picture shows: (shape, x, y, size, turn, color) on 256 pixels.
EFFECTS = {
    'fire': [('flame', 128, 120, 220, 0, '#d8321a'), ('flame', 86, 172, 130, 8, '#ff7a1e'), ('flame', 172, 168, 136, -8, '#ff9a22'), ('flame', 128, 178, 126, 0, '#fff0a0')],
    'smoke': [('puff', 168, 62, 116, 0, '#6c6c78'), ('puff', 108, 112, 124, 40, '#83838f'), ('puff', 146, 164, 104, 80, '#9a9aa6'), ('puff', 120, 214, 76, 10, '#b4b4be')],
    'steam': [('puff', 176, 58, 112, 0, '#d4dae6'), ('puff', 118, 98, 108, 40, '#e6ebf4'), ('puff', 138, 156, 78, 80, '#f4f7fc'), ('puff', 128, 206, 50, 10, '#ffffff')],
    'sparks': [('spark', 128+math.cos(a)*72, 150-math.sin(a)*72, 118, math.degrees(a), c) for a, c in ((.1, '#ff8a2a'), (.65, '#ffd24a'), (1.2, '#fff2a8'), (1.75, '#ffd24a'), (2.3, '#ff8a2a'), (2.9, '#ff6a1a'))]+[('glow', 128, 156, 120, 0, '#fff2a8')],
    'water': [('drop', x, y, 92, -90, c) for x, y, c in ((60, 60, '#8fd8f6'), (128, 44, '#eafaff'), (196, 66, '#8fd8f6'), (92, 134, '#c4ecfb'), (162, 140, '#5ab4e6'), (60, 204, '#5ab4e6'), (128, 214, '#8fd8f6'), (196, 206, '#c4ecfb'))],
    'snow': [('flake', 88, 84, 120, 10, '#ffffff'), ('flake', 186, 128, 92, 30, '#e4f2ff'), ('flake', 104, 196, 82, 50, '#ffffff')],
    'leaves': [('leaf', 92, 74, 130, 30, '#8fcf4a'), ('leaf', 178, 134, 124, -40, '#e8b93a'), ('leaf', 92, 196, 116, 12, '#d8702a')],
    'fireflies': [('glow', 76, 78, 116, 0, '#d8ff62'), ('glow', 188, 118, 136, 0, '#f6ffb0'), ('glow', 98, 194, 98, 0, '#9ee83a')],
    'bubbles': [('bubble', 94, 92, 128, 0, '#d8f6ff'), ('bubble', 188, 140, 96, 0, '#ffffff'), ('bubble', 104, 204, 72, 0, '#c0e8ff')],
    'confetti': [('paper', x, y, 62, t, c) for x, y, t, c in ((60, 70, 20, '#ff5d8f'), (128, 44, -30, '#ffd23f'), (198, 76, 50, '#4cc9f0'), (92, 132, -10, '#4cc9f0'), (168, 146, 30, '#ff5d8f'), (128, 206, 70, '#ffd23f'), (52, 192, 10, '#ffd23f'), (206, 206, -40, '#4cc9f0'))],
    'firework': [('star', 128+math.cos(i*math.pi/4)*88, 128-math.sin(i*math.pi/4)*88, 66, i*20, ('#ffd23f', '#ff5d5d')[i % 2]) for i in range(8)]+[('star', 128, 128, 90, 0, '#ffffff')],
}


def tile(name):
    """The library picture of an object, 64 pixels wide, put together from the game's own pictures."""
    sheet = Image.new('RGBA', (256, 256), (0, 0, 0, 0))

    def put(image, x, y, w, h, turn=0, tint=None):
        image = image().resize((round(w), round(h)), Image.Resampling.LANCZOS)
        if tint:
            r, g, b, a = image.split()
            image = Image.merge('RGBA', [c.point(lambda v, k=k: round(v*k)) for c, k in zip((r, g, b, a), tint)])
        image = image.rotate(turn, Image.Resampling.BICUBIC, expand=True)
        sheet.alpha_composite(image, (round(x-image.width/2), round(y-image.height/2)))

    if name in EFFECTS:
        for picture, x, y, size, turn, color in EFFECTS[name]:
            put(lambda: shape(picture), x, y, size, size, turn, [int(color[i:i+2], 16)/255 for i in (1, 3, 5)]+[1])
        return sheet.resize((64, 64), Image.Resampling.LANCZOS)
    whole = {'weak_crate': 'weak-box-wood', 'ball': 'ball-rubber', 'steel_ball': 'ball-metal', 'crate': 'box-wood', 'metal_box': 'box-metal', 'barrel': 'barrel', 'boulder': 'boulder'}
    if name in whole:
        put(IMAGES[whole[name]], 128, 128, 216, 216)
    elif name == 'box':
        put(IMAGES['box-wood'], 128, 128, 252, 252)
    elif name == 'beam':
        put(IMAGES['beam-wood'], 128, 128, 250, 44, 18)
    elif name == 'platform':
        put(IMAGES['beam-wood'], 128, 128, 252, 52)
    elif name == 'weak_floor':
        put(IMAGES['weak-beam-wood'], 128, 128, 252, 52)
    elif name == 'glass':
        put(IMAGES['weak-beam-glass'], 128, 128, 252, 52)
    elif name == 'bridge':
        for k, y in ((0, 150), (1, 170), (2, 150)):
            put(IMAGES['bridge'], 46+82*k, y, 86, 172, (-13, 0, 13)[k])
        for x in (12, 244):
            put(IMAGES['post'], x, 118, 24, 112)
    elif name == 'pendulum':
        for k in range(3):
            put(IMAGES['chain'], 62+26*k, 40+38*k, 20, 48, 35)
        put(IMAGES['ball-metal'], 164, 176, 140, 140)
        put(IMAGES['hook'], 48, 24, 44, 44)
    elif name == 'chain':
        for x in (58, 198):
            put(IMAGES['box-wood'], x, 168, 108, 108)
        for k in range(5):
            put(IMAGES['chain'], 72+28*k, (146, 164, 171, 164, 146)[k], 22, 40, 50+20*k)
        for x in (58, 198):
            put(IMAGES['hook'], x, 132, 36, 36)
    elif name in ('turbo', 'motor'):
        tint = (1, .62, .18, 1) if name == 'turbo' else (.95, .36, .33, 1)
        put(IMAGES['zone'], 128, 128, 250, 200, 0, tint)
        if name == 'turbo':
            for x in (72, 128, 184):
                put(IMAGES['chevron'], x, 128, 72, 96, 0, tint)
        else:
            put(IMAGES['motor-off'], 128, 128, 140, 140)
    elif name == 'spring':
        put(IMAGES['spring-coil'], 128, 170, 200, 120)
        put(IMAGES['spring-pad'], 128, 100, 250, 40)
    elif name == 'conveyor':
        put(IMAGES['belt'], 128, 160, 250, 60)
        for x in (72, 128, 184):
            put(IMAGES['chevron'], x, 92, 44, 58, 0, (.42, .86, .42, 1))
    elif name == 'seesaw':
        put(IMAGES['pivot'], 128, 172, 96, 96)
        put(IMAGES['plank'], 128, 128, 250, 30, 16)
    elif name == 'plate':
        put(IMAGES['plate'], 128, 170, 250, 34)
        put(IMAGES['chevron'], 128, 92, 64, 84, -90)
    elif name == 'gate':
        put(IMAGES['gate'], 128, 128, 54, 246)
    return sheet.resize((64, 64), Image.Resampling.LANCZOS)


TILES = ('crate', 'ball', 'steel_ball', 'box', 'metal_box', 'beam', 'barrel', 'boulder', 'platform', 'weak_crate', 'weak_floor', 'glass', 'bridge', 'pendulum', 'chain', 'turbo', 'motor', 'spring', 'conveyor', 'seesaw', 'plate', 'gate', *EFFECTS)
MATERIALS = ('rubber', 'wood', 'stone', 'metal')
BLOCKS = (*MATERIALS, 'glass')
IMAGES = {
    **{f'ball-{m}': (lambda m=m: ball(m)) for m in MATERIALS},
    **{f'box-{m}': (lambda m=m: slab(m, 160, 160)) for m in BLOCKS},
    **{f'beam-{m}': (lambda m=m: slab(m, 384, 48)) for m in BLOCKS},
    **{f'weak-box-{m}': (lambda m=m: weak(slab(m, 160, 160), len(m))) for m in BLOCKS},
    **{f'weak-beam-{m}': (lambda m=m: weak(slab(m, 384, 48), len(m)+9)) for m in BLOCKS},
    **{f'shard-{m}': (lambda m=m: shard(m)) for m in BLOCKS},
    'bridge': bridge, 'weak-bridge': weak_bridge, 'post': post, 'chain': chain, 'hook': hook,
    'barrel': barrel, 'boulder': boulder, 'chevron': chevron, 'zone': zone, 'spring-pad': spring_pad, 'spring-coil': spring_coil,
    'belt': belt, 'plank': plank, 'pivot': pivot, 'motor-on': lambda: bolt(False), 'motor-off': lambda: bolt(True),
    'plate': plate, 'gate': gate,
}
FILES = {
    'gadgets.atlas': lambda: ''.join(f'images {{\n  image: "/main/gadgets/{n}.png"\n}}\n' for n in IMAGES)+'margin: 0\nextrude_borders: 2\ninner_padding: 0\n',
    'effect/quads.buffer': quads,
}


SIDES = ('wood', 'metal', 'stone', 'rubber', 'glass', 'barrel', 'belt')


def sides():
    """The tops and sides of things with depth (gadget_depth.lua): one row each, 2 m wide, front edge at the bottom."""
    sheet, d, W, H = canvas(256, 640)
    rng = random.Random(SEED+698)
    for r, name in enumerate(SIDES):
        y0, y1 = (r*80+8)*SS, (r*80+72)*SS
        body = (0, y0-8*SS, W, y1+8*SS)
        if name == 'wood':
            d.rectangle(body, fill=solid(WOOD[1]))
            for k in range(3):
                a, b = y0+(y1-y0)*k/3, y0+(y1-y0)*(k+1)/3
                d.rectangle((0, a, W, b), fill=solid(mix(WOOD[1], WOOD[2] if k % 2 else WOOD[0], rng.uniform(.10, .26))))
                d.rectangle((0, a, W, a+SS*1.2), fill=solid(mix(WOOD[1], WOOD[2], .8)))
                d.rectangle((0, b-SS*1.6, W, b), fill=solid(mix(WOOD[0], INK, .35)))
                for _ in range(8):
                    x, y, run = rng.uniform(0, W*.9), rng.uniform(a+(b-a)*.3, b-(b-a)*.3), rng.uniform(.04, .1)*W
                    d.line((x, y, x+run, y), fill=solid(mix(WOOD[0], WOOD[1], .4)), width=SS)
                for x in (W*.06, W*.56):
                    q = 1.8*SS
                    d.ellipse((x-q, (a+b)/2-q, x+q, (a+b)/2+q), fill=solid((74, 58, 52)))
        elif name == 'metal':
            shade_box(d, body, mix(METAL[1], METAL[2], .65), METAL[1], 10, True)
            for x in range(0, W, W//4):
                d.line((x, y0-8*SS, x, y1+8*SS), fill=solid(mix(METAL[0], METAL[1], .4)), width=SS*2)
                d.line((x+SS*2, y0-8*SS, x+SS*2, y1+8*SS), fill=solid(METAL[2]), width=SS)
                for y in (y0+12*SS, y1-12*SS):
                    q = 2.6*SS
                    d.ellipse((x+14*SS-q, y-q, x+14*SS+q, y+q), fill=solid(METAL[0]))
        elif name == 'stone':
            d.rectangle(body, fill=solid(mix(*STONE, .30)))
            for k in range(4):
                b = (W*k/4+SS, y0+SS, W*(k+1)/4-SS, y1-SS)
                t = rng.uniform(.55, .8)
                d.rounded_rectangle(b, radius=4*SS, fill=solid(mix(*STONE, t)))
                for _ in range(8):
                    x, y, q = rng.uniform(b[0]+6*SS, b[2]-6*SS), rng.uniform(b[1]+6*SS, b[3]-6*SS), rng.uniform(.8, 2.2)*SS
                    d.ellipse((x-q, y-q*.7, x+q, y+q*.7), fill=solid(mix(*STONE, t-.2)))
        elif name == 'rubber':
            d.rectangle(body, fill=solid(mix(RUBBER[1], RUBBER[2], .15)))
            d.rectangle((0, y0+(y1-y0)*.42, W, y0+(y1-y0)*.58), fill=solid((252, 238, 216)))
        elif name == 'glass':
            d.rectangle(body, fill=solid((186, 232, 246)))
            for x, q in ((.1, .06), (.45, .03), (.7, .08)):
                d.polygon([(W*x, y1+8*SS), (W*(x+q), y1+8*SS), (W*(x+q+.1), y0-8*SS), (W*(x+.1), y0-8*SS)], fill=solid((240, 253, 255)))
        elif name == 'barrel':
            d.rectangle(body, fill=solid((222, 108, 42)))
            for k in (.18, .5, .82):
                y = y0+(y1-y0)*k
                d.rectangle((0, y-3*SS, W, y+3*SS), fill=solid((250, 160, 86)))
                d.rectangle((0, y+3*SS, W, y+5*SS), fill=solid((140, 60, 30)))
        else:
            d.rectangle(body, fill=solid((66, 62, 72)))
            for x in range(0, W, W//16):
                d.rectangle((x, y0, x+4*SS, y1), fill=solid((88, 84, 96)))
        # The back edge ends in ink like every other outline.
        d.rectangle((0, y0-8*SS, W, y0+2*SS), fill=solid(INK if name != 'glass' else (74, 128, 156)))
    return done(sheet, 256, 640)


def write(out=OUT):
    out.mkdir(parents=True, exist_ok=True)
    for name, draw in IMAGES.items():
        draw().save(out/f'{name}.png', optimize=True)
    (out/'thumbs').mkdir(exist_ok=True)
    (out/'depth').mkdir(exist_ok=True)
    sides().save(out/'depth/sides.png', optimize=True)
    (out/'effect').mkdir(exist_ok=True)
    shapes().save(out/'effect/shapes.png', optimize=True)
    for name in TILES:
        tile(name).save(out/'thumbs'/f'{name}.png', optimize=True)
    for name, text in FILES.items():
        (out/name).write_text(text())


def check(out=OUT):
    errors = []
    for name, draw in IMAGES.items():
        image = Image.open(out/f'{name}.png')
        if image.mode != 'RGBA' or image.tobytes() != draw().tobytes():
            errors.append(f'{name}: pixels differ')
    image = Image.open(out/'depth/sides.png')
    if image.mode != 'RGBA' or image.tobytes() != sides().tobytes():
        errors.append('depth/sides: pixels differ')
    image = Image.open(out/'effect/shapes.png')
    if image.mode != 'RGBA' or image.tobytes() != shapes().tobytes():
        errors.append('effect/shapes: pixels differ')
    for name in TILES:
        image = Image.open(out/'thumbs'/f'{name}.png')
        if image.mode != 'RGBA' or image.tobytes() != tile(name).tobytes():
            errors.append(f'thumbs/{name}: pixels differ')
    errors += [f'{name}: text differs' for name, text in FILES.items() if (out/name).read_text() != text()]
    return errors


def contact(path):
    sheet = Image.new('RGBA', (1180, 1100), (150, 190, 160, 255))
    x = y = 12
    row = 0
    for draw in [*IMAGES.values(), *((lambda n=n: tile(n)) for n in TILES)]:
        image = draw()
        if x+image.width > sheet.width-12:
            x, y, row = 12, y+row+12, 0
        sheet.alpha_composite(image, (x, y))
        x, row = x+image.width+12, max(row, image.height)
    sheet.save(path)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--write', action='store_true')
    parser.add_argument('--check', action='store_true')
    parser.add_argument('--contact')
    args = parser.parse_args()
    if args.write:
        write()
    if args.contact:
        contact(args.contact)
    if args.check:
        problems = check()
        print('gadgets: '+('; '.join(problems) if problems else 'PASS'))
        raise SystemExit(bool(problems))
