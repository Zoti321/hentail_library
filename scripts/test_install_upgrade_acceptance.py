import copy
import base64
from contextlib import closing
import gzip
import hashlib
import importlib.util
import io
import json
import os
from pathlib import Path
import sqlite3
import sys
import subprocess
import tarfile
import tempfile
import unittest
from unittest.mock import patch


ROOT = Path(__file__).resolve().parents[1]
HARNESS = ROOT / '.github/scripts/acceptance'


def load_module(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


data = load_module('acceptance_data', HARNESS / 'data.py')
with patch.dict(sys.modules, {'data': data}):
    desktop = load_module('acceptance_desktop', HARNESS / 'desktop.py')
    signing = load_module('acceptance_android_signing', HARNESS / 'android_signing.py')


class DataAcceptanceTest(unittest.TestCase):
    def setUp(self):
        self.root = Path(tempfile.mkdtemp(prefix='eromi-harness-test-'))
        self.support = self.root / 'support'
        self.support.mkdir()
        with closing(sqlite3.connect(self.support / 'my_database.sqlite')) as database:
            database.executescript('''
                CREATE TABLE libraries(library_id TEXT PRIMARY KEY, kind TEXT, catalog_kind TEXT,
                    root_path TEXT, name TEXT, enabled_format_groups TEXT, created_at INTEGER,
                    scan_on_startup INTEGER, scan_interval TEXT);
                CREATE TABLE comics(comic_id TEXT PRIMARY KEY, path TEXT, resource_type TEXT,
                    resource_size INTEGER, created_at INTEGER, last_updated_at INTEGER,
                    library_id TEXT REFERENCES libraries(library_id));
                CREATE TABLE comic_meta(comic_id TEXT PRIMARY KEY REFERENCES comics(comic_id),
                    title TEXT, page_count INTEGER, description TEXT, published_at INTEGER,
                    title_locked INTEGER, tags_locked INTEGER, languages TEXT);
                CREATE TABLE comic_reading_histories(comic_id TEXT PRIMARY KEY, title TEXT,
                    last_read_time INTEGER, page_index INTEGER);
                CREATE TABLE tags(name TEXT PRIMARY KEY);
                CREATE TABLE comic_tags(comic_id TEXT REFERENCES comics(comic_id),
                    tag_name TEXT REFERENCES tags(name));
                CREATE TABLE authors(id INTEGER PRIMARY KEY, name TEXT);
                CREATE TABLE comic_authors(comic_id TEXT REFERENCES comics(comic_id),
                    author_id INTEGER REFERENCES authors(id));
                CREATE TABLE image_sets(image_set_id TEXT PRIMARY KEY, library_id TEXT,
                    relative_path TEXT, name TEXT, created_at INTEGER);
                CREATE TABLE image_set_images(image_set_image_id TEXT PRIMARY KEY, library_id TEXT,
                    image_set_id TEXT, carrier_relative_path TEXT, member_path TEXT NOT NULL,
                    carrier_kind TEXT, name TEXT, sort_order INTEGER, width INTEGER, height INTEGER);
            ''')
        data.seed(self.support, self.root / 'media',
                  ROOT / 'app/test/fixtures/thumbnail_bug/grayscale_cover.png')
        backups = self.support / 'metadata_backups'
        backups.mkdir()
        (backups / 'metadata-test.hlmeta.json.gz').write_bytes(
            gzip.compress(json.dumps({'title': 'Upgrade Sentinel Comic'}).encode()))
        self.before = data.snapshot(self.support)

    def migrated(self):
        after = copy.deepcopy(self.before)
        preferences = after['preferences']
        preferences['flutter.library.upgrade-comics.library_sort_comics'] = preferences.pop(
            'flutter.library_sort_comics')
        return after

    def test_seed_contains_all_business_records(self):
        counts = {name: len(table['rows']) for name, table in self.before['tables'].items()}
        self.assertEqual(counts.pop('libraries'), 2)
        self.assertTrue(all(count == 1 for count in counts.values()))
        self.assertTrue(self.before['backups']['metadata-test.hlmeta.json.gz']['containsSeededComic'])

    def test_unchanged_old_profile_and_migrated_profile_pass(self):
        self.assertEqual(data.differences(self.before, self.before, migrated=False), [])
        self.assertEqual(data.differences(self.before, self.migrated(), migrated=True), [])

    def test_added_schema_columns_are_allowed(self):
        after = self.migrated()
        after['tables']['comics']['columns'].insert(0, 'new_field')
        after['tables']['comics']['rows'][0].insert(0, 'new_default')
        self.assertEqual(data.differences(self.before, after, migrated=True), [])

    def test_lost_records_and_columns_are_reported(self):
        after = self.migrated()
        after['tables']['comics']['rows'] = []
        after['tables']['comic_meta']['columns'].remove('title')
        failures = data.differences(self.before, after, migrated=True)
        self.assertIn('comics: original records changed', failures)
        self.assertIn('comic_meta: original columns missing', failures)

    def test_corrupt_or_missing_backup_fails(self):
        after = self.migrated()
        after['backups'] = {}
        self.assertTrue(any('backup' in message for message in data.differences(
            self.before, after, migrated=True)))
        (self.support / 'metadata_backups/metadata-test.hlmeta.json.gz').write_bytes(b'broken')
        with self.assertRaises(gzip.BadGzipFile):
            data.snapshot(self.support)

    def test_reading_progress_change_is_reported(self):
        after = self.migrated()
        table = after['tables']['comic_reading_histories']
        table['rows'][0][table['columns'].index('page_index')] = 0
        self.assertIn('comic_reading_histories: original records changed',
                      data.differences(self.before, after, migrated=True))

    def test_settings_and_sort_loss_are_reported(self):
        after = self.migrated()
        after['preferences']['flutter.app_setting_json'] = '{}'
        after['preferences'].pop('flutter.library.upgrade-comics.library_sort_comics')
        failures = data.differences(self.before, after, migrated=True)
        self.assertIn('Setting changed: themePreference', failures)
        self.assertTrue(any('Sort preference' in message for message in failures))

    def test_missing_database_is_not_silently_created(self):
        missing = self.root / 'missing'
        missing.mkdir()
        with self.assertRaisesRegex(RuntimeError, 'database missing'):
            with data.connect(missing):
                self.fail('Missing database was opened')
        self.assertFalse((missing / 'my_database.sqlite').exists())


class SafetyAcceptanceTest(unittest.TestCase):
    def test_real_installer_guard_rejects_local_and_self_hosted(self):
        for environment in ({}, {'GITHUB_ACTIONS': 'true', 'RUNNER_ENVIRONMENT': 'self-hosted'}):
            with self.subTest(environment=environment), patch.dict(os.environ, environment, clear=True):
                with self.assertRaisesRegex(RuntimeError, 'disposable GitHub-hosted'):
                    desktop.hosted_runner_only()

    def test_archive_path_traversal_is_rejected(self):
        root = Path(tempfile.mkdtemp(prefix='eromi-archive-test-'))
        archive_path = root / 'unsafe.tar.gz'
        with tarfile.open(archive_path, 'w:gz') as archive:
            entry = tarfile.TarInfo('../escape')
            entry.size = 1
            archive.addfile(entry, io.BytesIO(b'x'))
        with self.assertRaises(tarfile.OutsideDestinationError):
            desktop.unpack(archive_path, root / 'install')
        self.assertFalse((root / 'escape').exists())

    def test_public_apk_certificate_parsing_and_multiple_signer_rejection(self):
        digest = 'AB' * 32
        line = 'Signer #1 certificate SHA-256 digest: ' + digest
        self.assertEqual(signing.certificate_digest(line), digest.lower())
        with self.assertRaisesRegex(RuntimeError, 'exactly one'):
            signing.certificate_digest(line + '\n' + line.replace('#1', '#2'))
        with self.assertRaises(RuntimeError):
            signing.certificate_digest('verification failed')

    def test_workflow_keeps_acceptance_scope_explicit(self):
        workflow = (ROOT / '.github/workflows/install-upgrade.yml').read_text(encoding='utf-8')
        self.assertNotIn('workflow_dispatch:', workflow)
        self.assertNotIn('pull_request_target:', workflow)
        self.assertIn('contents: read', workflow)
        self.assertIn('scenario: [fresh, upgrade]', workflow)
        self.assertIn('NOT emulator', workflow)
        self.assertIn('if: always()', workflow)
        self.assertIn('BASELINE_TAG: v0.4.0', workflow)

    def test_windows_installer_does_not_inherit_the_legacy_shortcut_group(self):
        installer = (ROOT / 'app/windows/packaging/installer.iss').read_text(encoding='utf-8')
        self.assertIn('DefaultGroupName={#MyAppDisplayName}', installer)
        self.assertIn('UsePreviousGroup=no', installer)
        self.assertIn('8FCD170B-6A2A-47A9-8FB9-89B84DABEEA5', installer)


class AndroidPreflightTest(unittest.TestCase):
    def run_preflight(self, baseline_digest, configured=True, keytool_code=0):
        root = Path(tempfile.mkdtemp(prefix='eromi-signing-test-'))
        environment = {
            'GITHUB_ACTIONS': 'true', 'RUNNER_ENVIRONMENT': 'github-hosted',
            'ANDROID_HOME': str(root / 'sdk'), 'RUNNER_TEMP': str(root),
        }
        if configured:
            environment.update({
                'ANDROID_KEYSTORE_BASE64': base64.b64encode(b'synthetic-keystore').decode(),
                'ANDROID_KEYSTORE_PASSWORD': 'synthetic-password',
                'ANDROID_KEY_ALIAS': 'synthetic-alias',
            })
        results = [
            subprocess.CompletedProcess([], 0,
                stdout='Signer #1 certificate SHA-256 digest: ' + baseline_digest),
            subprocess.CompletedProcess([], keytool_code, stdout=b'public certificate'),
        ]
        reports = []
        error = None
        with patch.dict(os.environ, environment, clear=True), \
                patch.object(signing.subprocess, 'run', side_effect=results), \
                patch.object(signing, 'write_json', side_effect=lambda path, report: reports.append(dict(report))):
            try:
                signing.main()
            except RuntimeError as caught:
                error = caught
        return reports[0], error

    def test_missing_signing_secrets_are_blocked_not_skipped(self):
        report, error = self.run_preflight('ab' * 32, configured=False)
        self.assertIsNotNone(error)
        self.assertEqual(report['result'], 'blocked')
        self.assertIn('Missing signing configuration', report['error'])

    def test_mismatched_identity_fails_without_exposing_secrets(self):
        report, error = self.run_preflight('ab' * 32)
        self.assertIsNotNone(error)
        self.assertEqual(report['result'], 'blocked')
        self.assertIn('differs', report['error'])
        self.assertNotIn('synthetic-password', json.dumps(report))
        self.assertNotIn('synthetic-keystore', json.dumps(report))

    def test_matching_public_certificate_passes_only_preflight(self):
        report, error = self.run_preflight(hashlib.sha256(b'public certificate').hexdigest())
        self.assertIsNone(error)
        self.assertEqual(report['result'], 'passed')
        self.assertIn('no emulator upgrade performed', report['scope'])

    def test_keystore_export_failure_is_blocked(self):
        report, error = self.run_preflight('ab' * 32, keytool_code=1)
        self.assertIsNotNone(error)
        self.assertEqual(report['result'], 'blocked')
        self.assertIn('Unable to export', report['error'])


if __name__ == '__main__':
    unittest.main()
