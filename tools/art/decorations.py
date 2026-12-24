"""Original decoration set for every world (#559); --write regenerates, --check audits committed pixels, --contact OUT previews."""
import argparse
import hashlib
import json
import math
from pathlib import Path
import random

from PIL import Image, ImageDraw

import animals
from landscape import clamp, mix, solid, spire

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT/'main/decorations/meadow'
LUA = ROOT/'main/decorations/assets.lua'
LICENSE = 'Original work generated for Rider; no third-party input.'
PPM = 96  # art pixels per metre at scale 1
SS = 4    # supersampling
THUMB = 64
SEED = 5670
# id: name, width and height in metres, how far the base sinks below the anchor so it never floats.
ASSETS = {
    'tree-oak': ('Oak tree', 3.0, 4.0, .10),
    'tree-pine': ('Pine tree', 2.0, 4.5, .10),
    'bush-round': ('Bush', 1.5, 1.0, .06),
    'bush-berry': ('Berry bush', 1.75, 1.25, .06),
    'grass-tuft': ('Grass tuft', 1.0, .5, .03),
    'grass-tall': ('Tall grass', 1.25, 1.0, .03),
    'flowers': ('Flowers', 1.25, .625, .03),
    'rock-small': ('Small rock', 1.0, .625, .08),
    'rock-large': ('Rock', 2.25, 1.5, .12),
    'sign': ('Wooden sign', 1.25, 1.5, .08),
    'cone': ('Traffic cone', .625, .875, .02),
    'stump': ('Tree stump', 1.25, .875, .06),
    'mushrooms': ('Mushrooms', 1.0, .625, .03),
    'hay': ('Hay bale', 1.5, 1.25, .04),
    'arrow': ('Arrow sign', 1.5, 1.5, .06),
    'cactus': ('Cactus', 1.5, 2.5, .06),
    'dry-bush': ('Dry bush', 1.5, .875, .03),
    'rock-red': ('Red rock', 2.25, 1.5, .12),
    'tree-dead': ('Dead tree', 2.5, 3.5, .10),
    'spire-lava': ('Basalt spire', 1.5, 3.0, .12),
    'rock-lava': ('Lava rock', 2.0, 1.25, .12),
    'tree-city': ('Street tree', 2.25, 3.5, .02),
    'lamp': ('Street lamp', 1.25, 3.5, .02),
    'barrier': ('Barrier', 1.75, 1.0, .02),
    'tyres': ('Tyre stack', 1.0, .875, .02),
    'cow': ('Cow', *animals.SIZE['cow'], .03),
    'sheep': ('Sheep', *animals.SIZE['sheep'], .02),
    'pig': ('Pig', *animals.SIZE['pig'], .02),
}
# Kept so saved courses still draw them, but no longer offered: too close to bush-round and rock-large (#633).
LEGACY = ('bush-berry', 'rock-small')
# Repeating fence textures: pixels at 128 per metre, 2 m period, 1 m tall.
FENCES = {'fence-wood': ('Wooden fence', (256, 128))}
LEAF = ((34, 76, 50), (74, 132, 72), (122, 172, 88), (176, 210, 104))
BARK = ((62, 44, 36), (112, 80, 56), (158, 122, 84))
STONE = ((84, 90, 96), (206, 206, 192))
SAND = ((126, 74, 54), (236, 184, 136))
LAVA = ((34, 28, 38), (112, 96, 108))
METAL = ((48, 54, 62), (150, 160, 168))


def foliage(d, x, y, rx, ry, rng, dark=LEAF[0], lite=LEAF[3], leaves=260, size=.13):
    """A round mass of leaf clusters: dark inside, bright towards the light from the upper left."""
    d.ellipse((x-rx*.93, y-ry*.9, x+rx*.93, y+ry*.93), fill=solid(dark))
    spots = []
    for _ in range(leaves):
        a, r = rng.random()*math.tau, math.sqrt(rng.random())
        spots.append((math.cos(a)*r, math.sin(a)*r, rng.uniform(.55, 1.25)))
    spots.sort(key=lambda p: -p[1]*.8-p[0]*.4+p[2]*.2)
    for u, v, k in spots:
        t = clamp(.40-u*.30-v*.42+rng.uniform(-.13, .13))
        cx, cy, r = x+u*rx, y+v*ry, min(rx, ry)*size*k
        turn = rng.uniform(-.9, .9)
        for lobe in (-1, 0, 1):
            a = turn+lobe*1.1-math.pi/2
            ox, oy = math.cos(a)*r*.55, math.sin(a)*r*.55
            d.ellipse((cx+ox-r*.62, cy+oy-r*.56, cx+ox+r*.62, cy+oy+r*.56), fill=solid(mix(dark, lite, clamp(t+.05*lobe*-1))))


def limb(d, points, start, end, rng, dark=BARK[0], lite=BARK[2]):
    """A tapering round branch through the points, shaded in strips from the light side to the dark side."""
    path = []
    for (ax, ay), (bx, by) in zip(points, points[1:]):
        path += [(ax+(bx-ax)*i/12, ay+(by-ay)*i/12) for i in range(12)]
    path.append(points[-1])
    n = len(path)-1
    left, right = [], []
    for i, (x, y) in enumerate(path):
        (ax, ay), (bx, by) = path[max(0, i-1)], path[min(n, i+1)]
        length = math.hypot(bx-ax, by-ay) or 1
        half = (start+(end-start)*(i/n)**.8)/2*(1+rng.uniform(-.05, .05))
        nx, ny = (by-ay)/length*half, -(bx-ax)/length*half
        if nx > 0:
            nx, ny = -nx, -ny
        left.append((x+nx, y+ny))
        right.append((x-nx, y-ny))
    strips = 7
    for s in range(strips):
        a, b = s/strips, (s+1)/strips
        edge = [(l[0]+(r[0]-l[0])*a, l[1]+(r[1]-l[1])*a) for l, r in zip(left, right)]
        back = [(l[0]+(r[0]-l[0])*b, l[1]+(r[1]-l[1])*b) for l, r in zip(left, right)]
        d.polygon(edge+back[::-1], fill=solid(mix(lite, dark, clamp(a*1.15+rng.uniform(-.06, .06)))))


def stone(d, x, base, wide, tall, rng, dark, lite, rings=4):
    """A rounded boulder of flat facets, cut off level at its base."""
    n = 15
    rows = []
    for k in range(rings+1):
        u = k/rings
        rows.append([(x-wide*.10*(1-u)+math.cos(a)*wide/2*u**.75*rng.uniform(.90, 1.04)*(1 if u < 1 else .97),
                      base-tall*.46-tall*.16*(1-u)+math.sin(a)*tall*.54*u**.75*rng.uniform(.92, 1.03)*(1 if u < 1 else .98))
                     for a in (i/n*math.tau+k*.2 for i in range(n))])
    rows[-1] = [(px, min(py, base)) for px, py in rows[-1]]
    for inner, outer in zip(rows, rows[1:]):
        for i in range(n):
            j = (i+1) % n
            for tri in ((inner[i], outer[i], outer[j]), (inner[i], inner[j], outer[j])):
                mx = (sum(p[0] for p in tri)/3-x)/(wide/2)
                my = (sum(p[1] for p in tri)/3-(base-tall*.46))/(tall*.54)
                t = clamp(.56-mx*.26-my*.42+rng.uniform(-.07, .07))
                d.polygon(tri, fill=solid(mix(dark, lite, t)))


def blade(d, x, base, height, lean, width, colour):
    """A bent blade of grass."""
    mid = (x+lean*.35, base-height*.55)
    d.polygon([(x-width, base), (mid[0]-width*.8, mid[1]), (x+lean, base-height), (mid[0]+width*.8, mid[1]), (x+width, base)], fill=solid(colour))


def tuft(d, w, h, rng, count, low, high, width, dark=LEAF[0], lite=LEAF[3]):
    """Grass that stands dark at the back and bright at the front."""
    for i in range(count):
        k = i/count
        x = rng.uniform(.10, .90)*w
        edge = clamp(1.12-abs(x/w-.5)*1.7)
        lean = (x/w-.5)*w*.22+rng.uniform(-.07, .07)*w
        blade(d, x, h, h*rng.uniform(low, high)*edge*(1.02-.35*k), lean, width, mix(dark, lite, clamp(.12+.8*k+rng.uniform(-.14, .14))))


def pebbles(d, w, h, rng, count, size, dark, lite):
    for _ in range(count):
        r = w*rng.uniform(.5, 1)*size
        stone(d, rng.uniform(.10, .90)*w, h, r*2, r*1.5, rng, dark, lite, 2)


def shade_box(d, box, light, dark, steps=8, vertical=False):
    """A flat face with a soft gradient from the light side to the dark side."""
    x0, y0, x1, y1 = box
    for i in range(steps):
        a, b = i/steps, (i+1)/steps
        area = (x0, y0+(y1-y0)*a, x1, y0+(y1-y0)*b) if vertical else (x0+(x1-x0)*a, y0, x0+(x1-x0)*b, y1)
        d.rectangle(area, fill=solid(mix(light, dark, a)))


def plank(d, points, rng, grain=5):
    """A wooden board (four corners, clockwise from the upper left) with a lit edge and grain lines."""
    (ax, ay), (bx, by), (cx, cy), (ex, ey) = points
    d.polygon(points, fill=solid(BARK[1]))
    tall = ey-ay
    d.polygon([(ax, ay), (bx, by), (bx, by+tall*.16), (ax, ay+tall*.16)], fill=solid(BARK[2]))
    d.polygon([(ex, ey-tall*.12), (cx, cy-tall*.12), (cx, cy), (ex, ey)], fill=solid(BARK[0]))
    for _ in range(grain):
        v = rng.uniform(.26, .80)
        u0 = rng.uniform(.03, .45)
        u1 = u0+rng.uniform(.2, .5)
        at = lambda u: (ax+(bx-ax)*u, ay+(by-ay)*u+tall*v)
        d.line((at(u0), at(min(.97, u1))), fill=solid(mix(BARK[1], BARK[0], .55)), width=max(1, round(tall*.035)))


def paint(asset, w, h, rng):
    """Draw one asset on a supersampled canvas of w x h pixels with its base on the bottom edge."""
    image = Image.new('RGBA', (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(image)
    if asset == 'tree-oak':
        for x, y, rx, ry in ((.30, .47, .20, .12), (.72, .46, .20, .12)):
            foliage(d, w*x, h*y, w*rx, h*ry, rng, mix(LEAF[0], (20, 50, 40), .4), LEAF[2], 150, .17)
        limb(d, [(w*.50, h*1.01), (w*.495, h*.80), (w*.51, h*.40)], w*.15, w*.07, rng)
        limb(d, [(w*.50, h*.70), (w*.38, h*.56), (w*.30, h*.46)], w*.06, w*.025, rng)
        limb(d, [(w*.51, h*.64), (w*.62, h*.54), (w*.72, h*.45)], w*.055, w*.02, rng)
        for side in (-1, 1):
            d.polygon([(w*(.5+side*.05), h*.93), (w*(.5+side*.14), h), (w*(.5+side*.02), h)], fill=solid(BARK[2] if side < 0 else BARK[0]))
        for x, y, rx, ry, n in ((.68, .33, .27, .16, 240), (.30, .34, .27, .16, 240), (.52, .20, .34, .18, 340), (.45, .34, .30, .13, 240)):
            foliage(d, w*x, h*y, w*rx, h*ry, rng, leaves=n, size=.15)
    elif asset == 'tree-pine':
        limb(d, [(w*.5, h*1.01), (w*.5, h*.5)], w*.13, w*.05, rng)
        # Drooping boughs from the bottom up; each one is a fan of needles, darker below and on the right.
        rows = 13
        for row in range(rows, -1, -1):
            u = row/rows
            y, half, drop = h*(.03+.80*u), w*(.03+.44*u**.9), h*(.075+.055*u)
            d.polygon([(w*.5, y-drop*.5), (w*.5+half*.9, y+drop*.62), (w*.5, y+drop*.8), (w*.5-half*.9, y+drop*.62)], fill=solid((26, 62, 50)))
            count = 10+round(26*u)
            for i in rng.sample(range(count), count):
                side = 2*(i+.5)/count-1
                x0, y0 = w*.5+side*half*.55, y+drop*(.02+.42*abs(side))
                x1, y1 = w*.5+side*half*rng.uniform(.93, 1.06), y+drop*(.62+.42*abs(side)**.7)*rng.uniform(.9, 1.1)
                thick = w*(.012+.016*u)
                tone = clamp(.50-side*.34+rng.uniform(-.16, .16))
                d.polygon([(w*.5+side*half*.12, y-drop*.30), (x0-thick, y0), (x1, y1), (x0+thick, y0)], fill=solid(mix((30, 74, 54), (150, 194, 100), tone)))
    elif asset == 'tree-dead':
        limb(d, [(w*.46, h*1.01), (w*.47, h*.72), (w*.54, h*.40), (w*.50, h*.03)], w*.15, w*.02, rng, LAVA[0], (142, 122, 116))
        for path, wide in ((((.48, .70), (.30, .54), (.20, .32)), .075), (((.52, .52), (.72, .38), (.80, .16)), .065), (((.27, .50), (.12, .44), (.05, .36)), .035),
                           (((.70, .39), (.88, .36), (.95, .28)), .035), (((.53, .34), (.38, .22), (.34, .10)), .035), (((.53, .28), (.62, .18), (.62, .07)), .03)):
            limb(d, [(w*x, h*y) for x, y in path], w*wide, w*.008, rng, LAVA[0], (142, 122, 116))
        d.polygon([(w*.40, h*.93), (w*.30, h), (w*.60, h), (w*.53, h*.93)], fill=solid(mix(*LAVA, .3)))
    elif asset == 'tree-city':
        limb(d, [(w*.5, h*.90), (w*.5, h*.45)], w*.075, w*.045, rng)
        for x, y, rx, ry, n in ((.36, .36, .26, .16, 200), (.66, .35, .26, .16, 200), (.50, .22, .36, .20, 360)):
            foliage(d, w*x, h*y, w*rx, h*ry, rng, (32, 78, 60), (158, 204, 112), n, .15)
        shade_box(d, (w*.24, h*.89, w*.76, h), (188, 182, 176), (104, 100, 108))
        d.rectangle((w*.20, h*.865, w*.80, h*.90), fill=solid((206, 200, 192)))
        d.rectangle((w*.20, h*.893, w*.80, h*.90), fill=solid((96, 92, 100)))
    elif asset in ('bush-round', 'bush-berry'):
        for x, y, rx, ry, n in ((.78, .72, .20, .26, 130), (.22, .72, .20, .26, 130), (.50, .52, .33, .43, 260), (.38, .74, .26, .25, 150), (.66, .76, .24, .23, 150)):
            foliage(d, w*x, h*y, w*rx, h*ry, rng, leaves=n, size=.17)
        if asset == 'bush-berry':
            for _ in range(24):
                x, y, r = rng.uniform(.14, .86)*w, rng.uniform(.3, .85)*h, w*.016
                if image.getpixel((round(x), round(y)))[3]:  # berries only on leaves
                    d.ellipse((x-r, y-r, x+r, y+r), fill=solid((168, 36, 52)))
                    d.ellipse((x-r*.6, y-r*.7, x+r*.1, y), fill=solid((240, 128, 124)))
    elif asset == 'dry-bush':
        for _ in range(26):
            a = rng.uniform(-1.35, 1.35)
            reach = h*rng.uniform(.62, .95)
            tip = (w*.5+math.sin(a)*reach*.78, h-math.cos(a)*reach)
            bend = (w*.5+math.sin(a*.5)*reach*.5, h-math.cos(a*.5)*reach*.45)
            limb(d, [(w*.5+a*w*.03, h), bend, tip], w*.022, w*.006, rng, (112, 78, 48), (206, 166, 104))
        for _ in range(150):
            a, r = rng.uniform(-1.3, 1.3), rng.uniform(.45, .96)*h
            x, y, k = w*.5+math.sin(a)*r*.80, h-math.cos(a)*r, w*rng.uniform(.010, .020)
            d.ellipse((x-k*1.5, y-k, x+k*1.5, y+k), fill=solid(mix((132, 116, 58), (222, 206, 122), rng.random())))
    elif asset == 'cactus':
        def column(points, wide):
            limb(d, points, wide, wide*.92, rng, (36, 88, 62), (138, 188, 104))
            for x, y in (points[-1], points[0]):
                d.ellipse((x-wide*.46, y-wide*.40, x+wide*.46, y+wide*.40), fill=solid((104, 158, 90) if y == points[-1][1] else (70, 124, 76)))
            for k in (-.22, .0, .22):
                d.line([(x+wide*k, y) for x, y in points], fill=solid((48, 104, 68)), width=max(1, round(wide*.045)))
        column([(w*.52, h*.60), (w*.80, h*.57), (w*.81, h*.30)], w*.17)
        column([(w*.48, h*.72), (w*.19, h*.69), (w*.18, h*.44)], w*.16)
        column([(w*.50, h*1.02), (w*.50, h*.12)], w*.27)
        for _ in range(90):
            x, y = rng.uniform(.08, .92)*w, rng.uniform(.10, .97)*h
            if image.getpixel((round(x), round(y)))[3]:
                d.line((x, y, x-w*.018, y-h*.008), fill=solid((238, 234, 196)), width=max(1, round(w*.006)))
        for x, y in ((.50, .075), (.18, .40), (.81, .26)):
            for k in (-1, 0, 1):
                d.ellipse((w*(x+k*.035)-w*.035, h*y-h*.02, w*(x+k*.035)+w*.035, h*y+h*.022), fill=solid(((226, 96, 128), (246, 152, 160), (206, 72, 112))[k+1]))
    elif asset in ('grass-tuft', 'grass-tall'):
        tuft(d, w, h, rng, 110 if asset == 'grass-tall' else 90, .55, .98, w*.013)
        if asset == 'grass-tall':
            for _ in range(9):
                x, y = rng.uniform(.2, .8)*w, h*rng.uniform(.06, .30)
                d.line((x, y, w*.5+(x-w*.5)*.6, h), fill=solid(mix(LEAF[1], LEAF[2], .5)), width=max(1, round(w*.007)))
                for k in range(6):
                    d.ellipse((x-w*.012+(k % 2)*w*.010, y+h*.022*k, x+w*.008+(k % 2)*w*.010, y+h*.022*k+h*.032), fill=solid((214, 190, 116)))
    elif asset == 'flowers':
        tuft(d, w, h, rng, 80, .35, .62, w*.010)
        for i in range(11):
            x, y, r = w*(.09+.082*i)+rng.uniform(-.02, .02)*w, h*rng.uniform(.14, .55), h*rng.uniform(.065, .085)
            petals = ((250, 246, 236), (248, 206, 84), (232, 118, 150), (164, 132, 222))[i % 4]
            d.line((x, y, x+rng.uniform(-.02, .02)*w, h), fill=solid(LEAF[1]), width=max(1, round(w*.010)))
            for a in range(6):
                px, py = x+math.cos(a*1.047)*r, y+math.sin(a*1.047)*r*.9
                shade = clamp(.16+.22*math.sin(a*1.047)+.12*math.cos(a*1.047))
                d.ellipse((px-r*.66, py-r*.60, px+r*.66, py+r*.60), fill=solid(mix(petals, (120, 70, 110), shade)))
            d.ellipse((x-r*.5, y-r*.5, x+r*.5, y+r*.5), fill=solid((150, 92, 40)))
            d.ellipse((x-r*.4, y-r*.42, x+r*.15, y+r*.12), fill=solid((224, 164, 70)))
    elif asset in ('rock-small', 'rock-large'):
        if asset == 'rock-large':
            stone(d, w*.80, h, w*.36, h*.48, rng, *STONE)
        stone(d, w*(.44 if asset == 'rock-large' else .5), h, w*(.82 if asset == 'rock-large' else .92), h*.95, rng, *STONE)
        for _ in range(16):
            x = rng.uniform(.06, .94)*w
            blade(d, x, h, h*rng.uniform(.10, .24), rng.uniform(-.03, .03)*w, w*.010, mix(LEAF[0], LEAF[3], rng.random()))
    elif asset == 'rock-red':
        stone(d, w*.21, h, w*.38, h*.52, rng, *SAND)
        # A layered block: every bed is one shaded band.
        beds, top = 7, h*.05
        outline = [(w*rng.uniform(.24, .30), w*rng.uniform(.90, .96)) for _ in range(beds)]
        for i, (left, right) in enumerate(outline):
            y0, y1 = top+(h-top)*i/beds, top+(h-top)*(i+1)/beds
            left += w*.16*(1-i/beds)**2
            right -= w*.13*(1-i/beds)**2
            tone = .72 if i % 2 else .46
            for s in range(9):
                a, b = left+(right-left)*s/9, left+(right-left)*(s+1)/9
                d.rectangle((a, y0, b, y1), fill=solid(mix(*SAND, clamp(tone+.30-.62*s/9+rng.uniform(-.06, .06)))))
            d.rectangle((left, y0, right, y0+h*.016), fill=solid(mix(*SAND, .98)))
            d.rectangle((left, y1-h*.018, right, y1), fill=solid(mix(*SAND, .08)))
        pebbles(d, w, h, rng, 5, .035, *SAND)
    elif asset == 'rock-lava':
        stone(d, w*.80, h, w*.36, h*.55, rng, *LAVA)
        stone(d, w*.42, h, w*.80, h*.96, rng, *LAVA)
        for path in (((.18, .66), (.30, .56), (.34, .74), (.48, .66), (.56, .88)), ((.44, .22), (.50, .40), (.62, .44), (.68, .62)), ((.74, .74), (.82, .82), (.90, .80))):
            points = [(w*x, h*y) for x, y in path]
            for colour, wide in (((150, 40, 28), .034), ((240, 112, 36), .020), ((255, 220, 120), .008)):
                d.line(points, fill=solid(colour), width=max(1, round(w*wide)), joint='curve')
    elif asset == 'spire-lava':
        for x, tall, half in ((.70, .56, .22), (.28, .66, .22), (.48, .97, .27)):
            spire(d, w*x, h, h*tall, LAVA[0], (134, 114, 124), rng, w*half)
        pebbles(d, w, h, rng, 6, .06, *LAVA)
        for x0, x1 in ((.14, .34), (.52, .86)):
            d.line((w*x0, h*.985, w*x1, h*.985), fill=solid((240, 112, 36)), width=max(1, round(h*.010)))
    elif asset == 'sign':
        limb(d, [(w*.50, h*1.01), (w*.50, h*.03)], w*.12, w*.10, rng)
        d.polygon([(w*.06, h*.13), (w*.83, h*.13), (w*1.0, h*.34), (w*.83, h*.56), (w*.06, h*.56)], fill=solid(mix(BARK[0], (30, 20, 20), .3)))
        for y0, y1 in ((.10, .24), (.245, .385), (.39, .53)):
            tip = lambda y: .82+.15*(1-abs(y-.315)/.215)
            plank(d, [(w*.04, h*y0), (w*tip(y0), h*y0), (w*tip(y1), h*y1), (w*.04, h*y1)], rng)
        for y in (.17, .315, .46):
            d.ellipse((w*.475, h*y-w*.018, w*.511, h*y+w*.018), fill=solid((70, 66, 70)))
    elif asset == 'arrow':
        for x in (.22, .74):
            shade_box(d, (w*x, h*.30, w*(x+.05), h), METAL[1], METAL[0], 5)
        d.rounded_rectangle((w*.02, h*.04, w*.98, h*.58), radius=h*.05, fill=solid((40, 40, 48)))
        d.rounded_rectangle((w*.04, h*.06, w*.96, h*.56), radius=h*.04, fill=solid((250, 200, 52)))
        d.polygon([(w*.04, h*.40), (w*.96, h*.22), (w*.96, h*.52), (w*.92, h*.56), (w*.08, h*.56), (w*.04, h*.52)], fill=solid((238, 176, 40)))
        for x in (.12, .38, .64):
            d.polygon([(w*x, h*.12), (w*(x+.10), h*.12), (w*(x+.23), h*.31), (w*(x+.10), h*.50), (w*x, h*.50), (w*(x+.13), h*.31)], fill=solid((40, 40, 48)))
    elif asset == 'cone':
        # Every part is opaque and inside the outline: ImageDraw replaces pixels, a translucent fill would cut a hole (#633).
        left, right = lambda y: w*(.45-.27*y/h), lambda y: w*(.55+.27*y/h)
        d.rounded_rectangle((w*.04, h*.90, w*.96, h), radius=w*.04, fill=solid((44, 42, 46)))
        d.rounded_rectangle((w*.04, h*.90, w*.96, h*.945), radius=w*.03, fill=solid((92, 88, 94)))
        steps = 12
        for top, bottom, light, dark in ((.02, .92, (255, 158, 84), (176, 58, 22)), (.28, .44, (255, 255, 252), (176, 176, 188)), (.58, .76, (255, 255, 252), (176, 176, 188))):
            for s in range(steps):
                a, b, y0, y1 = s/steps, (s+1)/steps, h*top, h*bottom
                at = lambda y, u: left(y)+(right(y)-left(y))*u
                tone = clamp(abs(a-.28)*1.45)
                d.polygon([(at(y0, a), y0), (at(y0, b), y0), (at(y1, b), y1), (at(y1, a), y1)], fill=solid(mix(light, dark, tone)))
        d.ellipse((w*.445, h*.005, w*.555, h*.04), fill=solid((214, 92, 36)))
    elif asset == 'barrier':
        for x in (.12, .80):
            shade_box(d, (w*x, h*.10, w*(x+.07), h), METAL[1], METAL[0], 5)
            d.rounded_rectangle((w*(x-.07), h*.94, w*(x+.14), h), radius=h*.02, fill=solid(METAL[0]))
        for y0, y1 in ((.10, .36), (.48, .70)):
            d.rounded_rectangle((w*.02, h*y0, w*.98, h*y1), radius=h*.03, fill=solid((244, 240, 232)))
            for k in range(5):
                x = .06+.19*k
                d.polygon([(w*(x+.06), h*y0), (w*(x+.15), h*y0), (w*(x+.09), h*y1), (w*x, h*y1)], fill=solid((222, 62, 48)))
            d.rectangle((w*.03, h*(y1-.035), w*.97, h*y1), fill=solid((132, 84, 84)))
            d.rectangle((w*.03, h*y0, w*.97, h*(y0+.025)), fill=solid((255, 250, 244)))
        for x in (.155, .835):
            d.ellipse((w*x-h*.085, 0, w*x+h*.085, h*.15), fill=solid((196, 110, 24)))
            d.ellipse((w*x-h*.06, h*.01, w*x+h*.035, h*.10), fill=solid((255, 206, 96)))
    elif asset == 'tyres':
        for i, dx in enumerate((.0, .02, -.02)):
            y1 = h-h*.31*i
            y0 = y1-h*.35
            x0, x1 = w*(.06+dx), w*(.94+dx)
            d.rounded_rectangle((x0, y0, x1, y1), radius=(y1-y0)*.42, fill=solid((30, 30, 36)))
            for k in range(13):
                x = x0+(x1-x0)*(.07+.068*k)
                tone = clamp(.55-abs(k/12-.3)*.9)
                d.rectangle((x, y0+(y1-y0)*.24, x+(x1-x0)*.034, y0+(y1-y0)*.76), fill=solid(mix((38, 38, 44), (142, 144, 152), tone)))
            d.rounded_rectangle((x0+w*.10, y0+h*.012, x1-w*.16, y0+h*.05), radius=h*.018, fill=solid((104, 106, 116)))
        d.ellipse((w*.20, h*.045, w*.76, h*.155), fill=solid((16, 16, 20)))
    elif asset == 'lamp':
        shade_box(d, (w*.44, h*.10, w*.51, h), METAL[1], METAL[0], 6)
        shade_box(d, (w*.36, h*.93, w*.59, h), METAL[1], METAL[0], 6)
        d.rectangle((w*.40, h*.90, w*.55, h*.935), fill=solid(METAL[0]))
        limb(d, [(w*.475, h*.12), (w*.52, h*.035), (w*.80, h*.03)], w*.055, w*.045, rng, *METAL)
        d.polygon([(w*.64, h*.025), (w*.94, h*.025), (w*.99, h*.065), (w*.59, h*.065)], fill=solid(METAL[0]))
        d.rounded_rectangle((w*.62, h*.060, w*.96, h*.085), radius=h*.01, fill=solid((255, 226, 150)))
        d.rectangle((w*.66, h*.064, w*.90, h*.074), fill=solid((255, 250, 220)))
    elif asset == 'hay':
        x, y, r = w*.5, h*.5, h*.5
        d.ellipse((x-r*1.15, y-r, x+r*1.15, y+r), fill=solid((150, 108, 48)))
        for i in range(700):
            a, k = rng.random()*math.tau, math.sqrt(rng.random())*.97
            px, py = x+math.cos(a)*k*r*1.15, y+math.sin(a)*k*r
            tone = clamp(.62-math.cos(a)*k*.22-math.sin(a)*k*.40+rng.uniform(-.2, .2))
            tx, ty = -math.sin(a)*r*.13, math.cos(a)*r*.11
            ends = [(min(max(px+s*tx, 1), w-2), min(max(py+s*ty, 1), h-2)) for s in (-1, 1)]
            d.line(ends, fill=solid(mix((138, 96, 40), (250, 218, 122), tone)), width=max(1, round(r*.022)))
        for k in (.78, .54, .30):
            d.arc((x-r*1.15*k, y-r*k, x+r*1.15*k, y+r*k), 20, 320, fill=solid((128, 88, 38)), width=max(1, round(r*.020)))
    elif asset == 'stump':
        limb(d, [(w*.5, h*1.02), (w*.5, h*.30)], w*.62, w*.52, rng)
        for side, tone in ((-1, BARK[2]), (1, BARK[0])):
            d.polygon([(w*(.5+side*.27), h*.70), (w*(.5+side*.42), h), (w*(.5+side*.12), h)], fill=solid(tone))
        for _ in range(16):
            x = rng.uniform(.26, .74)
            d.line((w*x, h*rng.uniform(.36, .5), w*(.5+(x-.5)*1.12), h*rng.uniform(.7, .95)), fill=solid(mix(BARK[0], BARK[1], rng.random()*.5)), width=max(1, round(w*.010)))
        d.ellipse((w*.225, h*.16, w*.775, h*.44), fill=solid(BARK[0]))
        d.ellipse((w*.25, h*.18, w*.75, h*.41), fill=solid((224, 186, 130)))
        for k in (.84, .66, .48, .30, .14):
            d.ellipse((w*(.5-.25*k), h*(.295-.115*k), w*(.5+.25*k), h*(.295+.115*k)), outline=solid((178, 132, 84)), width=max(1, round(w*.008)))
        for _ in range(26):
            x = rng.choice((rng.uniform(.04, .24), rng.uniform(.74, .95)))*w
            blade(d, x, h, h*rng.uniform(.14, .34), rng.uniform(-.05, .05)*w, w*.011, mix(LEAF[0], LEAF[3], rng.random()))
    elif asset == 'mushrooms':
        for x, s, hgt in ((.28, .26, .62), (.86, .15, .42), (.62, .34, .92)):
            stem, top = w*s*.26, h*(1-hgt)
            shade_box(d, (w*x-stem, top+h*hgt*.3, w*x+stem, h), (255, 250, 236), (186, 170, 158), 7)
            cap = (w*(x-s), top, w*(x+s), top+h*hgt*.62)
            d.pieslice(cap, 180, 360, fill=solid((150, 30, 36)))
            for k in range(6):
                u = 1-k*.15
                cx = w*x-w*s*.16*(1-u)*2
                d.pieslice((cx-w*s*u*.97, top+h*hgt*.012*(k+1), cx+w*s*u*.90, top+h*hgt*(.62-.05*k)), 180, 360, fill=solid(mix((166, 34, 38), (238, 104, 84), k/5)))
            d.ellipse((w*(x-s*.98), top+h*hgt*.27, w*(x+s*.98), top+h*hgt*.36), fill=solid((122, 26, 34)))
            for dx, dy in ((-.45, .14), (.1, .05), (.52, .18), (-.05, .20)):
                r = w*s*.12
                cx, cy = w*(x+s*dx), top+h*hgt*dy+r
                d.ellipse((cx-r, cy-r*.85, cx+r, cy+r*.85), fill=solid((252, 246, 236)))
        for _ in range(34):
            blade(d, rng.uniform(.05, .95)*w, h, h*rng.uniform(.12, .32), rng.uniform(-.04, .04)*w, w*.011, mix(LEAF[0], LEAF[3], rng.random()))
    return image


def pictures(asset):
    """The file names of an asset: one, or one for each picture of an animal, the still one first."""
    rest = animals.letters(asset)[1:] if asset in animals.LOOPS else []
    return [asset, *(f'{asset}-{letter}' for letter in rest)]


def render(asset, picture=None):
    _, width, height, _ = ASSETS[asset]
    w, h = round(width*PPM), round(height*PPM)
    if asset in animals.LOOPS:
        letter = animals.letters(asset)[pictures(asset).index(picture or asset)]
        return animals.frame(asset, letter, PPM*SS).resize((w, h), Image.LANCZOS)
    # Every asset has its own stream, so changing one never changes another.
    rng = random.Random(f'{SEED}:{asset}')
    return paint(asset, w*SS, h*SS, rng).resize((w, h), Image.LANCZOS)


def fence(asset):
    w, h = FENCES[asset][1]
    image = Image.new('RGBA', (w*SS, h*SS), (0, 0, 0, 0))
    d = ImageDraw.Draw(image)
    W, H = w*SS, h*SS
    rng = random.Random(f'{SEED}:{asset}')
    for top, bottom in ((.24, .38), (.54, .68)):
        # The grain stays inside the tile, so both ends of the rail are the same flat columns.
        shade_box(d, (0, H*top, W, H*bottom), BARK[2], mix(BARK[1], BARK[0], .6), 8, True)
        for _ in range(16):
            x, y = rng.uniform(.03, .80)*W, H*rng.uniform(top+.03, bottom-.03)
            d.line((x, y, x+W*rng.uniform(.04, .16), y), fill=solid(mix(BARK[1], BARK[0], .5)), width=round(H*.007))
        d.rectangle((0, H*(bottom-.012), W, H*bottom), fill=solid(BARK[0]))
    for x in (.25, .75):
        d.rectangle((W*(x+.03), H*.24, W*(x+.055), H*.68), fill=solid(mix(BARK[0], (30, 20, 20), .3)))
        shade_box(d, (W*(x-.040), H*.08, W*(x+.040), H), BARK[2], BARK[0])
        d.polygon([(W*(x-.040), H*.085), (W*(x-.008), 0), (W*(x+.040), H*.085)], fill=solid((188, 152, 108)))
        for _ in range(7):
            gx, gy = W*(x+rng.uniform(-.03, .03)), H*rng.uniform(.12, .75)
            d.line((gx, gy, gx, gy+H*rng.uniform(.08, .2)), fill=solid(BARK[0]), width=round(W*.003))
    return image.resize((w, h), Image.BOX)


def fence_thumb(image):
    """Palette tile: the rails between two posts, like a short drawn fence."""
    w, h = image.size
    return thumbnail(image.crop((round(w*.2), 0, round(w*.8), h)))


def thumbnail(image):
    t = Image.new('RGBA', (THUMB, THUMB), (0, 0, 0, 0))
    copy = image.copy()
    copy.thumbnail((THUMB-4, THUMB-4), Image.LANCZOS)
    t.alpha_composite(copy, ((THUMB-copy.width)//2, THUMB-2-copy.height))
    return t


def digest(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def generator():
    """This file and the painting helpers it imports."""
    return hashlib.sha256(b''.join(Path(__file__).with_name(n).read_bytes() for n in ('decorations.py', 'landscape.py', 'animals.py'))).hexdigest()


def lua_catalog():
    rows = ''.join(f"    ['{a}']={{name='{n}',width={w},height={h},sink={s}}},\n" for a, (n, w, h, s) in ASSETS.items())
    order = ','.join(f"'{a}'" for a in ASSETS if a not in LEGACY)
    fences = ''.join(f"['{a}']={{name='{v[0]}'}}," for a, v in FENCES.items())
    return ('-- Generated by tools/art/decorations.py. Stable IDs of the preset decorations; sizes in metres.\n'
            f'return {{ORDER={{{order}}},FENCES={{{fences}}},ASSETS={{\n{rows}}}}}\n')


def atlas_text():
    def images(names):
        return ''.join(f'  images {{ image: "/main/decorations/meadow/{name}.png" }}\n' for name in names)
    anims = ''
    for a in ASSETS:
        if a in animals.LOOPS:
            _, order, fps = animals.LOOPS[a]
            names = dict(zip(animals.letters(a), pictures(a)))
            anims += f'animations {{\n  id: "{a}"\n{images(names[c] for c in order)}  playback: PLAYBACK_LOOP_FORWARD\n  fps: {fps}\n}}\n'
        else:
            anims += f'animations {{\n  id: "{a}"\n{images([a])}}}\n'
    return 'extrude_borders: 2\n'+anims


def write(out=OUT):
    out.mkdir(parents=True, exist_ok=True)
    (out/'thumbs').mkdir(exist_ok=True)
    files = {}
    for asset in ASSETS:
        image = render(asset)
        image.save(out/f'{asset}.png')
        thumbnail(image).save(out/'thumbs'/f'{asset}.png')
        files[asset] = {'sha256': digest(out/f'{asset}.png'), 'rgba_sha256': hashlib.sha256(image.tobytes()).hexdigest(),
                        'thumb_sha256': digest(out/'thumbs'/f'{asset}.png')}
        for name in pictures(asset)[1:]:
            image = render(asset, name)
            image.save(out/f'{name}.png')
            files[asset].setdefault('pictures', {})[name] = {'sha256': digest(out/f'{name}.png'), 'rgba_sha256': hashlib.sha256(image.tobytes()).hexdigest()}
    for asset in FENCES:
        image = fence(asset)
        image.save(out/f'{asset}.png')
        fence_thumb(image).save(out/'thumbs'/f'{asset}.png')
        files[asset] = {'sha256': digest(out/f'{asset}.png'), 'rgba_sha256': hashlib.sha256(image.tobytes()).hexdigest(),
                        'thumb_sha256': digest(out/'thumbs'/f'{asset}.png')}
    (out/'License.txt').write_text(LICENSE+'\n')
    (out/'PROVENANCE.md').write_text(
        '# Decorations\n\nThe folder keeps the name of the first world; the set now serves every world. Every pixel is generated by '
        '`tools/art/decorations.py`, `tools/art/animals.py` and the shared painting helpers in `tools/art/landscape.py` with Pillow. Inputs are these files and the '
        f'fixed seed {SEED}. No archive, external image, reference still or third-party asset is an input. `--write` reproduces the set; '
        '`--check` verifies committed files without any source archive. Kenney test assets are not part of this set. '
        'Claudio approves art direction in #560.\n')
    manifest = {'version': 1, 'license': LICENSE, 'seed': SEED, 'ppm': PPM, 'generator_sha256': generator(), 'assets': files}
    (out/'manifest.json').write_text(json.dumps(manifest, indent=1, sort_keys=True)+'\n')
    if out == OUT:
        LUA.write_text(lua_catalog())
        (ROOT/'main/decorations/decorations.atlas').write_text(atlas_text())


def check(out=OUT):
    errors = []
    try:
        manifest = json.loads((out/'manifest.json').read_text())
        if manifest.get('license') != LICENSE or (out/'License.txt').read_text().strip() != LICENSE:
            errors.append('license differs')
        if manifest.get('generator_sha256') != generator():
            errors.append('generator differs')
        if manifest.get('version') != 1 or manifest.get('seed') != SEED or manifest.get('ppm') != PPM:
            errors.append('layout differs')
        if list(sorted(manifest['assets'])) != sorted([*ASSETS, *FENCES]):
            errors.append('asset IDs differ')
        if {p.name for p in (out/'thumbs').iterdir()} != {f'{a}.png' for a in [*ASSETS, *FENCES]}:
            errors.append('thumbnail inventory differs')
        if {p.name for p in out.iterdir()} != {f'{a}.png' for a in [*(n for a in ASSETS for n in pictures(a)), *FENCES]} | {'thumbs', 'manifest.json', 'License.txt', 'PROVENANCE.md'}:
            errors.append('unexpected files')
        if out == OUT and (LUA.read_text() != lua_catalog() or (ROOT/'main/decorations/decorations.atlas').read_text() != atlas_text()):
            errors.append('catalog or atlas differs')
        for asset in FENCES:
            image = Image.open(out/f'{asset}.png')
            if image.mode != 'RGBA' or image.size != FENCES[asset][1] or image.tobytes() != fence(asset).tobytes():
                errors.append(f'{asset}: pixels differ')
            elif image.crop((0, 0, 1, image.height)).tobytes() != image.crop((image.width-1, 0, image.width, image.height)).tobytes():
                errors.append(f'{asset}: repeat seam')
            elif Image.open(out/'thumbs'/f'{asset}.png').tobytes() != fence_thumb(image).tobytes():
                errors.append(f'{asset}: thumbnail differs')
        for asset, entry in manifest['assets'].items():
            if asset in FENCES:
                continue
            _, width, height, _ = ASSETS[asset]
            if [*entry.get('pictures', {})] != sorted(pictures(asset)[1:]):
                errors.append(f'{asset}: pictures differ')
                continue
            for name in reversed(pictures(asset)):
                image = Image.open(out/f'{name}.png')
                known = entry if name == asset else entry['pictures'][name]
                if image.mode != 'RGBA' or image.size != (round(width*PPM), round(height*PPM)):
                    errors.append(f'{name}: dimensions or mode differ')
                    continue
                if hashlib.sha256(image.tobytes()).hexdigest() != known['rgba_sha256'] or digest(out/f'{name}.png') != known['sha256']:
                    errors.append(f'{name}: pixels differ')
                alpha = image.getchannel('A')
                box = alpha.getbbox()
                if alpha.getextrema() != (0, 255) or not box or box[3] != image.height:
                    errors.append(f'{name}: must be cut out and stand on its bottom edge')
            if Image.open(out/'thumbs'/f'{asset}.png').tobytes() != thumbnail(image).tobytes() or digest(out/'thumbs'/f'{asset}.png') != entry['thumb_sha256']:
                errors.append(f'{asset}: thumbnail differs')
    except (OSError, ValueError, KeyError, TypeError) as exc:
        errors.append(str(exc))
    return errors


def contact(path, out=OUT):
    """Preview on the Meadow sky so the set can be judged side by side."""
    images = [Image.open(out/f'{asset}.png') for asset in [*ASSETS, *FENCES]]
    places, x, y, row = [], 16, 16, 0
    for image in images:
        if x+image.width > 1484:
            x, y, row = 16, y+row+16, 0
        places.append((x, y))
        x, row = x+image.width+16, max(row, image.height)
    sheet = Image.open(ROOT/'main/background_presets/meadow/layer1.png').convert('RGBA').resize((1500, y+row+16))
    for image, place in zip(images, places):
        sheet.alpha_composite(image, place)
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
        failures = check()
        print('\n'.join(failures) if failures else 'decorations: PASS')
        raise SystemExit(bool(failures))
