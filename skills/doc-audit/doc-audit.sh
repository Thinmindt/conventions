#!/bin/bash
# check: SessionStart hook; says when 2000 or more lines (DOC_AUDIT_CHANGED_LINES) of this
#        project's tracked files have changed since its last documentation audit, or when no audit
#        commit is reachable. Silent for a directory with neither CLAUDE.md nor docs/, and outside
#        git, where an audit cannot be recorded.
# mark:  prints the trailer that records an audit; the audit's last commit carries it.
set -euo pipefail

project=${CLAUDE_PROJECT_DIR:-$PWD}
git=(git -C "$project")
cannot_tell="so whether a documentation audit is due cannot be told here."

case ${1:-} in
mark)
    echo "Doc-Audit: $(date +%F)"
    ;;
check)
    [ -f "$project/CLAUDE.md" ] || [ -d "$project/docs" ] || exit 0
    if ! "${git[@]}" rev-parse --git-dir >/dev/null 2>&1; then
        [ -e "$project/.git" ] || exit 0
        echo "git cannot read this repository, $cannot_tell"
        exit 0
    fi
    threshold=${DOC_AUDIT_CHANGED_LINES:-2000}
    offer="Offer the owner the conventions doc-audit skill in one line early in the session;"
    offer="$offer do not start it unasked."
    # The newest commit that carries the trailer in its trailer block; the same line elsewhere in
    # a message records nothing. One match at a time, so the walk stops at the newest audit.
    found=''
    if "${git[@]}" rev-parse -q --verify HEAD >/dev/null; then
        skip=0
        while :; do
            found=$("${git[@]}" log -1 --skip="$skip" --grep='^Doc-Audit: ' \
                --format='%H %(trailers:key=Doc-Audit,valueonly)')
            if [ -z "$found" ] || [ -n "${found#* }" ]; then
                break
            fi
            skip=$((skip + 1))
        done
    fi
    if [ -z "$found" ]; then
        if [ "$("${git[@]}" rev-parse --is-shallow-repository)" = true ]; then
            echo "This is a shallow clone with no documentation audit commit in reach, $cannot_tell"
        else
            echo "No documentation audit is recorded for this project. $offer"
        fi
        exit 0
    fi
    # Counting the change would fetch the audit's files from the remote. Older git marks a partial
    # clone with extensions.partialClone, newer git with remote.<name>.promisor only.
    partial='^(extensions\.partialclone|remote\..*\.promisor)$'
    if "${git[@]}" config --get-regexp "$partial" >/dev/null; then
        echo "This is a partial clone, $cannot_tell"
        exit 0
    fi
    read -r audit day <<<"$found"
    changed=$("${git[@]}" diff --numstat "$audit" |
        awk '{ added += $1; removed += $2 } END { print added + removed }')
    [ "$changed" -lt "$threshold" ] && exit 0
    echo "Since the documentation audit of $day, $changed lines of tracked files have changed" \
        "(threshold $threshold). $offer"
    ;;
*)
    echo "usage: doc-audit.sh check|mark" >&2
    exit 2
    ;;
esac
