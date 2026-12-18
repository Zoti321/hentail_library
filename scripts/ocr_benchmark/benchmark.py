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
    if results.get("schema_version") == 2:
        return score_repeated(results, images_path)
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


def distribution(values):
    if not values or any(isinstance(value, bool) or not isinstance(value, (int, float))
                         or not math.isfinite(value) or value < 0 for value in values):
        raise ValueError("Measurements must be finite nonnegative numbers")
    ordered = sorted(values)
    return {"count": len(values), "mean": statistics.mean(values),
            "p95": ordered[math.ceil(len(values) * .95) - 1]}


def optional_distribution(values):
    return distribution(values) if values else None


def score_repeated(results, images_path):
    """Score production candidate extraction separately from automatic eligibility."""
    images = read_json(images_path)
    if images["corpus_sha256"] != sha256(CORPUS) or results["images_manifest_sha256"] != sha256(images_path):
        raise ValueError("Results, corpus and rendered images must match")
    for key in ("platform", "os_version", "device", "backend", "engine_version", "model", "revision", "build"):
        if not isinstance(results.get(key), str) or not results[key].strip():
            raise ValueError(f"Missing provenance: {key}")
    repeats = results["warm_repeats"]
    if type(repeats) is not int or repeats < 1:
        raise ValueError("warm_repeats must be a positive integer")
    samples = {sample["id"]: sample for sample in read_json(CORPUS)["samples"]}
    if {image["id"] for image in images["images"]} != set(samples):
        raise ValueError("Exactly the fixed corpus is required")
    expected_keys = {(key, repeat) for key in samples for repeat in range(repeats + 1)}
    records = results["results"]
    keys = [(record["id"], record["repeat"]) for record in records]
    if len(set(keys)) != len(keys) or set(keys) != expected_keys:
        raise ValueError("Exactly one cold and warm_repeats warm records required per sample")
    rows = []
    for record in records:
        sample = samples[record["id"]]
        phase = "cold_worker" if record["repeat"] == 0 else "warm_worker"
        if record["phase"] != phase:
            raise ValueError("Invalid cold/warm label")
        dates = record["candidate_dates"]
        if not isinstance(dates, list) or any(not isinstance(date, str) for date in dates):
            raise ValueError("candidate_dates must be strings")
        eligible = record["classification"] == "eligible"
        if record["classification"] not in ("eligible", "unresolved", "not_found", "failed"):
            raise ValueError("Unknown classification")
        if eligible != isinstance(record["date"], str) or (not eligible and record["date"] is not None):
            raise ValueError("Only eligible records carry an automatic date")
        expected = normalized_text(sample["text"])
        expected_date = sample["date"]
        actual = normalized_text(record["raw_text"])
        rows.append({"id": record["id"], "repeat": record["repeat"], "phase": phase,
                     "character_errors": edit_distance(expected, actual), "characters": len(expected),
                     "candidate_hit": expected_date is not None and expected_date in dates,
                     "candidate_miss": expected_date is not None and expected_date not in dates,
                     "unexpected_candidate": bool(set(dates) - set(sample.get("candidate_dates", [expected_date] if expected_date else []))),
                     "unsafe_fill": eligible and record["date"] != expected_date,
                     "automatic_hit": eligible and record["date"] == expected_date,
                     "review_needed": record.get("outcome") == "ReviewNeeded",
                     "failed": record["classification"] == "failed"})
    phases = {}
    for phase in ("cold_worker", "warm_worker"):
        group = [row for row in rows if row["phase"] == phase]
        measured = [row for row in records if row["phase"] == phase]
        phases[phase] = {
            **{key: sum(row[key] for row in group) for key in
               ("candidate_hit", "candidate_miss", "unexpected_candidate", "unsafe_fill", "automatic_hit", "review_needed", "failed")},
            "character_error_rate": sum(row["character_errors"] for row in group) / sum(row["characters"] for row in group),
            "latency_ms": optional_distribution([row["latency_ms"] for row in measured if row["classification"] != "failed"]),
            "failed_attempt_latency_ms": optional_distribution([row["latency_ms"] for row in measured if row["classification"] == "failed"]),
            "readiness_us": optional_distribution([row["readiness_us"] for row in measured if row["readiness_us"] is not None]),
            "sampled_process_rss_bytes": optional_distribution([
                row["rss"]["sampled_peak_bytes"] for row in measured
                if row["rss"]["sampled_peak_bytes"] is not None]),
            "rss_unavailable_records": sum(row["rss"]["sampled_peak_bytes"] is None for row in measured),
        }
    return {"schema_version": 2, "provenance": {key: value for key, value in results.items() if key != "results"},
            "phases": phases, "samples": rows}


def compare(left_path, right_path, images_path):
    left, right = read_json(left_path), read_json(right_path)
    if left.get("schema_version") != 2 or right.get("schema_version") != 2:
        raise ValueError("Comparison requires repeated-run schema 2 artifacts")
    if left["images_manifest_sha256"] != right["images_manifest_sha256"] or left["warm_repeats"] != right["warm_repeats"]:
        raise ValueError("Comparison requires identical image bytes and repeat budgets")
    if not left.get("processing_budget") or left["processing_budget"] != right.get("processing_budget"):
        raise ValueError("Comparison requires identical declared processing budgets")
    first, second = score_repeated(left, images_path), score_repeated(right, images_path)
    pairs = []
    indexed = {(row["id"], row["repeat"]): row for row in right["results"]}
    for row in left["results"]:
        other = indexed[(row["id"], row["repeat"])]
        pairs.append({"id": row["id"], "repeat": row["repeat"], "phase": row["phase"],
                      "latency_ms_delta_right_minus_left": other["latency_ms"] - row["latency_ms"],
                      "candidate_dates_changed": sorted(row["candidate_dates"]) != sorted(other["candidate_dates"]),
                      "automatic_date_changed": row["date"] != other["date"]})
    return {"schema_version": 2, "left": first, "right": second, "paired": pairs,
            "limitation": "Equal inputs and repeat budget only; inspect device/build/load/memory scope before interpreting speed differences"}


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
    comparison = commands.add_parser("compare")
    comparison.add_argument("--left", type=Path, required=True)
    comparison.add_argument("--right", type=Path, required=True)
    comparison.add_argument("--images", type=Path, required=True)
    comparison.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    try:
        if args.command == "generate":
            generate(args.font, args.output)
        elif args.command == "compare":
            write_json(args.output, compare(args.left, args.right, args.images))
        else:
            write_json(args.output, score(args.results, args.images))
    except (ValueError, KeyError, TypeError, OSError) as error:
        parser.exit(2, f"benchmark: {error}\n")


if __name__ == "__main__":
    main()
