"""The committed effects and finish gate come from their generator (#742)."""
from pathlib import Path
import sys
import unittest

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT/'tools/art'))
import effects as art


class EffectsArt(unittest.TestCase):
    def test_committed_files(self):
        self.assertEqual(art.check(), [])

    def test_no_unexpected_files(self):
        self.assertEqual({p.name for p in art.OUT.iterdir()}, {f'{n}.png' for n in art.IMAGES} | set(art.FILES))


if __name__ == '__main__':
    unittest.main()
