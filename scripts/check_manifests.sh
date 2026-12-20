#!/bin/bash
# The manifests and every skill's front matter, as the Claude Code on PATH reads them; CI installs
# the version in .github/workflows/check.yml. Skipped, with a message, where there is no claude.
# Run from the plugin's root, as scripts/check.sh does.
set -euo pipefail

if ! command -v claude >/dev/null; then
    echo "plugin validate: claude is not on PATH, skipped"
    exit 0
fi
for target in .claude-plugin/marketplace.json .claude-plugin/plugin.json skills; do
    if ! report=$(claude plugin validate --strict "$target" 2>&1); then
        echo "$report" >&2
        exit 1
    fi
done
echo "plugin validate: manifests and skills valid ($(claude --version))"
