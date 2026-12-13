#!/usr/bin/env bash
# Installs the pinned Flutter SDK into ~/flutter (Linux) and precaches web artifacts.
# Idempotent: re-running with the right version installed does nothing.
set -euo pipefail

VERSION="3.50.3"
DEST="${FLUTTER_HOME:-$HOME/flutter}"
URL="https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_${VERSION}-stable.tar.xz"

if [ -x "$DEST/bin/flutter" ] && "$DEST/bin/flutter" --version --suppress-analytics 2>/dev/null | grep -q "Flutter $VERSION "; then
  echo "Flutter $VERSION already installed at $DEST"
else
  for tool in curl tar xz unzip; do command -v "$tool" >/dev/null || { echo "missing: $tool" >&2; exit 1; }; done
  tmp="$(mktemp -d)"
  trap 'rm -rf "$tmp"' EXIT
  echo "Downloading Flutter $VERSION…"
  curl -fsSL "$URL" -o "$tmp/flutter.tar.xz"
  rm -rf "$DEST"
  mkdir -p "$(dirname "$DEST")"
  tar -xJf "$tmp/flutter.tar.xz" -C "$(dirname "$DEST")"
  [ "$(dirname "$DEST")/flutter" = "$DEST" ] || mv "$(dirname "$DEST")/flutter" "$DEST"
fi

# Running as root (containers) trips git's ownership check on the SDK checkout.
git config --global --get-all safe.directory | grep -qx "$DEST" || git config --global --add safe.directory "$DEST"

"$DEST/bin/flutter" config --no-analytics >/dev/null
"$DEST/bin/flutter" --disable-analytics >/dev/null 2>&1 || true
"$DEST/bin/flutter" precache --web
"$DEST/bin/flutter" --version
echo "Add to PATH: export PATH=\"$DEST/bin:\$PATH\""
