"""Offline tests for the local fork-candidate identity audit."""
import hashlib
import importlib.util
import json
from pathlib import Path
import tempfile
import unittest

SCRIPT = Path(__file__).resolve().parents[2] / "scripts" / "audit-fork-candidate.py"
spec = importlib.util.spec_from_file_location("fork_candidate_audit", SCRIPT)
audit = importlib.util.module_from_spec(spec)
spec.loader.exec_module(audit)


class CandidateAuditTests(unittest.TestCase):
    def test_rejects_unsafe_paths(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            for name in ("../outside", "/absolute", "C:/windows", "a\\b"):
                with self.subTest(name=name), self.assertRaises(ValueError):
                    audit.safe_file(root, name)
            self.assertEqual(audit.safe_file(root, "runtime/test.dll"), root / "runtime" / "test.dll")

    def test_runtime_identity_reports_mismatch_and_missing(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / "valid.dll").write_bytes(b"original")
            known = hashlib.sha256(b"original").hexdigest()
            manifest = {"files": [{"path": "valid.dll", "sha256": known.upper()},
                                  {"path": "missing.dll", "sha256": known},
                                  {"path": "valid.dll", "sha256": "0" * 64}]}
            (root / "runtime.json").write_text(json.dumps(manifest), encoding="utf8")
            rows = audit.check_manifest(root, "runtime.json")
            self.assertEqual([row["matches"] for row in rows], [True, False, False])
            self.assertIsNone(rows[1]["actualSha256"])


if __name__ == "__main__":
    unittest.main()
