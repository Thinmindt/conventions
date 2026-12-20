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

# doc-audit.sh: silent without docs, reminds when nothing is recorded or the audit is stale.
audit=$root/skills/doc-audit/doc-audit.sh
export XDG_STATE_HOME=$work/state
mkdir -p "$work/nodocs" "$work/project/docs"
expect "doc-audit: no docs, no reminder" "" "$(CLAUDE_PROJECT_DIR=$work/nodocs bash "$audit" check)"
export CLAUDE_PROJECT_DIR=$work/project
expect "doc-audit: none recorded, reminder" yes "$(bash "$audit" check | grep -q 'No documentation audit' && echo yes)"
bash "$audit" mark >/dev/null
expect "doc-audit: just marked, no reminder" "" "$(bash "$audit" check)"
stamp=$(find "$XDG_STATE_HOME" -type f)
echo "$(($(date +%s) - 40 * 86400)) 2000-01-01" >"$stamp"
expect "doc-audit: 40 days old, reminder" yes "$(bash "$audit" check | grep -q '40 days ago' && echo yes)"
unset CLAUDE_PROJECT_DIR

# doc-audit.sh key: every spelling of one Windows path names one stamp. Git Bash's cygpath does the
# rewrite on Windows; the plain fallback does it elsewhere, and leaves a POSIX path as it was.
stamp_key() { bash "$audit" key "$1"; }
expect 'doc-audit key: C:\X' C--Nanoclaw "$(stamp_key 'C:\Nanoclaw')"
expect 'doc-audit key: C:/X' C--Nanoclaw "$(stamp_key 'C:/Nanoclaw')"
expect 'doc-audit key: /c/X' C--Nanoclaw "$(stamp_key /c/Nanoclaw)"
expect 'doc-audit key: c:\X' C--Nanoclaw "$(stamp_key 'c:\Nanoclaw')"
if ! command -v cygpath >/dev/null; then
    expect "doc-audit key: a POSIX path keeps its key" -home-me-project "$(stamp_key /home/me/project)"
fi

# Regression, git-bash-mark-unseen-by-hook: a mark run from Git Bash wrote -c-Nanoclaw while the
# SessionStart hook, given C:\Nanoclaw, read C--Nanoclaw, so the audit stayed due.
stamps=$XDG_STATE_HOME/conventions/doc-audit
CLAUDE_PROJECT_DIR=/c/Nanoclaw bash "$audit" mark >/dev/null
expect "doc-audit regression: git-bash-mark-unseen-by-hook" yes \
    "$([ -f "$stamps/$(stamp_key 'C:\Nanoclaw')" ] && [ ! -f "$stamps/-c-Nanoclaw" ] && echo yes)"

# On Windows, the same end to end: mark from Git Bash, check as the hook does, and a stamp
# written under the old Git Bash name still counts.
if command -v cygpath >/dev/null; then
    mkdir -p "$work/winproject/docs" "$work/legacy/docs"
    CLAUDE_PROJECT_DIR=$work/winproject bash "$audit" mark >/dev/null
    expect "doc-audit: marked from Git Bash, seen by the hook" "" \
        "$(CLAUDE_PROJECT_DIR=$(cygpath -w "$work/winproject") bash "$audit" check)"
    legacy=$(cygpath -m "$work/legacy" | sed 's|^\(.\):|/\L\1|; s|[^A-Za-z0-9._-]|-|g')
    echo "$(date +%s) $(date +%F)" >"$stamps/$legacy"
    expect "doc-audit: a stamp under the old Git Bash name counts" "" \
        "$(CLAUDE_PROJECT_DIR=$(cygpath -w "$work/legacy") bash "$audit" check)"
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

# build-item.sh report: writes the block on stdin and the session's Usage line to
# <exports>/builds/<timestamp>-<id>.md; refuses a block missing a field; without an exports folder
# it prints the block. SOURCE_DATE_EPOCH fixes the timestamp and the Usage line's now; the
# session is unset unless a test names one, so the session running the tests is not read.
exports=$work/exports
mkdir -p "$exports"
block="Build report, bird-counter-7
Branch: item/bird-counter-7 at abc1234, 2 commits on main
Rounds: 1 of 3; verdict: pass
Criteria:
1. met — the count is printed
Live checks: 1 run from the branch, 0 by the owner on a stop, 0 after merge, 0 not met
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
report() {
    printf '%s\n' "$block" |
        env -u EXPORTS -u CLAUDE_CODE_SESSION_ID XDG_CONFIG_HOME="$work/config" \
            CLAUDE_CONFIG_DIR="$work/claude" SOURCE_DATE_EPOCH=1000000000 "$@" \
            bash "$build" report bird-counter-7 2>&1 || true
}
expect "report: no exports configured, prints the block" yes \
    "$(report | grep -q '^Build report, bird-counter-7' && echo yes)"
first=$exports/builds/2001-09-09T014640Z-bird-counter-7.md
expect "report: EXPORTS set, file named by timestamp and id" "report=$first" "$(report EXPORTS="$exports" | head -n1)"
unmeasured="Usage: not measured: CLAUDE_CODE_SESSION_ID is not set"
expect "report: the file holds the block, then the Usage line" yes \
    "$(printf '%s\n%s\n' "$block" "$unmeasured" | cmp -s - "$first" && echo yes)"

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
expect "report: the Usage line ends the file" yes \
    "$(tail -n1 "$first" | grep -q '^Usage: 1h 30m' && echo yes)"
expect "report: a session with no transcript, not measured" yes \
    "$(report EXPORTS="$exports" CLAUDE_CODE_SESSION_ID=session-2 | grep -q '^Usage: not measured: no transcript for session session-2' && echo yes)"
expect "report: a missing exports folder prints the block" yes \
    "$(report EXPORTS="$work/absent" | grep -q '^Next: review the branch' && echo yes)"
block=$(printf '%s\n' "$block" | grep -v '^Live checks:')
expect "report: a block missing a field is refused" yes \
    "$(report EXPORTS="$exports" | grep -q 'no line starts with Live checks:' && echo yes)"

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
