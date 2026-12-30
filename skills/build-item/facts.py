"""The checks on a Build report's own lines, and its Facts line.

Reads the report on stdin and compares it with git in the current folder and with the session's
helper runs. Claude Code writes agent-<id>.meta.json beside each helper's transcript,
<config>/projects/<project>/<session>/subagents/agent-<id>.jsonl; its agentType and description say
what the helper was started for. A pull request text reader's description begins with "PR text".

Usage: python3 -I facts.py <item-id> < report
The session and the config folder are found as usage.py finds them.
Prints the Facts line. What the builder has to fix goes to stderr, all of it, with exit status 3.
What can't be read is "not measured", and why, in its own part of the line.
"""

import json
import re
import subprocess
import sys
from itertools import dropwhile, takewhile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
from usage import NotMeasured, session_transcript, subagent_transcripts

REFUSED = 3
READER = "PR text"
READS = "PR text reads:"
# The lines a report must have, besides Branch: and PR text reads:, whose own checks catch a
# missing line too.
REQUIRED = (
    "Rounds:",
    "Criteria:",
    "Live checks:",
    "Tested before this PR:",
    "After merge:",
    "Practices:",
    "Gates:",
    "Lessons:",
    "Out of scope, seen:",
    "Documents:",
    "Retrospective:",
    "Next:",
)
WRITTEN_BY_SCRIPT = ("Usage:", "Facts:")
# A branch follows "Branch:", a semicolon or a colon, or has a slash; "green at <commit>" is none.
NAMED_BRANCH = re.compile(r"(?:(?:^|[;:]) |(?=\S*/))(\S+) at ([0-9a-f]{7,40})\b")


def field(lines: list[str], name: str) -> str | None:
    """What follows a field's name on its line; None when no line starts with it."""
    return next((line.removeprefix(name) for line in lines if line.startswith(name)), None)


def named_branches(lines: list[str]) -> dict[str, str]:
    """Each branch the report names, with the commit it gives; empty when it says "none"."""
    if says_no_branch(lines):
        return {}
    return dict(NAMED_BRANCH.findall(field(lines, "Branch:") or ""))


def says_no_branch(lines: list[str]) -> bool:
    return re.match(r" *none\b", field(lines, "Branch:") or "") is not None


def text_reads(lines: list[str]) -> int | None:
    """How many pull request text reads the report gives; None when it gives no number."""
    number = re.match(r" *(\d+)", field(lines, READS) or "")
    return int(number[1]) if number else None


def lines_under_reads(lines: list[str]) -> int:
    after = dropwhile(lambda line: not line.startswith(READS), lines)
    return len(list(takewhile(lambda line: line.startswith("- "), list(after)[1:])))


def shape_problems(lines: list[str], item: str) -> list[str]:
    """What is wrong with the report's own lines, whatever git and the transcript say."""
    title = f"Build report, {item}"
    problems = []
    if not any(line == title or line.startswith(f"{title} ") for line in lines):
        problems.append(f'the title line must be "{title}"')
    problems += [f"no line starts with {name}" for name in REQUIRED if field(lines, name) is None]
    problems += [
        f"{name} is the script's to write; leave it out"
        for name in WRITTEN_BY_SCRIPT
        if field(lines, name) is not None
    ]
    if not says_no_branch(lines) and not named_branches(lines):
        problems.append('Branch: is missing, or gives neither "<branch> at <commit>" nor "none"')
    return problems + reads_problems(lines)


def reads_problems(lines: list[str]) -> list[str]:
    reads, under = text_reads(lines), lines_under_reads(lines)
    if reads is None:
        return [f"{READS} is missing, or gives no number"]
    problems = []
    if reads != under:
        problems.append(
            f"{READS} says {reads}, and {under} follow it: one unbroken line per read, each "
            'starting "- ", directly under it'
        )
    if reads == 0 and not re.search(r"[a-z]", field(lines, READS)):
        problems.append(f"{READS} 0 needs a reason: 0, <why>")
    return problems


def commit_problems(named: dict[str, str], tips: dict[str, str | NotMeasured]) -> list[str]:
    return [
        f"Branch: {branch} is at {tips[branch]} in git, not {commit}"
        for branch, commit in named.items()
        if isinstance(tips[branch], str) and not tips[branch].startswith(commit)
    ]


def reader_problems(reads: int | None, helpers: list[str]) -> list[str]:
    readers = [helper for helper in helpers if helper.startswith(READER)]
    if reads is None or len(readers) <= reads:
        return []
    return [
        f"{READS} says {reads}, and the session started {len(readers)} readers: {quoted(readers)}"
    ]


def quoted(descriptions: list[str]) -> str:
    return ", ".join(json.dumps(text, ensure_ascii=False) for text in descriptions)


def branches_fact(
    tips: dict[str, str | NotMeasured], ahead: dict[str, str | NotMeasured], base: str
) -> str:
    if not tips:
        return "no branch"
    return ", ".join(
        f"{branch} not measured: {tip}"
        if isinstance(tip, NotMeasured)
        else f"{branch} at {tip}, commits ahead of {base}: {told(ahead[branch])}"
        for branch, tip in tips.items()
    )


def helpers_fact(reads: int, helpers: list[str], unread: NotMeasured | None) -> str:
    if unread:
        return told(unread)
    readers = [helper for helper in helpers if helper.startswith(READER)]
    others = [helper for helper in helpers if not helper.startswith(READER)]
    count = f'{len(readers)} "{READER}"'
    if len(readers) < reads:
        count += f" in this session's transcript, {reads} reads in the report"
    return f"{count}; other helpers: {quoted(others) or 'none'}"


def told(value: str | NotMeasured) -> str:
    return f"not measured: {value}" if isinstance(value, NotMeasured) else value


def git(*args: str) -> str | NotMeasured:
    run = subprocess.run(["git", *args], capture_output=True, encoding="utf-8", check=False)
    return NotMeasured(run.stderr.partition("\n")[0]) if run.returncode else run.stdout.strip()


def uncommitted_files() -> str | NotMeasured:
    status = git("status", "--porcelain", "--untracked-files=all")
    if isinstance(status, NotMeasured):
        return status
    return f"{len(status.splitlines())} in {Path.cwd().as_posix()}"


def helper_descriptions() -> tuple[list[str], NotMeasured | None]:
    """What each helper of the session was started for, and why one of them can't be read."""
    try:
        transcript = session_transcript()
    except NotMeasured as reason:
        return [], reason
    helpers, unread = [], None
    for path in subagent_transcripts(transcript):
        meta = path.with_suffix(".meta.json")
        try:
            helper = json.loads(meta.read_text(encoding="utf-8"))
            helpers.append(f"{helper['description']} ({helper['agentType']})")
        except (OSError, ValueError, KeyError) as error:
            unread = NotMeasured(f"{meta.name}: {error!r}")
    return helpers, unread


def main(item: str) -> int:
    lines = sys.stdin.read().splitlines()
    named = named_branches(lines)
    tips = {
        branch: git("show-ref", "--verify", "--hash", f"refs/heads/{branch}") for branch in named
    }
    helpers, unread = helper_descriptions()
    reads = text_reads(lines)
    problems = (
        shape_problems(lines, item) + commit_problems(named, tips) + reader_problems(reads, helpers)
    )
    if problems:
        print(f"not a Build report for {item}:", *problems, sep="\n- ", file=sys.stderr)
        return REFUSED
    # A repository with no remote has no origin/HEAD.
    default = git("rev-parse", "--abbrev-ref", "origin/HEAD")
    base = "main" if isinstance(default, NotMeasured) else default
    ahead = {branch: git("rev-list", "--count", f"{base}..refs/heads/{branch}") for branch in named}
    print(
        f"Facts: branches: {branches_fact(tips, ahead, base)}; "
        f"uncommitted files: {told(uncommitted_files())}; "
        f"helpers: {helpers_fact(reads, helpers, unread)}"
    )
    return 0


if __name__ == "__main__":
    for stream in (sys.stdin, sys.stdout, sys.stderr):
        stream.reconfigure(encoding="utf-8", newline="\n")
    sys.exit(main(sys.argv[1]))
