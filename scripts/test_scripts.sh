#!/bin/bash
# Exercises doc-audit.sh, build-item.sh, the check_private.sh and check_secrets.sh templates,
# check_examples.sh and check_version.sh in throwaway directories.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
failures=0

expect() {
    local name=$1 want=$2 got=$3
    if [ "$want" = "$got" ]; then
        echo "ok   $name"
    else
        echo "FAIL $name: wanted $want, got $got"
        failures=$((failures + 1))
    fi
}

# doc-audit.sh: silent without docs or outside git; reminds when no audit commit is reachable, is
# quiet right after one, and reminds once the default 2000 lines have changed since it. A line
# that is not a trailer is not an audit. Where git refuses the repository, or a shallow or partial
# clone hides what is needed, it says it cannot tell.
audit=$root/skills/doc-audit/doc-audit.sh
trailer=$(bash "$audit" mark)
day=${trailer#Doc-Audit: }
expect "doc-audit: mark prints the trailer" yes \
    "$([[ $trailer =~ ^Doc-Audit:\ [0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] && echo yes)"
mkdir -p "$work/nodocs" "$work/project/docs"
expect "doc-audit: no docs, no reminder" "" "$(CLAUDE_PROJECT_DIR=$work/nodocs bash "$audit" check)"
export CLAUDE_PROJECT_DIR=$work/project
reminder() { bash "$audit" check | grep "$1" >/dev/null && echo yes; }
expect "doc-audit: docs but no repository, silent" "" "$(bash "$audit" check 2>&1)"
git -C "$work/project" init -q -b main
git -C "$work/project" config user.name Tester
git -C "$work/project" config user.email tester@example.org
expect "doc-audit: a repository with no commits, reminder and nothing else" \
    "No documentation audit is recorded for this project." \
    "$(bash "$audit" check 2>&1 | sed 's/\. Offer .*/./')"
seq 20 >"$work/project/docs/notes.md"
git -C "$work/project" add -A
git -C "$work/project" commit -q -m "first"
expect "doc-audit: no audit commit, reminder" yes "$(reminder 'No documentation audit')"
git -C "$work/project" commit -q --allow-empty -m "Audit the documentation" --trailer "$trailer"
expect "doc-audit: just audited, no reminder" "" "$(bash "$audit" check)"
seq 21 32 >>"$work/project/docs/notes.md"
expect "doc-audit: a threshold passed, reminder with date and count" yes \
    "$(DOC_AUDIT_CHANGED_LINES=10 reminder "audit of $day, 12 lines of tracked files")"
# Regression, git-bash-mark-unseen-by-hook: an audit recorded from Git Bash went unseen by the
# SessionStart hook, which Claude Code on Windows runs with a C:\X project path.
if command -v cygpath >/dev/null; then
    windows_path=$(cygpath -w "$work/project")
    expect "doc-audit regression: git-bash-mark-unseen-by-hook, under the threshold" "" \
        "$(CLAUDE_PROJECT_DIR=$windows_path bash "$audit" check)"
    expect "doc-audit regression: git-bash-mark-unseen-by-hook, the audit found" yes \
        "$(CLAUDE_PROJECT_DIR=$windows_path DOC_AUDIT_CHANGED_LINES=10 reminder "audit of $day")"
fi
seq 33 2019 >>"$work/project/docs/notes.md"
expect "doc-audit: 1999 lines changed, under the default" "" "$(bash "$audit" check)"
echo 2020 >>"$work/project/docs/notes.md"
expect "doc-audit: 2000 lines changed, the default reminds" yes "$(reminder ', 2000 lines of')"
git -C "$work/project" commit -q -am "more notes"
git -C "$work/project" commit -q --allow-empty -m "Describe the audit trailer" \
    -m "Doc-Audit: 2026-01-01" -m "A line like the one above, in the body, records nothing."
expect "doc-audit: a Doc-Audit line outside the trailers is not an audit" yes \
    "$(reminder "audit of $day, 2000 lines")"
git clone -q --depth 1 "file://$work/project" "$work/shallow"
expect "doc-audit: shallow clone hides the audit, cannot tell" yes \
    "$(CLAUDE_PROJECT_DIR=$work/shallow reminder 'shallow clone')"
git -C "$work/project" config uploadpack.allowFilter true
git clone -q --filter=blob:none "file://$work/project" "$work/partial"
expect "doc-audit: partial clone, cannot tell" yes \
    "$(CLAUDE_PROJECT_DIR=$work/partial reminder 'partial clone')"
git clone -q "$work/project" "$work/refused"
git -C "$work/refused" config core.repositoryformatversion 1
git -C "$work/refused" config extensions.unknownToGit true
expect "doc-audit: git refuses the repository, cannot tell" yes \
    "$(CLAUDE_PROJECT_DIR=$work/refused reminder 'git cannot read')"
git clone -q "$work/project" "$work/oldpartial"
git -C "$work/oldpartial" config core.repositoryformatversion 1
git -C "$work/oldpartial" config extensions.partialClone origin
expect "doc-audit: partial clone as older git marks it, cannot tell" yes \
    "$(CLAUDE_PROJECT_DIR=$work/oldpartial reminder 'partial clone')"
git -C "$work/project" commit -q --allow-empty -m "Audit again" --trailer "$trailer"
expect "doc-audit: a second audit, no reminder" "" "$(bash "$audit" check 2>&1)"
# The history before the newest audit is not read: with a commit there missing, check still works.
git -C "$work/project" commit -q --allow-empty -m "after the audit"
git -C "$work/project" commit -q --allow-empty -m "and after that"
git -C "$work/project" commit -q --allow-empty -m "Audit once more" --trailer "$trailer"
unread=$(git -C "$work/project" rev-parse HEAD~2)
rm -f "$work/project/.git/objects/${unread:0:2}/${unread:2}"
expect "doc-audit: the history before the audit is not read" "" "$(bash "$audit" check 2>&1)"
unset CLAUDE_PROJECT_DIR

# check_manifests.sh: skipped with a message where there is no claude; where there is one, a
# skill with no front matter fails the step.
manifests=$root/scripts/check_manifests.sh
mkdir -p "$work/empty-path" "$work/badplugin/skills/one"
cp -r "$root/.claude-plugin" "$work/badplugin/"
echo "A skill with no front matter." >"$work/badplugin/skills/one/SKILL.md"
expect "check_manifests: no claude, skipped" "plugin validate: claude is not on PATH, skipped" \
    "$(cd "$work/badplugin" && PATH=$work/empty-path "$BASH" "$manifests")"
if command -v claude >/dev/null; then
    status=0
    report=$(cd "$work/badplugin" && bash "$manifests" 2>&1) || status=$?
    expect "check_manifests: a skill with no front matter fails, saying why" "1 yes" \
        "$status $(grep -q 'No frontmatter block' <<<"$report" && echo yes)"
else
    echo "skip check_manifests: claude is not on PATH"
fi

# build-item.sh locate: needs a workbench path, finds an item by id, refuses one that is not
# ToDo or In progress. gates: runs scripts/check.sh, fails when there is nothing to run.
build=$root/skills/build-item/build-item.sh
wb=$work/workbench
mkdir -p "$wb/projects/bird-counter/items" "$work/config"
printf -- '---\nid: bird-counter-7\nproject: bird-counter\nstate: ToDo\n---\n# Count birds\n' >"$wb/projects/bird-counter/items/bird-counter-7.md"
printf -- '---\nid: bird-counter-8\nstate: Done\n---\n' >"$wb/projects/bird-counter/items/bird-counter-8.md"
locate() { env -u WORKBENCH XDG_CONFIG_HOME="$work/config" "$@" bash "$build" locate "${id:-bird-counter-7}" 2>&1 || true; }
expect "build-item: no workbench configured" yes \
    "$(locate | grep -q 'no workbench configured' && echo yes)"
expect "build-item: WORKBENCH set, item found" "item=$wb/projects/bird-counter/items/bird-counter-7.md" \
    "$(locate WORKBENCH="$wb" | head -n1)"
mkdir -p "$work/config/conventions"
printf '%s\n' "$wb" >"$work/config/conventions/workbench"
expect "build-item: path from the config file" "lessons=$wb/review-lessons.md" \
    "$(locate | sed -n 3p)"
expect "build-item: a Done item is refused" yes \
    "$(id=bird-counter-8 locate | grep -q 'is Done, not ToDo' && echo yes)"
expect "build-item: a missing item is refused" yes \
    "$(id=bird-counter-9 locate | grep -q 'no item bird-counter-9' && echo yes)"
gated=$work/gated
mkdir -p "$gated/scripts"
gates() { (cd "$gated" && bash "$build" gates >/dev/null 2>&1 && echo pass || echo fail); }
expect "build-item: no gate found" fail "$(gates)"
printf '#!/bin/bash\nexit 0\n' >"$gated/scripts/check.sh"
expect "build-item: check.sh passes" pass "$(gates)"
printf '#!/bin/bash\nexit 1\n' >"$gated/scripts/check.sh"
expect "build-item: check.sh fails" fail "$(gates)"

# build-item.sh report: writes the block on stdin and the script's Usage and Facts lines to
# <exports>/builds/<timestamp>-<id>.md, run in a checkout whose branch is two commits on
# origin/main, with two uncommitted files. SOURCE_DATE_EPOCH fixes the timestamp and the Usage
# line's now; the session is unset unless a test names one, so the session running the tests is
# not read.
birds=$work/birds
git init -q -b main "$birds"
git -C "$birds" config user.name Tester
git -C "$birds" config user.email tester@example.org
git -C "$birds" commit -q --allow-empty -m "first"
git -C "$birds" update-ref refs/remotes/origin/main main
git -C "$birds" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main
git -C "$birds" checkout -q -b item/bird-counter-7
git -C "$birds" commit -q --allow-empty -m "count"
git -C "$birds" branch item/feeder
git -C "$birds" branch hotfix
git -C "$birds" commit -q --allow-empty -m "print the count"
mkdir "$birds/drafts"
touch "$birds/drafts/one.md" "$birds/drafts/two.md"
tip=$(git -C "$birds" rev-parse HEAD)
feeder=$(git -C "$birds" rev-parse item/feeder)
exports=$work/exports
mkdir -p "$exports"
block="Build report, bird-counter-7
Branch: item/bird-counter-7 at ${tip:0:7}, 2 commits on main
Rounds: 1 of 3; verdict: pass
Criteria:
1. met — the count is printed
Live checks: 1 run from the branch, 0 by the owner on a stop, 0 after merge, 0 not met
PR text reads: 1
- first reader: a count with no source
Tested before this PR:
- count.sh → 3 birds
After merge: none, nothing is deployed
Practices: testing, design; 2 stood, 1 blocking, fixed; 1 refuted
Gates: bash scripts/check.sh pass
Lessons: kept
Out of scope, seen: none
Documents: none named
Retrospective:
- Went well: the count test failed first, then passed
- Cost a round: none
- Proposed lesson: none
Next: review the branch, push, open the pull request"
in_birds() { (cd "$birds" && "$@"); }
report() {
    printf '%s\n' "$block" | in_birds env -u EXPORTS -u CLAUDE_CODE_SESSION_ID XDG_CONFIG_HOME="$work/config" \
        CLAUDE_CONFIG_DIR="$work/claude" SOURCE_DATE_EPOCH=1000000000 "$@" \
        bash "$build" report bird-counter-7 2>&1 || true
}
expect "report: no exports configured, prints the block" yes \
    "$(report | grep -q '^Build report, bird-counter-7' && echo yes)"
first=$exports/builds/2001-09-09T014640Z-bird-counter-7.md
expect "report: EXPORTS set, file named by timestamp and id" "report=$first" "$(report EXPORTS="$exports" | head -n1)"
unmeasured="Usage: not measured: CLAUDE_CODE_SESSION_ID is not set"
expect "report: the file holds the block, then the Usage line, then the Facts line" yes \
    "$(printf '%s\n%s\n' "$block" "$unmeasured" | cmp -s - <(head -n -1 "$first") &&
        tail -n1 "$first" | grep -q '^Facts: ' && echo yes)"

# The Usage line: from the transcript's first entry to now; each model call once, though the
# transcript writes a message in one entry per content block; the subagent's calls included; the
# harness's <synthetic> messages and a half-written last line left out.
session=$work/claude/projects/bird-counter/session-1
mkdir -p "$session/subagents"
call() {
    printf '{"type":"assistant","timestamp":"2001-09-09T01:00:00Z","message":{"id":"%s","model":"%s",' "$1" "$2"
    printf '"usage":{"input_tokens":%s,"cache_creation_input_tokens":%s,"cache_read_input_tokens":%s,"output_tokens":%s}}}\n' "${@:3}"
}
{
    printf '{"type":"user","timestamp":"2001-09-09T00:16:40.000Z"}\n'
    call m1 claude-opus-5-5 2 1000 20000 300
    call m1 claude-opus-5-5 2 1000 20000 300
    call m2 '<synthetic>' 0 0 0 0
    printf '{"type":"assistant","timest'
} >"$session.jsonl"
call s1 claude-haiku-5-5 10 500 4000 1500 >"$session/subagents/agent-a1.jsonl"
expect "report: the Usage line, printed" \
    "Usage: 1h 30m since the session started; 2 model calls (1 in this session, 1 in 1 subagent); tokens: 1.8k output, 12 input, 1.5k cache writes, 24.0k cache reads; models: claude-opus-5-5 1, claude-haiku-5-5 1" \
    "$(report EXPORTS="$exports" CLAUDE_CODE_SESSION_ID=session-1 | sed -n 2p)"
expect "report: the Usage line, in the file" yes "$(grep -q '^Usage: 1h 30m' "$first" && echo yes)"
expect "report: a session with no transcript, not measured" yes \
    "$(report EXPORTS="$exports" CLAUDE_CODE_SESSION_ID=session-2 | grep -q '^Usage: not measured: no transcript for session session-2' && echo yes)"

# The Facts line. session-1 started one PR text reader and one other helper; the field names are
# Claude Code's own.
helper() {
    : >"$session/subagents/agent-$1.jsonl"
    printf '{"agentType":"%s","description":"%s","spawnDepth":1}\n' "$2" "$3" \
        >"$session/subagents/agent-$1.meta.json"
}
rm "$session/subagents/"*
helper a1 general-purpose "PR text, first read"
helper a2 conventions:item-reviewer "Criteria review — round 1"
facts() { report EXPORTS="$exports" CLAUDE_CODE_SESSION_ID=session-1 "$@" | grep '^Facts: '; }
# Whether $1 holds $2, which may be a pattern.
# shellcheck disable=SC2254
holds() { case $1 in *$2*) echo yes ;; *) echo "$1" ;; esac; }
good=$block
# The good report with the sed edits given.
edited() { printf '%s\n' "$good" | sed "$@"; }
helpers='helpers: 1 "PR text"; other helpers: "Criteria review — round 1 (conventions:item-reviewer)"'
expect "report: the Facts line, printed" yes "$(holds "$(facts)" \
    "Facts: branches: item/bird-counter-7 at $tip, commits ahead of origin/main: 2; uncommitted files: 2 in */birds; $helpers")"
block=$(edited "s/^Branch:.*/Branch: A: item\/bird-counter-7 at ${tip:0:7}, 2 commits on main, item\/feeder at $feeder, 1 commit on main. C: hotfix at $feeder, 1 commit on main; CI green at ${tip:0:7}/")
expect "report: several branches" yes "$(holds "$(facts)" \
    "branches: item/bird-counter-7 at $tip, commits ahead of origin/main: 2, item/feeder at $feeder, commits ahead of origin/main: 1, hotfix at $feeder, commits ahead of origin/main: 1; uncommitted")"
block=$(edited "s/^Branch:.*/Branch: gone at abc1234, 2 commits on main; item\/feeder at $feeder, 1 commit on main/")
expect "report: a branch that is not in the checkout" yes "$(holds "$(facts)" \
    "branches: gone not measured: fatal: 'refs/heads/gone'*, item/feeder at $feeder, commits ahead of origin/main: 1; uncommitted")"
block=$(edited "s/^Build report, .*/& (part a)/; s/^Branch:.*/Branch: none; item\/feeder at abc1234, 1 commit on main, was dropped/")
expect "report: no branch, and a title with more after the id" yes "$(holds "$(facts)" "branches: no branch; uncommitted files: 2 in")"
block=$good
git -C "$birds" symbolic-ref -d refs/remotes/origin/HEAD
expect "report: a repository with no remote, counted from main" yes \
    "$(holds "$(facts)" "at $tip, commits ahead of main: 2;")"
git -C "$birds" branch -q -m main trunk
expect "report: no default branch to count from, the commit still given" yes \
    "$(holds "$(facts)" "at $tip, commits ahead of main: not measured: fatal: *; uncommitted files: 2 in")"
git -C "$birds" branch -q -m trunk main
expect "report: outside a repository, git not measured, the helpers still given" yes \
    "$(holds "$(birds=$work/nodocs facts)" \
        "item/bird-counter-7 not measured: fatal: not a git repository*; uncommitted files: not measured: fatal: not a git repository*; $helpers")"
block=$(edited 's/^PR text reads: 1/PR text reads: 2/; s/^- first reader.*/&\n- second reader: nothing/')
expect "report: fewer readers in the transcript than reads" yes \
    "$(holds "$(facts)" "helpers: 1 \"PR text\" in this session's transcript, 2 reads in the report; other")"
block=$good
expect "report: no session, helpers not measured, git still given" yes \
    "$(holds "$(facts CLAUDE_CODE_SESSION_ID=)" "at $tip, *; helpers: not measured: CLAUDE_CODE_SESSION_ID is not set")"
echo '{"agentType":"Explore"}' >"$session/subagents/agent-a2.meta.json"
expect "report: a helper file without a description" yes \
    "$(holds "$(facts)" "helpers: not measured: agent-a2.meta.json: KeyError('description')")"
echo '{"description":"Criteria review — round 1"}' >"$session/subagents/agent-a2.meta.json"
expect "report: a helper file without a type" yes \
    "$(holds "$(facts)" "helpers: not measured: agent-a2.meta.json: KeyError('agentType')")"
echo '{"agentTy' >"$session/subagents/agent-a2.meta.json"
expect "report: a helper file that is not JSON" yes \
    "$(holds "$(facts)" "helpers: not measured: agent-a2.meta.json: JSONDecodeError")"
rm "$session/subagents/agent-a2.meta.json"
expect "report: a helper with no file" yes \
    "$(holds "$(facts)" "helpers: not measured: agent-a2.meta.json: FileNotFoundError")"
helper a2 conventions:item-reviewer "Criteria review — round 1"
mkdir "$work/broken"
cp "$root"/skills/build-item/*.{sh,py} "$work/broken/"
echo 'raise SystemExit(1)' >"$work/broken/facts.py"
expect "report: facts.py fails, the report still goes out" "report=$first Facts: not measured: facts.py failed" \
    "$(build=$work/broken/build-item.sh report EXPORTS="$exports" | sed -n '1p;$p' | paste -sd' ')"

# What report refuses: every problem in one message, exit 1, and nothing written.
refusals=$work/refusals
mkdir "$refusals"
refused() {
    local out rc=0
    out=$(printf '%s\n' "$1" | in_birds env CLAUDE_CONFIG_DIR="$work/claude" CLAUDE_CODE_SESSION_ID=session-1 \
        EXPORTS="$refusals" bash "$build" report bird-counter-7 2>&1) || rc=$?
    if [ -n "$(ls "$refusals")" ]; then echo "wrote a file"; fi
    echo "$rc $out"
}
got=$(refused "$(edited 's/^Build report, .*/Build report, bird-counter-70/; s/^Branch:.*/Branch: item\/feeder/
    /^Tested before/d; /^After merge/d; /^Live checks/d; s/^PR text reads: 1/PR text reads: 2/; /^- count.sh/d')
Usage: 1m
Facts: none")
for problem in 'the title line must be "Build report, bird-counter-7"' "no line starts with Live checks:" \
    "no line starts with Tested before this PR:" "no line starts with After merge:" \
    "Usage: is the script's to write" "Facts: is the script's to write" "Branch: is missing, or gives neither" \
    'PR text reads: says 2, and 1 follow it: one unbroken line per read'; do
    expect "report refuses, in one message: $problem" yes "$(holds "$got" "$problem")"
done
expect "report refuses with exit 1 and writes nothing" "1 not a Build report for bird-counter-7:" "${got%%$'\n'*}"
got=$(refused "$(edited 's/^PR text reads: 1/PR text reads: 0/')")
expect "report refuses: 0 reads with a line under it" yes "$(holds "$got" "PR text reads: says 0, and 1 follow it")"
expect "report refuses: 0 reads with no reason" yes "$(holds "$got" "PR text reads: 0 needs a reason")"
expect "report refuses: more readers in the transcript than reads" yes \
    "$(holds "$got" 'PR text reads: says 0, and the session started 1 readers: "PR text, first read (general-purpose)"')"
got=$(refused "$(edited '/^PR text reads/d; /^Branch:/d')")
expect "report refuses: no PR text reads line" yes "$(holds "$got" "PR text reads: is missing")"
expect "report refuses: no Branch line" yes "$(holds "$got" "Branch: is missing")"
got=$(refused "$(edited 's/^Branch:.*/&; item\/feeder at abc1234, merged; hotfix at abc1234, 1 commit on main/')")
for branch in item/feeder hotfix; do
    expect "report refuses: a commit that is not the tip of a later branch, $branch" yes \
        "$(holds "$got" "Branch: $branch is at $feeder in git, not abc1234")"
done
rm "$session/subagents/"*
block=$(edited 's/^PR text reads: 1/PR text reads: 0, no pull request/; /^- first reader/d')
expect "report: 0 reads with a reason, in a session with no helpers" yes \
    "$(holds "$(facts)" 'helpers: 0 "PR text"; other helpers: none')"

# Without the exports folder, or when the file can't be written, the whole block is printed, exit 2.
block=$good
unwritten() {
    local out rc=0
    out=$(printf '%s\n' "$block" | in_birds env -u CLAUDE_CODE_SESSION_ID SOURCE_DATE_EPOCH=1000000000 \
        EXPORTS="$1" bash "$build" report bird-counter-7 2>/dev/null) || rc=$?
    [ "$rc" = 2 ] && holds "$out" "$block"$'\n'"Usage: *"$'\n'"Facts: "
}
mkdir -p "$work/no-folder" "$work/no-file/builds/$(basename "$first")"
: >"$work/no-folder/builds"
expect "report: a missing exports folder prints the block" yes "$(unwritten "$work/absent")"
expect "report: the builds folder can't be made, prints the block" yes "$(unwritten "$work/no-folder")"
expect "report: the file can't be written, prints the block" yes "$(unwritten "$work/no-file")"
# A device that is always full stands in for a disk that fills up mid-write.
mkdir -p "$work/full/builds"
ln -s /dev/full "$work/full/builds/$(basename "$first")"
expect "report: the disk is full, prints the block" yes "$(unwritten "$work/full")"
expect "report: the disk is full, no cut-short file is left" "" "$(ls "$work/full/builds")"

# build-item.sh cites: every file:line on stdin names one tracked file at the commit and lines it has.
cited=$work/cited
mkdir -p "$cited/src" "$cited/tests"
git -C "$cited" init -q
printf 'one\ntwo\nthree\n' >"$cited/src/count.py"
printf 'one\n' >"$cited/tests/count.py"
git -C "$cited" add -A
git -C "$cited" -c user.name=Tester -c user.email=tester@example.org commit -q -m "first"
cites() { (cd "$cited" && printf '%s\n' "$1" | bash "$build" cites >/dev/null 2>&1 && echo pass || echo fail); }
expect "cites: a full path and a range that exist" pass "$(cites 'made true at src/count.py:2-3')"
expect "cites: a file not tracked" fail "$(cites 'shown at src/absent.py:1')"
expect "cites: a line past the end" fail "$(cites 'shown at src/count.py:4')"
expect "cites: a short path naming two files" fail "$(cites 'shown at count.py:1')"

# build-item.sh version: one line when the marketplace's manifest is newer than the installed one,
# silent when they match. A stub curl serves the marketplace's manifest from $latest.
mkdir -p "$work/bin"
cat >"$work/bin/curl" <<'SH'
#!/bin/bash
cat "$latest"
SH
chmod +x "$work/bin/curl"
version() { PATH="$work/bin:$PATH" latest=$1 bash "$build" version 2>&1 || true; }
expect "version: current, silent" "" "$(version "$root/.claude-plugin/plugin.json")"
printf '{ "version": "99.0.0" }\n' >"$work/latest.json"
expect "version: behind, one line" yes \
    "$(version "$work/latest.json" | grep -q 'the marketplace has 99.0.0' && echo yes)"

# check_private.sh: passes with no terms, fails on a term in a file or an unpushed commit.
repo=$work/repo
mkdir -p "$repo/scripts"
cp "$root/skills/doc-audit/check_private.sh" "$repo/scripts/"
git -C "$repo" init -q
git -C "$repo" config user.name Tester
git -C "$repo" config user.email tester@example.org
printf '.private-terms\n' >"$repo/.gitignore"
echo "hello" >"$repo/notes.md"
git -C "$repo" add -A
git -C "$repo" commit -q -m "first"
status() { bash "$repo/scripts/check_private.sh" >/dev/null 2>&1 && echo pass || echo fail; }
expect "check_private: no terms configured" pass "$(status)"
printf '# a comment\nzanzibar\n' >"$repo/.private-terms"
expect "check_private: terms, none present" pass "$(status)"
echo "we met in Zanzibar" >"$repo/draft.md"
expect "check_private: term in an untracked file" fail "$(status)"
rm "$repo/draft.md"
printf '#!/bin/bash\necho quokka\n' >"$repo/scripts/private_terms.sh"
echo "a quokka" >"$repo/draft.md"
expect "check_private: term from private_terms.sh" fail "$(status)"
rm "$repo/draft.md"
git -C "$repo" -c user.email=me@zanzibar.example commit -q --allow-empty -m "second"
expect "check_private: term in an unpushed commit's author" fail "$(status)"

# check_private.sh in a main checkout and its linked worktree. Each case starts from both clean and
# without a list, on a script the project tracks that prints the names in the gitignored .env.
main=$work/terms
tree=$work/terms-tree
mkdir -p "$main/scripts"
cp "$root/skills/doc-audit/check_private.sh" "$main/scripts/"
cat >"$main/scripts/private_terms.sh" <<'SH'
#!/bin/bash
if [ -f .env ]; then cat .env; fi
SH
printf '.private-terms\n.env\n' >"$main/.gitignore"
git -C "$main" init -q -b main
git -C "$main" config user.name Tester
git -C "$main" config user.email tester@example.org
private() {
    local out rc=0
    out=$(bash "$1/scripts/check_private.sh" 2>&1) || rc=$?
    echo "$rc $out"
}
# Whether the check of checkout $1 exits with $2 and its output holds $3.
says() {
    local got
    got=$(private "$1")
    # shellcheck disable=SC2254 # $3 may hold a pattern
    case $got in "$2 "*$3*) echo yes ;; *) echo "$got" ;; esac
}
clean() { for dir in "$main" "$tree"; do git -C "$dir" reset -q --hard main && git -C "$dir" clean -q -fdx; done; }
found="private terms found above"
echo zanzibar >"$main/.private-terms"
git -C "$main" add -A
expect "check_private: a list and no commits yet" yes "$(says "$main" 0 'no commits yet')"
echo damaged >"$main/.git/refs/heads/main"
expect "check_private: a damaged branch" yes "$(says "$main" 1 'git log failed')"
rm "$main/.git/refs/heads/main"
git -C "$main" commit -q -m "first"
git -C "$main" worktree add -q -b topic "$tree"

echo "we met in Zanzibar" >"$tree/draft.md"
expect "check_private: worktree without a list, term in a file" yes "$(says "$tree" 1 "$found")"
rm "$tree/draft.md"
git -C "$tree" -c user.email=me@zanzibar.example commit -q --allow-empty -m "second"
expect "check_private: worktree without a list, term in an unpushed commit's author" yes \
    "$(says "$tree" 1 "$found")"
git -C "$tree" reset -q --hard main
git -C "$tree" commit -q --allow-empty -m "Audit" -m "Removed zanzibar."
expect "check_private: term in an unpushed commit's message" yes "$(says "$tree" 1 "$found")"
git -C "$tree" reset -q --hard main
expect "check_private: worktree without a list, no term present" yes "$(says "$tree" 0 'none in')"
printf wombat >"$tree/.private-terms"
printf quokka >"$tree/.env"
for term in wombat quokka zanzibar; do
    echo "a $term" >"$tree/draft.md"
    expect "check_private: worktree and main checkout lists joined, $term" yes "$(says "$tree" 1 "$found")"
done

clean
expect "check_private: main checkout, the script prints nothing" yes "$(says "$main" 0 skipped)"
expect "check_private: worktree, no list anywhere, the owner's to supply" yes \
    "$(says "$tree" 1 "no list"*"the owner puts")"
: >"$tree/.private-terms"
expect "check_private: an empty list in the worktree is no list" yes "$(says "$tree" 1 "no list")"
printf '# a comment\n\n' >"$main/.private-terms"
for dir in "$main" "$tree"; do
    expect "check_private: a list with only comments in the main checkout, ${dir##*/}" yes \
        "$(says "$dir" 0 'list is empty')"
done

# Git Bash may refuse to make the broken link; no file there is the same case.
clean
for dir in "$main" "$tree"; do ln -s gone "$dir/.private-terms" 2>/dev/null || true; done
expect "check_private: a broken link in the main checkout is no list" yes "$(says "$main" 0 skipped)"
expect "check_private: broken links in both are no list" yes "$(says "$tree" 1 "no list")"

# A folder by that name cannot be read on any platform, whoever runs the tests.
clean
echo zanzibar >"$main/.private-terms"
mkdir "$tree/.private-terms"
expect "check_private: a list that cannot be read, worktree" yes "$(says "$tree" 1 'cannot read')"
clean
mkdir "$main/.private-terms"
expect "check_private: a list that cannot be read, main checkout" yes "$(says "$main" 1 'cannot read')"

clean
printf 'echo quokka\nexit 3\n' >"$main/scripts/private_terms.sh"
for dir in "$main" "$tree"; do
    got=$(private "$dir")
    expect "check_private: the script fails, named without its terms, ${dir##*/}" yes \
        "$([[ $got == "1 "*"scripts/private_terms.sh failed"* && $got != *quokka* ]] && echo yes)"
done
rm "$main/scripts/private_terms.sh" "$tree/scripts/private_terms.sh"
echo zanzibar >"$main/.private-terms"
expect "check_private: worktree, no script in either checkout" yes "$(says "$tree" 0 'none in')"
git -C "$tree" checkout -q scripts
expect "check_private: the script is in the worktree only" yes \
    "$(says "$tree" 1 'has no scripts/private_terms.sh')"

# A real commit through a hook, where git's environment points every git command at the worktree.
clean
echo quokka >"$main/.env"
printf '#!/bin/bash\nbash scripts/check_private.sh\n' >"$work/pre-commit"
chmod +x "$work/pre-commit"
cp "$work/pre-commit" "$main/.git/hooks/"
# Commits a file saying $1 in worktree $2 and prints what git and the hook say.
hooked() {
    echo "$1" >"$2/draft.md"
    git -C "$2" add -A
    git -C "$2" commit -m "a draft" 2>&1 || true
}
expect "check_private: worktree commit through a hook, a term from the main checkout's script" yes \
    "$(hooked "a quokka" "$tree" | grep -q "$found" && echo yes)"
expect "check_private: worktree commit through a hook, no term" yes \
    "$(hooked "a bird" "$tree" | grep -q 'private terms: none in' && echo yes)"
git clone -q --bare "$main" "$work/terms-bare.git"
cp "$work/pre-commit" "$work/terms-bare.git/hooks/"
git -C "$work/terms-bare.git" config user.name Tester
git -C "$work/terms-bare.git" config user.email tester@example.org
git -C "$work/terms-bare.git" worktree add -q "$work/terms-bare-tree" main
echo zanzibar >"$work/terms-bare-tree/.private-terms"
expect "check_private: a commit through a hook in a worktree of a bare repository" yes \
    "$(hooked "a bird" "$work/terms-bare-tree" | grep -q 'no main checkout' && echo yes)"

# A search that fails. git grep exits 1, as for no match, when it cannot read a file, and says so on
# stderr; killed, it exits higher and says nothing. The stubs do both, and stop the commits' grep.
clean
echo zanzibar >"$main/.private-terms"
mkdir "$work/no-git-grep" "$work/no-grep"
cat >"$work/no-git-grep/git" <<SH
#!/bin/bash
if [ "\$1" != grep ]; then exec "$(command -v git)" "\$@"; fi
if [ "\$git_grep_exit" = 1 ]; then echo "error: 'notes.md': Permission denied" >&2; fi
exit "\$git_grep_exit"
SH
printf '#!/bin/bash\nexit 2\n' >"$work/no-grep/grep"
chmod +x "$work/no-git-grep/git" "$work/no-grep/grep"
for git_grep_exit in 1 139; do
    export git_grep_exit
    expect "check_private: git grep fails with exit $git_grep_exit" yes \
        "$(PATH=$work/no-git-grep:$PATH says "$main" 1 'git grep failed')"
done
expect "check_private: the search of the commits fails" yes \
    "$(PATH=$work/no-grep:$PATH says "$main" 1 'grep failed on the unpushed commits')"
# On a terminal git grep starts a pager, and one that is not installed is not a failed search.
if command -v script >/dev/null; then
    git -C "$main" config core.pager no-such-pager
    expect "check_private: no pager on a terminal" yes \
        "$(env -u GIT_PAGER script -qec "bash $main/scripts/check_private.sh" /dev/null </dev/null |
            grep -q 'private terms: none in' && echo yes)"
    git -C "$main" config --unset core.pager
else
    echo "skip check_private: no pager on a terminal: script is not on PATH"
fi
mv "$main/.git/HEAD" "$main/.git/HEAD.gone"
expect "check_private: git cannot open the repository" yes "$(says "$main" 1 'git rev-parse failed')"

# check_secrets.sh, with the pinned scanner, in a throwaway repo. The token is put together here at
# run time, so no scanner finds one in this file.
repo=$work/secrets
mkdir -p "$repo/scripts"
cp "$root/skills/doc-audit/check_secrets.sh" "$repo/scripts/"
git -C "$repo" init -q
git -C "$repo" config user.name Tester
git -C "$repo" config user.email tester@example.org
echo "hello" >"$repo/notes.md"
git -C "$repo" add -A
git -C "$repo" commit -q -m "first"
# Runs the check with the env assignments given and prints its exit status and its last line.
check_secrets() {
    local out rc=0
    out=$(env "$@" bash "$repo/scripts/check_secrets.sh" 2>&1) || rc=$?
    echo "$rc ${out##*$'\n'}"
}
# pass is exit 0 with the all-clear; fail is exit 1 with the closing message.
secrets() {
    local got
    got=$(check_secrets "$@")
    case $got in
        "0 secrets: none in tracked files or unpushed commits") echo pass ;;
        "1 secrets: "*"found a secret above, or could not run; only the owner adds entries to .gitleaksignore") echo fail ;;
        *) echo "$got" ;;
    esac
}
failed_with() { case $1 in "1 secrets: "*"$2"*) echo yes ;; *) echo "$1" ;; esac; }
expect "check_secrets: a clean repo with no remote" pass "$(secrets)"
mkdir "$work/not-ours"
secrets staging="$work/not-ours" tree="$work/not-ours" >/dev/null
expect "check_secrets: a folder named in the environment is left alone" yes \
    "$([ -d "$work/not-ours" ] && echo yes)"
prefix=gh
token="${prefix}p_$(head -c 18 /dev/urandom | od -An -tx1 | tr -d ' \n')"
echo "token = $token" >"$repo/token.txt"
expect "check_secrets: a token in an untracked file" fail "$(secrets)"
out=$(bash "$repo/scripts/check_secrets.sh" 2>&1 || true)
expect "check_secrets: the finding names the file, not the token" yes \
    "$([[ $out == *"token.txt"* && $out != *"$token"* ]] && echo yes)"
rm "$repo/token.txt"
printf 'secret.env\n' >"$repo/.gitignore"
echo "token = $token" >"$repo/secret.env"
expect "check_secrets: a token in an ignored file is not read" pass "$(secrets)"
mkdir -p "$repo/nested"
git -C "$repo/nested" init -q
printf '.env\n' >"$repo/nested/.gitignore"
echo "token = $token" >"$repo/nested/.env"
expect "check_secrets: a token ignored by a nested repo is not read" pass "$(secrets)"
rm -rf "$repo/nested"
rm "$repo/notes.md"
expect "check_secrets: a tracked file deleted from the tree" pass "$(secrets)"
git -C "$repo" checkout -q notes.md
echo "token = $token # gitleaks:allow" >"$repo/allow.txt"
expect "check_secrets: an inline allow comment is not honored" fail "$(secrets)"
rm "$repo/allow.txt"
printf '[allowlist]\npaths = ["token.txt"]\n' >"$repo/.gitleaks.toml"
expect "check_secrets: a repo's own scanner config is refused" yes "$(failed_with "$(check_secrets)" refused)"
rm "$repo/.gitleaks.toml"
git -C "$repo" add .gitignore
git -C "$repo" commit -q -m "ignore secret.env"
git init -q --bare "$work/secrets-remote.git"
git -C "$repo" remote add origin "$work/secrets-remote.git"
git -C "$repo" push -q origin HEAD
echo "token = $token" >"$repo/token.txt"
git -C "$repo" add token.txt
git -C "$repo" commit -q -m "add the token"
git -C "$repo" rm -q token.txt
git -C "$repo" commit -q -m "remove the token"
expect "check_secrets: the token in a commit on top of pushed ones" fail "$(secrets)"
git -C "$repo" push -q origin HEAD
expect "check_secrets: the commit pushed, the tree clean" pass "$(secrets)"
echo "token = $token" >"$repo/token.txt"
echo "token.txt:github-pat:1" >"$repo/.gitleaksignore"
expect "check_secrets: an ignored fingerprint" pass "$(secrets)"

# With no scanner in the cache, each way the install can fail stops the check with exit 1 and a
# line that says why. Stubs: curl writes junk to its -o file and exits with $curl_exit; uname
# names a platform; sha256sum accepts anything; tar and unzip write part of the binary and fail,
# as a killed unpack would.
mkdir -p "$work/fetch" "$work/platform" "$work/unpack"
cat >"$work/fetch/curl" <<'SH'
#!/bin/bash
while [ $# -gt 0 ] && [ "$1" != -o ]; do shift; done
[ $# -ge 2 ] || exit 2
echo junk >"$2"
exit "${curl_exit:-0}"
SH
printf '#!/bin/bash\necho Darwin arm64\n' >"$work/platform/uname"
printf '#!/bin/bash\nexit 0\n' >"$work/unpack/sha256sum"
cat >"$work/unpack/tar" <<'SH'
#!/bin/bash
echo part >"$4/$5"
chmod +x "$4/$5"
exit 1
SH
cat >"$work/unpack/unzip" <<'SH'
#!/bin/bash
echo part >"$6/$4"
chmod +x "$6/$4"
exit 1
SH
chmod +x "$work"/fetch/* "$work"/platform/* "$work"/unpack/*
expect "check_secrets: the curl stub stops when there is no -o" 2 \
    "$(timeout 5 "$work/fetch/curl" --output "$work/x" >/dev/null 2>&1; echo $?)"
fetch() { check_secrets PATH="$work/fetch:$PATH" XDG_CACHE_HOME="$work/cache" "$@"; }
expect "check_secrets: a platform with no pinned scanner" yes \
    "$(failed_with "$(fetch PATH="$work/platform:$PATH")" 'no pinned')"
expect "check_secrets: a failed download" yes \
    "$(failed_with "$(fetch curl_exit=22)" 'could not download')"
expect "check_secrets: a download that fails its hash" yes \
    "$(failed_with "$(fetch)" 'does not match its pinned sha256')"
fetch PATH="$work/unpack:$work/fetch:$PATH" >/dev/null
expect "check_secrets: a failed unpack leaves nothing in the cache" "" \
    "$(ls -A "$work/cache/conventions/"*/)"
# A cached scanner that cannot run: the version folder is <scanner>-<version>, and the stub sits
# under the scanner's name with and without .exe, so it is found on every platform.
dir=$(echo "$work/cache/conventions/"*)
name=$(basename "$dir")
for bin in "$dir/${name%-*}" "$dir/${name%-*}.exe"; do printf '#!/bin/bash\nexit 2\n' >"$bin"; chmod +x "$bin"; done
expect "check_secrets: a cached scanner that cannot run" fail "$(secrets XDG_CACHE_HOME="$work/cache")"

# check_examples.sh: a fragment that follows the guide passes; one that breaks it, or does not
# parse, fails at the skill's own line.
skill=$work/skill/SKILL.md
mkdir -p "$(dirname "$skill")"
examples() { bash "$root/scripts/check_examples.sh" "$skill" 2>/dev/null || echo "fail"; }
cat >"$skill" <<'MD'
```python
log.info("ok %s", x)
return None
```
MD
expect "check_examples: fragment following the guide" \
    "skill examples: parse and pass ruff" "$(examples)"
cat >"$skill" <<'MD'
text
```python
print("x")
```
MD
expect "check_examples: print in an example" yes \
    "$(examples | grep 'SKILL.md:3:1: T201' >/dev/null && echo yes)"
cat >"$skill" <<'MD'
```python
return 1 +
```
MD
expect "check_examples: example that does not parse" yes \
    "$(examples | grep 'SKILL.md:2: invalid syntax' >/dev/null && echo yes)"

# check_version.sh: a change under skills/ needs a new version, compared with origin/main.
bare=$work/origin.git
git init -q --bare "$bare"
plugin=$work/plugin
mkdir -p "$plugin/.claude-plugin" "$plugin/skills/one" "$plugin/scripts"
git -C "$plugin" init -q -b main
git -C "$plugin" config user.name Tester
git -C "$plugin" config user.email tester@example.org
git -C "$plugin" remote add origin "$bare"
cp "$root/scripts/check_version.sh" "$plugin/scripts/"
echo '{"name": "p", "version": "1.0.0"}' >"$plugin/.claude-plugin/plugin.json"
echo "rule" >"$plugin/skills/one/SKILL.md"
version_status() { bash "$plugin/scripts/check_version.sh" >/dev/null 2>&1 && echo pass || echo fail; }
git -C "$plugin" add -A
git -C "$plugin" commit -q -m "first"
expect "check_version: no origin/main, skipped" pass "$(version_status)"
git -C "$plugin" push -q -u origin main
expect "check_version: nothing differs" pass "$(version_status)"
echo "another rule" >>"$plugin/skills/one/SKILL.md"
expect "check_version: skill changed, version not" fail "$(version_status)"
echo '{"name": "p", "version": "1.1.0"}' >"$plugin/.claude-plugin/plugin.json"
expect "check_version: skill changed, version bumped" pass "$(version_status)"

[ "$failures" -eq 0 ] || exit 1
