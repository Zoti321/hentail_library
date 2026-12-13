import tempfile
import subprocess
import unittest
from pathlib import Path

from check_agent_text_references import (
    adr_status_references,
    references,
    reference_summary,
)


class ReferenceCheckTest(unittest.TestCase):
    def setUp(self):
        # Retain fixtures; recursive cleanup is prohibited in this repository.
        self.root = Path(tempfile.mkdtemp(prefix="agent_text_refs_"))
        subprocess.run(['git', 'init', '-q', str(self.root)], check=True)

    def test_resolves_relative_links_and_ignores_external_urls(self):
        root = self.root
        (root / "docs").mkdir()
        (root / "docs" / "target.md").write_text("ok", encoding="utf-8")
        (root / "docs" / "guide.md").write_text(
            "[target](target.md) [external](https://example.com)\n",
            encoding="utf-8",
        )
        rows = list(references(root))
        self.assertEqual(len(rows), 1)
        self.assertTrue(rows[0]["exists"])

    def test_reports_missing_root_link(self):
        root = self.root
        (root / "guide.md").write_text("[missing](missing.md)\n", encoding="utf-8")
        rows = list(references(root))
        self.assertEqual(rows[0]["target"], "missing.md")
        self.assertFalse(rows[0]["exists"])

    def test_summary_keeps_informational_code_paths_separate_from_links(self):
        rows = [
            {'kind': 'markdown-link', 'exists': True},
            {'kind': 'markdown-link', 'exists': False},
            {'kind': 'code-path', 'exists': False},
            {'kind': 'code-path', 'exists': True},
        ]
        summary = reference_summary(rows)
        self.assertEqual(summary['markdown_links'], 2)
        self.assertEqual(summary['missing_markdown_links'], 1)
        self.assertEqual(summary['code_path_candidates'], 2)
        self.assertEqual(summary['missing_code_paths_informational'], 1)

    def test_code_paths_use_repository_root_and_links_are_not_double_counted(self):
        root = self.root
        (root / 'app/lib').mkdir(parents=True)
        (root / 'app/lib/main.dart').write_text('void main() {}', encoding='utf-8')
        (root / 'docs').mkdir()
        (root / 'docs/guide.md').write_text(
            '[app](../app/lib/main.dart) `app/lib/main.dart`', encoding='utf-8')
        rows = list(references(root))
        self.assertEqual(len(rows), 2)
        self.assertEqual({r['kind'] for r in rows}, {'markdown-link', 'code-path'})
        self.assertTrue(all(r['exists'] for r in rows))

    def test_discovers_ignored_agent_text_but_excludes_ignored_build_output(self):
        root = self.root
        (root / '.gitignore').write_text('.cursor/\nbuild/\n', encoding='utf-8')
        (root / '.cursor/skills/sample').mkdir(parents=True)
        (root / '.cursor/skills/sample/SKILL.md').write_text(
            '[missing](missing.md)', encoding='utf-8')
        (root / 'build').mkdir()
        (root / 'build/bad.md').write_text('[ignored](missing.md)', encoding='utf-8')
        rows = list(references(root))
        self.assertEqual(len(rows), 1)
        self.assertEqual(rows[0]['source'], '.cursor/skills/sample/SKILL.md')
        self.assertFalse(rows[0]['exists'])

    def test_adr_index_status_matches_the_linked_record(self):
        root = self.root
        (root / 'docs/adr').mkdir(parents=True)
        (root / 'docs/adr/README.md').write_text(
            '| [0001](./0001-sample.md) | Sample | Accepted |\n',
            encoding='utf-8',
        )
        adr = root / 'docs/adr/0001-sample.md'
        adr.write_text('# ADR-0001: Sample\n\n## Status\n\nAccepted; detail.\n', encoding='utf-8')
        rows = adr_status_references(root)
        self.assertEqual(len(rows), 1)
        self.assertTrue(rows[0]['exists'])

        (root / 'docs/adr/README.md').write_text(
            '| [0001](./0001-sample.md) | Sample | Superseded by ADR-0002 |\n',
            encoding='utf-8',
        )
        rows = adr_status_references(root)
        self.assertFalse(rows[0]['exists'])
        self.assertIn('does not start with source status', rows[0]['detail'])

    def test_adr_index_rejects_link_number_mismatch(self):
        root = self.root
        (root / 'docs/adr').mkdir(parents=True)
        (root / 'docs/adr/README.md').write_text(
            '| [0002](./0001-sample.md) | Sample | Accepted |\n',
            encoding='utf-8',
        )
        (root / 'docs/adr/0001-sample.md').write_text(
            '# ADR-0001: Sample\n\n## Status\n\nAccepted\n', encoding='utf-8'
        )
        rows = adr_status_references(root)
        self.assertFalse(rows[0]['exists'])
        self.assertIn('number disagrees', rows[0]['detail'])

    def test_adr_index_rejects_duplicate_status_even_when_first_matches(self):
        (self.root / 'docs/adr').mkdir(parents=True)
        (self.root / 'docs/adr/README.md').write_text(
            '| [0001](./0001-sample.md) | Sample | Accepted |\n', encoding='utf-8')
        (self.root / 'docs/adr/0001-sample.md').write_text(
            '# ADR-0001: Sample\n\n## Status\n\nAccepted\n\n'
            '## Status\n\nDeprecated\n', encoding='utf-8')
        rows = adr_status_references(self.root)
        self.assertFalse(rows[0]['exists'])
        self.assertIn('exactly one', rows[0]['detail'])


if __name__ == "__main__":
    unittest.main()
