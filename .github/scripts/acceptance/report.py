import json
import os
from pathlib import Path


def render(results, jobs, run_url):
    lines = [
        '# Installation / upgrade acceptance',
        '',
        f'Single workflow run: {run_url}',
        '',
        '| Job | Result | Failed step |',
        '| --- | --- | --- |',
    ]
    for job in jobs:
        failed = ', '.join(step['name'] for step in job.get('steps', [])
                           if step.get('conclusion') == 'failure')
        values = [f"[{job['name']}]({job['html_url']})",
                  job.get('conclusion') or job['status'], failed or '—']
        lines.append('| ' + ' | '.join(value.replace('|', r'\|').replace('\n', ' ')
                                       for value in values) + ' |')
    lines.extend([
        '',
        '## Required job groups',
        *[f"- {name}: {result['result']}" for name, result in results.items()],
        '',
        'Baseline: v0.4.0. Candidate: this workflow commit; acceptance version only.',
        'A failed build or skipped job is NOT installation / upgrade acceptance.',
        'Android is source-rebuilt data migration using a disposable shared test key. '
        'No release signing secrets are required. This is NOT published-APK signature '
        'continuity or a guarantee of in-place upgrades for existing installations.',
        'iOS is source-rebuilt simulator migration, NOT signed-device upgrade. '
        'The pinned ONNX Runtime 1.15.1 CocoaPods archives must remain downloadable; '
        'a missing archive is a dependency blocker, not evidence of data loss.',
        'Native icon appearance and motion remain manual.',
    ])
    return '\n'.join(lines) + '\n'


def main():
    results = json.loads(os.environ['RESULTS'])
    pages = json.loads(Path('acceptance-jobs.json').read_text(encoding='utf-8'))
    jobs = [job for page in pages for job in page['jobs'] if job['name'] != 'report']
    run_url = (f"{os.environ['GITHUB_SERVER_URL']}/{os.environ['GITHUB_REPOSITORY']}"
               f"/actions/runs/{os.environ['GITHUB_RUN_ID']}")
    report = render(results, jobs, run_url)
    Path('acceptance-summary.md').write_text(report, encoding='utf-8')
    with open(os.environ['GITHUB_STEP_SUMMARY'], 'a', encoding='utf-8') as summary:
        summary.write(report)
    if any(result['result'] != 'success' for result in results.values()):
        raise SystemExit('Acceptance incomplete; inspect the consolidated report and linked jobs')


if __name__ == '__main__':
    main()
