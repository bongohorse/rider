"""The committed pictures of the course objects come from their generator and match the object table (#689)."""
from pathlib import Path
import re
import sys
import unittest

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT/'tools/art'))
import gadgets as art

KINDS = (ROOT/'main/game/gadget_kinds.lua').read_text()
TEMPLATES = {f'{n}.{e}' for n in ('belt', 'body', 'static') for e in ('go', 'factory', 'collisionobject')} | {'look.go', 'look.factory', 'gadget.sprite', 'thumbs', 'depth', 'effect'}


class GadgetArt(unittest.TestCase):
    def test_committed_files(self):
        self.assertEqual(art.check(), [])

    def test_no_unexpected_files(self):
        self.assertEqual({p.name for p in art.OUT.iterdir()}, {f'{n}.png' for n in art.IMAGES} | {n for n in art.FILES if '/' not in n} | TEMPLATES)
        self.assertEqual({p.stem for p in (art.OUT/'thumbs').iterdir()}, set(art.TILES))

    def test_boulder_picture_has_the_corners_of_its_body(self):
        corners = re.search(r'M\.BOULDER=\{(.*?)\}\n', KINDS).group(1)
        self.assertEqual(tuple((float(a), float(b)) for a, b in re.findall(r'\{([-.\d]+),([-.\d]+)\}', corners+'}')), art.BOULDER)

    def test_every_tile_has_a_picture(self):
        tiles = set(re.findall(r"\{id='(\w+)',kind=", KINDS)) | {'crate', 'plate', 'gate'}
        self.assertEqual(tiles, set(art.TILES))

    def test_effects_use_the_pictures_and_the_mesh_of_the_generator(self):
        lua = (ROOT/'main/game/course_effects.lua').read_text()
        places = {name: int(n) for name, n in re.findall(r'(\w+)=\{(\d+),', re.search(r'M\.SHAPE=\{(.*)\}', lua).group(1))}
        self.assertEqual(places, {name: i for i, name in enumerate(art.SHAPES)})
        self.assertIn(f'MAX={art.PARTICLES},', lua)


if __name__ == '__main__':
    unittest.main()
