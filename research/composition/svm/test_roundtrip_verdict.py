"""Regression tests for the replay evidence gate (no validator required)."""
import importlib.util
import json
from pathlib import Path
import unittest

HERE = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location("roundtrip", HERE / "check-roundtrip-verdict.py")
gate = importlib.util.module_from_spec(spec)
spec.loader.exec_module(gate)


class VerdictTest(unittest.TestCase):
    def setUp(self):
        self.evidence = json.loads((HERE / "v5-agave-verdict.json").read_text())
        self.digest = self.evidence["elf_sha256"]

    def test_accepts_complete_receipts(self):
        gate.validate(self.evidence, self.digest)

    def test_rejects_different_binary(self):
        with self.assertRaisesRegex(SystemExit, "ELF SHA-256"):
            gate.validate(self.evidence, "0" * 64)

    def test_rejects_oversized_exit(self):
        self.evidence["unshield"]["succeeded"]["bytes"] = 1233
        with self.assertRaisesRegex(SystemExit, "transaction limits"):
            gate.validate(self.evidence, self.digest)

    def test_rejects_wrong_replay_failure(self):
        self.evidence["unshield"]["replayRejected"]["err"] = None
        with self.assertRaisesRegex(SystemExit, "rejection code 8"):
            gate.validate(self.evidence, self.digest)

    def test_rejects_mismatched_settlement(self):
        self.evidence["unshield"]["recipientAmount"] = 40
        with self.assertRaisesRegex(SystemExit, "SPL conservation"):
            gate.validate(self.evidence, self.digest)


if __name__ == "__main__":
    unittest.main()
