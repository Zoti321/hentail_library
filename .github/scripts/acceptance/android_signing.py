import base64
import hashlib
import os
from pathlib import Path
import re
import subprocess
import tempfile

from data import require, write_json


def certificate_digest(output):
    matches = re.findall(r'^Signer #\d+ certificate SHA-256 digest: ([0-9a-fA-F]{64})$',
                         output, re.MULTILINE)
    require(len(matches) == 1, 'Expected exactly one APK signer; signing lineage requires explicit review')
    return matches[0].lower()


def main():
    report = {'result': 'blocked', 'scope': 'signing preflight only; no emulator upgrade performed'}
    try:
        require(os.environ.get('GITHUB_ACTIONS') == 'true'
                and os.environ.get('RUNNER_ENVIRONMENT') == 'github-hosted',
                'Signing preflight requires a disposable GitHub-hosted runner')
        sdk = Path(os.environ['ANDROID_HOME'])
        apksigner = sdk / 'build-tools/36.0.0/apksigner'
        apk = Path('baseline/hentai_library_0.4.0_android-arm64.apk')
        verified = subprocess.run([str(apksigner), 'verify', '--print-certs', str(apk)],
                                  text=True, capture_output=True, check=True)
        baseline_digest = certificate_digest(verified.stdout)
        report['baselineCertificateSha256'] = baseline_digest
        for variable in ('ANDROID_KEYSTORE_BASE64', 'ANDROID_KEYSTORE_PASSWORD',
                         'ANDROID_KEY_ALIAS', 'ANDROID_KEY_PASSWORD'):
            require(bool(os.environ.get(variable)),
                    'Missing signing configuration: ' + variable + '; debug fallback is not acceptance')
        secret_directory = Path(tempfile.mkdtemp(prefix='eromi-signing-', dir=os.environ['RUNNER_TEMP']))
        keystore = secret_directory / 'release.jks'
        keystore.write_bytes(base64.b64decode(os.environ['ANDROID_KEYSTORE_BASE64'], validate=True))
        keystore.chmod(0o600)
        exported = subprocess.run([
            'keytool', '-exportcert', '-keystore', str(keystore),
            '-storepass:env', 'ANDROID_KEYSTORE_PASSWORD',
            '-alias', os.environ['ANDROID_KEY_ALIAS'],
        ], capture_output=True, check=False)
        require(exported.returncode == 0, 'Unable to export configured public signing certificate')
        configured_digest = hashlib.sha256(exported.stdout).hexdigest()
        report['configuredCertificateSha256'] = configured_digest
        require(configured_digest == baseline_digest,
                'Configured signing certificate differs from actual published baseline. '
                'Do not uninstall, clear data, re-sign the baseline or bypass platform validation.')
        report['result'] = 'passed'
    except Exception as error:
        report['error'] = str(error)
        raise
    finally:
        write_json(Path('evidence/android-signing.json'), report)
        if os.environ.get('GITHUB_STEP_SUMMARY'):
            with open(os.environ['GITHUB_STEP_SUMMARY'], 'a', encoding='utf-8') as summary:
                summary.write(f"### Android signing preflight: {report['result']}\n")
                summary.write(report.get('error', report['scope']) + '\n')


if __name__ == '__main__':
    main()
