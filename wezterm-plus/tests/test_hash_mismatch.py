import hashlib
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))

from wtp_lib import BuildError, download  # noqa: E402


class HashMismatchTests(unittest.TestCase):
    def test_offline_hash_mismatch_fails(self):
        with tempfile.TemporaryDirectory() as td:
            cached = Path(td) / "artifact.bin"
            cached.write_bytes(b"not-the-locked-bytes")
            with self.assertRaises(BuildError) as ctx:
                download("https://example.invalid/artifact.bin", cached, "0" * 64, offline=True)
            self.assertEqual(ctx.exception.code, 2)

    def test_https_required(self):
        with tempfile.TemporaryDirectory() as td:
            dest = Path(td) / "x.bin"
            with self.assertRaises(BuildError):
                download("http://example.invalid/x.bin", dest, hashlib.sha256(b"x").hexdigest(), offline=True)


if __name__ == "__main__":
    unittest.main()
