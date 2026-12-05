"""Check the generated Godot sky pack through its command-line entry point."""

import hashlib
import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

GAME = Path(__file__).resolve().parent
REPO = GAME.parents[1]
WEB = REPO / "designlab/galaxy-shift"


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


class TestSkyPack(unittest.TestCase):
    def generate(self, output):
        result = subprocess.run(
            [sys.executable, str(GAME / "prepare_sky.py"), "--output", str(output)],
            text=True,
            capture_output=True,
            check=False,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        return json.loads((output / "manifest.json").read_text(encoding="utf-8"))

    def test_complete_atlas_keeps_unplaced_stories_off_the_map(self):
        with tempfile.TemporaryDirectory() as output:
            manifest = self.generate(Path(output))
        self.assertEqual(manifest["coordinateSystem"], "ICRF/J2000")
        self.assertEqual(len(manifest["galaxies"]), 24)
        self.assertEqual(len(manifest["discoveries"]), 10)
        self.assertEqual(manifest["allSky"]["title"], "Открытия по всему небу")
        unplaced = manifest["allSky"]["discoveries"]
        self.assertEqual(
            [card["id"] for card in unplaced],
            [
                "hubble-asteroids", "frb-121102", "exominer-kepler", "seti-candidates",
                "laiss-ztf", "euclid-zoobot", "ic755", "rubin-first-imagery", "roman-wide-surveys",
            ],
        )
        self.assertTrue(all(card["ra"] is None and card["dec"] is None for card in unplaced))


    def test_artifacts_match_admitted_sources_and_repeat_byte_for_byte(self):
        with tempfile.TemporaryDirectory() as output:
            left, right = Path(output) / "first", Path(output) / "second"
            manifest = self.generate(left)
            self.generate(right)
            self.assertEqual(manifest["schemaVersion"], 1)
            entries = manifest["filesSha256"]
            self.assertEqual(
                {path.relative_to(left).as_posix() for path in left.rglob("*") if path.is_file()},
                set(entries) | {"manifest.json", "manifest.sha256"},
            )
            for relative, expected in entries.items():
                self.assertEqual(digest(left / relative), expected, relative)
                self.assertEqual(digest(right / relative), expected, relative)
            first_digest = digest(left / "manifest.json")
            self.assertEqual(first_digest, (left / "manifest.sha256").read_text().strip())
            self.assertEqual(first_digest, digest(right / "manifest.json"))
            for relative, expected in manifest["sourceSha256"].items():
                self.assertEqual(digest(REPO / relative), expected, relative)

            catalog = json.loads((WEB / "archive-catalog.json").read_text(encoding="utf-8"))
            admission = json.loads((WEB / "archive-admission.json").read_text(encoding="utf-8"))
            expected_galaxies = {item["id"]: item for item in catalog["images"]}
            self.assertEqual({item["id"] for item in manifest["galaxies"]}, set(expected_galaxies))
            for galaxy in manifest["galaxies"]:
                expected = expected_galaxies[galaxy["id"]]
                for field in ("ra", "dec", "source", "credit"):
                    self.assertEqual(galaxy[field], expected[field], galaxy["id"])
                self.assertEqual(galaxy["sha256"], admission["files"][expected["src"]])
                self.assertEqual(galaxy["sha256"], entries[galaxy["src"]])

            targets = manifest["taskTargets"]
            self.assertEqual(manifest["taskIds"], ["child_m85", "child_ic5332", "child_ngc5023", "fixed_ngc3318"])
            self.assertEqual([target["id"] for target in targets], manifest["taskIds"])
            self.assertEqual((targets[-1]["ra"], targets[-1]["dec"]), (159.317625, -41.6275278))
            ngc3318 = targets[-1]
            self.assertEqual(ngc3318.get("explanation"), "На снимке видны спиральные рукава NGC 3318.")
            provenance = json.loads((WEB / "provenance.json").read_text(encoding="utf-8"))
            original = next(row for row in provenance["images"] if row["id"] == ngc3318["id"])
            for field in ("sourceCaption", "source", "credit"):
                self.assertEqual(ngc3318[field], original[field], field)
            atlas = {card["id"]: card for card in manifest["discoveries"] + manifest["allSky"]["discoveries"]}
            self.assertEqual(len(atlas), 19)
            self.assertEqual(atlas["m85"]["coordinateSource"], "SIMBAD: M 85")
            self.assertEqual((atlas["m85"]["ra"], atlas["m85"]["dec"]), (186.35022083333328, 18.191080555555555))
            self.assertNotEqual(atlas["m85"]["ra"], expected_galaxies["child_m85"]["ra"])
            self.assertEqual(
                {card["id"] for card in atlas.values() if card["image"] is None},
                {"pics-pulsars", "frb-121102", "seti-candidates", "laiss-ztf", "euclid-zoobot",
                 "rubin-trifid-2025", "rubin-first-imagery"},
            )
            image_provenance = json.loads((WEB / "discovery-provenance.json").read_text(encoding="utf-8"))
            images = {item["source"]: item["sha256"] for item in image_provenance["assets"]}
            for card in atlas.values():
                self.assertTrue(card["credit"] and card["locationNote"] and card["source"])
                self.assertEqual(card["imageSha256"], images[card["imageSource"]])
                if card["image"] is not None:
                    self.assertEqual(card["imageSha256"], entries[card["image"]])
                    self.assertTrue(card["imageLicense"])
                else:
                    self.assertIsNone(card["imageLicense"])
            self.assertEqual(len({card["image"] for card in atlas.values() if card["image"]}), 11)

            self.assertEqual(len(manifest["stars"]), 2058)
            self.assertEqual(len(manifest["constellations"]), 8)
            self.assertEqual(
                [item["name"] for item in manifest["constellations"]],
                ["Скульптор", "Кассиопея", "Волосы Вероники", "Гончие Псы",
                 "Лебедь", "Большая Медведица", "Лира", "Орион"],
            )
            texture = manifest["texture"]
            self.assertEqual((texture["width"], texture["height"]), (8192, 4096))
            self.assertEqual(texture["source"], "https://svs.gsfc.nasa.gov/4851")
            self.assertEqual(texture["sha256"], entries[texture["file"]])
            for relative in (
                "LICENSE", "THIRD_PARTY_NOTICES.md", "LICENSES/CC-BY-4.0.txt",
                "LICENSES/CC-BY-SA-4.0.txt", "LICENSES/FAL-1.3.txt", "LICENSES/GPL-2.0.txt",
            ):
                self.assertEqual((left / relative).read_bytes(), (REPO / relative).read_bytes())


if __name__ == "__main__":
    unittest.main()
