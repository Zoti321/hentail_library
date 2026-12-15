"""Generate local OCR fixtures and score exported results; never runs network OCR."""

import argparse
import hashlib
import json
import math
from pathlib import Path
import statistics
import unicodedata

CORPUS = Path(__file__).with_name("corpus.json")


def read_json(path):
    return json.loads(Path(path).read_text(encoding="utf-8"))


def write_json(path, value):
    Path(path).write_text(json.dumps(value, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def sha256(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def generate(font_path, output):
    from PIL import Image, ImageDraw, ImageFilter, ImageFont, __version__

    corpus = read_json(CORPUS)
    output = Path(output)
    # Prevent accidentally mixing a different corpus/font with old measurements.
    output.mkdir(parents=True, exist_ok=False)
    font = ImageFont.truetype(str(font_path), 42)
    images = []
    for sample in corpus["samples"]:
        image = Image.new("RGB", (1000, 1400), "white")
        draw = ImageDraw.Draw(image)
        if sample["layout"] == "vertical":
            # Columns run right to left; glyphs are upright, as on Japanese pages.
            for column, line in enumerate(sample["text"].splitlines()):
                for row, glyph in enumerate(line):
                    draw.text((850 - column * 90, 100 + row * 55), glyph, font=font, fill="black")
        else:
            draw.multiline_text((70, 450), sample["text"], font=font, fill="black", spacing=28)
        layout = sample["layout"]
        if layout == "rotated":
            image = image.transpose(Image.Transpose.ROTATE_90)
        elif layout == "skew":
            image = image.rotate(5, resample=Image.Resampling.BICUBIC, fillcolor="white")
        elif layout == "low_resolution":
            image = image.resize((250, 350), Image.Resampling.LANCZOS)
        elif layout == "blurred":
            image = image.filter(ImageFilter.GaussianBlur(2))
        target = output / (sample["id"] + ".png")
        image.save(target)
        images.append({"id": sample["id"], "file": target.name, "sha256": sha256(target),
                       "width": image.width, "height": image.height})
    write_json(output / "images.json", {"schema_version": 1, "corpus_sha256": sha256(CORPUS),
               "font_sha256": sha256(font_path), "pillow_version": __version__, "images": images})


def normalized_text(text):
    return "".join(unicodedata.normalize("NFKC", text).split())


def edit_distance(expected, actual):
    previous = list(range(len(actual) + 1))
    for row, char in enumerate(expected, 1):
        current = [row]
        for column, other in enumerate(actual, 1):
            current.append(min(current[-1] + 1, previous[column] + 1,
                               previous[column - 1] + (char != other)))
        previous = current
    return previous[-1]


def score(result_path, images_path):
    corpus = read_json(CORPUS)
    images = read_json(images_path)
    results = read_json(result_path)
    if images["corpus_sha256"] != sha256(CORPUS):
        raise ValueError("Image manifest belongs to a different corpus")
    if results["images_manifest_sha256"] != sha256(images_path):
        raise ValueError("Results belong to a different rendered image set")
    # Provenance is a required measurement record, not guessed by this scorer.
    for key in ("platform", "os_version", "device", "backend", "engine_version", "model"):
        if not isinstance(results.get(key), str) or not results[key].strip():
            raise ValueError(f"Missing provenance: {key}")
    samples = {sample["id"]: sample for sample in corpus["samples"]}
    records = results["results"]
    ids = [record["id"] for record in records]
    if len(set(ids)) != len(ids) or set(ids) != set(samples):
        raise ValueError("Exactly one result is required for every corpus sample")
    rows, latencies = [], []
    total_errors = total_characters = 0
    for record in records:
        sample = samples[record["id"]]
        classification = record["classification"]
        if classification not in ("eligible", "unresolved", "not_found", "failed"):
            raise ValueError("Unknown classification")
        predicted = record["date"]
        if (classification == "eligible") != isinstance(predicted, str):
            raise ValueError("Only eligible results must have a date string")
        if classification != "eligible" and predicted is not None:
            raise ValueError("Unresolved, not_found and failed results must have a null date")
        elapsed = record["latency_ms"]
        if isinstance(elapsed, bool) or not isinstance(elapsed, (int, float)) or not math.isfinite(elapsed) or elapsed < 0:
            raise ValueError("latency_ms must be a measured finite nonnegative number")
        latencies.append(elapsed)
        expected = normalized_text(sample["text"])
        actual = normalized_text(record["raw_text"])
        errors = edit_distance(expected, actual)
        total_errors += errors
        total_characters += len(expected)
        rows.append({"id": sample["id"], "character_errors": errors,
                     "semantic_correct": classification == sample["expected"] and predicted == sample["date"],
                     "unsafe_fill": classification == "eligible" and predicted != sample["date"],
                     "missed_date": sample["date"] is not None and classification != "eligible",
                     "classification": classification})
    ordered = sorted(latencies)
    return {"schema_version": 1, "provenance": {key: value for key, value in results.items() if key != "results"},
            "sample_count": len(rows), "character_error_rate": total_errors / total_characters,
            "semantic_correct": sum(row["semantic_correct"] for row in rows),
            "unsafe_fills": sum(row["unsafe_fill"] for row in rows),
            "missed_dates": sum(row["missed_date"] for row in rows),
            "unresolved": sum(row["classification"] == "unresolved" for row in rows),
            "failed": sum(row["classification"] == "failed" for row in rows),
            "latency_mean_ms": statistics.mean(latencies),
            "latency_p95_ms": ordered[math.ceil(len(ordered) * 0.95) - 1], "samples": rows}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    render = commands.add_parser("generate")
    render.add_argument("--font", type=Path, required=True)
    render.add_argument("--output", type=Path, required=True)
    evaluate = commands.add_parser("score")
    evaluate.add_argument("--results", type=Path, required=True)
    evaluate.add_argument("--images", type=Path, required=True)
    evaluate.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    try:
        if args.command == "generate":
            generate(args.font, args.output)
        else:
            write_json(args.output, score(args.results, args.images))
    except (ValueError, KeyError, TypeError, OSError) as error:
        parser.exit(2, f"benchmark: {error}\n")


if __name__ == "__main__":
    main()
