"""Tests with made-up data: no ROM is needed.  python3 -m unittest discover -s romtool"""
import contextlib, hashlib, io, os, sys, tempfile, unittest, zipfile, zlib
from unittest import mock
sys.path.insert(0, os.path.dirname(__file__))
import make_galaga_rom as m


class Builder(unittest.TestCase):
    def setUp(self):
        t = tempfile.TemporaryDirectory(); self.addCleanup(t.cleanup); self.d = t.name
        self.data, parts = {}, []
        for i, p in enumerate(m.PARTS):
            blob = self.data.setdefault(p[2], bytes([len(self.data) + 1]) * p[1])
            parts.append((p[0], p[1], zlib.crc32(blob)) + p[3:])
        self.blobs = list(self.data.values())
        self.image = b"".join(self.data[p[2]] for p in m.PARTS)
        self.out = os.path.join(self.d, "out.rom")
        for name, value in (("PARTS", parts), ("WANTED", {(p[1], p[2]) for p in parts}),
                            ("MD5", hashlib.md5(self.image).hexdigest())):
            q = mock.patch.object(m, name, value); q.start(); self.addCleanup(q.stop)

    def zip(self, name, blobs):
        path = os.path.join(self.d, name)
        with zipfile.ZipFile(path, "w") as z:
            for i, b in enumerate(blobs):
                z.writestr(f"odd/folder/name{i}.xyz", b)
        return path

    def run_main(self, *args):
        err = io.StringIO()
        with contextlib.redirect_stderr(err), contextlib.redirect_stdout(io.StringIO()):
            try:
                m.main([*args, "-o", self.out]); code = None
            except SystemExit as e:
                code = e.code
        return code, err.getvalue()

    def test_several_zips_any_names(self):
        code, _ = self.run_main(self.zip("a.zip", self.blobs[:9]), self.zip("b.zip", self.blobs[9:]))
        self.assertIsNone(code)
        with open(self.out, "rb") as f:
            self.assertEqual(f.read(), self.image)

    def test_loose_file_and_folder(self):
        with open(os.path.join(self.d, "mcu"), "wb") as f:
            f.write(self.blobs[-1])
        self.zip("a.zip", self.blobs[:-1])
        code, _ = self.run_main(self.d)
        self.assertIsNone(code)

    def test_missing_is_named_and_nothing_written(self):
        code, err = self.run_main(self.zip("a.zip", self.blobs[:-1]))
        self.assertIn("No file written", code)
        self.assertIn("namco54.zip", err); self.assertNotIn("namco51.zip", err)
        self.assertFalse(os.path.exists(self.out))

    def test_wrong_md5_is_refused(self):
        with mock.patch.object(m, "MD5", "0" * 32):
            code, _ = self.run_main(self.zip("a.zip", self.blobs))
        self.assertIn("expected", code); self.assertFalse(os.path.exists(self.out))


if __name__ == "__main__":
    unittest.main()
