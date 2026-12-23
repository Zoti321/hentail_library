import argparse
import hashlib
import os
import shlex
from pathlib import Path
import shutil
import subprocess
import tempfile
import time
import xml.etree.ElementTree as xml

from data import connect, differences, require, seed, snapshot, write_json
from desktop import hosted_runner_only, single_asset
from android_build import SCOPE, verify_provenance


PACKAGE = 'com.zoti321.hentailibrary'
REMOTE = '/data/user/0/' + PACKAGE


def adb(*arguments, check=True):
    if arguments and arguments[0] == 'shell':
        # adb joins shell arguments before passing them to the device shell.
        arguments = ('shell', shlex.join(map(str, arguments[1:])))
    return subprocess.run(['adb', '-s', os.environ.get('ANDROID_SERIAL', 'emulator-5554'),
                           *map(str, arguments)], capture_output=True, timeout=180, check=check)


class Preferences:
    def __init__(self, path):
        self.path = path

    def read(self):
        if not self.path.exists():
            return {}
        result = {}
        for element in xml.parse(self.path).getroot():
            name = element.attrib['name']
            if not name.startswith('flutter.'):
                continue
            if element.tag == 'string':
                result[name] = element.text or ''
            elif element.tag == 'boolean':
                result[name] = element.attrib['value'] == 'true'
            elif element.tag in ('int', 'long'):
                result[name] = int(element.attrib['value'])
            elif element.tag == 'float':
                result[name] = float(element.attrib['value'])
            else:
                raise RuntimeError('Unsupported preference type: ' + element.tag)
        return result

    def write(self, values):
        root = xml.Element('map')
        for name, value in values.items():
            if isinstance(value, bool):
                xml.SubElement(root, 'boolean', name=name, value=str(value).lower())
            elif isinstance(value, int):
                xml.SubElement(root, 'long', name=name, value=str(value))
            elif isinstance(value, float):
                xml.SubElement(root, 'float', name=name, value=str(value))
            elif isinstance(value, str):
                xml.SubElement(root, 'string', name=name).text = value
            else:
                raise RuntimeError('Unsupported preference value for ' + name)
        self.path.write_bytes(xml.tostring(root, encoding='utf-8', xml_declaration=True))


def stop():
    adb('shell', 'am', 'force-stop', PACKAGE)


def install(asset, output, label):
    result = adb('install', '-r', asset, check=False)
    (output / (label + '-install.log')).write_bytes(result.stdout + result.stderr)
    require(result.returncode == 0 and b'Success' in result.stdout,
            'APK installation failed; no uninstall/data-clear fallback: ' + label)


def launch(output, label):
    log_path = REMOTE + '/files/logs/rust_log.txt'
    offset = len(adb('exec-out', 'cat', log_path, check=False).stdout)
    launched = adb('shell', 'am', 'start', '-W', '-n', PACKAGE + '/.MainActivity')
    (output / (label + '-activity.log')).write_bytes(launched.stdout + launched.stderr)
    try:
        deadline = time.monotonic() + 150
        while time.monotonic() < deadline:
            raw = adb('exec-out', 'cat', log_path, check=False).stdout
            if b'database initialized' in raw[offset:]:
                time.sleep(20)
                require(adb('shell', 'pidof', PACKAGE, check=False).returncode == 0,
                        'Android app exited after initialization')
                return
            time.sleep(2)
        raise RuntimeError('Android database initialization timed out: ' + label)
    finally:
        stop()
        logcat = adb('logcat', '-d', '-t', '1500', check=False)
        (output / (label + '-logcat.log')).write_bytes(logcat.stdout + logcat.stderr)


def pull_profile(temporary):
    mirror = Path(tempfile.mkdtemp(prefix='profile-', dir=temporary))
    adb('pull', REMOTE + '/files', mirror)
    preferences = mirror / 'FlutterSharedPreferences.xml'
    result = adb('exec-out', 'cat', REMOTE + '/shared_prefs/FlutterSharedPreferences.xml', check=False)
    require(result.returncode == 0, 'Native shared preferences were not created')
    preferences.write_bytes(result.stdout)
    return mirror / 'files', Preferences(preferences)


def push_owned(local, remote):
    owner = adb('shell', 'stat', '-c', '%u:%g', REMOTE).stdout.decode().strip()
    require(all(part.isdigit() for part in owner.split(':')) and ':' in owner,
            'Cannot determine Android application data owner')
    adb('push', local, remote)
    adb('shell', 'chown', owner, remote)
    adb('shell', 'chmod', '600', remote)


def run(arguments, report):
    hosted_runner_only()
    report.update({'platform': 'android', 'scenario': arguments.scenario,
                   'commit': os.environ.get('GITHUB_SHA'), 'scope': SCOPE})
    output = arguments.output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    candidate = single_asset(arguments.candidate, '*.apk')
    candidate_provenance = verify_provenance(arguments.candidate, candidate, candidate=True)
    report['sourceProvenance'] = candidate_provenance
    baseline = None
    if arguments.scenario == 'upgrade':
        baseline = single_asset(arguments.baseline, '*.apk')
        old_commit = subprocess.check_output(['git', 'rev-parse', 'v0.4.0^{commit}'],
                                             text=True).strip()
        old_provenance = verify_provenance(arguments.baseline, baseline, candidate=False,
                                           expected_baseline=old_commit)
        require(old_provenance == candidate_provenance,
                'Android baseline and candidate are not from the same migration build')
    temporary = Path(tempfile.mkdtemp(prefix='eromi-android-', dir=os.environ['RUNNER_TEMP']))
    adb('root')
    adb('wait-for-device')
    require(b'uid=0' in adb('shell', 'id').stdout, 'Acceptance requires a rooted disposable emulator')
    require(adb('shell', 'pm', 'path', PACKAGE, check=False).stdout.strip() == b'',
            'Application is already installed; refusing to clear or replace test state')
    before = None
    if arguments.scenario == 'upgrade':
        report['baselineSha256'] = hashlib.sha256(baseline.read_bytes()).hexdigest()
        install(baseline, output, 'baseline')
        launch(output, 'baseline-first-launch')
        support, preferences = pull_profile(temporary)
        fixture = Path(__file__).resolve().parents[3] / 'app/test/fixtures/thumbnail_bug/grayscale_cover.png'
        seed(support, support / 'acceptance-media', fixture, preferences)
        remote_media = REMOTE + '/files/acceptance-media'
        with connect(support) as database:
            database.execute('UPDATE libraries SET root_path=replace(root_path,?,?)',
                             (str(support / 'acceptance-media'), remote_media))
            database.execute('UPDATE comics SET path=replace(path,?,?)',
                             (str(support / 'acceptance-media'), remote_media))
        with connect(support) as database:
            database.execute('PRAGMA wal_checkpoint(TRUNCATE)')
        for suffix in ('', '-wal'):
            local = support / ('my_database.sqlite' + suffix)
            if local.exists():
                push_owned(local, REMOTE + '/files/' + local.name)
        push_owned(preferences.path, REMOTE + '/shared_prefs/FlutterSharedPreferences.xml')
        adb('push', support / 'acceptance-media', REMOTE + '/files/')
        owner = adb('shell', 'stat', '-c', '%u:%g', REMOTE).stdout.decode().strip()
        adb('shell', 'chown', '-R', owner, remote_media)
        seeded = snapshot(support, preferences)
        launch(output, 'baseline-seeded-launch')
        support, preferences = pull_profile(temporary)
        before = snapshot(support, preferences)
        require(not differences(seeded, before, migrated=False), 'Old Android app changed seeded data')
        require(any(item['containsSeededComic'] for item in before['backups'].values()),
                'Actual old APK did not generate seeded metadata backup')
        write_json(output / 'before-upgrade.json', before)
    report['candidateSha256'] = hashlib.sha256(candidate.read_bytes()).hexdigest()
    install(candidate, output, 'candidate')
    for iteration in (1, 2):
        launch(output, f'candidate-launch-{iteration}')
        support, preferences = pull_profile(temporary)
        after = snapshot(support, preferences)
        shutil.copytree(support, output / f'synthetic-profile-{iteration}', dirs_exist_ok=True)
        write_json(output / f'native-preferences-{iteration}.json', preferences.read())
        write_json(output / f'after-launch-{iteration}.json', after)
        failures = differences(before, after, migrated=True) if before else []
        if before:
            table = after['tables']['comics']
            path = table['rows'][0][table['columns'].index('path')]
            require(adb('shell', 'test', '-f', path + '/001.png', check=False).returncode == 0,
                    'Original media is no longer accessible after upgrade')
        if before is None:
            require(not after['tables']['libraries']['rows'], 'Fresh catalog is not empty')
        write_json(output / f'differences-{iteration}.json', failures)
        require(not failures, '; '.join(failures))
        report[f'launch{iteration}'] = 'passed'
    report['result'] = 'passed'


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--scenario', choices=['fresh', 'upgrade'], required=True)
    parser.add_argument('--candidate', type=Path, required=True)
    parser.add_argument('--baseline', type=Path, required=True)
    parser.add_argument('--output', type=Path, required=True)
    arguments = parser.parse_args()
    report = {'result': 'failed', 'scope': SCOPE}
    try:
        run(arguments, report)
    except Exception as error:
        report['error'] = str(error)
        raise
    finally:
        write_json(arguments.output / 'report.json', report)
        if os.environ.get('GITHUB_STEP_SUMMARY'):
            with open(os.environ['GITHUB_STEP_SUMMARY'], 'a', encoding='utf-8') as summary:
                summary.write(f"### Android {arguments.scenario}: {report['result']}\n")
                summary.write(report.get('error', '') + '\n')


if __name__ == '__main__':
    main()
