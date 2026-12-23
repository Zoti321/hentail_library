"""Public CLI checks using synthetic exports, not real-engine acceptance evidence."""

import copy
import hashlib
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
import benchmark
import package_inventory
import struct
import zipfile

SCRIPT = Path(__file__).with_name("benchmark.py")
CORPUS = Path(__file__).with_name("corpus.json")


class ScoreCliTest(unittest.TestCase):
    def setUp(self):
        # Keep files for manual cleanup, respecting the repository removal policy.
        self.root = Path(tempfile.mkdtemp(prefix="eromi_ocr_score_test_"))
        self.images = self.root / "images.json"
        self.images.write_text(json.dumps({"corpus_sha256": hashlib.sha256(CORPUS.read_bytes()).hexdigest()}), encoding="utf-8")
        self.results = {
            "images_manifest_sha256": hashlib.sha256(self.images.read_bytes()).hexdigest(),
            "platform": "test-only", "os_version": "test-only", "device": "test-only",
            "backend": "synthetic-export-test", "engine_version": "test-only", "model": "none-test-only",
            "results": [{"id": sample["id"], "raw_text": sample["text"],
                         "classification": sample["expected"], "date": sample["date"], "latency_ms": 10}
                        for sample in json.loads(CORPUS.read_text(encoding="utf-8"))["samples"]],
        }

    def run_cli(self, results=None):
        result_path, summary = self.root / "results.json", self.root / "summary.json"
        result_path.write_text(json.dumps(results or self.results), encoding="utf-8")
        process = subprocess.run([sys.executable, str(SCRIPT), "score", "--results", str(result_path),
                                  "--images", str(self.images), "--output", str(summary)],
                                 capture_output=True, text=True, check=False)
        return process, json.loads(summary.read_text(encoding="utf-8")) if summary.exists() else None

    def test_complete_export_preserves_exact_semantics(self):
        process, summary = self.run_cli()
        self.assertEqual(process.returncode, 0, process.stderr)
        self.assertEqual(summary["sample_count"], 18)
        self.assertEqual(summary["semantic_correct"], 18)
        self.assertEqual(summary["character_error_rate"], 0)
        self.assertEqual(summary["unsafe_fills"], 0)
        self.assertEqual(summary["latency_p95_ms"], 10)

    def test_false_fill_and_missed_date_are_distinct(self):
        results = copy.deepcopy(self.results)
        results["results"][0].update(classification="unresolved", date=None)
        results["results"][9].update(classification="eligible", date="2024-07-08")
        process, summary = self.run_cli(results)
        self.assertEqual(process.returncode, 0, process.stderr)
        self.assertEqual(summary["unsafe_fills"], 1)
        self.assertEqual(summary["missed_dates"], 1)
        self.assertEqual(summary["semantic_correct"], 16)

    def test_missing_ocr_character_is_counted_without_changing_semantic_score(self):
        self.results["results"][0]["raw_text"] = "河短篇集\n初版发行：2024年2月29日\n星河合成出版"
        process, summary = self.run_cli()
        self.assertEqual(process.returncode, 0, process.stderr)
        self.assertEqual(summary["samples"][0]["character_errors"], 1)
        self.assertGreater(summary["character_error_rate"], 0)
        self.assertEqual(summary["semantic_correct"], 18)

    def test_missing_sample_is_not_scored_as_no_match(self):
        self.results["results"].pop()
        process, _ = self.run_cli()
        self.assertEqual(process.returncode, 2)
        self.assertIn("Exactly one result", process.stderr)

    def test_different_image_set_is_rejected(self):
        self.results["images_manifest_sha256"] = "0" * 64
        process, _ = self.run_cli()
        self.assertEqual(process.returncode, 2)
        self.assertIn("different rendered image set", process.stderr)

    def test_non_measurement_latency_is_rejected(self):
        self.results["results"][0]["latency_ms"] = float("nan")
        process, _ = self.run_cli()
        self.assertEqual(process.returncode, 2)
        self.assertIn("finite nonnegative", process.stderr)

    def test_failed_engine_must_not_masquerade_as_eligible(self):
        self.results["results"][0].update(classification="failed")
        process, _ = self.run_cli()
        self.assertEqual(process.returncode, 2)
        self.assertIn("Only eligible", process.stderr)


class RepeatedScoreTest(unittest.TestCase):
    def setUp(self):
        self.root = Path(tempfile.mkdtemp(prefix="eromi_repeated_score_"))
        self.images = self.root / "images.json"
        samples = benchmark.read_json(CORPUS)["samples"]
        benchmark.write_json(self.images, {"corpus_sha256": benchmark.sha256(CORPUS),
                            "images": [{"id": s["id"]} for s in samples]})
        self.result = {"schema_version": 2, "images_manifest_sha256": benchmark.sha256(self.images),
                       **{k: "test-only" for k in ("platform", "os_version", "device", "backend",
                            "engine_version", "model", "revision", "build")},
                       "warm_repeats": 1, "processing_budget": {"detector_side": 1280}, "results": []}
        for sample in samples:
            for repeat in range(2):
                self.result["results"].append({"id": sample["id"], "repeat": repeat,
                    "phase": "warm_worker" if repeat else "cold_worker", "raw_text": sample["text"],
                    "classification": sample["expected"], "date": sample["date"],
                    "candidate_dates": [sample["date"]] if sample["date"] else [],
                    "latency_ms": 10 + repeat, "readiness_us": 100,
                    "rss": {"sampled_peak_bytes": 1000}})

    def test_candidate_recall_and_unsafe_automatic_fill_are_separate(self):
        row = self.result["results"][0]
        row.update(classification="unresolved", date=None, outcome="ReviewNeeded")
        scored = benchmark.score_repeated(self.result, self.images)["samples"][0]
        self.assertTrue(scored["candidate_hit"])
        self.assertFalse(scored["automatic_hit"])
        self.assertFalse(scored["unsafe_fill"])
        row.update(classification="eligible", date="2000-01-01")
        self.assertTrue(benchmark.score_repeated(self.result, self.images)["samples"][0]["unsafe_fill"])

    def test_failed_attempts_keep_separate_latency_distribution(self):
        self.result["results"][0].update(classification="failed", date=None, latency_ms=900, readiness_us=None)
        phase = benchmark.score_repeated(self.result, self.images)["phases"]["cold_worker"]
        self.assertEqual(phase["failed_attempt_latency_ms"]["mean"], 900)
        self.assertEqual(phase["latency_ms"]["mean"], 10)
        self.assertEqual(phase["failed"], 1)

    def test_duplicate_repetition_is_rejected(self):
        self.result["results"][-1] = self.result["results"][0]
        with self.assertRaisesRegex(ValueError, "Exactly one cold"):
            benchmark.score_repeated(self.result, self.images)

    def test_unavailable_memory_stays_null_and_does_not_change_recognition_score(self):
        self.result["memory_measurement_source"] = "/proc/self/status VmRSS (kB x 1024)"
        for row in self.result["results"]:
            if row["phase"] == "cold_worker":
                row["rss"] = {"sampled_peak_bytes": None, "unavailable_samples": 4,
                              "last_unavailable_reason": "unreadable /proc/self/status"}
        scored = benchmark.score_repeated(self.result, self.images)
        cold = scored["phases"]["cold_worker"]
        self.assertIsNone(cold["sampled_process_rss_bytes"])
        self.assertEqual(cold["rss_unavailable_records"], len(benchmark.read_json(CORPUS)["samples"]))
        self.assertEqual(cold["candidate_hit"], 9)
        self.assertEqual(cold["failed"], 0)
        warm = scored["phases"]["warm_worker"]
        self.assertEqual(warm["sampled_process_rss_bytes"]["mean"], 1000)
        self.assertEqual(warm["rss_unavailable_records"], 0)
        self.assertEqual(scored["provenance"]["memory_measurement_source"],
                         self.result["memory_measurement_source"])

    def test_comparison_rejects_changed_numeric_budget(self):
        left, right = self.root / "left.json", self.root / "right.json"
        benchmark.write_json(left, self.result)
        benchmark.write_json(right, self.result)
        comparison = benchmark.compare(left, right, self.images)
        self.assertTrue(all(r["latency_ms_delta_right_minus_left"] == 0 for r in comparison["paired"]))
        self.result["processing_budget"]["detector_side"] = 960
        benchmark.write_json(right, self.result)
        with self.assertRaisesRegex(ValueError, "processing budgets"):
            benchmark.compare(left, right, self.images)


class InventoryTest(unittest.TestCase):
    def test_elf_load_and_zip_alignment_are_independent(self):
        root = Path(tempfile.mkdtemp(prefix="eromi_inventory_test_"))
        data = bytearray(120)
        data[:6] = b"\x7fELF\x02\x01"
        struct.pack_into("<Q", data, 32, 64)
        struct.pack_into("<HH", data, 54, 56, 1)
        struct.pack_into("<IIQQQQQQ", data, 64, 1, 5, 0, 0, 0, 120, 120, 16384)
        for compression in (zipfile.ZIP_STORED, zipfile.ZIP_DEFLATED):
            target = root / f"package-{compression}.apk"
            with zipfile.ZipFile(target, "w", compression=compression) as archive:
                archive.writestr("lib/x86_64/libfixture.so", data)
            result = package_inventory.inventory(target)
            library = result["native_libraries"][0]
            self.assertTrue(library["elf_compatible_16k"])
            self.assertEqual(result["native_uncompressed_bytes"], len(data))
            self.assertEqual(library["zip_payload_aligned_16k"], False if compression == zipfile.ZIP_STORED else None)
        struct.pack_into("<Q", data, 112, 4096)
        self.assertFalse(package_inventory.describe("fixture", data)["elf_compatible_16k"])


if __name__ == "__main__":
    unittest.main()
