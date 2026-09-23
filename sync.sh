#!/usr/bin/env bash
# Sync this release copy from the moonloader working copy (source of truth).
# Run after testing changes in-game: ./sync.sh
set -euo pipefail
SRC="/mnt/data/Games/samp-0.3.7/moonloader"
DST="$(cd "$(dirname "$0")" && pwd)"
cp -v "$SRC/autobind.lua" "$DST/autobind.lua"
rm -rf "$DST/lib/autobind" "$DST/lib/akacross" "$DST/docs"
mkdir -p "$DST/lib/autobind" "$DST/lib/akacross" "$DST/docs"
cp -av "$SRC"/lib/autobind/. "$DST/lib/autobind/"
cp -av "$SRC"/lib/akacross/. "$DST/lib/akacross/"
# Manifests are release outputs; never carry the game install's cached hashes.
find "$DST/lib" -name manifest.lua -type f -delete
cp -v "$SRC/LICENSE" "$DST/LICENSE" 2>/dev/null || true
cp -v "$SRC/README.md" "$DST/README.md" 2>/dev/null || true
cp -v "$SRC/RELEASE.md" "$DST/RELEASE.md" 2>/dev/null || true
cp -v "$SRC/CHANGELOG.md" "$DST/CHANGELOG.md" 2>/dev/null || true
cp -v "$SRC/changelog.json" "$DST/changelog.json" 2>/dev/null || true
cp -v "$SRC"/docs/*.md "$DST/docs/" 2>/dev/null || true
echo "Release copy synced from moonloader working copy."
