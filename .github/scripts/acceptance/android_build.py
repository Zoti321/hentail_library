import argparse
import hashlib
import json
import os
from pathlib import Path
import secrets
import shutil
import subprocess

from android_signing import certificate_digest
from data import require, write_json
from desktop import hosted_runner_only


BASELINE_TAG = 'v0.4.0'
SCOPE = 'source-rebuilt Android data migration; NOT published-APK signature continuity'


def command(*arguments, **kwargs):
    return subprocess.run(list(map(str, arguments)), capture_output=True, check=True, **kwargs)


def properties(key, password):
    require('\n' not in str(key) and '\r' not in str(key), 'Invalid test keystore path')
    key_path = str(key).replace('\\', '\\\\').replace(' ', '\\ ')
    return (f'storeFile={key_path}\nstorePassword={password}\n'
            f'keyAlias=acceptance-only\nkeyPassword={password}\n')


def prepare():
    hosted_runner_only()
    baseline = Path('android-baseline')
    key = Path(os.environ['RUNNER_TEMP']) / 'eromi-migration-only.p12'
    require(not key.exists(), 'Refusing to replace an existing signing key')
    password = secrets.token_urlsafe(32)
    environment = dict(os.environ, EROMI_MIGRATION_KEY_PASSWORD=password)
    command('keytool', '-genkeypair', '-keystore', key, '-storetype', 'PKCS12',
            '-storepass:env', 'EROMI_MIGRATION_KEY_PASSWORD',
            '-keypass:env', 'EROMI_MIGRATION_KEY_PASSWORD',
            '-alias', 'acceptance-only', '-keyalg', 'RSA', '-keysize', '2048',
            '-validity', '7', '-dname', 'CN=Eromi disposable migration test', env=environment)
    key.chmod(0o600)
    for source in (Path('.'), baseline):
        path = source / 'app/android/key.properties'
        require(not path.exists(), 'Refusing to replace an existing signing configuration')
        path.write_text(properties(key, password), encoding='utf-8')
        path.chmod(0o600)


def signer(apk):
    executable = Path(os.environ['ANDROID_HOME']) / 'build-tools/36.0.0/apksigner'
    return certificate_digest(command(executable, 'verify', '--print-certs', apk,
                                      text=True).stdout)


def record():
    hosted_runner_only()
    old_commit = command('git', '-C', 'android-baseline', 'rev-parse', 'HEAD', text=True).stdout.strip()
    tag_commit = command('git', '-C', 'android-baseline', 'rev-parse',
                         BASELINE_TAG + '^{commit}', text=True).stdout.strip()
    require(old_commit == tag_commit, 'Baseline checkout differs from pinned release tag')
    current_commit = command('git', 'rev-parse', 'HEAD', text=True).stdout.strip()
    require(current_commit == os.environ['GITHUB_SHA'], 'Candidate checkout differs from workflow commit')
    apk_path = 'app/build/app/outputs/flutter-apk/app-release.apk'
    baseline = Path('android-baseline') / apk_path
    candidate = Path(apk_path)
    certificate = signer(baseline)
    require(signer(candidate) == certificate, 'Migration APKs must use the same disposable test key')
    provenance = {
        'origin': 'source-rebuilt', 'scope': SCOPE, 'tag': BASELINE_TAG,
        'commit': old_commit, 'candidateCommit': current_commit, 'platform': 'android-x86_64',
        'baselineSha256': hashlib.sha256(baseline.read_bytes()).hexdigest(),
        'candidateSha256': hashlib.sha256(candidate.read_bytes()).hexdigest(),
        'testCertificateSha256': certificate,
        'baselineDataCodeModified': False,
    }
    for name, apk in (('android-baseline', baseline), ('android-candidate', candidate)):
        output = Path('dist') / name
        output.mkdir(parents=True, exist_ok=True)
        shutil.copy2(apk, output / 'app-release.apk')
        write_json(output / 'provenance.json', provenance)


def verify_provenance(directory, apk, candidate, expected_baseline=None):
    provenance = json.loads((directory / 'provenance.json').read_text(encoding='utf-8'))
    require(provenance['origin'] == 'source-rebuilt' and provenance['tag'] == BASELINE_TAG
            and provenance['platform'] == 'android-x86_64', 'Unexpected Android migration source')
    require(provenance['candidateCommit'] == os.environ['GITHUB_SHA'],
            'Android artifact does not match candidate commit')
    require(provenance['baselineDataCodeModified'] is False,
            'Unexpected baseline data changes')
    if expected_baseline is not None:
        require(provenance['commit'] == expected_baseline,
                'Android baseline source does not match pinned release tag')
    digest_key = 'candidateSha256' if candidate else 'baselineSha256'
    require(provenance[digest_key] == hashlib.sha256(apk.read_bytes()).hexdigest(),
            'Android APK does not match recorded build output')
    return provenance


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('stage', choices=['prepare', 'record'])
    arguments = parser.parse_args()
    if arguments.stage == 'prepare':
        prepare()
    else:
        record()
