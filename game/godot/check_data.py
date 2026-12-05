"""Check the self-contained Godot pack against the frozen Science Day sources."""

import hashlib
import json
import subprocess
import sys
import tempfile
import unittest
from itertools import product
from pathlib import Path

GAME = Path(__file__).resolve().parent
WEB = GAME.parents[1] / "designlab/galaxy-shift"
TABLE = WEB / "experiments/cnn-label-correction/cnn-experiments.json"


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


class TestSciencePack(unittest.TestCase):
    def test_exact_lookup_covers_full_protocol(self):
        with tempfile.TemporaryDirectory() as output:
            result = subprocess.run(
                [sys.executable, str(GAME / "prepare_assets.py"), "--output", output],
                text=True,
                capture_output=True,
                check=False,
            )
            self.assertEqual(result.returncode, 0, result.stderr)
            root = Path(output)
            manifest_path = root / "manifest.json"
            manifest = json.loads(manifest_path.read_text())
            self.assertEqual(digest(manifest_path), (root / "manifest.sha256").read_text().strip())
            self.assertEqual(manifest["datasetVersion"], "2026-10-08-hubble-15-v4")
            self.assertEqual(manifest["protocolVersion"], "2026-10-08-cnn-constructor-v1")
            self.assertEqual(len(manifest["photos"]), 15, "The complete dataset must be bundled")

            source = json.loads(TABLE.read_text())
            protocol = source["protocol"]
            for field in ("editableIds", "trainingIds", "reviewIds", "finalIds", "architectures"):
                self.assertEqual(manifest[field], protocol[field])
            self.assertEqual([entry["id"] for entry in manifest["classes"]], protocol["classes"])
            self.assertEqual(manifest["sourceTableSha256"], digest(TABLE))
            self.assertTrue(manifest["historicallyKnownFinal"])

            files = manifest["filesSha256"]
            for name in ("ART-CREDITS.md", "NIKA-CREDITS.md"):
                self.assertEqual(files.get(name), digest(WEB / "assets/art" / name))
                self.assertEqual(digest(root / name), files[name])
            provenance = json.loads((WEB / "provenance.json").read_text())
            for expected in provenance["images"]:
                photo = manifest["photos"][expected["id"]]
                self.assertEqual(
                    tuple(photo[key] for key in ("file", "sha256", "split", "credit", "source", "license")),
                    tuple(expected[key] for key in ("file", "sha256", "split", "credit", "source", "license")),
                )
                self.assertEqual(photo["label"], expected["classroomLabel"])
                self.assertEqual(files[photo["file"]], expected["sha256"])
                self.assertEqual(digest(root / photo["file"]), expected["sha256"])
            self.assertEqual(digest(root / "CC-BY-4.0.txt"), files["CC-BY-4.0.txt"])

            expected_keys = {"".join(digits) for digits in product("012", repeat=7)}
            self.assertEqual(len(manifest["architectures"]), 22)
            self.assertEqual(set(manifest["resultFiles"]), set(manifest["architectures"]))
            count = 0
            for architecture in manifest["architectures"]:
                filename = manifest["resultFiles"][architecture]
                self.assertEqual(digest(root / filename), files[filename])
                actual = json.loads((root / filename).read_text())
                self.assertEqual(set(actual), expected_keys, architecture)
                for key, run in actual.items():
                    if run != source["experiments"][architecture][key]:
                        self.fail(f"Run {architecture}/{key} differs from the frozen source")
                count += len(actual)
            self.assertEqual(count, 48_114)

            legacy = manifest["runs"]
            self.assertEqual(len(legacy), 27)
            self.assertEqual(legacy["0121100"], ["smooth", "smooth", "smooth"])
            self.assertEqual(legacy["0121120"], ["smooth", "smooth", "edge_on"])


if __name__ == "__main__":
    unittest.main()
