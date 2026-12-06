#!/usr/bin/env bash
# Embed vendored pdfium inside the sandboxed macOS app, before Runner signing.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
VENDOR="${SCRIPT_DIR}/../../../core/vendor"
SOURCES=()
for arch in ${ARCHS:?ARCHS is required}; do
  case "$arch" in
    arm64) platform=macos-aarch64 ;;
    x86_64) platform=macos-x86_64 ;;
    *) echo "error: Unsupported macOS architecture: $arch" >&2; exit 1 ;;
  esac
  source_lib="${VENDOR}/${platform}/libpdfium.dylib"
  if [[ ! -f "$source_lib" ]]; then
    echo "error: Missing $source_lib; run core/vendor/fetch-native-deps.sh" >&2
    exit 1
  fi
  SOURCES+=("$source_lib")
done

DEST="${TARGET_BUILD_DIR}/${FRAMEWORKS_FOLDER_PATH}/libpdfium.dylib"
mkdir -p "$(dirname "$DEST")"
lipo -create "${SOURCES[@]}" -output "$DEST"
if [[ "${CODE_SIGNING_ALLOWED:-YES}" != "NO" ]]; then
  codesign --force --sign "${EXPANDED_CODE_SIGN_IDENTITY:--}" "$DEST"
fi
