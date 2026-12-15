"""Public CLI checks using synthetic exports, not real-engine acceptance evidence."""

import copy
import hashlib
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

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
        self.assertEqual(summary["sample_count"], 17)
        self.assertEqual(summary["semantic_correct"], 17)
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
        self.assertEqual(summary["semantic_correct"], 15)

    def test_missing_ocr_character_is_counted_without_changing_semantic_score(self):
        self.results["results"][0]["raw_text"] = "河短篇集\n初版发行：2024年2月29日\n星河合成出版"
        process, summary = self.run_cli()
        self.assertEqual(process.returncode, 0, process.stderr)
        self.assertEqual(summary["samples"][0]["character_errors"], 1)
        self.assertGreater(summary["character_error_rate"], 0)
        self.assertEqual(summary["semantic_correct"], 17)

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


if __name__ == "__main__":
    unittest.main()
