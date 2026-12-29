#!/usr/bin/env bash
set -euo pipefail

# Resolve the exact directory where this script lives (no hardcoded paths)
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MANIFEST="$SCRIPT_DIR/manifest.json"

if [[ ! -f "$MANIFEST" ]]; then
  echo "Error: manifest.json not found in $SCRIPT_DIR" >&2
  exit 1
fi

# Read plugin ID dynamically from manifest.json (fallback to folder name)
if command -v jq >/dev/null 2>&1; then
  PLUGIN_ID=$(jq -r '.id // empty' "$MANIFEST")
else
  PLUGIN_ID=$(grep -oP '"id"\s*:\s*"\K[^"]+' "$MANIFEST" || true)
fi

if [[ -z "$PLUGIN_ID" ]]; then
  PLUGIN_ID="$(basename "$SCRIPT_DIR")"
fi

TARGET_DIR="$HOME/.config/omarchy/plugins/$PLUGIN_ID"

echo "==> Validating $PLUGIN_ID in $SCRIPT_DIR..."
if command -v omarchy >/dev/null 2>&1; then
  omarchy plugin validate "$SCRIPT_DIR"
fi

if command -v qmllint >/dev/null 2>&1 && [[ -n "${OMARCHY_PATH:-}" ]]; then
  qmllint -I "$OMARCHY_PATH/shell" "$SCRIPT_DIR"/*.qml
fi

echo "==> Installing clean copy to $TARGET_DIR..."
rm -rf "$TARGET_DIR"
mkdir -p "$TARGET_DIR"

# Copy all files except .git, dev scripts, and any symlinks
if command -v rsync >/dev/null 2>&1; then
  rsync -a --no-links \
    --exclude='.git/' \
    --exclude='.github/' \
    --exclude="$(basename "${BASH_SOURCE[0]}")" \
    "$SCRIPT_DIR/" "$TARGET_DIR/"
else
  cp -r "$SCRIPT_DIR/." "$TARGET_DIR/"
  rm -rf "$TARGET_DIR/.git" "$TARGET_DIR/.github" "$TARGET_DIR/$(basename "${BASH_SOURCE[0]}")"
fi
chmod 755 "$TARGET_DIR/bin/omadot"

echo "==> Enabling $PLUGIN_ID..."
if command -v omarchy >/dev/null 2>&1; then
  omarchy plugin enable "$PLUGIN_ID" >/dev/null 2>&1 || true
fi

if command -v omarchy >/dev/null 2>&1; then
  echo "==> Restarting Omarchy shell to load fresh plugin QML..."
  omarchy restart shell
elif command -v omarchy-shell >/dev/null 2>&1 && omarchy-shell shell ping >/dev/null 2>&1; then
  omarchy-shell shell reloadPlugins
fi

echo "Done! $PLUGIN_ID is updated and active."

