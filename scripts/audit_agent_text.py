"""Inventory repository text without changing or removing source files."""

import argparse
import csv
import hashlib
import json
import os
import re
import subprocess
from pathlib import Path


GENERATED_AUDIT_FILES = {
    'docs/engineering/agent-text-audit.md',
    'docs/engineering/agent-text-ablation-results.json',
    'docs/engineering/agent-text-summary.json',
    'docs/engineering/agent-text-inventory.csv',
    'docs/engineering/agent-text-reference-check.json',
    'docs/engineering/agent-text-reviewed.json',
    'docs/engineering/agent-text-skill-references.csv',
    'docs/engineering/agent-text-statements.ndjson',
}

# Unrelated user work excluded from this audit by the task handoff.
EXCLUDED_SOURCE_DIRS = {'docs/research', 'static/branding'}


def excluded_source(name):
    return any(name == folder or name.startswith(folder + '/')
               for folder in EXCLUDED_SOURCE_DIRS)


def inventory(root: Path):
    names = set(subprocess.check_output(
        ['git', 'ls-files', '--cached', '--others', '--exclude-standard', '-z'],
        cwd=root,
    ).decode().split('\0'))
    # Ignored nested instructions still apply to agents. Query exact instruction
    # names without admitting every ignored Markdown file from build/vendor trees.
    names.update(subprocess.check_output(
        ['git', 'ls-files', '--others', '--ignored', '--exclude-standard', '-z',
         '--', 'AGENTS.md', '**/AGENTS.md', 'CLAUDE.md', '**/CLAUDE.md',
         '.cursorrules', '**/.cursorrules'], cwd=root,
    ).decode().split('\0'))
    # Agent configuration is often ignored by Git; inspect text there too.
    for folder in ('.cursor', '.agents', '.codex', '.claude'):
        if (root / folder).is_dir():
            for item in (root / folder).rglob('*'):
                if item.is_file() and (
                    item.suffix.lower() in ('.md', '.mdc') or item.name == '.cursorrules'
                ):
                    names.add(item.relative_to(root).as_posix())
    rows = []
    for name in sorted(names):
        if name in GENERATED_AUDIT_FILES or excluded_source(name):
            continue
        path = root / name
        if not path.is_file() or not (
            path.suffix.lower() in ('.md', '.mdc') or path.name == '.cursorrules'
        ):
            continue
        data = path.read_bytes()
        if name.startswith('docs/adr/'):
            kind = 'decision-history'
        elif '/skills/' in name and '/references/' in name:
            kind = 'skill-reference'
        elif '/skills/' in name:
            kind = 'skill'
        elif name.endswith(('AGENTS.md', 'CLAUDE.md', '.mdc', '.cursorrules')):
            kind = 'instruction'
        else:
            kind = 'reference'
        rows.append(dict(path=name, bytes=len(data), sha256=hashlib.sha256(data).hexdigest(), kind=kind))
    return rows


def review_hash(source: Path):
    """Hash UTF-8 text with canonical LF endings, independent of Git checkout."""
    return hashlib.sha256(source.read_text(encoding='utf-8-sig').encode('utf-8')).hexdigest()


def load_reviews(root: Path):
    """Validate semantic reviews against the exact source they describe."""
    reviewed = {}
    checked_evidence = set()
    register = root / 'docs/engineering/agent-text-reviewed.json'
    if register.is_file():
        data = json.loads(register.read_text(encoding='utf-8'))
        reviews = data.get('source_reviews', [])
        if data.get('reader_review'):
            reviews = [data['reader_review'], *reviews]
        for review in reviews:
            source = root / review['source']
            if not source.resolve().is_relative_to(root.resolve()):
                raise ValueError(f"Review source escapes repository: {review['source']}")
            if review_hash(source) != review['sha256']:
                raise ValueError(f"Review is stale: {review['source']}; review the changed source before regenerating.")
            lines = source.read_text(encoding='utf-8-sig').splitlines()
            for record in review['records']:
                if not 1 <= record['line'] <= len(lines) or lines[record['line'] - 1] != record['text']:
                    raise ValueError(f"Review line does not match: {review['source']}:{record['line']}")
                key = (review['source'], record['line'], record['text'])
                if key in reviewed:
                    raise ValueError(f'Duplicate review: {key[:2]}')
                if record['category'] not in {'judgment', 'mechanizable', 'code-duplicate'}:
                    raise ValueError(f'Unknown review category: {key[:2]}')
                if not record.get('reason') or not record.get('disposition'):
                    raise ValueError(f'Incomplete review: {key[:2]}')
                for evidence in record.get('evidence', []):
                    if evidence in checked_evidence:
                        continue
                    target = (root / evidence).resolve()
                    if not target.is_relative_to(root.resolve()):
                        raise ValueError(f'Review evidence escapes repository: {evidence}')
                    if not target.exists():
                        raise ValueError(f'Review evidence is missing: {evidence}')
                    checked_evidence.add(evidence)
                reviewed[key] = record
    return reviewed


def statements(root: Path, rows):
    """Lossless nonblank-line register; labels are triage, never deletion authority."""
    reviewed = load_reviews(root)
    for row in rows:
        fenced = False
        for line, text in enumerate((root / row['path']).read_text(encoding='utf-8-sig').splitlines(), 1):
            if not text.strip():
                continue
            if text.lstrip().startswith('```'):
                fenced = not fenced
            # ADRs and the glossary are definitions or historical rationale. Their
            # imperative-looking prose is not evidence that a code check can replace
            # the meaning, so keep it in the judgment bucket for human review.
            if row['kind'] == 'decision-history' or row['path'] == 'GLOSSARY.md':
                category, reason = 'judgment', 'Historical decision or domain definition; provisional label, review against current code and tests.'
            elif fenced or text.lstrip().startswith(('```', '#', '---', '|---')):
                category, reason = 'judgment', 'Structural/example content; review in its enclosing section.'
            elif re.search(r'\b(test/|analysis_options|pubspec|Cargo\.toml|\.github/workflows)', text):
                category, reason = 'code-duplicate', 'Names executable sources; verify semantic equivalence before pruning.'
            elif re.search(r'\b(must|never|only|always|do not|forbid|reject|enforce)\b', text, re.I):
                category, reason = 'mechanizable', 'Normative candidate; requires a red-capable behavioral or AST check.'
            else:
                category, reason = 'judgment', 'No proven executable equivalent; not evidence of irreducibility.'
            record = reviewed.get((row['path'], line, text))
            if record:
                yield dict(path=row['path'], line=line, text=text,
                           category=record['category'],
                           status=('section-disposition' if record.get('review_level') == 'section-disposition' else 'reviewed'),
                           reason=record['reason'], disposition=record['disposition'],
                           evidence=record['evidence'])
            else:
                yield dict(path=row['path'], line=line, text=text, category=category,
                           status='unreviewed', reason=reason, disposition='pending-evidence')


def repo_mentions(root: Path, rows):
    """Count static repository references; this is not runtime open-history evidence."""
    text_files = []
    for directory, folders, files in os.walk(root):
        parent = Path(directory)
        folders[:] = [name for name in folders
                      if name not in {'.git', '.dart_tool', 'build', 'target'}
                      and not excluded_source((parent / name).relative_to(root).as_posix())]
        for name in files:
            path = parent / name
            if path.relative_to(root).as_posix() in GENERATED_AUDIT_FILES or path.suffix.lower() not in {'.md', '.mdc', '.yaml', '.yml', '.txt', '.json'}:
                continue
            try:
                text_files.append(path.read_text(encoding='utf-8-sig'))
            except (OSError, UnicodeDecodeError):
                continue
    output = []
    for row in rows:
        if row['kind'] != 'skill':
            continue
        name = Path(row['path']).parent.name
        needle = row['path'].replace('\\', '/')
        output.append(dict(path=row['path'], skill=name,
                           exact_path_mentions=sum(content.count(needle) for content in text_files)))
    return output


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--root', type=Path, default=Path(__file__).resolve().parents[1])
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument('--output', type=Path)
    mode.add_argument('--check-reviews', action='store_true',
                      help='Validate source hashes, quotations and evidence paths without writing artifacts.')
    args = parser.parse_args()
    if args.check_reviews:
        if not (args.root / 'docs/engineering/agent-text-reviewed.json').is_file():
            parser.error('The semantic review register is missing.')
        records = list(load_reviews(args.root).values())
        section_count = sum(record.get('review_level') == 'section-disposition'
                            for record in records)
        print(json.dumps(dict(validated_dispositions=len(records),
                              reviewed_lines=len(records) - section_count,
                              section_disposition_lines=section_count)))
        return
    # Validate before writing any output, so a stale review cannot leave a
    # partially refreshed inventory behind.
    load_reviews(args.root)
    args.output.mkdir(parents=True, exist_ok=True)
    rows = inventory(args.root)
    with (args.output / 'agent-text-inventory.csv').open('w', newline='', encoding='utf-8') as out:
        writer = csv.DictWriter(out, fieldnames=['path', 'bytes', 'sha256', 'kind'])
        writer.writeheader()
        writer.writerows(rows)
    count = 0
    reviewed_count = 0
    section_count = 0
    categories = {}
    with (args.output / 'agent-text-statements.ndjson').open('w', encoding='utf-8') as out:
        for item in statements(args.root, rows):
            out.write(json.dumps(item, ensure_ascii=False) + '\n')
            count += 1
            reviewed_count += item['status'] == 'reviewed'
            section_count += item['status'] == 'section-disposition'
            categories[item['category']] = categories.get(item['category'], 0) + 1
    with (args.output / 'agent-text-skill-references.csv').open('w', newline='', encoding='utf-8') as out:
        writer = csv.DictWriter(out, fieldnames=['path', 'skill', 'exact_path_mentions'])
        writer.writeheader()
        writer.writerows(repo_mentions(args.root, rows))
    summary = dict(files=len(rows), bytes=sum(r['bytes'] for r in rows),
                   nonblank_lines=count, reviewed_lines=reviewed_count,
                   section_disposition_lines=section_count,
                   unreviewed_lines=count - reviewed_count - section_count,
                   pending_semantic_review_lines=count - reviewed_count, categories=categories,
                   classification='heuristic triage, not a completed semantic audit')
    (args.output / 'agent-text-summary.json').write_text(json.dumps(summary, indent=2), encoding='utf-8')
    print(json.dumps(summary))


if __name__ == '__main__':
    main()
