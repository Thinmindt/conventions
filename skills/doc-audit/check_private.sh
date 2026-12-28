#!/bin/bash
# Fail if a private term appears in a file git tracks or would add, or in the author, committer
# or message of a commit no remote has yet.
# The terms are each line of .private-terms (gitignored; # starts a comment) and whatever
# scripts/private_terms.sh prints, if the project has one. Gitignored files do not follow into a
# linked worktree, so there the main checkout's terms join the worktree's own, and with no list in
# either the check fails. A main checkout or a fresh clone with no list, as on CI, passes.
set -euo pipefail
cd "$(dirname "$0")/.."

fail() {
    echo "private terms: $*" >&2
    exit 1
}

dirs=$(git rev-parse --path-format=absolute --git-dir --git-common-dir) || fail "git rev-parse failed"
common=${dirs#*$'\n'}
# In a git hook GIT_DIR names the worktree wherever git runs, so the main checkout is asked for by
# its own git folder.
main=''
if [ "${dirs%$'\n'*}" != "$common" ]; then
    main=$(git -C "$common/.." --git-dir="$common" rev-parse --show-toplevel) ||
        fail "this worktree has no main checkout to read a list from; $common is bare"
    if [ -f scripts/private_terms.sh ] && [ ! -f "$main/scripts/private_terms.sh" ]; then
        fail "the main checkout, $main, has no scripts/private_terms.sh and this worktree does"
    fi
fi

# Each source ends with a newline of its own, so the next one's first term starts a line.
print_terms() {
    if [ -e "$1/.private-terms" ]; then
        sed '/^[[:space:]]*#/d' "$1/.private-terms" || fail "cannot read $1/.private-terms"
        echo
    fi
    if [ -f "$1/scripts/private_terms.sh" ]; then
        (cd "$1" && bash scripts/private_terms.sh) || fail "$1/scripts/private_terms.sh failed"
        echo
    fi
}
terms=$(mktemp)
commits=$(mktemp)
trap 'rm -f "$terms" "$commits"' EXIT
{
    print_terms .
    if [ -n "$main" ]; then print_terms "$main"; fi
} | sed 's/^[[:space:]]*//; s/[[:space:]]*$//; /^$/d' >"$terms"

if [ ! -s "$terms" ]; then
    if [ -e "${main:-.}/.private-terms" ]; then
        echo "private terms: the list is empty, nothing to search for"
        exit 0
    fi
    if [ -n "$main" ]; then
        fail "no list in this worktree or in the main checkout, $main;" \
            "put a .private-terms file there (an empty one if there is nothing to list)"
    fi
    echo "private terms: none configured, skipped"
    exit 0
fi

found=0
searched=0
git grep --untracked -I -n -i -w -F -f "$terms" -- . || searched=$?
case $searched in
    0) found=1 ;;
    1) ;;
    *) fail "git grep failed" ;;
esac
# A branch with no commits yet: HEAD names it and it does not resolve. On a damaged branch
# symbolic-ref fails too, and git log then says what is wrong.
if git symbolic-ref -q HEAD >/dev/null && ! git rev-parse -q --verify HEAD >/dev/null; then
    clear="no match in tracked files, and no commits yet"
else
    git log HEAD --not --remotes --format='%h %an <%ae> committed by %cn <%ce>%n%B' >"$commits" ||
        fail "git log failed"
    clear="none in tracked files or unpushed commits"
fi
if grep -i -w -F -f "$terms" "$commits"; then
    echo "(in an unpushed commit; see git log HEAD --not --remotes)"
    found=1
fi
if [ "$found" -eq 1 ]; then
    echo "private terms found above; move them to a gitignored file" >&2
    exit 1
fi
echo "private terms: $clear"
