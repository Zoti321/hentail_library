import argparse
import hashlib
import json
import os
from pathlib import Path
import plistlib
import shutil
import signal
import subprocess
import sys
import tempfile
import time

from data import differences, require, seed, snapshot, write_json
from desktop import hosted_runner_only, single_asset


BUNDLE_ID = 'com.zoti321.hentailibrary'


def command(*arguments):
    return subprocess.run([str(argument) for argument in arguments], check=True,
                          capture_output=True, timeout=180).stdout


def bundle_info(bundle, candidate):
    info_path = bundle / ('Contents/Info.plist' if (bundle / 'Contents').is_dir() else 'Info.plist')
    with info_path.open('rb') as source:
        info = plistlib.load(source)
    require(info['CFBundleIdentifier'] == BUNDLE_ID, 'Application bundle identity changed')
    if candidate:
        require(info.get('CFBundleDisplayName') == 'Eromi', 'Candidate display name is not Eromi')
    return info


def install_dmg(asset, destination, temporary, candidate):
    mount = Path(tempfile.mkdtemp(prefix='mount-', dir=temporary))
    command('hdiutil', 'attach', '-readonly', '-nobrowse', '-mountpoint', mount, asset)
    try:
        bundles = list(mount.glob('*.app'))
        require(len(bundles) == 1, 'Expected exactly one app at DMG root')
        info = bundle_info(bundles[0], candidate)
        if destination.exists():
            previous = Path(tempfile.mkdtemp(prefix='previous-app-', dir=temporary))
            destination.rename(previous / destination.name)
        destination.parent.mkdir(parents=True, exist_ok=True)
        command('ditto', bundles[0], destination)
    finally:
        command('hdiutil', 'detach', mount)
    return info


class Preferences:
    def __init__(self, path, temporary, simulator):
        self.path = path
        self.temporary = temporary
        self.simulator = simulator

    def read(self):
        if self.simulator:
            if not self.path.exists():
                return {}
            raw = self.path.read_bytes()
        else:
            exported = subprocess.run(['defaults', 'export', str(self.path.with_suffix('')), '-'],
                                      capture_output=True, timeout=30, check=False)
            if exported.returncode != 0:
                require(not self.path.exists(), 'Cannot read existing native preferences')
                return {}
            raw = exported.stdout
        return {key: value for key, value in plistlib.loads(raw).items()
                if key.startswith('flutter.')}

    def write(self, values):
        if self.simulator:
            existing = plistlib.loads(self.path.read_bytes()) if self.path.exists() else {}
            existing.update(values)
            self.path.parent.mkdir(parents=True, exist_ok=True)
            self.path.write_bytes(plistlib.dumps(existing))
        else:
            source = self.temporary / 'seed-preferences.plist'
            source.write_bytes(plistlib.dumps(values))
            command('defaults', 'import', str(self.path.with_suffix('')), source)


def find_support(library):
    databases = list((library / 'Application Support').rglob('my_database.sqlite'))
    require(len(databases) == 1, 'Expected exactly one application database in ' + str(library))
    return databases[0].parent


class AppleApp:
    def __init__(self, platform, temporary, output):
        self.platform = platform
        self.temporary = temporary
        self.output = output
        self.device = None
        self.booted = False
        self.library = None
        self.support_relative = None
        self.bundle = temporary / 'installed/hentai_library.app'
        self.info = None
        if platform == 'ios':
            inventory = json.loads(command('xcrun', 'simctl', 'list', 'devices', 'available', '-j'))
            devices = [(runtime, device) for runtime, entries in inventory['devices'].items()
                       if '.iOS-' in runtime for device in entries
                       if device.get('isAvailable') and device['name'].startswith('iPhone')]
            require(bool(devices), 'No available iPhone simulator runtime')
            runtime, model = devices[0]
            self.device = command('xcrun', 'simctl', 'create', 'Eromi acceptance',
                                  model['deviceTypeIdentifier'], runtime).decode().strip()
        else:
            home_library = Path.home() / 'Library'
            libraries = [home_library / 'Containers' / BUNDLE_ID / 'Data/Library', home_library]
            for library in libraries:
                require(not (library / 'Application Support' / BUNDLE_ID).exists(),
                        'Existing macOS data profile; refusing to overwrite')
                require(not (library / 'Preferences' / (BUNDLE_ID + '.plist')).exists(),
                        'Existing macOS preferences; refusing to overwrite')

    def boot(self):
        if self.device and not self.booted:
            command('xcrun', 'simctl', 'boot', self.device)
            command('xcrun', 'simctl', 'bootstatus', self.device, '-b')
            self.booted = True

    def shutdown(self):
        if self.booted:
            command('xcrun', 'simctl', 'shutdown', self.device)
            self.booted = False

    def install(self, asset, candidate):
        if self.device:
            archive = Path(tempfile.mkdtemp(prefix='app-', dir=self.temporary))
            command('ditto', '-x', '-k', asset, archive)
            bundles = list(archive.glob('*.app'))
            require(len(bundles) == 1, 'Expected one simulator app bundle')
            self.info = bundle_info(bundles[0], candidate)
            require('iPhoneSimulator' in self.info.get('CFBundleSupportedPlatforms', []),
                    'Refusing device-only app as simulator baseline')
            self.boot()
            command('xcrun', 'simctl', 'install', self.device, bundles[0])
            container = Path(command('xcrun', 'simctl', 'get_app_container',
                                     self.device, BUNDLE_ID, 'data').decode().strip())
            self.library = container / 'Library'
            self.shutdown()
        else:
            self.info = install_dmg(asset, self.bundle, self.temporary, candidate)

    def preferences(self):
        return Preferences(self.library / 'Preferences' / (BUNDLE_ID + '.plist'),
                           self.temporary, bool(self.device))

    def support(self):
        support = find_support(self.library)
        relative = support.relative_to(self.library).as_posix()
        if self.support_relative is not None:
            require(relative == self.support_relative, 'App support namespace changed during upgrade')
        self.support_relative = relative
        return support

    def capture_launch_failure(self, label, process, started):
        # Diagnostics must not replace the original acceptance failure.
        target = self.output / (label + '-diagnostics')
        target.mkdir(exist_ok=True)
        write_json(target / 'process.json', {
            'pid': process.pid, 'returncode': process.poll(), 'platform': self.platform,
        })
        if self.device:
            return
        result = subprocess.run([
            'log', 'show', '--last', '5m', '--style', 'compact',
            '--predicate', f'processIdentifier == {process.pid}',
        ], capture_output=True, timeout=30, check=False)
        (target / 'system.log').write_bytes(result.stdout + result.stderr)
        for directory in (Path.home() / 'Library/Logs/DiagnosticReports',
                          Path('/Library/Logs/DiagnosticReports')):
            if directory.is_dir():
                for path in directory.iterdir():
                    if (path.is_file() and path.suffix in ('.ips', '.crash')
                            and path.name.startswith(self.info['CFBundleExecutable'])
                            and path.stat().st_mtime >= started):
                        shutil.copy2(path, target / path.name)

    def launch(self, label):
        self.boot()
        if self.device:
            invocation = ['xcrun', 'simctl', 'launch', '--console', self.device, BUNDLE_ID]
        else:
            invocation = [str(self.bundle / 'Contents/MacOS' / self.info['CFBundleExecutable'])]
        if self.library:
            previous = list((self.library / 'Application Support').rglob('logs/rust_log.txt'))
        else:
            previous = []
        offsets = {path: path.stat().st_size for path in previous}
        started = time.time()
        with (self.output / (label + '.log')).open('wb') as log:
            process = subprocess.Popen(invocation, stdout=log, stderr=log, start_new_session=True)
            try:
                deadline = time.monotonic() + 120
                while time.monotonic() < deadline:
                    require(process.poll() is None, 'App exited during ' + label)
                    if self.library is None:
                        home_library = Path.home() / 'Library'
                        sandbox = home_library / 'Containers' / BUNDLE_ID / 'Data/Library'
                        for location in (sandbox, home_library):
                            if list((location / 'Application Support').rglob('my_database.sqlite')):
                                self.library = location
                                break
                    logs = (list((self.library / 'Application Support').rglob('logs/rust_log.txt'))
                            if self.library else [])
                    ready = False
                    for path in logs:
                        with path.open('rb') as source:
                            source.seek(offsets.get(path, 0))
                            ready = ready or b'database initialized' in source.read()
                    if ready:
                        time.sleep(20)
                        require(process.poll() is None, 'App exited after initialization')
                        return
                    time.sleep(1)
                raise RuntimeError('Database initialization timed out: ' + label)
            except Exception:
                try:
                    self.capture_launch_failure(label, process, started)
                except Exception as diagnostic_error:
                    (self.output / (label + '-diagnostic-error.txt')).write_text(
                        str(diagnostic_error), encoding='utf-8')
                raise
            finally:
                if self.device:
                    subprocess.run(['xcrun', 'simctl', 'terminate', self.device, BUNDLE_ID],
                                   capture_output=True, timeout=30, check=False)
                elif process.poll() is None:
                    os.killpg(process.pid, signal.SIGTERM)
                try:
                    process.wait(timeout=20)
                except subprocess.TimeoutExpired:
                    os.killpg(process.pid, signal.SIGKILL)
                    process.wait(timeout=10)
                self.shutdown()


def run(arguments, report):
    hosted_runner_only()
    require(sys.platform == 'darwin', 'Apple acceptance requires macOS')
    output = arguments.output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    temporary = Path(tempfile.mkdtemp(prefix='eromi-apple-', dir=os.environ['RUNNER_TEMP']))
    app = AppleApp(arguments.platform, temporary, output)
    report.update({'platform': arguments.platform, 'scenario': arguments.scenario,
                   'commit': os.environ.get('GITHUB_SHA'),
                   'scope': ('source-rebuilt v0.4.0 simulator migration; NOT published device upgrade'
                             if arguments.platform == 'ios' else 'native DMG installation; published v0.4.0 baseline for upgrades')})
    pattern = '*.zip' if arguments.platform == 'ios' else '*.dmg'
    try:
        before = None
        if arguments.scenario == 'upgrade':
            baseline = single_asset(arguments.baseline, pattern)
            report['baselineSha256'] = hashlib.sha256(baseline.read_bytes()).hexdigest()
            if arguments.platform == 'ios':
                provenance = json.loads(single_asset(arguments.baseline, 'provenance.json').read_text())
                require(provenance['tag'] == 'v0.4.0' and provenance['platform'] == 'iphonesimulator',
                        'Simulator baseline provenance is invalid')
                report['baselineProvenance'] = provenance
            app.install(baseline, candidate=False)
            app.launch('baseline-first-launch')
            support = app.support()
            fixture = Path(__file__).resolve().parents[3] / 'app/test/fixtures/thumbnail_bug/grayscale_cover.png'
            seed(support, support / 'acceptance-media', fixture, app.preferences())
            seeded = snapshot(support, app.preferences())
            app.launch('baseline-seeded-launch')
            before = snapshot(app.support(), app.preferences())
            require(not differences(seeded, before, migrated=False), 'Old app changed seeded data')
            require(any(item['containsSeededComic'] for item in before['backups'].values()),
                    'Old Apple app did not create a seeded metadata backup')
            write_json(output / 'before-upgrade.json', before)
        candidate = single_asset(arguments.candidate, pattern)
        report['candidateSha256'] = hashlib.sha256(candidate.read_bytes()).hexdigest()
        app.install(candidate, candidate=True)
        for iteration in (1, 2):
            app.launch(f'candidate-launch-{iteration}')
            after = snapshot(app.support(), app.preferences())
            write_json(output / f'after-launch-{iteration}.json', after)
            failures = differences(before, after, migrated=True) if before else []
            if before:
                table = after['tables']['comics']
                path = Path(table['rows'][0][table['columns'].index('path')])
                require((path / '001.png').is_file(),
                        'Original media is no longer accessible after upgrade')
            if before is None:
                require(not after['tables']['libraries']['rows'], 'Fresh catalog is not empty')
            write_json(output / f'differences-{iteration}.json', failures)
            require(not failures, '; '.join(failures))
            report[f'launch{iteration}'] = 'passed'
        report['supportRelativePath'] = app.support_relative
        report['result'] = 'passed'
    finally:
        app.shutdown()
        if app.library:
            if app.support_relative:
                support = app.library / app.support_relative
                if support.exists():
                    shutil.copytree(support, output / 'synthetic-profile', dirs_exist_ok=True)
                write_json(output / 'native-preferences.json', app.preferences().read())
            for path in (app.library / 'Application Support').rglob('logs/*.txt'):
                target = output / 'native-logs' / path.name
                target.parent.mkdir(parents=True, exist_ok=True)
                target.write_bytes(path.read_bytes())


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--platform', choices=['macos', 'ios'], required=True)
    parser.add_argument('--scenario', choices=['fresh', 'upgrade'], required=True)
    parser.add_argument('--candidate', type=Path, required=True)
    parser.add_argument('--baseline', type=Path, required=True)
    parser.add_argument('--output', type=Path, required=True)
    arguments = parser.parse_args()
    report = {'result': 'failed'}
    try:
        run(arguments, report)
    except Exception as error:
        report['error'] = str(error)
        raise
    finally:
        write_json(arguments.output / 'report.json', report)
        if os.environ.get('GITHUB_STEP_SUMMARY'):
            with open(os.environ['GITHUB_STEP_SUMMARY'], 'a', encoding='utf-8') as summary:
                summary.write(f"### {arguments.platform} {arguments.scenario}: {report['result']}\n")
                summary.write(report.get('scope', '') + '\n' + report.get('error', '') + '\n')


if __name__ == '__main__':
    main()
