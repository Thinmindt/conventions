"""The time and tokens one Claude Code session has spent, as the build report's Usage line.

Reads the session's transcript, <config>/projects/<project>/<session>.jsonl, and the transcripts of
the subagents it started, <session>/subagents/*.jsonl. A model call is one assistant message; the
transcript writes a message in several entries, one per content block, and it is counted once. The
time runs from the transcript's first entry to now, so it includes waits on the owner and on queued
test runs.

Usage: python3 -I usage.py
The session is $CLAUDE_CODE_SESSION_ID, the config folder $CLAUDE_CONFIG_DIR or ~/.claude, and now
$SOURCE_DATE_EPOCH or the clock.
Prints one line. build-item.sh writes the report even when this fails, so none is lost to it.
facts.py finds the session's transcript and its helpers' through the functions here.
"""

import json
import os
import sys
from collections import Counter
from collections.abc import Iterable
from datetime import UTC, datetime
from pathlib import Path

TOKEN_KINDS = {
    "output_tokens": "output",
    "input_tokens": "input",
    "cache_creation_input_tokens": "cache writes",
    "cache_read_input_tokens": "cache reads",
}


class NotMeasured(Exception):
    """Why something could not be read."""


def model_calls(entries: Iterable[dict]) -> list[dict]:
    """Each model call's message, the last entry written for it."""
    calls = {}
    for entry in entries:
        message = entry.get("message") or {}
        if entry.get("type") == "assistant" and message.get("model") != "<synthetic>":
            calls[message["id"]] = message
    return list(calls.values())


def plural(count: int, noun: str) -> str:
    return f"{count} {noun}" if count == 1 else f"{count} {noun}s"


def amount(tokens: int) -> str:
    if tokens >= 1_000_000:
        return f"{tokens / 1_000_000:.1f}M"
    if tokens >= 1_000:
        return f"{tokens / 1_000:.1f}k"
    return str(tokens)


def duration(seconds: float) -> str:
    minutes = int(seconds // 60)
    return f"{minutes // 60}h {minutes % 60:02d}m" if minutes >= 60 else f"{minutes}m"


def usage_line(main: list[dict], subagents: list[list[dict]], now: datetime) -> str:
    here = model_calls(main)
    elsewhere = [call for entries in subagents for call in model_calls(entries)]
    calls = here + elsewhere
    started = min(datetime.fromisoformat(e["timestamp"]) for e in main if "timestamp" in e)
    tokens = ", ".join(
        f"{amount(sum(call['usage'].get(key) or 0 for call in calls))} {label}"
        for key, label in TOKEN_KINDS.items()
    )
    per_model = Counter(call["model"] for call in calls).most_common()
    models = ", ".join(f"{model} {count}" for model, count in per_model)
    return (
        f"Usage: {duration((now - started).total_seconds())} since the session started; "
        f"{plural(len(calls), 'model call')} ({len(here)} in this session, "
        f"{len(elsewhere)} in {plural(len(subagents), 'subagent')}); "
        f"tokens: {tokens}; models: {models}"
    )


def read_entries(path: Path) -> list[dict]:
    """A transcript's entries. The live session may be mid-way through writing its last line."""
    entries = []
    for line in path.read_text(encoding="utf-8").splitlines():
        try:
            entries.append(json.loads(line))
        except json.JSONDecodeError:
            continue
    return entries


def session_transcript() -> Path:
    session = os.environ.get("CLAUDE_CODE_SESSION_ID")
    if not session:
        raise NotMeasured("CLAUDE_CODE_SESSION_ID is not set")
    projects = Path(os.environ.get("CLAUDE_CONFIG_DIR") or Path.home() / ".claude") / "projects"
    transcripts = sorted(projects.glob(f"*/{session}.jsonl"))
    if not transcripts:
        raise NotMeasured(f"no transcript for session {session} under {projects}")
    return transcripts[0]


def subagent_transcripts(transcript: Path) -> list[Path]:
    return sorted(transcript.with_suffix("").glob("subagents/*.jsonl"))


def main() -> str:
    try:
        transcript = session_transcript()
    except NotMeasured as reason:
        return f"Usage: not measured: {reason}"
    epoch = os.environ.get("SOURCE_DATE_EPOCH")
    now = datetime.fromtimestamp(int(epoch), UTC) if epoch else datetime.now(UTC)
    return usage_line(
        read_entries(transcript),
        [read_entries(path) for path in subagent_transcripts(transcript)],
        now,
    )


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    print(main())
