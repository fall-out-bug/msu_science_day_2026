"""Generate the Godot sky atlas from the checked-in Science Day sources."""

import argparse
import base64
import hashlib
import json
import subprocess
import sys
from pathlib import Path
from urllib.parse import urlsplit

GAME = Path(__file__).resolve().parent
REPO = GAME.parents[1]
WEB = REPO / "designlab/galaxy-shift"
DISCOVERY_DATA_SHA256 = "e87e1c2c573f8886c7f28ec187d68589501970231a980198368a7d8fcecbea5c"
NASA_TERMS = {
    "name": "NASA Images and Media Usage Guidelines",
    "url": "https://www.nasa.gov/nasa-brand-center/images-and-media/",
}


def require(condition, message):
    if not condition:
        raise ValueError(message)


def sha256(contents):
    return hashlib.sha256(contents).hexdigest()


def read_json(path):
    return json.loads(path.read_text(encoding="utf-8"))


def read_js_json(path, marker):
    text = path.read_text(encoding="utf-8")
    return json.JSONDecoder().raw_decode(text.split(marker, 1)[1])[0]


def locked_asset(path, expected):
    contents = path.read_bytes()
    require(sha256(contents) == expected, f"Source SHA-256 differs: {path.name}")
    return contents


def position_degrees(position):
    def degrees(parts):
        whole, minutes, seconds = map(float, parts.split())
        return whole + minutes / 60 + seconds / 3600

    ra = 15 * degrees(position["ra"])
    sign = -1 if position["dec"].startswith("-") else 1
    dec_parts = position["dec"].lstrip("-").translate(str.maketrans("°'\"", "   "))
    return ra, sign * degrees(dec_parts)


def check_coordinates(item):
    ra, dec = item["ra"], item["dec"]
    require(0 <= ra < 360 and -90 <= dec <= 90, f"Invalid sky coordinates: {item['id']}")


def read_discoveries():
    data = (WEB / "discovery-data.js").read_bytes()
    require(sha256(data) == DISCOVERY_DATA_SHA256, "Discovery source SHA-256 differs")
    # This pinned data file uses JavaScript object literals. Evaluate only it
    # in an empty context, then keep the JSON data for the offline Godot pack.
    script = """
        const fs = require("node:fs");
        const vm = require("node:vm");
        const context = {};
        vm.runInNewContext(fs.readFileSync(0, "utf8"), context, {timeout: 1000});
        process.stdout.write(JSON.stringify({
            cards: context.GALAXY_DISCOVERIES,
            coordinateSource: context.GALAXY_COORDINATE_SOURCE
        }));
    """
    result = subprocess.run(
        ["node", "-e", script], input=data, capture_output=True, check=True
    )
    return json.loads(result.stdout)


def archive_cards(files, catalog, admission):
    require(catalog["datasetVersion"] == admission["datasetVersion"], "Archive version differs")
    require(catalog["license"] == admission["license"], "Archive license differs")
    galaxies = catalog["images"]
    positions = admission["sourcePositions"]
    hashes = admission["files"]
    require(len(galaxies) == len({row["id"] for row in galaxies}) == 24, "Expected 24 galaxies")
    require({row["id"] for row in galaxies} == positions.keys(), "Archive IDs differ")
    require({row["src"] for row in galaxies} == hashes.keys(), "Archive image paths differ")
    for galaxy in galaxies:
        check_coordinates(galaxy)
        position = positions[galaxy["id"]]
        expected_ra, expected_dec = position_degrees(position)
        require(
            position["source"] == galaxy["source"]
            and abs(galaxy["ra"] - expected_ra) < 1e-7
            and abs(galaxy["dec"] - expected_dec) < 1e-7,
            f"Archive position differs from provenance: {galaxy['id']}",
        )
        require(bool(galaxy["credit"]), f"Missing archive credit: {galaxy['id']}")
        source = galaxy["src"]
        destination = Path(source).relative_to("assets").as_posix()
        files[destination] = locked_asset(WEB / source, hashes[source])
        galaxy.update(src=destination, sha256=hashes[source], license=admission["license"]["name"],
                      coordinateSource=position)
    return galaxies


def discovery_cards(files, provenance, hubble_license):
    source = read_discoveries()
    cards = source["cards"]
    assets = {asset["file"]: asset for asset in provenance["assets"]}
    require(len(cards) == len({card["id"] for card in cards}) == 19, "Expected 19 stories")
    require({Path(card["image"]).name for card in cards} == assets.keys(), "Discovery image paths differ")
    located, unplaced = [], []
    for card in cards:
        require(bool(card["locationNote"]), f"Missing coordinate note: {card['id']}")
        if card["ra"] is None and card["dec"] is None:
            unplaced.append(card)
        else:
            require(card["coordinateSource"].startswith("SIMBAD: "), f"Missing SIMBAD source: {card['id']}")
            check_coordinates(card)
            located.append(card)

        image = Path(card["image"])
        asset = assets[image.name]
        require(card["imageSource"] == asset["source"] and bool(card["credit"]),
                f"Discovery image attribution differs: {card['id']}")
        image_data = locked_asset(WEB / image, asset["sha256"])
        image_host = urlsplit(asset["source"]).hostname
        # The existing notices name concrete terms for ESA/Hubble and NASA.
        # Cards with credits but no documented terms keep their source metadata.
        terms = {
            "esahubble.org": hubble_license,
            "www.nasa.gov": NASA_TERMS,
            "science.nasa.gov": NASA_TERMS,
        }.get(image_host)
        destination = image.relative_to("assets").as_posix() if terms else None
        if destination:
            files[destination] = image_data
        card.update(image=destination, imageSha256=asset["sha256"], imageLicense=terms)
    require(len(located) == 10 and len(unplaced) == 9, "Discovery positions differ")
    return source["coordinateSource"], located, unplaced


def task_targets(files, galaxies, provenance, sky_provenance):
    data = read_js_json(WEB / "data.js", "globalThis.GALAXY_DATA = ")
    require(data["datasetVersion"] == provenance["datasetVersion"], "Training dataset differs")
    ids = data["childIds"]
    galaxy_by_id = {galaxy["id"]: galaxy for galaxy in galaxies}
    published = {entry["id"]: entry for entry in sky_provenance["targets"]}
    require(len(ids) == len(set(ids)) == 4 and len(published) == 3, "Unexpected sky targets")
    require(set(ids) - published.keys() == {"fixed_ngc3318"}, "Fourth sky target differs")
    targets = {}
    for image_id, position in published.items():
        galaxy = galaxy_by_id[image_id]
        require(galaxy["source"] == position["source"], f"Target source differs: {image_id}")
        targets[image_id] = dict(galaxy, ra=position["ra_degrees"], dec=position["dec_degrees"])
    fourth = next((entry for entry in provenance["images"] if entry["id"] == "fixed_ngc3318"), None)
    if fourth is None:
        raise ValueError("Missing NGC 3318 training image provenance")
    check_coordinates(fourth)
    require(fourth["coordinateSource"] == fourth["source"] and bool(fourth["credit"]),
            "NGC 3318 has no published position attribution")
    training_image = next(entry for entry in data["images"] if entry["id"] == fourth["id"])
    source = training_image["src"]
    destination = Path(source).relative_to("assets").as_posix()
    require(Path(source).name == fourth["file"], "NGC 3318 training image differs")
    files[destination] = locked_asset(WEB / source, fourth["sha256"])
    targets[fourth["id"]] = dict(fourth, src=destination, explanation=training_image["explanation"])
    return ids, [targets[image_id] for image_id in ids]


def sky_layers(files, provenance):
    sky_file = WEB / "sky-data.js"
    locked_asset(sky_file, provenance["output_sha256"])
    sky = read_js_json(sky_file, "window.OBSERVATORY_SKY_DATA = ")
    expected = provenance["reused"]
    require([sky["width"], sky["height"]] == expected["dimensions"], "Sky texture dimensions differ")
    require(len(sky["stars"]) == expected["stars"] == 2058, "Star catalog count differs")
    require(sky["source"]["frame"] == "ICRF/J2000", "Unexpected sky coordinate frame")

    lines = provenance["constellations"]
    input_file = REPO / lines["input"]
    locked_asset(input_file, lines["input_sha256"])
    original_lines = read_js_json(input_file, "window.NIGHT_CONSTELLATIONS = ")
    line_by_name = {line["name"]: line for line in original_lines}
    used_lines = read_js_json(WEB / "sky.js", "const FALLBACK_CONSTELLATIONS = ")
    require(len(used_lines) == 8 and {line["name"] for line in used_lines} == set(lines["names"]),
            "Sky constellation set differs")
    require(all(line == line_by_name[line["name"]] for line in used_lines), "Sky constellation lines differ")

    scheme, encoded = sky["texture"].split(",", 1)
    require(scheme == "data:image/webp;base64", "Unexpected sky texture format")
    texture = base64.b64decode(encoded, validate=True)
    file = "sky-map.webp"
    files[file] = texture
    texture_metadata = {
        "file": file, "sha256": sha256(texture), "width": sky["width"], "height": sky["height"],
        "credit": sky["source"]["credit"], "source": sky["source"]["url"], "license": NASA_TERMS,
    }
    return {
        "coordinateSystem": sky["source"]["frame"],
        "projection": sky["source"]["projection"],
        "texture": texture_metadata,
        "stars": sky["stars"],
        "constellations": used_lines,
    }


def pack(output):
    provenance_files = ("archive-admission.json", "discovery-provenance.json", "provenance.json", "sky-provenance.json")
    archive, discoveries, dataset, sky = [read_json(WEB / file) for file in provenance_files]
    catalog = read_json(WEB / "archive-catalog.json")
    licenses = (
        "LICENSE", "THIRD_PARTY_NOTICES.md", "LICENSES/CC-BY-4.0.txt",
        "LICENSES/CC-BY-SA-4.0.txt", "LICENSES/FAL-1.3.txt", "LICENSES/GPL-2.0.txt",
    )
    files = {file: (REPO / file).read_bytes() for file in licenses}
    files.update({f"provenance/{file}": (WEB / file).read_bytes() for file in provenance_files})

    galaxies = archive_cards(files, catalog, archive)
    coordinate_source, located, unplaced = discovery_cards(files, discoveries, archive["license"])
    ids, targets = task_targets(files, galaxies, dataset, sky)
    layers = sky_layers(files, sky)
    sources = (
        *(WEB / file for file in provenance_files),
        *(WEB / file for file in ("archive-catalog.json", "data.js", "discovery-data.js", "sky.js", "sky-data.js")),
        REPO / sky["constellations"]["input"],
        REPO / "docs/design-2026-10-07/discovery-atlas.md",
    )
    manifest = {
        "schemaVersion": 1,
        **layers,
        "archiveVersion": archive["datasetVersion"],
        "discoveryVersion": discoveries["version"],
        "taskIds": ids,
        "taskTargets": targets,
        "galaxies": galaxies,
        "discoveryCoordinateSource": coordinate_source,
        "discoveries": located,
        "allSky": {"title": "Открытия по всему небу", "discoveries": unplaced},
        "licenseFiles": licenses,
        "sourceSha256": {file.relative_to(REPO).as_posix(): sha256(file.read_bytes()) for file in sources},
        "filesSha256": {name: sha256(contents) for name, contents in files.items()},
    }

    output.mkdir(parents=True, exist_ok=True)
    for name, contents in files.items():
        destination = output / name
        destination.parent.mkdir(parents=True, exist_ok=True)
        destination.write_bytes(contents)
    contents = (json.dumps(manifest, ensure_ascii=False, indent=2, allow_nan=False) + "\n").encode()
    (output / "manifest.json").write_bytes(contents)
    (output / "manifest.sha256").write_text(sha256(contents) + "\n", encoding="utf-8")
    print(f"Godot sky pack: {len(galaxies)} galaxies, {len(located)} located and {len(unplaced)} unplaced stories; {output}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=GAME / "assets/generated/sky")
    args = parser.parse_args()
    try:
        pack(args.output)
    except (OSError, ValueError, KeyError, TypeError, IndexError, subprocess.CalledProcessError) as error:
        sys.exit(f"Godot sky import failed: {error}")


if __name__ == "__main__":
    main()
