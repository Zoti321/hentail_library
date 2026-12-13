"""Validate file references used by agent-facing Markdown without editing files."""

from __future__ import annotations

import argparse
import json
import re
from pathlib import Path

from audit_agent_text import inventory


MARKDOWN_LINK = re.compile(r"\[[^\]]+\]\(([^)]+)\)")
CODE_PATH = re.compile(
    r"(?<![\w/.-])(?:\.\.?/|(?:app|core|docs|scripts|\.github|\.cursor)/)[^\s`),;]+"
)
ADR_ROW = re.compile(r"^\|\s*\[(\d{4})\]\(([^)]+)\)\s*\|.*\|\s*([^|]+?)\s*\|\s*$", re.M)
ADR_STATUS = re.compile(r"(?m)^## Status\s*\n+([^\n]+)")
def markdown_files(root: Path) -> list[Path]:
    return [root / row['path'] for row in inventory(root)]


def resolve_path(source: Path, target: str, root: Path, *, markdown: bool) -> Path | None:
    target = target.strip()
    if not target or target.startswith(("#", "http://", "https://", "mailto:")):
        return None
    target = target.split("#", 1)[0]
    # Markdown targets are relative to their file; literal code paths beginning
    # with a repository directory are relative to the repository root.
    root_relative = not markdown and target.startswith(
        ("app/", "core/", "docs/", "scripts/", ".github/", ".cursor/")
    )
    candidate = (root if root_relative else source.parent) / target
    candidate = candidate.resolve()
    try:
        candidate.relative_to(root.resolve())
    except ValueError:
        return None
    return candidate


def references(root: Path):
    for source in markdown_files(root):
        text = source.read_text(encoding="utf-8-sig")
        markdown_matches = list(MARKDOWN_LINK.finditer(text))
        for match in markdown_matches:
            target = match.group(1).strip()
            resolved = resolve_path(source, target, root, markdown=True)
            if resolved is not None:
                yield {
                    "source": source.relative_to(root).as_posix(),
                    "line": text[: match.start()].count("\n") + 1,
                    "kind": "markdown-link",
                    "target": target,
                    "exists": resolved.exists(),
                }
        for match in CODE_PATH.finditer(text):
            if any(link.start() <= match.start() < link.end() for link in markdown_matches):
                continue
            token = match.group(0).rstrip(".!?,;:)}]>\"'")
            if any(char in token for char in "{}*<>"):
                continue
            resolved = resolve_path(source, token, root, markdown=False)
            if resolved is not None and ("/" in token or "\\" in token):
                yield {
                    "source": source.relative_to(root).as_posix(),
                    "line": text[: match.start()].count("\n") + 1,
                    "kind": "code-path",
                    "target": token,
                    "exists": resolved.exists(),
                }


def adr_status_references(root: Path):
    """Check that the ADR index status category agrees with each source ADR."""
    index = root / 'docs/adr/README.md'
    if not index.is_file():
        return []
    text = index.read_text(encoding='utf-8-sig')
    rows = []
    for match in ADR_ROW.finditer(text):
        number, target, index_status = match.groups()
        path = resolve_path(index, target, root, markdown=True)
        if path is None or not path.is_file():
            continue  # The ordinary Markdown-link check reports a missing target.
        problem = None
        adr_text = path.read_text(encoding='utf-8-sig')
        heading = re.search(r"(?m)^# ADR-(\d{4}):", adr_text)
        status_match = ADR_STATUS.search(adr_text)
        if path.name[:4] != number or (heading is not None and heading.group(1) != number):
            problem = 'ADR number disagrees with linked filename or heading'
        elif len(re.findall(r'(?m)^## Status\s*$', adr_text)) != 1:
            problem = 'linked ADR must have exactly one ## Status'
        elif status_match is None:
            problem = 'linked ADR has no ## Status'
        else:
            source_status = status_match.group(1).strip()
            prefix = re.match(r"^(Accepted|Deprecated|Superseded by ADR-\d+)", source_status)
            if prefix is None or not index_status.strip().startswith(prefix.group(1)):
                problem = f"index status {index_status.strip()!r} does not start with source status {source_status!r}"
        rows.append({
            'source': 'docs/adr/README.md',
            'line': text[:match.start()].count('\n') + 1,
            'kind': 'adr-index-status',
            'target': target,
            'exists': problem is None,
            'detail': problem,
        })
    return rows


def reference_summary(rows):
    return {
        'markdown_links': sum(row['kind'] == 'markdown-link' for row in rows),
        'missing_markdown_links': sum(
            row['kind'] == 'markdown-link' and not row['exists'] for row in rows),
        'code_path_candidates': sum(row['kind'] == 'code-path' for row in rows),
        'missing_code_paths_informational': sum(
            row['kind'] == 'code-path' and not row['exists'] for row in rows),
        'adr_index_status_rows': sum(row['kind'] == 'adr-index-status' for row in rows),
        'adr_index_status_mismatches': sum(
            row['kind'] == 'adr-index-status' and not row['exists'] for row in rows),
        'default_failure_policy': 'missing Markdown links fail; literal code paths remain informational because ADRs and build-output references are historical or pattern-based.',
    }


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=Path(__file__).resolve().parents[1])
    parser.add_argument('--report-json', type=Path,
                        help='Write measured reference counts to a JSON artifact.')
    parser.add_argument(
        "--check-code-paths",
        action="store_true",
        help="Treat literal code paths as failures too; historical ADR paths are informational by default.",
    )
    args = parser.parse_args()
    rows = [*references(args.root), *adr_status_references(args.root)]
    if args.report_json:
        args.report_json.write_text(
            json.dumps(reference_summary(rows), indent=2) + '\n', encoding='utf-8')
    missing = [row for row in rows if not row["exists"] and row["kind"] in {"markdown-link", "adr-index-status"}]
    code_missing = [row for row in rows if not row["exists"] and row["kind"] == "code-path"]
    if args.check_code_paths:
        missing.extend(code_missing)
    for row in missing:
        print(f"{row['source']}:{row['line']}: {row['kind']} -> {row['target']}")
    print(
        f"markdown_links={sum(row['kind'] == 'markdown-link' for row in rows)} "
        f"missing={len(missing)} "
        f"code_path_candidates={sum(row['kind'] == 'code-path' for row in rows)} "
        f"code_path_missing_informational={len(code_missing)} "
        f"adr_index_status_rows={sum(row['kind'] == 'adr-index-status' for row in rows)} "
        f"adr_index_status_mismatches={sum(row['kind'] == 'adr-index-status' and not row['exists'] for row in rows)}"
    )
    return 1 if missing else 0


if __name__ == "__main__":
    raise SystemExit(main())
