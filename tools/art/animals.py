"""Meadow animals for the decoration set (#663): a cow, a sheep and a pig, drawn as short picture loops."""
import math

from PIL import Image, ImageChops, ImageDraw

from landscape import mix, solid

HIDE = ((176, 166, 172), (232, 226, 222), (255, 253, 246))    # white coat: shade, middle, light
PATCH = ((70, 40, 32), (118, 70, 48), (160, 104, 70))         # brown patches
SKIN = ((196, 120, 120), (232, 164, 156), (250, 200, 186))    # muzzle, udder, ear
HOOF = ((44, 36, 40), (74, 60, 60), (110, 92, 86))
HORN = ((150, 132, 106), (214, 196, 160), (246, 236, 208))
WOOL = ((168, 158, 168), (226, 220, 218), (255, 252, 244))
FACE = ((46, 40, 48), (78, 68, 76), (118, 104, 108))
PINK = ((206, 122, 128), (240, 172, 170), (255, 212, 204))
SNOUT = ((190, 96, 108), (228, 140, 144), (250, 182, 178))
INK = (38, 30, 34)

# The pictures of each animal: how far the head is down (0 up, 1 at the grass), jaw, tail (-1..1), eye shut, ear.
COW = {
    'a': dict(), 'b': dict(jaw=1), 'c': dict(jaw=.5, eye=1), 'd': dict(tail=.6, ear=1), 'e': dict(tail=1, jaw=.5), 'f': dict(tail=-.5, jaw=1),
    'g': dict(down=.3), 'h': dict(down=.7), 'i': dict(down=1), 'j': dict(down=1, jaw=1, tail=.5),
}
SHEEP = {'a': dict(), 'b': dict(jaw=1), 'c': dict(eye=1, ear=1), 'd': dict(down=.5), 'e': dict(down=1), 'f': dict(down=1, jaw=1)}
PIG = {'a': dict(), 'b': dict(tail=1), 'c': dict(eye=1, ear=1), 'd': dict(jaw=1, tail=1), 'e': dict(down=.5), 'f': dict(down=1), 'g': dict(down=1, push=1, tail=1)}
# Width and height in metres.
SIZE = {'cow': (2.75, 1.75), 'sheep': (1.5, 1.125), 'pig': (1.625, 1.0)}
# id: pictures, the order they play in (one letter a picture) and pictures per second.
LOOPS = {
    'cow': (COW, 'ababcbababadefdababababcaaghijijijijhgaababa', 6),
    'sheep': (SHEEP, 'ababababcaababdefefefefedaaaaacaa', 6),
    'pig': (PIG, 'aabababcaadadaaefgfgfgffgfgfeaabab', 6),
}


def curve(points, closed=True, steps=10):
    """A smooth line through the points (Catmull-Rom)."""
    n = len(points)
    out = []
    for i in range(n if closed else n-1):
        p = [points[(i+k) % n] if closed else points[min(n-1, max(0, i+k))] for k in (-1, 0, 1, 2)]
        for s in range(steps):
            t = s/steps
            out.append(tuple(.5*(2*b+(c-a)*t+(2*a-5*b+4*c-d)*t*t+(3*b-a-3*c+d)*t**3) for a, b, c, d in zip(*p)))
    if not closed:
        out.append(points[-1])
    return out


class Sheet:
    """A picture in metres: x to the right from `left`, y up from the ground."""

    def __init__(self, width, height, scale, left=0):
        self.w, self.h, self.k, self.left = round(width*scale), round(height*scale), scale, left
        self.image = Image.new('RGBA', (self.w, self.h), (0, 0, 0, 0))

    def form(self, points, tones, depth=.05, within=None, line=True):
        """A rounded shape lit from the upper left: middle tone, light on its upper side, shade below, a thin dark edge.

        within: a shape made before that cuts this one. Works on the part of the picture the shape covers."""
        dark, middle, light = tones
        flat = [((x-self.left)*self.k, self.h-y*self.k) for x, y in points]
        edge = max(1, round(.010*self.k))
        x0, y0 = math.floor(min(x for x, _ in flat))-edge-1, math.floor(min(y for _, y in flat))-edge-1
        size = (math.ceil(max(x for x, _ in flat))+edge+2-x0, math.ceil(max(y for _, y in flat))+edge+2-y0)
        m = Image.new('L', size, 0)
        ImageDraw.Draw(m).polygon([(x-x0, y-y0) for x, y in flat], fill=255)
        if within:
            cut = Image.new('L', size, 0)
            cut.paste(within[0], (within[1]-x0, within[2]-y0))
            m = ImageChops.multiply(m, cut)

        def moved(dx, dy):
            out = Image.new('L', size, 0)
            out.paste(m, (dx, dy))
            return out

        def fill(mask, colour):
            self.image.paste(solid(colour), (x0, y0), mask)
        if line:
            for k in range(12):
                a = k/12*math.tau
                fill(moved(round(edge*math.cos(a)), round(edge*math.sin(a))), mix(dark, INK, .45))
        fill(m, middle)
        for part, colour, sign in ((1, mix(middle, dark, .45), 1), (.5, dark, 1), (.75, mix(middle, light, .6), -1), (.32, light, -1)):
            d = round(depth*part*self.k)
            fill(ImageChops.multiply(m, ImageChops.invert(moved(-sign*round(d*.45), -sign*d))), colour)
        return m, x0, y0

    def blob(self, x, y, rx, ry, tones, turn=0, **more):
        c, s = math.cos(turn), math.sin(turn)
        return self.form([(x+c*rx*math.cos(a)-s*ry*math.sin(a), y+s*rx*math.cos(a)+c*ry*math.sin(a)) for a in (i/36*math.tau for i in range(36))], tones, **more)

    def limb(self, points, widths, tones, **more):
        """A leg, neck or tail along the points, as wide as `widths` says at each of them."""
        path = curve(points, False, 8)
        n = len(path)-1
        left, right = [], []
        for i, (x, y) in enumerate(path):
            (ax, ay), (bx, by) = path[max(0, i-1)], path[min(n, i+1)]
            length = math.hypot(bx-ax, by-ay) or 1
            u = i/n*(len(widths)-1)
            j = min(int(u), len(widths)-2)
            half = (widths[j]+(widths[j+1]-widths[j])*(u-j))/2
            left.append((x-(by-ay)/length*half, y+(bx-ax)/length*half))
            right.append((x+(by-ay)/length*half, y-(bx-ax)/length*half))
        return self.form(left+right[::-1], tones, **more)


def turned(points, pivot, angle, to):
    c, s = math.cos(angle), math.sin(angle)
    return [(to[0]+(x-pivot[0])*c-(y-pivot[1])*s, to[1]+(x-pivot[0])*s+(y-pivot[1])*c) for x, y in points]


def cow(scale, down=0, jaw=0, tail=0, eye=0, ear=0):
    """Looks to the right; the tail has room to swing on the left."""
    s = Sheet(*SIZE['cow'], scale, -.24)
    far = tuple(mix(c, (120, 112, 130), .35) for c in HIDE)
    # Legs on the far side.
    for x, knee in ((.62, .02), (1.62, -.02)):
        s.limb([(x, .75), (x+knee, .40), (x-.01, .08)], [.22, .12, .11], far, depth=.03)
        s.form([(x-.07, 0), (x-.05, .10), (x+.05, .10), (x+.08, 0)], HOOF, depth=.02)
    # Tail behind the body, with a tuft that lags.
    root = (.33, 1.22)
    tip = (root[0]-.13-.17*abs(tail)-.06*max(0, tail), .52+.36*abs(tail))
    mid = (root[0]-.15-.10*tail, .90+.12*abs(tail))
    s.limb([root, mid, tip], [.075, .045, .04], HIDE, depth=.015)
    a = math.atan2(tip[1]-mid[1], tip[0]-mid[0])
    s.blob(tip[0]+.06*math.cos(a), tip[1]+.06*math.sin(a), .12, .05, PATCH, a, depth=.02)
    # The neck reaches from the shoulder to the head, which goes down to the grass.
    head = (1.98-.01*down, 1.36-.86*down)
    turn = -.42-.60*down
    neck = [(1.38, 1.00), (1.70, 1.14-.34*down), (head[0]-.03, head[1]+.01)]
    s.limb(neck, [.46, .46, .30], HIDE, depth=.06)
    # Udder and legs on the near side come before the body so its belly covers them.
    s.blob(.86, .55, .15, .11, SKIN, depth=.03)
    body = curve([(.30, 1.12), (.42, 1.28), (.80, 1.30), (1.20, 1.27), (1.52, 1.34), (1.70, 1.18), (1.72, .92), (1.60, .68), (1.25, .56), (.85, .58), (.55, .66), (.34, .84)])
    for x, knee, top in ((.48, -.03, .95), (1.47, .02, .85)):
        s.limb([(x, top), (x+knee, .42), (x-.01, .08)], [.34, .14, .12], HIDE, depth=.035)
        s.form([(x-.075, 0), (x-.06, .11), (x+.05, .11), (x+.085, 0)], HOOF, depth=.02)
    m = s.form(body, HIDE, depth=.13)
    for patch in ([(.28, 1.30), (.62, 1.36), (.74, 1.12), (.60, .92), (.40, .96), (.26, 1.04)], [(1.02, 1.40), (1.36, 1.40), (1.40, 1.12), (1.24, .92), (1.06, .98), (.96, 1.16)], [(.80, .72), (.96, .76), (1.02, .62), (.90, .52), (.76, .58)]):
        s.form(curve(patch), PATCH, depth=.09, within=m, line=False)
    # Head: skull, muzzle, jaw, ear, horn and eye, turned about the poll.
    def at(points):
        return turned(points, (0, 0), turn, head)
    s.form(at([(-.02, .10), (.02, .25), (.07, .27), (.08, .12)]), HORN, depth=.02)
    s.form(at(curve([(.30, -.09-.045*jaw), (.44, -.10-.05*jaw), (.47, -.04-.04*jaw), (.30, .02)])), SKIN, depth=.02)
    skull = s.form(at(curve([(-.09, .02), (-.02, .13), (.14, .13), (.32, .07), (.45, .06), (.50, -.01), (.45, -.07), (.28, -.09), (.08, -.14), (-.06, -.10)])), HIDE, depth=.05)
    s.form(at(curve([(-.10, .16), (.10, .16), (.20, .06), (.12, -.04), (.02, -.16), (-.12, -.12)])), PATCH, depth=.05, within=skull, line=False)
    s.form(at(curve([(.33, .12), (.47, .09), (.54, -.01), (.46, -.10), (.34, -.12), (.30, 0)])), SKIN, depth=.035, within=skull, line=False)
    s.blob(*at([(.45, .015)])[0], .018, .012, (INK, INK, INK), turn, line=False)
    lift = .5*ear
    s.form(turned(curve([(0, .03), (-.10, .08), (-.22, .03), (-.12, -.04), (0, -.03)]), (0, 0), turn+.55-lift, at([(-.02, .07)])[0]), PATCH, depth=.025)
    ex, ey = at([(.17, .045)])[0]
    if eye:
        s.limb([(ex-.03, ey), (ex+.03, ey-.01)], [.014, .014], (INK, INK, INK), line=False, depth=.01)
    else:
        s.blob(ex, ey, .030, .034, (INK, INK, INK), line=False)
        s.blob(ex-.008, ey+.012, .010, .010, ((255, 255, 255),)*3, line=False)
    return s.image


def sheep(scale, down=0, jaw=0, eye=0, ear=0):
    """Looks to the right."""
    s = Sheet(*SIZE['sheep'], scale)
    far = tuple(mix(c, (110, 104, 122), .30) for c in FACE)
    for x, tones in ((.44, far), (.92, far), (.34, FACE), (.81, FACE)):
        s.limb([(x, .45), (x+.015, .24), (x, .05)], [.10, .062, .058], tones, depth=.018)
        s.form([(x-.04, 0), (x-.032, .065), (x+.03, .065), (x+.052, 0)], HOOF, depth=.012)
    s.blob(.13, .70, .09, .08, WOOL, depth=.03)
    head = (1.13+.05*down, .86-.50*down)
    turn = -.60-.40*down
    # The neck is wool too and goes under the curls of the body.
    for t, r in ((.75, .115), (.45, .14), (.15, .16)):
        x, y = .96+(head[0]-.96)*t+.05*down*math.sin(math.pi*t), .74+(head[1]-.74)*t
        s.blob(x, y, r, r*.95, WOOL, depth=.035)
    # Small curls around the edge, the round body over them, a few curls on it.
    cx, cy, rx, ry = .62, .66, .45, .29
    for i in range(18):
        a = i/18*math.tau
        s.blob(cx+rx*math.cos(a), cy+ry*math.sin(a), .10, .095, WOOL, depth=.03)
    s.blob(cx, cy, rx, ry, WOOL, depth=.12, line=False)
    ink = (mix(WOOL[0], WOOL[1], .35),)*3
    for u, v in ((-.62, .30), (-.25, .52), (.18, .42), (.52, .10), (-.70, -.22), (-.30, -.02), (.10, -.18), (.45, -.42), (-.25, -.55), (.60, .45)):
        x, y = cx+u*rx, cy+v*ry
        s.limb([(x-.05, y+.01), (x-.01, y-.035), (x+.05, y+.015)], [.016, .020, .016], ink, line=False, depth=.005)

    def at(points):
        return turned(points, (0, 0), turn, head)
    s.form(at(curve([(.10, -.06-.03*jaw), (.24, -.075-.04*jaw), (.27, -.03-.03*jaw), (.12, .0)])), FACE, depth=.015)
    s.form(at(curve([(-.07, 0), (-.01, .10), (.12, .09), (.25, .045), (.30, -.01), (.25, -.06), (.10, -.09), (-.03, -.08)])), FACE, depth=.04)
    for u, v, r in ((-.09, -.01, .06), (-.06, .07, .068), (.01, .105, .055)):
        s.blob(*at([(u, v)])[0], r, r, WOOL, depth=.02)
    s.form(turned(curve([(0, .025), (-.07, .06), (-.17, .02), (-.08, -.035), (0, -.025)]), (0, 0), turn+.75-.55*ear, at([(.02, .035)])[0]), FACE, depth=.018)
    ex, ey = at([(.125, .025)])[0]
    if eye:
        s.limb([(ex-.022, ey), (ex+.022, ey-.006)], [.012, .012], (INK, INK, INK), line=False, depth=.01)
    else:
        s.blob(ex, ey, .026, .026, ((250, 246, 236),)*3, line=False)
        s.blob(ex+.006, ey-.002, .014, .016, (INK, INK, INK), line=False)
    return s.image


def pig(scale, down=0, jaw=0, tail=0, eye=0, ear=0, push=0):
    """Looks to the right; roots in the ground with its snout."""
    s = Sheet(*SIZE['pig'], scale)
    far = tuple(mix(c, (120, 84, 110), .32) for c in PINK)
    for x, tones in ((.50, far), (1.03, far)):
        s.limb([(x, .40), (x+.01, .20), (x, .05)], [.20, .115, .095], tones, depth=.025)
        s.form([(x-.055, 0), (x-.045, .07), (x+.04, .07), (x+.065, 0)], HOOF, depth=.012)
    # A curl of a tail: one turn of a spiral, wound a little tighter when it wags.
    ring = [(.17-.055*tail*.4+(.030+.026*t)*math.cos(2.2+t*7.2), .64+.03*tail+(.030+.026*t)*math.sin(2.2+t*7.2)) for t in (i/9 for i in range(10))]
    s.limb([(.27, .60), *ring[::-1]], [.050, .036, .034, .026], PINK, depth=.010)
    head = (1.17+.03*down+.02*push, .60-.21*down)
    turn = -.12-.50*down+.06*push
    s.limb([(.95, .56), (1.08, .57-.06*down), (head[0]+.02, head[1])], [.50, .46, .36], PINK, depth=.05)
    for x, top in ((.40, .52), (.95, .46)):
        s.limb([(x, top), (x-.005, .22), (x-.01, .05)], [.30, .135, .105], PINK, depth=.03)
        s.form([(x-.07, 0), (x-.058, .08), (x+.04, .08), (x+.062, 0)], HOOF, depth=.015)
    body = curve([(.20, .56), (.27, .74), (.48, .85), (.74, .87), (.98, .82), (1.14, .68), (1.13, .48), (.98, .33), (.70, .26), (.42, .30), (.25, .41)])
    m = s.form(body, PINK, depth=.11)
    s.form(curve([(.42, .92), (.66, .94), (.70, .74), (.56, .62), (.43, .72)]), SNOUT, depth=.05, within=m, line=False)

    def at(points):
        return turned(points, (0, 0), turn, head)
    # Far ear, jaw, skull, snout and its disc, near ear, eye.
    s.form(at(curve([(-.01, .15), (.05, .27), (.12, .24), (.10, .13)])), far, depth=.02)
    s.form(at(curve([(.10, -.12-.03*jaw), (.26, -.13-.05*jaw), (.31, -.07-.04*jaw), (.16, -.02)])), SNOUT, depth=.018)
    s.form(at(curve([(-.17, .02), (-.10, .16), (.06, .18), (.18, .10), (.30, .05), (.33, -.03), (.28, -.09), (.10, -.14), (-.10, -.15)])), PINK, depth=.06)
    s.form(at(curve([(.29, .075), (.345, .065), (.375, -.02), (.350, -.095), (.295, -.10), (.275, -.01)])), SNOUT, depth=.022)
    for u, v in ((.325, .015), (.327, -.045)):
        s.blob(*at([(u, v)])[0], .010, .018, (INK, INK, INK), turn, line=False)
    s.form(turned(curve([(-.055, 0), (-.045, .12), (.01, .17), (.075, .06), (.065, -.045), (.01, -.03)]), (0, 0), turn-.42+.5*ear, at([(-.035, .10)])[0]), SNOUT, depth=.028)
    ex, ey = at([(.125, .060)])[0]
    if eye:
        s.limb([(ex-.022, ey), (ex+.022, ey-.004)], [.012, .012], (INK, INK, INK), line=False, depth=.01)
    else:
        s.blob(ex, ey, .021, .025, (INK, INK, INK), line=False)
        s.blob(ex-.005, ey+.009, .008, .008, ((255, 255, 255),)*3, line=False)
    return s.image


PAINT = {'cow': cow, 'sheep': sheep, 'pig': pig}


def letters(asset):
    """The letters of an animal's pictures; the first is the one it stands still with."""
    return list(LOOPS[asset][0])


def frame(asset, letter, scale):
    return PAINT[asset](scale, **LOOPS[asset][0][letter])
