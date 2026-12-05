"""Generate the Godot science pack from the pinned Science Day sources."""

import argparse
import hashlib
import json
import shutil
import sys
from itertools import product
from pathlib import Path

GAME = Path(__file__).resolve().parent
REPO = GAME.parents[1]
WEB = REPO / "designlab/galaxy-shift"
EXPERIMENTS = WEB / "experiments/cnn-label-correction"
TABLE = EXPERIMENTS / "cnn-experiments.json"
TABLE_SHA256 = "6add4c3a34a758526e2edbededba891b7b37a48981ceeb6bd66a406cb31a4118"
DATASET = "2026-10-08-hubble-15-v4"
PROTOCOL = "2026-10-08-cnn-constructor-v1"
ARCHITECTURE = "d1-r"
BASELINE = "0121100"


def sha256(contents):
    return hashlib.sha256(contents).hexdigest()


def require(condition, message):
    if not condition:
        raise ValueError(message)


def collect_photos(web_data, provenance, splits):
    images = {image["id"]: image for image in web_data["images"]}
    sources = {image["id"]: image for image in provenance["images"]}
    split_ids = [image_id for ids in splits.values() for image_id in ids]
    require(len(set(split_ids)) == len(split_ids) == 15, "Expected 15 distinct photo IDs")
    require(
        len(web_data["images"]) == len(provenance["images"]) == len(split_ids)
        and set(split_ids) == images.keys() == sources.keys(),
        "Photo IDs differ from the CNN protocol",
    )
    photos = {}
    files = {}
    for split, ids in splits.items():
        for image_id in ids:
            image = images[image_id]
            source = sources[image_id]
            photo = WEB / image["src"]
            require(photo.name == source["file"], f"Wrong image file for {image_id}")
            require(photo.name not in files, f"Repeated image filename: {photo.name}")
            require(image["split"] == source["split"] == split, f"Wrong split for {image_id}")
            require(
                sha256(photo.read_bytes()) == source["sha256"],
                f"Image SHA-256 differs for {image_id}",
            )
            for field in ("credit", "source", "name"):
                require(image[field] == source[field], f"Image {field} differs for {image_id}")
            require(image["label"] == source["classroomLabel"], f"Image label differs for {image_id}")
            require(source["license"] == "CC BY 4.0", f"Missing bundled license for {image_id}")
            record = {
                "name": image["name"],
                "label": image["label"],
                "explanation": image["explanation"],
                "role": image["role"],
                "split": split,
                "file": photo.name,
                "credit": source["credit"],
                "source": source["source"],
                "sourceCaption": source["sourceCaption"],
                "license": source["license"],
                "sha256": source["sha256"],
            }
            for field in ("ra", "dec", "coordinateSource", "coordinateKind"):
                if field in image:
                    record[field] = image[field]
            photos[image_id] = record
            files[photo.name] = photo
    return photos, files


def validate_runs(experiments, protocol, photos, fixed_labels):
    class_ids = protocol["classes"]
    editable_ids = protocol["editableIds"]
    expected_keys = {"".join(digits) for digits in product("012", repeat=len(editable_ids))}
    for architecture, runs in experiments.items():
        require(runs.keys() == expected_keys, f"Incomplete label table for {architecture}")
        for key, run in runs.items():
            context = f"{architecture}/{key}"
            require(
                run["key"] == key and run["architectureId"] == architecture,
                f"Wrong CNN run {context}",
            )
            editable_labels = {image_id: class_ids[int(digit)] for image_id, digit in zip(editable_ids, key)}
            require(run["trainLabels"] == fixed_labels | editable_labels, f"Wrong training labels for {context}")
            for split in ("review", "final"):
                review_ids = protocol[split + "Ids"]
                result = run[split]
                predictions = result["predictions"]
                require(
                    [row["id"] for row in predictions] == review_ids,
                    f"Wrong {split} order for {context}",
                )
                for row in predictions:
                    require(
                        row["expected"] == photos[row["id"]]["label"]
                        and row["predicted"] in class_ids
                        and row["probabilities"].keys() == set(class_ids),
                        f"Invalid {split} prediction for {context}/{row['id']}",
                    )
                correct = sum(row["predicted"] == row["expected"] for row in predictions)
                require(
                    correct == result["correct"] and result["total"] == len(review_ids),
                    f"Invalid {split} score for {context}",
                )


def pack(output):
    table_contents = TABLE.read_bytes()
    require(sha256(table_contents) == TABLE_SHA256, "CNN source SHA-256 differs")
    table = json.loads(table_contents)
    protocol = table["protocol"]
    require(protocol["datasetVersion"] == DATASET, "Unexpected CNN dataset")
    require(protocol["protocolVersion"] == PROTOCOL, "Unexpected CNN protocol")
    protocol_contents = (EXPERIMENTS / "protocol.json").read_bytes()
    protocol_digest = sha256(protocol_contents)
    require(table["source"]["protocolSha256"] == protocol_digest, "CNN protocol SHA-256 differs")
    frozen = json.loads(protocol_contents)
    architectures = protocol["architectures"]
    experiments = table["experiments"]
    require(
        len(architectures) == 22
        and architectures == frozen["stateTable"]["architectures"] == list(experiments),
        "CNN architecture order or coverage differs",
    )
    require(protocol["historicallyKnownFinal"] is True, "Missing final-split status")

    data_contents = (WEB / "data.js").read_bytes()
    marker = "globalThis.GALAXY_DATA = "
    web_data, _ = json.JSONDecoder().raw_decode(data_contents.decode().split(marker, 1)[1])
    provenance_contents = (WEB / "provenance.json").read_bytes()
    provenance = json.loads(provenance_contents)
    require(web_data["datasetVersion"] == provenance["datasetVersion"] == DATASET, "Dataset mismatch")
    classes = [item["id"] for item in web_data["classes"]]
    require(classes == protocol["classes"] == ["smooth", "spiral", "edge_on"], "CNN class order differs")
    editable_ids = protocol["editableIds"]
    child_ids = web_data["childIds"]
    old_ids = web_data["oldIds"]
    require(
        len(child_ids) == 4 and len(old_ids) == 3
        and editable_ids == web_data["editableIds"] == child_ids + old_ids,
        "Expected four pupil labels and three archive labels in protocol order",
    )
    initial_old_labels = web_data["initialOldLabels"]
    require(initial_old_labels == frozen["labelConditions"]["corrupt_old"], "Wrong initial archive labels")
    splits = {split: protocol[key] for split, key in (
        ("train", "trainingIds"),
        ("review", "reviewIds"),
        ("final", "finalIds"),
    )}
    require([len(ids) for ids in splits.values()] == [9, 3, 3], "Wrong CNN split sizes")
    require(set(editable_ids) <= set(splits["train"]), "Editable photos must be in the training split")
    photos, files = collect_photos(web_data, provenance, splits)
    tutorial_id = web_data["tutorialId"]
    fixed_labels = {
        image_id: photos[image_id]["label"] for image_id in splits["train"]
        if image_id not in editable_ids
    }
    require(len(fixed_labels) == 2 and tutorial_id in fixed_labels, "Wrong fixed training labels")
    require(
        [classes[int(digit)] for digit in BASELINE]
        == [photos[image_id]["label"] for image_id in child_ids]
        + [initial_old_labels[image_id] for image_id in old_ids],
        "Unexpected labels in the original Godot shift",
    )
    validate_runs(experiments, protocol, photos, fixed_labels)

    for filename in (
        "observatory-night-v4.png", "nika-warm-v1.png", "nika-curious-v1.png",
        "nika-thinking-v1.png", "ART-CREDITS.md", "NIKA-CREDITS.md",
    ):
        files[filename] = WEB / "assets/art" / filename
    for filename in ("LICENSE", "THIRD_PARTY_NOTICES.md"):
        files[filename] = REPO / filename
    files["CC-BY-4.0.txt"] = REPO / "LICENSES/CC-BY-4.0.txt"

    result_files = {architecture: f"cnn-{architecture}.json" for architecture in architectures}
    manifest = {
        "schemaVersion": 2,
        "datasetVersion": DATASET,
        "protocolVersion": PROTOCOL,
        "sourceTable": TABLE.relative_to(REPO).as_posix(),
        "sourceTableSha256": TABLE_SHA256,
        "sourceProtocolSha256": protocol_digest,
        "sourceDataSha256": sha256(data_contents),
        "sourceProvenanceSha256": sha256(provenance_contents),
        "architecture": ARCHITECTURE,
        "baselineKey": BASELINE,
        "architectures": architectures,
        "resultFiles": result_files,
        "classes": web_data["classes"],
        "editableIds": editable_ids,
        "childIds": child_ids,
        "oldIds": old_ids,
        "initialOldLabels": initial_old_labels,
        "tutorialId": tutorial_id,
        "fixedTrainingLabels": fixed_labels,
        "trainingIds": splits["train"],
        "reviewIds": splits["review"],
        "finalIds": splits["final"],
        "historicallyKnownFinal": protocol["historicallyKnownFinal"],
        "photos": photos,
        # Keep the slice's original manifest interface until its scene moves to resultFiles.
        "runs": {
            key: [row["predicted"] for row in run["review"]["predictions"]]
            for key, run in experiments[ARCHITECTURE].items()
            if key.startswith(BASELINE[:len(child_ids)])
        },
        "filesSha256": {name: sha256(source.read_bytes()) for name, source in files.items()},
    }

    output.mkdir(parents=True, exist_ok=True)
    for name, source in files.items():
        destination = output / name
        shutil.copyfile(source, destination)
        require(
            sha256(destination.read_bytes()) == manifest["filesSha256"][name],
            f"Copied file SHA-256 differs for {name}",
        )
    for architecture, filename in result_files.items():
        # One file per architecture lets the runtime open only the requested table.
        contents = json.dumps(experiments[architecture], separators=(",", ":"), allow_nan=False).encode()
        (output / filename).write_bytes(contents)
        manifest["filesSha256"][filename] = sha256(contents)
    contents = (json.dumps(manifest, ensure_ascii=False, indent=2) + "\n").encode()
    (output / "manifest.json").write_bytes(contents)
    (output / "manifest.sha256").write_text(sha256(contents) + "\n")
    count = sum(len(runs) for runs in experiments.values())
    print(f"Godot source pack: {count:,} CNN runs across {len(architectures)} architectures, "
          f"{len(photos)} photos; {output}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=GAME / "assets/generated")
    args = parser.parse_args()
    try:
        pack(args.output)
    except (OSError, ValueError, KeyError) as error:
        sys.exit(f"Godot asset import failed: {error}")


if __name__ == "__main__":
    main()
