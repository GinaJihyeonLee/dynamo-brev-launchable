#!/bin/bash
# Keep the paired notebook (.ipynb) and markdown (.md) guides in sync (jupytext).
#
# Usage:
#   ./sync-notebooks.sh                 sync all guides (newest file wins)
#   ./sync-notebooks.sh <file.md|ipynb> sync one guide
#
# Requires: pip install jupytext

set -euo pipefail
cd "$(dirname "$0")/.."

if ! command -v jupytext >/dev/null; then
    echo "jupytext not found - install it with: pip install jupytext" >&2
    exit 1
fi

if [ -z "${1:-}" ]; then
    echo "🔄 Syncing all guides..."
    jupytext --sync [0-9][0-9]-*.md
else
    echo "🔄 Syncing $1..."
    jupytext --sync "$1"
fi
echo "✓ Done"
