import importlib.util
from pathlib import Path
import tempfile
import unittest

spec = importlib.util.spec_from_file_location('fork_inventory', Path(__file__).resolve().parents[2] / 'scripts/fork-package-inventory.py')
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)


class ForkInventoryTests(unittest.TestCase):
    def test_roundtrip_and_changes(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root/'app').mkdir()
            (root/'app'/'file.dll').write_bytes(b'known')
            (root/'run.cmd').write_bytes(b'run')
            (root/'app.txt').write_bytes(b'path ordering regression')
            manifest = mod.create(root, 'unverified test build')
            self.assertTrue(mod.verify(root, manifest))
            (root/'app'/'file.dll').write_bytes(b'changed')
            self.assertFalse(mod.verify(root, manifest))
            (root/'app'/'file.dll').write_bytes(b'known')
            (root/'extra').write_bytes(b'extra')
            self.assertFalse(mod.verify(root, manifest))
            (root/'extra').unlink()
            (root/'run.cmd').unlink()
            self.assertFalse(mod.verify(root, manifest))

    def test_rejects_malformed_or_duplicate_paths(self):
        valid = {'path': 'app/file', 'size': 1, 'sha256': 'a'*64}
        for bad in ('../escape', '/absolute', 'app/../file', 'C:/file', 'app\\file', 'app//file', mod.MANIFEST):
            with self.subTest(bad=bad), self.assertRaises(ValueError):
                mod.validate_rows([{**valid, 'path': bad}])
        with self.assertRaises(ValueError):
            mod.validate_rows([valid, {**valid, 'path': 'APP/FILE'}])
        with self.assertRaises(ValueError):
            mod.validate_rows([{**valid, 'size': True}])
        with self.assertRaises(ValueError):
            mod.validate_rows([{**valid, 'sha256': 'z'*64}])

    def test_no_overwrite_or_release_approval(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            data = mod.create(root, 'test')
            self.assertFalse(data['releaseReady'])
            self.assertTrue(mod.verify(root, data))
            data['releaseReady'] = True
            with self.assertRaises(ValueError):
                mod.verify(root, data)
            (root/mod.MANIFEST).write_text('{}')
            with self.assertRaises(ValueError):
                mod.create(root, 'test')


if __name__ == '__main__':
    unittest.main()
