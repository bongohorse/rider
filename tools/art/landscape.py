"""Painted, horizontally periodic landscapes. Pillow only, no image inputs; every pixel follows from the seeds.

Far layers are real height fields: relief() projects them and lights them from the left. Near layers are drawn
tree by tree and blade by blade. All sizes are given for a 2048x1024 layer; `s` is the supersampling factor.
"""
import math
import random

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageMath

TAU = math.tau
calc = ImageMath.lambda_eval


def mix(a, b, t):
    return tuple(a[i]+(b[i]-a[i])*t for i in range(3))


def solid(c):
    return (int(c[0]), int(c[1]), int(c[2]), 255)


def clamp(v):
    return 0 if v < 0 else 1 if v > 1 else v


def curve(stops, t):
    """Piecewise-linear lookup in [(position, value)]; values are numbers or colours."""
    if t <= stops[0][0]:
        return stops[0][1]
    for (a, va), (b, vb) in zip(stops, stops[1:]):
        if t <= b:
            k = (t-a)/(b-a)
            return mix(va, vb, k) if isinstance(va, tuple) else va+(vb-va)*k
    return stops[-1][1]


# ---------------------------------------------------------------- noise fields (mode F, periodic in x)
def octave(w, h, cx, cy, rng):
    pad, rows = 2, cy+3
    grid = [[rng.random() for _ in range(cx)] for _ in range(rows)]
    field = Image.new('F', (cx+2*pad, rows))
    field.putdata([grid[y][(x-pad) % cx] for y in range(rows) for x in range(cx+2*pad)])
    return field.resize((w, h), Image.Resampling.BICUBIC, box=(pad+.5, 1, pad+.5+cx, 1+cy))


def noise(w, h, cx, cy, rng, octaves=5, gain=.5, ridged=False):
    total, amplitude, norm = Image.new('F', (w, h), 0), 1, 0
    for _ in range(octaves):
        n = octave(w, h, cx, cy, rng)
        if ridged:
            total = calc(lambda a: a['t']+(1-abs(a['n']*2-1))**2*a['k'], t=total, n=n, k=amplitude)
        else:
            total = calc(lambda a: a['t']+a['n']*a['k'], t=total, n=n, k=amplitude)
        norm += amplitude
        amplitude *= gain
        cx, cy = min(w//2, cx*2), min(max(2, h//2), cy*2)
    return calc(lambda a: a['t']/a['k'], t=total, k=norm)


def by_row(size, stops):
    w, h = size
    column = Image.new('F', (1, h))
    column.putdata([curve(stops, y/(h-1)) for y in range(h)])
    return column.resize((w, h))


def times(a, b):
    return calc(lambda v: v['a']*v['b'], a=a, b=b)


def values(image):
    return list(image.get_flattened_data())


def shifted(image, dx, dy):
    """Moved right by dx (wrapping) and down by dy (edge repeated)."""
    w, h = image.size
    out = Image.new(image.mode, (w, h))
    out.paste(image, (dx, 0))
    out.paste(image.crop((w-dx, 0, w, h)), (0, 0))
    down = Image.new(image.mode, (w, h))
    down.paste(out.crop((0, 0, w, 1)).resize((w, dy)), (0, 0))
    down.paste(out.crop((0, 0, w, h-dy)), (0, dy))
    return down


def to_mask(field):
    return calc(lambda a: a['convert'](a['min'](a['max'](a['f']*255, 0), 255), 'L'), f=field)


# ---------------------------------------------------------------- lit relief
def relief(height, h, colour, far, near, rise, power, fog, fog_max, light=(1.0, -.35)):
    """Parallel projection of a height field; rows are depth, the last row is nearest.

    far/near: y of ground level at both ends; rise(depth): pixels per height unit; colour(v, light, depth, x, z, i).
    """
    w, depth_rows = height.size
    hs = values(height)
    out = Image.new('RGBA', (w, h), (0, 0, 0, 0))
    draw = ImageDraw.Draw(out)
    lx, lz = light
    last = depth_rows-1
    for x in range(w):
        lowest = h
        left, right = (x-1) % w, (x+1) % w
        for z in range(last, -1, -1):
            row = z*w
            v = hs[row+x]
            depth = z/last
            y = int(far+(near-far)*depth-v*rise(depth))
            if y >= lowest:
                continue
            slope_x = hs[row+right]-hs[row+left]
            slope_z = hs[min(last, z+1)*w+x]-hs[max(0, z-1)*w+x]
            lit = clamp(.5+(slope_x*lx+slope_z*lz)*power*.5)
            c = mix(colour(v, lit, depth, x, z, row+x), fog, fog_max*(1-depth))
            y = max(0, y)
            draw.line((x, y, x, lowest-1), fill=solid(c))
            lowest = y
            if y == 0:
                break
    return out


def settle(image, start, end, colour):
    """Fade everything below into one calm colour: ground that nearer layers cover anyway."""
    w, h = image.size
    mask = Image.new('L', (1, h))
    mask.putdata([int(255*clamp((y/h-start)/(end-start))) for y in range(h)])
    flat = Image.new('RGBA', (w, h), solid(colour))
    flat.putalpha(image.getchannel('A'))
    return Image.composite(flat, image, mask.resize((w, h)))


# ---------------------------------------------------------------- skies
def cloud(image, x, y, wide, rng, light, shade, haze):
    """One heap of puffs on a flat base, lit from the upper left. haze: how much of it the air takes away."""
    w = image.width
    tall = wide*rng.uniform(.26, .38)
    towers = [(rng.uniform(-.45, .3), 1)]+[(rng.uniform(-.8, .8), rng.uniform(.35, .75)) for _ in range(3)]
    puffs = []
    for i in range(46):
        at = -1+2*(i+rng.random())/46
        top = max(k*math.exp(-((at-c)/.30)**2) for c, k in towers)*.86+.14*(1-at*at)
        r = wide*rng.uniform(.035, .085)*(.55+.45*(1-at*at))
        puffs.append((at*(wide*.5-r), -max(0, tall*top*rng.random()**.45-r*.6), r))
    span, high, base = int(wide*.75), int(tall*1.9), int(tall*1.5)

    def heap(shift, grow, soft):
        """All puffs moved towards the light and shrunk: what is left of them is what the sun reaches."""
        mask = Image.new('L', (2*span, high), 0)
        draw = ImageDraw.Draw(mask)
        for px, py, r in puffs:
            cx, cy, q = span+px-r*shift, base+py-r*.4-r*shift*1.35, r*grow
            draw.ellipse((cx-q, cy-q, cx+q, cy+q), fill=255)
            if not shift:
                draw.rectangle((cx-q*.85, cy, cx+q*.85, base), fill=255)
        return mask.filter(ImageFilter.GaussianBlur(max(.6, wide*soft)))

    # Down the heap the light fades into the shade of the base.
    column = Image.new('L', (1, high))
    column.putdata([int(255*clamp((base-j)/(tall*.85))) for j in range(high)])
    column = column.resize((2*span, high))
    body = Image.new('RGB', (2*span, high), solid(shade)[:3])
    middle = Image.new('RGB', body.size, solid(mix(shade, light, .55))[:3])
    bright = Image.new('RGB', body.size, solid(light)[:3])
    body.paste(middle, (0, 0), column)
    body.paste(middle, (0, 0), ImageChops.multiply(heap(.22, .92, .006), column.point(lambda v: 90+v*165//255)))
    body.paste(bright, (0, 0), ImageChops.multiply(heap(.42, .74, .010), column))
    # The flat base thins out into the air.
    fade = Image.new('L', (1, high))
    fade.putdata([int(255*clamp((base-j)/(tall*.20))) for j in range(high)])
    cover = ImageChops.multiply(heap(0, 1, .0035), fade.resize(body.size)).point(lambda v: int(v*(1-haze)))
    for at in (x-w, x, x+w):
        if at+span > 0 and at-span < w:
            image.paste(body, (int(at-span), int(y-base)), cover)


def glow(image, x, y, radius, colour, strength, power=2.2):
    """Soft round light around the sun, wrapping at the sides."""
    w, h = image.size
    small = Image.new('L', (w//4, h//4))
    # Nothing of it on the upper edge, whose colour goes on above the picture.
    small.putdata([int(255*strength*clamp(1-math.hypot(min(abs(i*4-x), w-abs(i*4-x)), j*4-y)/radius)**power*clamp((j-4)*4/(h*.12)))
                   for j in range(h//4) for i in range(w//4)])
    image.paste(Image.new('RGB', (w, h), solid(colour)[:3]), (0, 0), small.resize((w, h), Image.Resampling.BICUBIC))


def sky(w, h, seed, top, bottom, light, shade, heaps, sun, warm):
    """heaps: number of near clouds; sun: (x, y, radius) in parts of the picture or None; warm: colour of its light."""
    rng = random.Random(seed)
    column = Image.new('RGB', (1, h))
    column.putdata([solid(mix(top, bottom, min(1, y/h/.62)**.9))[:3] for y in range(h)])
    out = column.resize((w, h))
    if sun:
        x, y, r = sun[0]*w, sun[1]*h, sun[2]*h
        glow(out, x, y, h*.85, warm, .55)
        glow(out, x, y, h*.30, mix(warm, (255, 255, 255), .5), .75, 1.6)
        ImageDraw.Draw(out).ellipse((x-r, y-r, x+r, y+r), fill=solid(mix(warm, (255, 255, 255), .75))[:3])
        out = out.filter(ImageFilter.GaussianBlur(h/400))
    # Far clouds: small, low, many, half gone in the air. Near ones: few and large. None touches the upper edge,
    # because the renderer repeats that row upwards when the camera shows more sky.
    for i in range(heaps*3):
        x = (i+rng.uniform(.1, .9))*w/(heaps*3)
        cloud(out, x, h*rng.uniform(.40, .52), h*rng.uniform(.16, .34), rng, mix(light, bottom, .25), mix(shade, bottom, .45), .25)
    for i in range(heaps):
        x = (i+rng.uniform(.25, .75))*w/heaps
        wide = h*rng.uniform(.42, .70)
        y = max(h*rng.uniform(.27, .36), h*.06+wide*.44)
        cloud(out, x, y, wide, rng, light, shade, .04)
        # Smaller heaps in front of the big one give it depth.
        for side in (-1, 1):
            cloud(out, x+side*wide*rng.uniform(.12, .34), y+h*rng.uniform(.004, .022), wide*rng.uniform(.38, .56), rng, light, shade, .04)
    return out.convert('RGBA')


# ---------------------------------------------------------------- far relief scenes
def alps(w, h, seed, s):
    rng, depth = random.Random(seed), 340*s
    size = (w, depth)
    broad = noise(*size, 4, 2, rng, 2)
    ridges = noise(*size, 6, 3, rng, 5+s, .46, True)
    height = calc(lambda a: a['b']*.7*a['r']+a['r']*a['r']*.45, b=broad, r=ridges)
    height = times(height, by_row(size, [(0, .75), (.35, 1), (.62, .62), (.85, .22), (1, .1)]))
    rough = values(noise(*size, 70, 30, rng, 3))
    folds = values(noise(*size, 38, 14, rng, 4, .6, True))

    def colour(v, lit, depth, x, z, i):
        r = rough[i]
        # Folds of the rock and snow break up the large faces that the height field leaves flat.
        lit = clamp(lit+(folds[i]-.50)*1.15*min(1, v*2.2))
        rock = mix((84, 104, 140), (188, 192, 196), lit)
        line = .33+(r-.5)*.30-(lit-.5)*.10
        if v > line:
            return mix(rock, mix((132, 164, 212), (255, 253, 246), min(1, lit*1.25)), min(1, (v-line)*18))
        return mix(rock, mix((58, 96, 96), (134, 166, 122), lit), clamp((.27-v)*9+(r-.5)*1.4))
    image = relief(height, h, colour, h*.50, h*.80, lambda d: h*.47, 15*s, (176, 206, 228), .48)
    return settle(image, .56, .66, (150, 186, 178))


def farmland(w, h, seed, s):
    rng, depth = random.Random(seed), 420*s
    size = (w, depth)
    height = times(noise(*size, 4, 3, rng, 4, .38), by_row(size, [(0, .9), (.5, 1), (1, .75)]))
    fine, wood = values(noise(*size, 200, 90, rng, 2)), values(noise(*size, 14, 8, rng, 4, .55))
    tone = [[rng.random() for _ in range(22)] for _ in range(40)]
    crops = [(150, 184, 92), (120, 166, 84), (198, 194, 104), (172, 190, 96), (104, 150, 80), (214, 200, 120)]

    def colour(v, lit, d, x, z, i):
        n = fine[i]
        u = x/w*22+math.sin(d*13+x/w*TAU*2)*.35
        q = d*11+math.sin(x/w*TAU*3)*.55
        iu, iq, fu, fq = math.floor(u) % 22, math.floor(q) % 40, u % 1, q % 1
        t = tone[iq][iu]
        base = crops[int(t*6) % 6]
        if fu < .05 or fq < .09:
            base = (66, 112, 62)
        elif int(fu*9 if t > .5 else fq*7) % 2:
            base = mix(base, (90, 130, 66), .16)
        if wood[i] > .56:
            base, lit = mix((44, 86, 58), (92, 142, 74), n), lit*.6+n*.5
        return mix(mix(base, (40, 78, 92), .55), mix(base, (255, 246, 190), .28), clamp(lit))
    image = relief(height, h, colour, h*.545, h*.98, lambda d: h*(.19+.10*d), 22*s, (178, 208, 206), .55)
    return settle(image, .74, .84, (92, 136, 92))


def canyon(w, h, seed, s, far, near, rise, fog, fog_max, warm, cells, steps=6):
    """Sandstone mesas: a terraced height field with banded cliffs."""
    rng, depth = random.Random(seed), 360*s
    size = (w, depth)
    base = noise(*size, *cells, rng, 5, .45)
    raw = values(base)
    rough = values(noise(*size, 90, 40, rng, 3))
    band = [rng.random() for _ in range(64)]
    lo, hi = min(raw), max(raw)
    height = Image.new('F', size)
    terraces = []
    for i, v in enumerate(raw):
        t = ((v-lo)/(hi-lo)+(rough[i]-.5)*.035)*steps
        whole = math.floor(t)
        f = t-whole
        f = 0 if f < .62 else (f-.62)/.38
        terraces.append((whole+f*f*(3-2*f))/steps)
    height.putdata(terraces)
    height = times(height, by_row(size, [(0, .8), (.4, 1), (.8, .6), (1, .3)]))

    def colour(v, lit, d, x, z, i):
        r = rough[i]
        b = band[int((terraces[i]+(r-.5)*.02)*46) % 64]
        rock = mix(warm[0], warm[1], b)
        rock = mix(rock, (244, 226, 190), (r-.4)*.35 if r > .4 else 0)
        return mix(mix(rock, (62, 52, 84), .62), mix(rock, (255, 238, 200), .38), lit)
    return relief(height, h, colour, far, near, rise, 9*s, fog, fog_max)


def volcano_range(w, h, seed, s):
    rng, depth = random.Random(seed), 340*s
    size = (w, depth)
    ridges = noise(*size, 7, 3, rng, 5+s, .48, True)
    rough = values(noise(*size, 80, 34, rng, 3))
    vein = values(noise(*size, 26, 7, rng, 3, .5, True))
    height = values(times(ridges, by_row(size, [(0, .35), (.4, .5), (.8, .3), (1, .1)])))
    cones = [(.30, .40, .150, 1.02), (.78, .30, .095, .62)]
    streams = [[(rng.random()*TAU, rng.uniform(.06, .13)) for _ in range(5)] for _ in cones]
    glow = [0.0]*len(height)
    for (cx, cz, radius, tall), flows in zip(cones, streams):
        for z in range(depth):
            dz = (z/depth-cz)*.52
            for x in range(int((cx-radius*1.4)*w), int((cx+radius*1.4)*w)):
                dx = x/w-cx
                r = math.hypot(dx, dz)/radius
                if r >= 1.35:
                    continue
                i = z*w+x % w
                body = tall*(max(0, 1-r/1.35)**1.55)*(1+(rough[i]-.5)*.10)
                if r < .13:
                    body = tall*(max(0, 1-.13/1.35)**1.55)-(.13-r)*1.6
                    glow[i] = clamp((.115-r)*30)
                else:
                    angle = math.atan2(dz, dx)+(vein[i]-.5)*.55
                    for a, wide in flows:
                        off = abs((angle-a+math.pi) % TAU-math.pi)/(wide*(.45+.35/(r+.25)))
                        if off < 1 and r < .55+3.2*wide:
                            glow[i] = max(glow[i], (1-off*off)*(1.05-r*.8))
                height[i] = max(height[i]*(.35+.65*min(1, r)), body+height[i]*.12)
    field = Image.new('F', size)
    field.putdata(height)

    def colour(v, lit, d, x, z, i):
        rock = mix((36, 28, 50), (176, 128, 120), lit*.95+(rough[i]-.5)*.30)
        rock = mix(rock, (112, 92, 104), clamp((.2-v)*3)*.5)
        g = glow[i]
        return mix(rock, mix((224, 74, 34), (255, 214, 120), g), min(1, g*1.5)) if g else rock
    image = relief(field, h, colour, h*.50, h*.78, lambda d: h*.46, 22*s, (150, 104, 112), .38)
    # Smoke leaning with the wind; it stays with the crater because it belongs to this layer.
    plume = Image.new('F', (w, h))
    billow = values(noise(w, h, 24, 14, rng, 5, .55))
    cx, cz, radius, tall = cones[0]
    mouth = h*.50+(h*.28)*cz-tall*.80*h*.46
    data = []
    for y in range(h):
        up = (mouth+h*.015-y)/(h*.30)
        for x in range(w):
            if up <= 0 or up > 1.3:
                data.append(0)
                continue
            middle = cx+.115*up**1.5
            spread = .013+.060*up
            d = abs((x/w-middle+.5) % 1-.5)/spread
            data.append(clamp((1-d*d)*1.5+(billow[y*w+x]-.55)*3.4)*clamp((1.25-up)*2.2)*clamp((y/h-.01)*16)*.86 if d < 1.6 else 0)
    plume.putdata(data)
    shade = noise(w, h, 24, 14, random.Random(seed+1), 5, .55)
    lit = calc(lambda a: (a['n']-a['s'])*7+.5, n=shade, s=shifted(shade, max(1, w//200), max(1, h//60)))
    smoke = Image.composite(Image.new('RGB', (w, h), (214, 178, 168)), Image.new('RGB', (w, h), (92, 74, 92)), to_mask(lit)).convert('RGBA')
    smoke.putalpha(to_mask(plume))
    smoke.alpha_composite(image)
    return settle(smoke, .58, .68, (104, 78, 92))


def lava_plain(w, h, seed, s):
    rng, depth = random.Random(seed), 380*s
    size = (w, depth)
    height = times(noise(*size, 7, 4, rng, 5, .5), by_row(size, [(0, .9), (.5, 1), (1, .7)]))
    crack, rough = values(noise(*size, 11, 6, rng, 3, .45, True)), values(noise(*size, 120, 60, rng, 3))

    def colour(v, lit, d, x, z, i):
        rock = mix((30, 25, 40), (138, 106, 108), lit*.9+(rough[i]-.5)*.4)
        k = crack[i]-.80-.05*v
        if k > 0:
            return mix((196, 58, 30), (255, 220, 124), min(1, k*16))
        return mix(rock, (190, 70, 44), clamp(1+k*26)*.45)
    image = relief(height, h, colour, h*.555, h*.98, lambda d: h*(.17+.09*d), 20*s, (134, 92, 104), .34)
    return settle(image, .76, .86, (58, 46, 60))


# ---------------------------------------------------------------- near scenes, drawn at s times the size
class Ground:
    """A periodic ground line plus drawing helpers that repeat everything across the seam."""
    def __init__(self, w, h, seed, base, waves):
        self.w, self.h, self.rng = w, h, random.Random(seed)
        self.image = Image.new('RGBA', (w, h), (0, 0, 0, 0))
        self.draw = ImageDraw.Draw(self.image)
        self.line = self.wave(base, waves)

    def wave(self, base, waves):
        parts = [(a, n, self.rng.random()*TAU) for a, n in waves]
        return [base+sum(a*math.sin(x/self.w*TAU*n+p) for a, n, p in parts) for x in range(self.w)]

    def fill(self, line, drop, colour):
        points = [(x, line[x]+drop) for x in range(0, self.w, 4)]+[(self.w, line[0]+drop), (self.w, self.h), (0, self.h)]
        self.draw.polygon(points, fill=solid(colour))

    def copies(self, x, reach):
        return [x+o for o in (-self.w, 0, self.w) if -reach < x+o < self.w+reach]


def conifer(draw, x, y, tall, dark, lite, rng):
    tiers, wide = max(8, int(9+tall/60)), tall*rng.uniform(.23, .30)
    draw.rectangle((x-tall*.02, y-tall*.16, x+tall*.02, y+tall*.02), fill=solid(mix(dark, (60, 42, 34), .5)))
    for t in range(tiers, -1, -1):
        u = t/tiers
        top, half, drop = y-tall*.05-(1-u)*tall*.95, wide*u**.8+tall*.012, tall/tiers*1.55
        for side in (-1, 1):
            tone = mix(dark, lite, clamp((.80 if side < 0 else .24)+rng.uniform(-.1, .12)-.20*u))
            j = rng.uniform(-.08, .08)*half
            draw.polygon([(x, top-drop*.3), (x+side*half*.5, top+drop*.38+j), (x+side*(half+j), top+drop*.98),
                          (x+side*half*.72, top+drop*.80), (x+side*half*.45, top+drop*1.05), (x+side*half*.2, top+drop*.82),
                          (x, top+drop)], fill=solid(tone))


def crown(draw, x, y, tall, dark, lite, rng):
    r, cy = tall*.38, y-tall*.60
    draw.rectangle((x-tall*.03, y-tall*.4, x+tall*.03, y+tall*.02), fill=solid(mix(dark, (60, 42, 34), .5)))
    draw.ellipse((x-r*1.02, cy-r*.82, x+r*1.02, cy+r*.9), fill=solid(dark))
    blobs = []
    for _ in range(80):
        a, d = rng.random()*TAU, math.sqrt(rng.random())*r
        blobs.append((x+math.cos(a)*d*1.08, cy+math.sin(a)*d*.90, rng.uniform(.10, .26)*r))
    blobs.sort(key=lambda b: -(b[1]-cy)-(b[0]-x)*.4)
    for bx, by, br in blobs:
        t = .46-(bx-x)/r*.30-(by-cy)/r*.42+rng.uniform(-.09, .09)
        draw.ellipse((bx-br, by-br*.85, bx+br, by+br*.85), fill=solid(mix(dark, lite, clamp(t))))


def boulder(draw, x, y, size, dark, lite, rng):
    """An irregular faceted stone, lit from the upper left."""
    n = 11
    rim = [(x+math.cos(a)*size*rng.uniform(.82, 1.1), y-size*.34+math.sin(a)*size*.62*rng.uniform(.85, 1.08))
           for a in (i/n*TAU for i in range(n))]
    peak = (x-size*.16, y-size*.62)
    for (ax, ay), (bx, by) in zip(rim, rim[1:]+rim[:1]):
        mx, my = (ax+bx)/2-x, (ay+by)/2-(y-size*.34)
        t = clamp(.50-mx/size*.36-my/size*.62+rng.uniform(-.07, .07))
        draw.polygon([peak, (ax, ay), (bx, by)], fill=solid(mix(dark, lite, t)))


def spire(draw, x, y, tall, dark, lite, rng, half):
    left, right, steps = [(x-half, y)], [(x+half, y)], 7
    for i in range(1, steps):
        u = i/steps
        left.append((x-half*(1-u)**.8+rng.uniform(-.14, .10)*half, y-tall*u))
        right.append((x+half*(1-u)**.8+rng.uniform(-.10, .14)*half, y-tall*u))
    tip = (x+rng.uniform(-.2, .2)*half, y-tall)
    ridge = [(x+rng.uniform(-.2, .3)*half*(1-i/steps), y-tall*i/steps) for i in range(steps)]
    draw.polygon(left+[tip]+ridge[::-1], fill=solid(lite))
    draw.polygon(ridge+[tip]+right[::-1], fill=solid(dark))
    for i in range(1, steps-1):
        draw.polygon([left[i], ridge[i], ridge[i+1]], fill=solid(mix(lite, dark, rng.uniform(.10, .45))))
        draw.polygon([right[i], ridge[i], right[i+1]], fill=solid(mix(dark, lite, rng.uniform(.05, .30))))


def forest(w, h, seed, s, base, colours, sizes, count, conifers):
    far_dark, far_lite, near_dark, near_lite = colours
    g = Ground(w, h, seed, 0, [])
    rng, rows = g.rng, 5
    for row in range(rows):
        k = row/(rows-1)
        line = g.wave(base+k*h*.09, [(h*.020, 2), (h*.012, 5), (h*.005, 11)])
        dark, lite = mix(far_dark, near_dark, k), mix(far_lite, near_lite, k)
        trees = [(rng.uniform(*sizes)*(.72+.5*k)*s, rng.randrange(w), rng.random()) for _ in range(count)]
        for tall, x, kind in sorted(trees, reverse=True):
            for at in g.copies(x, tall):
                (conifer if kind < conifers else crown)(g.draw, at, line[x]+6*s, tall, dark, lite, random.Random(x*7+row))
        g.fill(line, 0, mix(dark, lite, .10))
    return settle(g.image, .80, .90, mix(near_dark, near_lite, .10))


def meadow_bank(w, h, seed, s):
    g = Ground(w, h, seed, h*.80, [(h*.028, 2), (h*.012, 5)])
    rng, draw, line = g.rng, g.draw, g.line
    dark, lite = (46, 92, 50), (146, 188, 86)
    for _ in range(26):
        x, tall = rng.randrange(w), rng.uniform(h*.08, h*.16)
        for at in g.copies(x, tall):
            crown(draw, at, line[x]+tall*.35, tall, (44, 88, 56), (126, 172, 86), random.Random(x))
    gap, post = 74*s, h*.072
    for i in range(3):
        start = w*i//3+rng.randrange(100*s)
        for p in range(7):
            x = (start+p*gap) % w
            y, y2 = line[x], line[(x+gap) % w]
            for at in g.copies(x, gap*2):
                if p < 6:
                    for q in (.88, .52):
                        draw.polygon([(at, y-post*q), (at+gap, y2-post*q), (at+gap, y2-post*q+9*s), (at, y-post*q+9*s)], fill=solid((156, 126, 90)))
                        draw.line([(at, y-post*q+9*s), (at+gap, y2-post*q+9*s)], fill=solid((98, 74, 54)), width=3*s)
                draw.rectangle((at-6*s, y-post, at+6*s, y+8*s), fill=solid((140, 110, 80)))
                draw.rectangle((at+2*s, y-post, at+6*s, y+8*s), fill=solid((98, 74, 56)))
    flowers = [(250, 232, 130), (250, 250, 244), (236, 140, 160), (180, 150, 230)]
    for step in range(16):
        k = step/15
        drop = k*h*.20
        g.fill(line, drop, mix(mix(dark, lite, .62), dark, k))
        for _ in range(1500):
            x = rng.randrange(w)
            y, blade, lean = line[x]+drop+rng.uniform(-2*s, h*.014), rng.uniform(10, 24)*(1+k*.6)*s, rng.uniform(-7, 9)*s
            c = solid(mix(mix(dark, lite, .95-.55*k), mix(dark, lite, .35-.25*k), rng.random()))
            for at in g.copies(x, 20*s):
                draw.polygon([(at-1.6*s, y), (at+1.6*s, y), (at+lean, y-blade)], fill=c)
        for _ in range(24):
            x, r, c = rng.randrange(w), rng.uniform(2.4, 4.4)*s, rng.choice(flowers)
            y = line[x]+drop-rng.uniform(4, 14)*s
            for at in g.copies(x, 20*s):
                draw.ellipse((at-r, y-r*.8, at+r, y+r*.8), fill=solid(c))
                draw.ellipse((at-r*.35, y-r*.35, at+r*.35, y+r*.35), fill=solid(mix(c, (200, 130, 40), .6)))
    return settle(g.image, .93, .985, (52, 96, 52))


def stone_bank(w, h, seed, s, base, dark, lite, soil, stones, tufts, spires=0, ember=None):
    """Near ground of the dry worlds: scree over a slope, boulders, optional rock spires, tufts and embers."""
    g = Ground(w, h, seed, base, [(h*.026, 2), (h*.013, 5), (h*.005, 13)])
    rng, draw, line = g.rng, g.draw, g.line
    for tall, x in sorted(((rng.uniform(h*.10, h*.27), rng.randrange(w)) for _ in range(spires)), reverse=True):
        for at in g.copies(x, tall):
            spire(draw, at, line[x]+h*.02, tall, mix(dark, soil[1], .15), mix(dark, lite, .72), random.Random(x), tall*random.Random(x+1).uniform(.20, .34))
    for _ in range(stones):
        x, size = rng.randrange(w), rng.uniform(16, 62)*s
        for at in g.copies(x, size*2):
            boulder(draw, at, line[x]+size*.25, size, dark, lite, random.Random(x))
    for step in range(14):
        k = step/13
        drop = k*h*.24
        g.fill(line, drop, mix(soil[0], soil[1], k))
        for _ in range(240):
            x, size = rng.randrange(w), rng.uniform(3, 11)*(1+k*.7)*s
            for at in g.copies(x, size*2):
                boulder(draw, at, line[x]+drop+rng.uniform(0, h*.02), size, mix(soil[1], dark, .5), mix(soil[0], lite, .45-.25*k), random.Random(x+step))
        if ember:
            for _ in range(16):
                x, r = rng.randrange(w), rng.uniform(1.5, 4)*s
                y = line[x]+drop+rng.uniform(0, h*.02)
                for at in g.copies(x, 20*s):
                    draw.ellipse((at-r*2.4, y-r, at+r*2.4, y+r), fill=solid(ember[0]))
                    draw.ellipse((at-r*1.3, y-r*.5, at+r*1.3, y+r*.5), fill=solid(ember[1]))
        for _ in range(tufts):
            x = rng.randrange(w)
            y = line[x]+drop
            for at in g.copies(x, 40*s):
                r = random.Random(x*3+step)
                for _ in range(11):
                    lean = r.uniform(-15, 15)*s
                    draw.polygon([(at-1.7*s+lean*.2, y+3*s), (at+1.7*s+lean*.2, y+3*s), (at+lean, y-r.uniform(12, 32)*s)],
                                 fill=solid(mix((128, 112, 62), (206, 186, 112), r.random()*(1-.5*k))))
    return settle(g.image, .93, .985, soil[1])


def skyline(w, h, seed, s, base, sizes, widths, count, wall, haze, windows, details):
    """Rows of lit towers with window grids; warm light from the left, some rooms already lit."""
    g = Ground(w, h, seed, base, [])
    rng, draw = g.rng, g.draw
    blocks = sorted(((rng.uniform(*sizes)*h, rng.randrange(w), rng.uniform(*widths)*s) for _ in range(count)), reverse=True)
    for tall, x, wide in blocks:
        tone = mix(rng.choice(wall), haze[0], haze[1])
        tone = mix(tone, (255, 255, 255), rng.uniform(-.04, .08))
        side = wide*rng.uniform(.22, .36)
        top, style = base-tall, rng.random()
        pitch_x, pitch_y = rng.uniform(9, 14)*s, rng.uniform(12, 18)*s
        cells = random.Random(x)
        for at in g.copies(x, wide*2):
            r = random.Random(x+1)
            draw.rectangle((at, top, at+wide, h), fill=solid(mix(tone, (255, 214, 170), .20)))
            draw.polygon([(at+wide, top), (at+wide+side, top+side*.35), (at+wide+side, h), (at+wide, h)], fill=solid(mix(tone, (34, 38, 66), .46)))
            draw.rectangle((at, top, at+wide, top+5*s), fill=solid(mix(tone, (255, 240, 220), .42)))
            cells.seed(x)
            for row in range(int(min(tall, h*.55)/pitch_y)-1):
                y = top+(row+1)*pitch_y
                for col in range(int(wide/pitch_x)-1):
                    left = at+pitch_x*(col+.75)
                    lamp = cells.random() < windows
                    c = mix((255, 222, 142), tone, haze[1]*.35) if lamp else mix(tone, (52, 66, 98), .44)
                    if style < .3:
                        draw.rectangle((left, y, left+pitch_x*.92, y+pitch_y*.42), fill=solid(c))
                    else:
                        draw.rectangle((left, y, left+pitch_x*.52, y+pitch_y*.56), fill=solid(c))
            if details and r.random() < .55:
                mast = r.uniform(.25, .75)*wide
                draw.rectangle((at+mast, top-r.uniform(30, 80)*s, at+mast+3*s, top), fill=solid(mix(tone, (40, 44, 66), .5)))
            if details and r.random() < .5:
                a, b, up = at+wide*.12, at+wide*r.uniform(.35, .55), r.uniform(14, 30)*s
                draw.rectangle((a, top-up, b, top), fill=solid(mix(tone, (255, 214, 170), .08)))
                draw.rectangle((b-(b-a)*.25, top-up, b, top), fill=solid(mix(tone, (34, 38, 66), .35)))
    return g.image


def park(w, h, seed, s):
    """City foreground bank: street trees behind a brick wall with lamps."""
    g = Ground(w, h, seed, h*.82, [(h*.004, 2)])
    rng, draw, line = g.rng, g.draw, g.line
    for x in range(0, w, w//16):
        x, tall = (x+rng.randrange(40*s)) % w, rng.uniform(h*.16, h*.24)
        for at in g.copies(x, tall):
            crown(draw, at, line[x]+h*.02, tall, (40, 66, 66), (128, 146, 92), random.Random(x))
    for i in range(8):
        x = w*i//8+40*s
        for at in g.copies(x, 40*s):
            draw.rectangle((at-3*s, h*.64, at+3*s, h*.84), fill=solid((48, 52, 70)))
            draw.ellipse((at-26*s, h*.64-26*s, at+26*s, h*.64+26*s), fill=(255, 220, 150, 60))
            draw.ellipse((at-10*s, h*.64-10*s, at+10*s, h*.64+10*s), fill=solid((255, 236, 186)))
    top, course = int(h*.815), 15*s
    draw.rectangle((0, top, w, h), fill=solid((104, 74, 74)))
    bricks = 64
    for row in range(int((h-top)/course)+1):
        y = top+row*course
        for col in range(-1, bricks+1):
            k = random.Random((col % bricks)*131+row).random()
            left = (col+(row % 2)*.5)*w/bricks
            draw.rectangle((left+s, y+s, left+w/bricks-s, y+course-s), fill=solid(mix(mix((128, 84, 76), (170, 116, 98), k), (64, 52, 70), row/16)))
    draw.rectangle((0, top-9*s, w, top+2*s), fill=solid((176, 164, 158)))
    draw.rectangle((0, top-1*s, w, top+2*s), fill=solid((112, 102, 108)))
    return settle(g.image, .93, .985, (70, 54, 66))


def front(w, h, seed, s, colours, kind):
    """The optional layer in front of the road: a low, dark, simple fringe."""
    g = Ground(w, h, seed, h*.93, [(h*.010, 3), (h*.006, 9)])
    rng, draw, line = g.rng, g.draw, g.line
    dark, tone = colours
    for _ in range({'grass': 900, 'stone': 70, 'wall': 0}[kind]):
        x = rng.randrange(w)
        c = solid(mix(dark, tone, rng.random()))
        if kind == 'grass':
            tall, lean = rng.uniform(.04, .13)*h, rng.uniform(-14, 14)*s
            for at in g.copies(x, 40*s):
                draw.polygon([(at-3*s, line[x]+6*s), (at+3*s, line[x]+6*s), (at+lean, line[x]-tall)], fill=c)
        else:
            size = rng.uniform(14, 44)*s
            for at in g.copies(x, size*2):
                boulder(draw, at, line[x]+size*.3, size, dark, tone, random.Random(x))
    if kind == 'wall':
        for i in range(32):
            x = w*i//32
            draw.rectangle((x+6*s, h*.87, x+12*s, h*.95), fill=solid(tone))
        draw.rectangle((0, h*.865, w, h*.878), fill=solid(tone))
    g.fill(line, 0, dark)
    return g.image


# ---------------------------------------------------------------- the four worlds
QUARRY = ((186, 128, 92), (226, 188, 140))


def layer(world, slot, seed, w, h, s):
    """One finished layer at s times (w, h); slot 0 is the sky, 5 the foreground."""
    w, h, seed = w*s, h*s, seed+slot*17
    if world == 'meadow':
        return [lambda: sky(w, h, 3, (58, 136, 208), (222, 238, 236), (255, 254, 248), (170, 194, 222), 4, (.18, .17, .035), (255, 240, 196)),
                lambda: alps(w, h, 5471, s),
                lambda: farmland(w, h, 99, s),
                lambda: forest(w, h, 12, s, h*.655, ((70, 116, 112), (146, 184, 144), (26, 62, 54), (104, 152, 86)), (74, 158), 62, .55),
                lambda: meadow_bank(w, h, 8, s),
                lambda: front(w, h, seed, s, ((26, 58, 44), (44, 84, 58)), 'grass')][slot]()
    if world == 'quarry':
        return [lambda: sky(w, h, 21, (84, 146, 194), (252, 228, 186), (255, 248, 230), (206, 186, 178), 2, (.18, .15, .040), (255, 232, 170)),
                lambda: settle(canyon(w, h, 31, s, h*.50, h*.78, lambda d: h*.30, (236, 208, 180), .50, QUARRY, (4, 2)), .60, .70, (206, 170, 134)),
                lambda: settle(canyon(w, h, 58, s, h*.62, h*.95, lambda d: h*(.27-.05*d), (214, 170, 132), .24, ((142, 84, 62), (206, 146, 100)), (7, 3), 5), .76, .86, (134, 94, 74)),
                lambda: forest(w, h, 52, s, h*.70, ((132, 126, 100), (188, 176, 126), (62, 76, 62), (142, 146, 90)), (50, 116), 26, .8),
                lambda: stone_bank(w, h, 63, s, h*.80, (92, 76, 78), (226, 200, 160), ((178, 142, 106), (98, 76, 68)), 34, 34),
                lambda: front(w, h, seed, s, ((52, 46, 50), (92, 80, 78)), 'stone')][slot]()
    if world == 'volcano':
        return [lambda: sky(w, h, 77, (50, 40, 78), (246, 146, 92), (236, 150, 116), (86, 60, 90), 4, None, (255, 170, 90)),
                lambda: volcano_range(w, h, 81, s),
                lambda: lava_plain(w, h, 92, s),
                lambda: stone_bank(w, h, 95, s, h*.70, (40, 32, 48), (150, 112, 112), ((74, 58, 70), (44, 36, 50)), 20, 0, 34),
                lambda: stone_bank(w, h, 97, s, h*.80, (30, 26, 38), (128, 104, 110), ((66, 54, 64), (32, 28, 40)), 40, 0, 5, ((214, 74, 34), (255, 206, 110))),
                lambda: front(w, h, seed, s, ((26, 22, 32), (62, 50, 62)), 'stone')][slot]()
    if world == 'city':
        walls = [(128, 134, 164), (150, 132, 146), (116, 126, 150), (170, 146, 142)]
        return [lambda: sky(w, h, 41, (82, 112, 174), (254, 206, 160), (255, 234, 208), (172, 154, 186), 3, (.18, .30, .045), (255, 216, 150)),
                lambda: settle(skyline(w, h, 111, s, h*.66, (.10, .40), (34, 74), 70, walls, ((222, 196, 190), .60), .10, True), .62, .72, (190, 172, 182)),
                lambda: settle(skyline(w, h, 113, s, h*.76, (.10, .38), (50, 104), 44, walls, ((206, 178, 182), .30), .22, True), .74, .84, (134, 124, 148)),
                lambda: settle(skyline(w, h, 117, s, h*.84, (.10, .28), (84, 168), 24, [(104, 92, 112), (136, 98, 92), (92, 98, 122)], ((206, 178, 182), .06), .34, True), .82, .90, (78, 72, 94)),
                lambda: park(w, h, 119, s),
                lambda: front(w, h, seed, s, ((38, 40, 54), (66, 70, 88)), 'wall')][slot]()
    raise ValueError(world)


def paint(world, slot, seed, size, s=2):
    """Supersampled layer reduced to its size with correct edge colours; first and last column are identical."""
    w, h = size
    image = layer(world, slot, seed, w, h, s)
    if s > 1:
        image = image.convert('RGBa').resize((w, h), Image.Resampling.BOX).convert('RGBA')
    image.paste(image.crop((0, 0, 1, h)), (w-1, 0))
    return image
