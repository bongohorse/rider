"""The pinned JDK download of CI (tools/g1/jdk.py)."""
import hashlib
import io
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tools/g1'))
import jdk

DATA = b'archive'
PINNED = {'archives': {'linux-x86_64': {'url': 'https://example.invalid/jdk.tar.gz',
                                        'sha256': hashlib.sha256(DATA).hexdigest()}}}


class PinnedJdk(unittest.TestCase):
    def fetch(self, answers, host='linux-x86_64'):
        with tempfile.TemporaryDirectory() as folder, mock.patch.object(jdk, 'LOCK', PINNED), \
                mock.patch('urllib.request.urlopen', side_effect=answers):
            target = jdk.fetch(host, folder, wait=lambda _: None)
            return target.name, target.read_bytes()

    def test_the_pinned_file_is_taken_also_after_a_network_error(self):
        self.assertEqual(self.fetch([io.BytesIO(DATA)]), ('jdk.tar.gz', DATA))
        self.assertEqual(self.fetch([OSError('reset'), io.BytesIO(DATA)]), ('jdk.tar.gz', DATA))

    def test_another_content_a_dead_server_and_an_unknown_runner_fail(self):
        with self.assertRaisesRegex(RuntimeError, 'mismatch'):
            self.fetch([io.BytesIO(b'other')])
        with self.assertRaises(OSError):
            self.fetch([OSError('down')] * jdk.ATTEMPTS)
        with self.assertRaisesRegex(RuntimeError, 'No pinned JDK'):
            self.fetch([], 'darwin-arm64')

    def test_every_workflow_uses_it(self):
        for workflow in (ROOT / '.github/workflows').glob('*.yml'):
            text = workflow.read_text(encoding='utf-8')
            self.assertNotIn('distribution: temurin', text, workflow.name)
            self.assertEqual(text.count('actions/setup-java@'), text.count('run: python tools/g1/jdk.py'), workflow.name)


if __name__ == '__main__':
    unittest.main()
