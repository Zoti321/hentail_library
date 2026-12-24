import argparse
from contextlib import closing
import hashlib
import os
from pathlib import Path
import shutil
import signal
import sqlite3
import subprocess
import sys
import tarfile
import tempfile
import time

from data import connect, differences, require, seed, snapshot, write_json


def hosted_runner_only():
    require(os.environ.get('GITHUB_ACTIONS') == 'true'
            and os.environ.get('RUNNER_ENVIRONMENT') == 'github-hosted',
            'Real installers may only run on disposable GitHub-hosted runners')


def single_asset(directory, pattern):
    matches = list(directory.glob(pattern))
    require(len(matches) == 1, f'Expected one {pattern} in {directory}, got {len(matches)}')
    return matches[0].resolve()


def executable_path(destination, platform, *, candidate):
    name = 'eromi' if candidate else 'hentai_library'
    return destination / (name + '.exe' if platform == 'win32' else 'bundle/' + name)


def unpack(asset, destination, *, candidate=False):
    with tarfile.open(asset) as archive:
        archive.extractall(destination, filter='data')
    require(executable_path(destination, 'linux', candidate=candidate).is_file(),
            'Bundle executable missing')
    if candidate:
        require((destination / 'bundle/lib/liberomi_flutter.so').is_file(),
                'Eromi native library missing')


def install_windows(asset, destination, log, *, candidate=False):
    arguments = [
        str(asset), '/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART', '/SP-',
        '/TASKS=desktopicon', '/LOG=' + str(log),
    ]
    # Exercise DefaultDirName or reuse the registered old path for the candidate.
    if not candidate:
        arguments.append('/DIR=' + str(destination))
    result = subprocess.run(arguments, timeout=180, check=False)
    require(result.returncode == 0, f'Installer failed: {result.returncode}; see {log.name}')
    require(executable_path(destination, 'win32', candidate=candidate).is_file(),
            'Installed executable missing')
    if candidate:
        require((destination / 'eromi_flutter.dll').is_file(), 'Eromi native library missing')
        for name in ('hentai_library.exe', 'hentai_flutter.dll'):
            require(not (destination / name).exists(), 'Legacy owned file remains: ' + name)


def windows_identity(install):
    import winreg
    key_path = r'SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\{8FCD170B-6A2A-47A9-8FB9-89B84DABEEA5}_is1'
    with winreg.OpenKey(winreg.HKEY_LOCAL_MACHINE, key_path, 0,
                        winreg.KEY_READ | winreg.KEY_WOW64_64KEY) as key:
        display_name = winreg.QueryValueEx(key, 'DisplayName')[0]
        location = Path(winreg.QueryValueEx(key, 'InstallLocation')[0])
    require(display_name == 'Eromi', 'Installer display name is not Eromi')
    require(location.resolve() == install.resolve(), 'Installer changed installation directory')
    programs = Path(os.environ['PROGRAMDATA']) / 'Microsoft/Windows/Start Menu/Programs'
    desktop = Path(os.environ['PUBLIC']) / 'Desktop'
    require((programs / 'Eromi/Eromi.lnk').is_file(), 'Eromi Start Menu shortcut missing')
    require((desktop / 'Eromi.lnk').is_file(), 'Eromi desktop shortcut missing')
    require(not (programs / 'hentai_library/hentai_library.lnk').exists(),
            'Legacy Start Menu shortcut remains')
    require(not (desktop / 'hentai_library.lnk').exists(), 'Legacy desktop shortcut remains')
    return {'displayName': display_name, 'installDirectoryPreserved': True,
            'startMenuShortcut': True, 'desktopShortcut': True}


def launch(executable, support, env, log_path, backup_required=False):
    log_file = support / 'logs/rust_log.txt'
    offset = log_file.stat().st_size if log_file.exists() else 0
    command = ([str(executable)] if sys.platform == 'win32'
               else ['dbus-run-session', '--', str(executable)])
    with log_path.open('w', encoding='utf-8') as log:
        process = subprocess.Popen(command, env=env, stdout=log, stderr=log,
                                   start_new_session=sys.platform != 'win32')
        try:
            deadline = time.monotonic() + 90
            while time.monotonic() < deadline:
                require(process.poll() is None, 'App exited during startup; see ' + log_path.name)
                if log_file.exists():
                    with log_file.open('rb') as source:
                        source.seek(offset)
                        initialized = b'database initialized' in source.read()
                    if initialized and (support / 'shared_preferences.json').is_file():
                        if not backup_required or any(
                            item['containsSeededComic']
                            for item in snapshot(support)['backups'].values()
                        ):
                            time.sleep(10)
                            require(process.poll() is None, 'App exited after database initialization')
                            return
                time.sleep(1)
            raise RuntimeError('App initialization or seeded backup timed out; see ' + log_path.name)
        finally:
            if process.poll() is None:
                if sys.platform == 'win32':
                    subprocess.run(['taskkill', '/PID', str(process.pid), '/T'],
                                   capture_output=True, timeout=15, check=False)
                else:
                    os.killpg(process.pid, signal.SIGTERM)
                try:
                    process.wait(timeout=15)
                except subprocess.TimeoutExpired:
                    if sys.platform == 'win32':
                        subprocess.run(['taskkill', '/PID', str(process.pid), '/T', '/F'],
                                       capture_output=True, timeout=15, check=True)
                    else:
                        os.killpg(process.pid, signal.SIGKILL)
                    process.wait(timeout=10)


def run(arguments, report):
    hosted_runner_only()
    require(sys.platform in ('win32', 'linux'), 'Unsupported desktop platform')
    output = arguments.output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    root = Path(tempfile.mkdtemp(prefix='eromi-acceptance-', dir=os.environ['RUNNER_TEMP']))
    install = root / 'install'
    env = os.environ.copy()
    if sys.platform == 'win32':
        if arguments.scenario == 'fresh':
            install = Path(os.environ['ProgramW6432']) / 'Eromi'
        support = Path(os.environ['APPDATA']) / 'com.example/hentai_library'
        candidate = single_asset(arguments.candidate, 'eromi_Setup_*_x64.exe')
        baseline_pattern = 'hentai_library_Setup_0.4.0_x64.exe'
    else:
        for variable, name in [('HOME', 'home'), ('XDG_DATA_HOME', 'data'),
                               ('XDG_CONFIG_HOME', 'config'), ('XDG_CACHE_HOME', 'cache')]:
            directory = root / name
            directory.mkdir()
            env[variable] = str(directory)
        env['GDK_BACKEND'] = 'x11'
        env['LIBGL_ALWAYS_SOFTWARE'] = '1'
        support = root / 'data/com.zoti321.hentailibrary'
        candidate = single_asset(arguments.candidate, 'candidate.tar.gz')
        baseline_pattern = 'hentai_library_0.4.0_linux_x64.tar.gz'
    executable = executable_path(install, sys.platform, candidate=True)
    old_executable = executable_path(install, sys.platform, candidate=False)
    require(not support.exists(), 'Data profile already exists; refusing to overwrite it')
    report.update({'scenario': arguments.scenario, 'platform': sys.platform,
                   'commit': os.environ.get('GITHUB_SHA'),
                   'baselineTag': os.environ.get('BASELINE_TAG', 'v0.4.0'),
                   'candidateSha256': hashlib.sha256(candidate.read_bytes()).hexdigest()})

    def install_package(package, label):
        if sys.platform == 'win32':
            install_windows(package, install, output / (label + '-installer.log'),
                            candidate=label == 'candidate')
        else:
            unpack(package, install, candidate=label == 'candidate')

    try:
        baseline = None
        if arguments.scenario == 'upgrade':
            old_asset = single_asset(arguments.baseline, baseline_pattern)
            report['baselineSha256'] = hashlib.sha256(old_asset.read_bytes()).hexdigest()
            install_package(old_asset, 'baseline')
            launch(old_executable, support, env, output / 'baseline-first-launch.log')
            fixture = Path(__file__).resolve().parents[3] / 'app/test/fixtures/thumbnail_bug/grayscale_cover.png'
            seed(support, root / 'media', fixture)
            seeded = snapshot(support)
            launch(old_executable, support, env, output / 'baseline-seeded-launch.log', backup_required=True)
            baseline = snapshot(support)
            require(not differences(seeded, baseline, migrated=False),
                    'Old app changed the seeded acceptance records or settings')
            require(any(item['containsSeededComic'] for item in baseline['backups'].values()),
                    'Actual old app did not export seeded metadata')
            write_json(output / 'before-upgrade.json', baseline)
            with connect(support) as database:
                with closing(sqlite3.connect(output / 'before-upgrade.sqlite')) as target:
                    database.backup(target)
        install_package(candidate, 'candidate')
        if sys.platform == 'win32':
            report['installerIdentity'] = windows_identity(install)
        for iteration in (1, 2):
            launch(executable, support, env, output / f'candidate-launch-{iteration}.log')
            current = snapshot(support)
            write_json(output / f'after-launch-{iteration}.json', current)
            if baseline is None:
                require(not current['tables']['libraries']['rows'], 'Fresh installation is not empty')
            else:
                failures = differences(baseline, current, migrated=True)
                write_json(output / f'differences-{iteration}.json', failures)
                require(not failures, '; '.join(failures))
            report[f'launch{iteration}'] = 'passed'
        report['result'] = 'passed'
    finally:
        if support.exists():
            shutil.copytree(support, output / 'synthetic-profile', dirs_exist_ok=True)


def main():
    parser = argparse.ArgumentParser()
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
                summary.write(f"### Desktop {arguments.scenario}: {report['result']}\n")
                summary.write(report.get('error', 'See evidence artifact for synthetic data, backups and logs.') + '\n')


if __name__ == '__main__':
    main()
