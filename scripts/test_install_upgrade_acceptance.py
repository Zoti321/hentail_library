import copy
import base64
from contextlib import closing
import gzip
import hashlib
import importlib.util
import io
import json
import os
import plistlib
import shlex
from pathlib import Path
import sqlite3
import sys
import subprocess
import tarfile
import tempfile
import unittest
from unittest.mock import Mock, patch


ROOT = Path(__file__).resolve().parents[1]
HARNESS = ROOT / '.github/scripts/acceptance'


def load_module(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


data = load_module('acceptance_data', HARNESS / 'data.py')
reporting = load_module('acceptance_reporting', HARNESS / 'report.py')
with patch.dict(sys.modules, {'data': data}):
    desktop = load_module('acceptance_desktop', HARNESS / 'desktop.py')
    signing = load_module('acceptance_android_signing', HARNESS / 'android_signing.py')
with patch.dict(sys.modules, {'data': data, 'desktop': desktop, 'android_signing': signing}):
    android_build = load_module('acceptance_android_build', HARNESS / 'android_build.py')
with patch.dict(sys.modules, {'data': data, 'desktop': desktop, 'android_build': android_build}):
    apple = load_module('acceptance_apple', HARNESS / 'apple.py')
    android = load_module('acceptance_android', HARNESS / 'android.py')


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
    def test_executable_paths_distinguish_baseline_and_candidate(self):
        root = Path('installed')
        for platform, old, new in (
            ('win32', 'hentai_library.exe', 'eromi.exe'),
            ('linux', 'bundle/hentai_library', 'bundle/eromi'),
        ):
            with self.subTest(platform=platform):
                self.assertEqual(desktop.executable_path(root, platform, candidate=False), root / old)
                self.assertEqual(desktop.executable_path(root, platform, candidate=True), root / new)

    def test_windows_candidate_exercises_directory_reuse_and_requires_new_library(self):
        root = Path(tempfile.mkdtemp(prefix='eromi-installer-test-'))
        (root / 'hentai_library.exe').write_bytes(b'baseline')
        with patch.object(desktop.subprocess, 'run', return_value=Mock(returncode=0)) as run:
            desktop.install_windows(Path('old.exe'), root, root / 'old.log')
            self.assertIn('/DIR=' + str(root), run.call_args.args[0])
            (root / 'eromi.exe').write_bytes(b'candidate')
            with self.assertRaisesRegex(RuntimeError, 'native library missing'):
                desktop.install_windows(Path('new.exe'), root, root / 'new.log', candidate=True)
            self.assertFalse(any(arg.startswith('/DIR=') for arg in run.call_args.args[0]))
            (root / 'eromi_flutter.dll').write_bytes(b'native library')
            with self.assertRaisesRegex(RuntimeError, 'Legacy owned file remains'):
                desktop.install_windows(Path('new.exe'), root, root / 'new.log', candidate=True)
        clean = root / 'fresh'
        clean.mkdir()
        (clean / 'eromi.exe').write_bytes(b'candidate')
        (clean / 'eromi_flutter.dll').write_bytes(b'native library')
        with patch.object(desktop.subprocess, 'run', return_value=Mock(returncode=0)):
            desktop.install_windows(Path('new.exe'), clean, root / 'fresh.log', candidate=True)

    def test_linux_candidate_cannot_pass_with_only_legacy_binary(self):
        root = Path(tempfile.mkdtemp(prefix='eromi-bundle-naming-'))
        archive_path = root / 'bundle.tar.gz'
        with tarfile.open(archive_path, 'w:gz') as archive:
            member = tarfile.TarInfo('bundle/hentai_library')
            member.size = 3
            archive.addfile(member, io.BytesIO(b'old'))
        desktop.unpack(archive_path, root / 'baseline', candidate=False)
        with self.assertRaisesRegex(RuntimeError, 'Bundle executable missing'):
            desktop.unpack(archive_path, root / 'candidate', candidate=True)
        with tarfile.open(archive_path, 'w:gz') as archive:
            for path in ('bundle/eromi', 'bundle/lib/liberomi_flutter.so'):
                member = tarfile.TarInfo(path)
                member.size = 3
                archive.addfile(member, io.BytesIO(b'new'))
        desktop.unpack(archive_path, root / 'valid', candidate=True)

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
        self.assertIn('workflow_dispatch:', workflow)
        self.assertNotIn('  push:', workflow)
        self.assertNotIn('  pull_request:', workflow)
        self.assertNotIn('pull_request_target:', workflow)
        self.assertIn('contents: read', workflow)
        self.assertIn('scenario: [fresh, upgrade]', workflow)
        self.assertIn('python3 .github/scripts/acceptance/report.py', workflow)
        self.assertIn('NOT installation / upgrade acceptance',
                      reporting.render({}, [], 'https://example.test/run/1'))
        self.assertIn('if: always()', workflow)
        self.assertIn('BASELINE_TAG: v0.4.0', workflow)

    def test_windows_installer_does_not_inherit_the_legacy_shortcut_group(self):
        installer = (ROOT / 'app/windows/packaging/installer.iss').read_text(encoding='utf-8')
        self.assertIn('DefaultGroupName={#MyAppDisplayName}', installer)
        self.assertIn('UsePreviousGroup=no', installer)
        self.assertIn('8FCD170B-6A2A-47A9-8FB9-89B84DABEEA5', installer)
        self.assertIn('DefaultDirName={autopf}' + chr(92) + '{#MyAppDisplayName}', installer)
        self.assertIn('UsePreviousAppDir=yes', installer)
        self.assertIn('#define MyAppExeName "eromi.exe"', installer)
        for name in ('hentai_library.exe', 'hentai_flutter.dll'):
            self.assertIn('Type: files; Name: '+chr(34)+'{app}'+chr(92)+name+chr(34), installer)
        resources = (ROOT / 'app/windows/runner/Runner.rc').read_text(encoding='utf-8')
        for value in ('"CompanyName", "com.example"',
                      '"ProductName", "hentai_library"',
                      '"ProductName", "hentai_library_dev"'):
            self.assertIn(value, resources)


class NativePlatformAcceptanceTest(unittest.TestCase):
    def test_android_shell_preserves_media_paths_with_spaces_and_quotes(self):
        path = "/data/user/0/app/files/Upgrade Sentinel's book/001.png"
        with patch.object(android.subprocess, 'run') as run:
            android.adb('shell', 'test', '-f', path, check=False)
        invocation = run.call_args.args[0]
        remote = invocation[invocation.index('shell') + 1:]
        self.assertEqual(shlex.split(' '.join(remote)), ['test', '-f', path])

    def test_android_preferences_round_trip_preserves_native_types(self):
        root = Path(tempfile.mkdtemp(prefix='eromi-android-prefs-'))
        preferences = android.Preferences(root / 'FlutterSharedPreferences.xml')
        values = {'flutter.text': '中文<&"', 'flutter.flag': True,
                  'flutter.timestamp': 1797774608426, 'flutter.scale': 1.5}
        preferences.write(values)
        self.assertEqual(preferences.read(), values)

    def test_android_signature_install_rejection_never_uninstalls(self):
        root = Path(tempfile.mkdtemp(prefix='eromi-install-reject-'))
        rejected = subprocess.CompletedProcess([], 1, stdout=b'',
                                               stderr=b'INSTALL_FAILED_UPDATE_INCOMPATIBLE')
        with patch.object(android, 'adb', return_value=rejected) as mocked:
            with self.assertRaisesRegex(RuntimeError, 'no uninstall/data-clear fallback'):
                android.install(root / 'candidate.apk', root, 'candidate')
        self.assertEqual(mocked.call_count, 1)
        self.assertEqual(mocked.call_args.args[:2], ('install', '-r'))
        self.assertIn(b'UPDATE_INCOMPATIBLE', (root / 'candidate-install.log').read_bytes())

    def test_ios_preferences_preserve_non_flutter_values(self):
        root = Path(tempfile.mkdtemp(prefix='eromi-ios-prefs-'))
        path = root / 'Library/Preferences/com.zoti321.hentailibrary.plist'
        path.parent.mkdir(parents=True)
        path.write_bytes(plistlib.dumps({'AppleLanguages': ['en'], 'flutter.old': True}))
        preferences = apple.Preferences(path, root, simulator=True)
        preferences.write({'flutter.value': '中文<&', 'flutter.enabled': False})
        self.assertEqual(preferences.read(), {'flutter.old': True,
                         'flutter.value': '中文<&', 'flutter.enabled': False})
        self.assertEqual(plistlib.loads(path.read_bytes())['AppleLanguages'], ['en'])

    def test_macos_preferences_use_defaults_without_direct_cache_edits(self):
        root = Path(tempfile.mkdtemp(prefix='eromi-macos-prefs-'))
        preferences = apple.Preferences(root / 'native.plist', root, simulator=False)
        raw = plistlib.dumps({'flutter.value': 17, 'AppleLanguages': ['en']})
        result = subprocess.CompletedProcess([], 0, stdout=raw)
        with patch.object(apple.subprocess, 'run', return_value=result):
            self.assertEqual(preferences.read(), {'flutter.value': 17})
        with patch.object(apple, 'command') as mocked:
            preferences.write({'flutter.value': 17})
        self.assertEqual(mocked.call_args.args[:2], ('defaults', 'import'))

    def test_macos_failure_captures_exit_status_and_current_app_crashes(self):
        root = Path(tempfile.mkdtemp(prefix='eromi-crash-test-'))
        crashes = root / 'Library/Logs/DiagnosticReports'
        crashes.mkdir(parents=True)
        (crashes / 'hentai_library-current.ips').write_text('current crash')
        old = crashes / 'hentai_library-old.ips'
        old.write_text('old crash')
        os.utime(old, (1, 1))
        (crashes / 'unrelated.ips').write_text('other app')
        app = apple.AppleApp.__new__(apple.AppleApp)
        app.output = root
        app.device = None
        app.platform = 'macos'
        app.info = {'CFBundleExecutable': 'hentai_library'}
        process = Mock(pid=123)
        process.poll.return_value = -6
        result = subprocess.CompletedProcess([], 0, stdout=b'Metal error', stderr=b'')
        with patch.object(apple.Path, 'home', return_value=root), patch.object(
                apple.subprocess, 'run', return_value=result):
            app.capture_launch_failure('candidate', process, started=2)
        target = root / 'candidate-diagnostics'
        self.assertEqual(json.loads((target / 'process.json').read_text())['returncode'], -6)
        self.assertEqual((target / 'system.log').read_bytes(), b'Metal error')
        self.assertTrue((target / 'hentai_library-current.ips').is_file())
        self.assertFalse((target / old.name).exists())
        self.assertFalse((target / 'unrelated.ips').exists())

    def test_apple_bundle_identity_and_candidate_brand_are_required(self):
        root = Path(tempfile.mkdtemp(prefix='eromi-bundle-test-'))
        bundle = root / 'Runner.app'
        bundle.mkdir()
        info = {'CFBundleIdentifier': apple.BUNDLE_ID, 'CFBundleDisplayName': 'Eromi',
                'CFBundleSupportedPlatforms': ['iPhoneSimulator']}
        (bundle / 'Info.plist').write_bytes(plistlib.dumps(info))
        self.assertEqual(apple.bundle_info(bundle, candidate=True), info)
        info['CFBundleDisplayName'] = 'Legacy'
        (bundle / 'Info.plist').write_bytes(plistlib.dumps(info))
        with self.assertRaisesRegex(RuntimeError, 'display name'):
            apple.bundle_info(bundle, candidate=True)
        self.assertEqual(apple.bundle_info(bundle, candidate=False)['CFBundleDisplayName'], 'Legacy')
        info['CFBundleIdentifier'] = 'different.application'
        (bundle / 'Info.plist').write_bytes(plistlib.dumps(info))
        with self.assertRaisesRegex(RuntimeError, 'bundle identity'):
            apple.bundle_info(bundle, candidate=False)

    def test_device_only_ios_package_is_not_a_simulator_baseline(self):
        root = Path(tempfile.mkdtemp(prefix='eromi-device-bundle-'))
        application = apple.AppleApp.__new__(apple.AppleApp)
        application.device = 'test-device'
        application.temporary = root

        def fake_extract(*arguments):
            archive = arguments[-1]
            bundle = archive / 'Runner.app'
            bundle.mkdir()
            (bundle / 'Info.plist').write_bytes(plistlib.dumps({
                'CFBundleIdentifier': apple.BUNDLE_ID,
                'CFBundleSupportedPlatforms': ['iPhoneOS'],
            }))

        with patch.object(apple, 'command', side_effect=fake_extract) as mocked:
            with self.assertRaisesRegex(RuntimeError, 'device-only app'):
                application.install(root / 'published-device.zip', candidate=False)
        self.assertEqual(mocked.call_count, 1)

    def test_shared_seed_and_snapshot_support_native_preferences(self):
        case = DataAcceptanceTest()
        case.setUp()
        root = case.root
        native = apple.Preferences(root / 'native.plist', root, simulator=True)
        native.write(case.before['preferences'])
        captured = data.snapshot(case.support, native)
        self.assertEqual(captured['tables'], case.before['tables'])
        self.assertEqual(captured['preferences'], case.before['preferences'])
        after = copy.deepcopy(captured)
        after['preferences']['flutter.library.upgrade-comics.library_sort_comics'] = 'title,true'
        self.assertEqual(data.differences(captured, after, migrated=True), [])

    def test_workflow_reports_source_rebuilt_migrations_without_release_keys(self):
        workflow = (ROOT / '.github/workflows/install-upgrade.yml').read_text(encoding='utf-8')
        self.assertIn('source-rebuilt simulator migration, NOT signed-device upgrade',
                      reporting.render({}, [], 'https://example.test/run/1'))
        self.assertIn('needs: build-android-migration', workflow)
        self.assertIn('acceptance-baseline-android-source', workflow)
        self.assertIn('path: android-baseline', workflow)
        self.assertIn('android_build.py prepare', workflow)
        self.assertIn('android_build.py record', workflow)
        self.assertNotIn('secrets.ANDROID_', workflow)
        self.assertNotIn('android-signing-preflight:', workflow)
        self.assertNotIn('hentai_library_0.4.0_android-arm64.apk', workflow)
        self.assertIn('NOT published-APK signature', reporting.render({}, [], 'run'))
        self.assertIn('acceptance-baseline-ios-simulator', workflow)
        self.assertIn('v0.4.0^{commit}', workflow)
        self.assertIn('platform: [macos, ios]', workflow)
        self.assertNotIn('continue-on-error: true', workflow)
        self.assertIn("packages: 'platform-tools build-tools;36.0.0'", workflow)

    def test_codegen_excludes_external_skill_fixture_without_skipping_its_test(self):
        configuration = (ROOT / 'app/build.yaml').read_text(encoding='utf-8')
        self.assertIn('test/gate/path_skill_examples_test.dart', configuration)
        self.assertTrue((ROOT / 'app/test/gate/path_skill_examples_test.dart').is_file())
        self.assertIn('        - test/**', configuration)
        self.assertNotIn("- '**'", configuration)


class AndroidMigrationBuildTest(unittest.TestCase):
    def test_prepare_uses_one_ephemeral_key_without_release_secrets(self):
        root = Path(tempfile.mkdtemp(prefix='eromi-migration-build-'))
        for source in (root, root / 'android-baseline'):
            (source / 'app/android').mkdir(parents=True)
        temporary = root / 'runner-temp'
        temporary.mkdir()
        def fake_command(*arguments, **kwargs):
            Path(arguments[3]).write_bytes(b'synthetic-test-key')
            self.assertIn('-storepass:env', arguments)
            self.assertIn('EROMI_MIGRATION_KEY_PASSWORD', kwargs['env'])
        with patch.object(android_build, 'hosted_runner_only'), \
                patch.object(android_build, 'Path', side_effect=lambda value: root / value), \
                patch.object(android_build, 'command', side_effect=fake_command) as generated, \
                patch.dict(os.environ, {'RUNNER_TEMP': str(temporary)}, clear=True):
            android_build.prepare()
        self.assertEqual(generated.call_count, 1)
        current = (root / 'app/android/key.properties').read_text()
        old = (root / 'android-baseline/app/android/key.properties').read_text()
        self.assertEqual(current, old)
        self.assertIn('keyAlias=acceptance-only\n', current)
        self.assertEqual(len(current.splitlines()), 4)
        self.assertNotIn('BASELINE_GRADLE', vars(android_build))

    def test_prepare_rejects_non_hosted_execution(self):
        with patch.dict(os.environ, {}, clear=True), patch.object(android_build, 'command') as command:
            with self.assertRaises(RuntimeError):
                android_build.prepare()
        command.assert_not_called()

    def test_record_rejects_different_test_certificates_before_upload(self):
        outputs = [subprocess.CompletedProcess([], 0, stdout=value)
                   for value in ('baseline\n', 'baseline\n', 'candidate\n')]
        with patch.object(android_build, 'hosted_runner_only'), \
                patch.object(android_build, 'command', side_effect=outputs), \
                patch.object(android_build, 'signer', side_effect=['old-cert', 'new-cert']), \
                patch.object(android_build.shutil, 'copy2') as copied, \
                patch.dict(os.environ, {'GITHUB_SHA': 'candidate'}, clear=True):
            with self.assertRaisesRegex(RuntimeError, 'same disposable test key'):
                android_build.record()
        copied.assert_not_called()

    def test_provenance_rejects_wrong_source_commit_and_changed_apk(self):
        root = Path(tempfile.mkdtemp(prefix='eromi-migration-provenance-'))
        apk = root / 'app-release.apk'
        apk.write_bytes(b'old-apk')
        provenance = {
            'origin': 'source-rebuilt', 'tag': 'v0.4.0', 'platform': 'android-x86_64',
            'candidateCommit': 'candidate', 'commit': 'baseline',
            'baselineDataCodeModified': False,
            'baselineSha256': hashlib.sha256(apk.read_bytes()).hexdigest(),
            'candidateSha256': hashlib.sha256(apk.read_bytes()).hexdigest(),
        }
        (root / 'provenance.json').write_text(json.dumps(provenance))
        with patch.dict(os.environ, {'GITHUB_SHA': 'candidate'}, clear=True):
            self.assertEqual(android_build.verify_provenance(root, apk, False, 'baseline'), provenance)
            self.assertEqual(android_build.verify_provenance(root, apk, True), provenance)
            with self.assertRaisesRegex(RuntimeError, 'pinned release tag'):
                android_build.verify_provenance(root, apk, False, 'other-baseline')
            apk.write_bytes(b'changed-apk')
            with self.assertRaisesRegex(RuntimeError, 'recorded build output'):
                android_build.verify_provenance(root, apk, False, 'baseline')
        with patch.dict(os.environ, {'GITHUB_SHA': 'wrong-candidate'}, clear=True):
            with self.assertRaisesRegex(RuntimeError, 'candidate commit'):
                android_build.verify_provenance(root, apk, True)

    def test_properties_escape_paths_and_reject_line_injection(self):
        rendered = android_build.properties(Path('folder name/key.p12'), 'test-password')
        self.assertIn('folder\\ name', rendered)
        with self.assertRaisesRegex(RuntimeError, 'keystore path'):
            android_build.properties(Path('key\nother=value'), 'test-password')


class ConsolidatedReportTest(unittest.TestCase):
    def test_matrix_rows_include_failure_step_and_link(self):
        rendered = reporting.render({'build-apple': {'result': 'failure'}}, [{
            'name': 'build-apple (ios)', 'conclusion': 'failure',
            'html_url': 'https://example.test/job/1', 'status': 'completed',
            'steps': [{'name': 'Build | simulator', 'conclusion': 'failure'}],
        }], 'https://example.test/run/1')
        self.assertIn('[build-apple (ios)](https://example.test/job/1)', rendered)
        self.assertIn(r'Build \| simulator', rendered)
        self.assertIn('build-apple: failure', rendered)
        self.assertIn('NOT installation / upgrade acceptance', rendered)

    def test_failed_or_skipped_groups_still_fail_after_writing_summary(self):
        for outcome in ('failure', 'skipped', 'cancelled'):
            with self.subTest(outcome=outcome):
                environment = {
                    'RESULTS': json.dumps({'android-acceptance': {'result': outcome}}),
                    'GITHUB_SERVER_URL': 'https://example.test',
                    'GITHUB_REPOSITORY': 'owner/repo', 'GITHUB_RUN_ID': '123',
                    'GITHUB_STEP_SUMMARY': 'summary.md',
                }
                summary = io.StringIO()
                with patch.dict(os.environ, environment, clear=True), \
                        patch.object(Path, 'read_text', return_value='[{"jobs": []}]'), \
                        patch.object(Path, 'write_text') as write, \
                        patch('builtins.open') as opened:
                    opened.return_value.__enter__.return_value = summary
                    with self.assertRaises(SystemExit):
                        reporting.main()
                write.assert_called_once()
                self.assertIn(outcome, summary.getvalue())

    def test_all_successful_groups_pass(self):
        environment = {
            'RESULTS': '{"desktop-acceptance": {"result": "success"}}',
            'GITHUB_SERVER_URL': 'https://example.test',
            'GITHUB_REPOSITORY': 'owner/repo', 'GITHUB_RUN_ID': '123',
            'GITHUB_STEP_SUMMARY': 'summary.md',
        }
        with patch.dict(os.environ, environment, clear=True), \
                patch.object(Path, 'read_text', return_value='[{"jobs": []}]'), \
                patch.object(Path, 'write_text'), patch('builtins.open'):
            reporting.main()


class AndroidPreflightTest(unittest.TestCase):
    def run_preflight(self, baseline_digest, configured=True, keytool_code=0, missing=None):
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
                'ANDROID_KEY_PASSWORD': 'synthetic-key-password',
            })
        if missing:
            environment.pop(missing, None)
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

    def test_missing_key_password_is_blocked_before_candidate_build(self):
        report, error = self.run_preflight('ab' * 32, missing='ANDROID_KEY_PASSWORD')
        self.assertIsNotNone(error)
        self.assertEqual(report['result'], 'blocked')
        self.assertIn('ANDROID_KEY_PASSWORD', report['error'])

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
