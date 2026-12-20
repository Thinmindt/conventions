#!/bin/bash
# Fail if skills/, hooks/ or agents/ differ from origin/main and the version in
# .claude-plugin/plugin.json does not (README, "Updating"). Skipped, with a message, where there
# is no origin/main to compare with.
set -euo pipefail
cd "$(dirname "$0")/.."

# By commit id: Git Bash rewrites origin/main:<path> as a Windows path list before git sees it.
if ! main=$(git rev-parse -q --verify origin/main); then
    echo "version bump: no origin/main to compare with, skipped"
    exit 0
fi
if git diff --quiet "$main" -- skills hooks agents; then
    echo "version bump: nothing the plugin ships differs from origin/main"
    exit 0
fi
version() { python3 -c 'import json, sys; print(json.load(sys.stdin)["version"])'; }
before=$(git show "$main:.claude-plugin/plugin.json" | version)
now=$(version <.claude-plugin/plugin.json)
if [ "$before" = "$now" ]; then
    echo "skills/, hooks/ or agents/ differ from origin/main, but the version is still $now;" \
        "bump it in .claude-plugin/plugin.json" >&2
    exit 1
fi
echo "version bump: $before -> $now"
