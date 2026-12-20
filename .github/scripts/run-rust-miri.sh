#!/usr/bin/env bash
# CI-only filtered Miri run for hentai-core lib tests (Nightly).
# Native FFI (pdfium / unrar / SQLite via sqlx) is out of Miri's interpreter.
# Lib tests that open SQLite/FFI use `#[cfg_attr(miri, ignore = "sqlite/FFI unavailable under miri")]`.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
CORE_MANIFEST="$REPO_ROOT/core/Cargo.toml"
TEST_FILTERS=(util::browse_query::tests:: util::html_entities::tests:: util::natural_sort::tests::)
export MIRIFLAGS="${MIRIFLAGS:--Zmiri-disable-isolation -Zmiri-ignore-leaks}"

usage() {
  cat <<'EOF'
用法: bash .github/scripts/run-rust-miri.sh

环境变量:
  MIRIFLAGS  传给 Miri（默认 -Zmiri-disable-isolation -Zmiri-ignore-leaks）

仅跑 hentai-core 的 browse_query、html_entities、natural_sort 单元测试。
图像处理、数据库、异步运行时、集成测与 FFI 路径不在 Miri 范围内。
EOF
}

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  usage
  exit 0
fi

if ! rustup run nightly miri --version >/dev/null 2>&1; then
  echo "nightly miri 不可用。运行: rustup toolchain install nightly --component miri rust-src" >&2
  exit 1
fi

for test_filter in "${TEST_FILTERS[@]}"; do
  echo "==> rust-miri ($test_filter)"
  cargo +nightly miri test \
    --manifest-path "$CORE_MANIFEST" \
    -p hentai-core \
    --lib "$test_filter"
done
