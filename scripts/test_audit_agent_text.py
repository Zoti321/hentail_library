import tempfile
import json
import subprocess
import unittest
from pathlib import Path
from unittest.mock import patch

from audit_agent_text import inventory, load_reviews, repo_mentions, review_hash, statements


class InventoryTest(unittest.TestCase):
    def test_unrelated_user_content_is_excluded_from_inventory_and_mentions(self):
        root = Path(tempfile.mkdtemp(prefix='agent_text_scope_'))
        subprocess.run(['git', 'init', '-q', str(root)], check=True)
        skill = '.cursor/skills/example/SKILL.md'
        for folder in ['docs/research', 'static/branding']:
            (root / folder).mkdir(parents=True)
            (root / folder / 'README.md').write_text(skill, encoding='utf-8')
        self.assertEqual(inventory(root), [])
        self.assertEqual(repo_mentions(root, [{'path': skill, 'kind': 'skill'}])[0]['exact_path_mentions'], 0)

    def test_discovers_ignored_nested_instructions_and_legacy_cursor_rules(self):
        root = Path(tempfile.mkdtemp(prefix='agent_text_ignored_instructions_'))
        subprocess.run(['git', 'init', '-q', str(root)], check=True)
        (root / '.gitignore').write_text('private/\n.cursor/\nbuild/\n', encoding='utf-8')
        for folder in ['private', '.cursor', 'build']:
            (root / folder).mkdir()
        (root / 'private/AGENTS.md').write_text('Local instructions.', encoding='utf-8')
        (root / 'private/CLAUDE.md').write_text('Other agent instructions.', encoding='utf-8')
        (root / '.cursor/.cursorrules').write_text('Legacy rules.', encoding='utf-8')
        (root / 'build/generated.md').write_text('Not agent guidance.', encoding='utf-8')
        paths = {row['path'] for row in inventory(root)}
        self.assertEqual(paths, {'private/AGENTS.md', 'private/CLAUDE.md', '.cursor/.cursorrules'})

    def test_source_reviews_reject_duplicate_or_unclassified_records(self):
        root = Path(tempfile.mkdtemp(prefix='agent_text_review_schema_'))
        (root / 'docs/engineering').mkdir(parents=True)
        source = root / 'policy.md'
        source.write_text('A policy.\n', encoding='utf-8')
        record = dict(line=1, text='A policy.', category='judgment',
                      reason='A judgment.', disposition='pending', evidence=[])
        review = dict(source='policy.md', sha256=review_hash(source), records=[record])
        register = root / 'docs/engineering/agent-text-reviewed.json'
        cases = [
            ([record, record], 'Duplicate review'),
            ([dict(record, category='unknown')], 'Unknown review category'),
            ([dict(record, reason='')], 'Incomplete review'),
        ]
        for records, error in cases:
            with self.subTest(error=error):
                review['records'] = records
                register.write_text(json.dumps({'source_reviews': [review]}), encoding='utf-8')
                with self.assertRaisesRegex(ValueError, error):
                    load_reviews(root)

    def test_review_hash_ignores_checkout_line_endings_but_detects_text_edits(self):
        root = Path(tempfile.mkdtemp(prefix='agent_text_review_eol_'))
        source = root / 'policy.md'
        source.write_bytes(b'First line.\nSecond line.\n')
        expected = review_hash(source)
        source.write_bytes(b'\xef\xbb\xbfFirst line.\r\nSecond line.\r\n')
        self.assertEqual(review_hash(source), expected)
        source.write_bytes(b'Changed line.\r\nSecond line.\r\n')
        self.assertNotEqual(review_hash(source), expected)

    def test_review_evidence_must_exist_inside_repository(self):
        root = Path(tempfile.mkdtemp(prefix='agent_text_review_evidence_'))
        (root / 'docs/engineering').mkdir(parents=True)
        source = root / 'policy.md'
        source.write_text('A policy.\n', encoding='utf-8')
        record = dict(line=1, text='A policy.', category='mechanizable',
                      reason='Enforced by a test.', disposition='enforced', evidence=[])
        register = root / 'docs/engineering/agent-text-reviewed.json'
        for evidence, error in [('missing_test.py', 'evidence is missing'),
                                ('../outside.py', 'evidence escapes repository')]:
            with self.subTest(evidence=evidence):
                record['evidence'] = [evidence]
                register.write_text(json.dumps({'source_reviews': [{
                    'source': 'policy.md', 'sha256': review_hash(source),
                    'records': [record],
                }]}), encoding='utf-8')
                with self.assertRaisesRegex(ValueError, error):
                    load_reviews(root)
        (root / 'missing_test.py').write_text('assert True\n', encoding='utf-8')
        record['evidence'] = ['missing_test.py']
        register.write_text(json.dumps({'source_reviews': [{
            'source': 'policy.md', 'sha256': review_hash(source), 'records': [record],
        }]}), encoding='utf-8')
        self.assertEqual(len(load_reviews(root)), 1)

    def test_review_cannot_escape_repository(self):
        root = Path(tempfile.mkdtemp(prefix='agent_text_review_escape_'))
        (root / 'docs/engineering').mkdir(parents=True)
        register = root / 'docs/engineering/agent-text-reviewed.json'
        register.write_text(json.dumps({'source_reviews': [{
            'source': '../outside.md', 'sha256': '', 'records': [],
        }]}), encoding='utf-8')
        with self.assertRaisesRegex(ValueError, 'escapes repository'):
            load_reviews(root)

    def test_audit_artifacts_do_not_count_as_skill_use(self):
        root = Path(tempfile.mkdtemp(prefix='agent_text_mentions_'))
        (root / 'docs/engineering').mkdir(parents=True)
        skill = '.cursor/skills/example/SKILL.md'
        (root / 'docs/engineering/agent-text-reviewed.json').write_text(
            json.dumps({'source': skill}), encoding='utf-8')
        rows = [{'path': skill, 'kind': 'skill'}]
        self.assertEqual(repo_mentions(root, rows)[0]['exact_path_mentions'], 0)
        (root / 'README.md').write_text(skill, encoding='utf-8')
        self.assertEqual(repo_mentions(root, rows)[0]['exact_path_mentions'], 1)

    def test_reviewed_claim_is_bound_to_source_hash_and_exact_line(self):
        root = Path(tempfile.mkdtemp(prefix='agent_text_review_'))
        (root / 'docs/engineering').mkdir(parents=True)
        source = root / 'policy.md'
        source.write_text('Keep source resolution.\nUnreviewed text.\n', encoding='utf-8')
        (root / 'policy_test.dart').write_text('// Test fixture.\n', encoding='utf-8')
        review = {'reader_review': {
            'source': 'policy.md',
            'sha256': review_hash(source),
            'records': [{'line': 1, 'text': 'Keep source resolution.',
                         'category': 'mechanizable', 'reason': 'Tested at decode seam.',
                         'disposition': 'enforced', 'evidence': ['policy_test.dart']}],
        }}
        (root / 'docs/engineering/agent-text-reviewed.json').write_text(
            json.dumps(review), encoding='utf-8')
        rows = [{'path': 'policy.md', 'kind': 'reference'}]
        records = list(statements(root, rows))
        self.assertEqual(records[0]['status'], 'reviewed')
        self.assertEqual(records[1]['status'], 'unreviewed')
        review['reader_review']['records'][0]['review_level'] = 'section-disposition'
        (root / 'docs/engineering/agent-text-reviewed.json').write_text(
            json.dumps(review), encoding='utf-8')
        self.assertEqual(list(statements(root, rows))[0]['status'], 'section-disposition')
        review['reader_review']['records'][0]['text'] = 'Incorrect quotation.'
        (root / 'docs/engineering/agent-text-reviewed.json').write_text(
            json.dumps(review), encoding='utf-8')
        with self.assertRaisesRegex(ValueError, 'does not match'):
            list(statements(root, rows))
        review['reader_review']['records'][0]['text'] = 'Keep source resolution.'
        (root / 'docs/engineering/agent-text-reviewed.json').write_text(
            json.dumps(review), encoding='utf-8')
        source.write_text('A changed contract.\n', encoding='utf-8')
        with self.assertRaisesRegex(ValueError, 'stale'):
            list(statements(root, rows))

    def test_bytes_ignored_skills_and_unicode_paths(self):
        # Retain fixtures for manual cleanup under the repository removal policy.
        tmp = tempfile.mkdtemp(prefix='agent_text_audit_')
        if tmp:
            root = Path(tmp)
            (root / '.cursor/skills/example').mkdir(parents=True)
            (root / '.cursor/skills/example/SKILL.md').write_text('must validate\n', encoding='utf-8')
            (root / '说明.md').write_bytes('中文\n'.encode('utf-8'))
            with patch('audit_agent_text.subprocess.check_output', return_value='说明.md\0'.encode()):
                rows = inventory(root)
            self.assertEqual(len(rows), 2)
            self.assertEqual(next(r['bytes'] for r in rows if r['path'] == '说明.md'), 7)
            self.assertEqual(next(r['kind'] for r in rows if r['path'].endswith('SKILL.md')), 'skill')
            records = list(statements(root, rows))
            self.assertEqual(records[0]['line'], 1)
            self.assertTrue(all(r['status'] == 'unreviewed' for r in records))
            refs = repo_mentions(root, rows)
            self.assertEqual(next(r['exact_path_mentions'] for r in refs if r['skill'] == 'example'), 0)


if __name__ == '__main__':
    unittest.main()
