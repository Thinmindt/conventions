# conventions

A Claude Code plugin carrying how code is written in every project, whatever machine it runs on.
Three skills loaded when the work calls for them, and one the owner invokes:

- **python-style** — the Python style guide: naming over narration, what a comment may say,
  docstrings, logging, interfaces versus internals (hardware behind a boundary), errors, tests,
  tooling, how to write a design document so it is still true months later, and how to keep a
  roadmap the plan as it stands. The skill body *is* the guide; a project's `docs/STYLE.md` is
  one line linking to it, so people read it without Claude and no copy drifts.
- **python-traps** — rules for code that runs unattended: threads and locks, callbacks on someone
  else's thread, files that must survive a crash, network filesystems, services under systemd,
  uv with apt-only packages, and what may go in a public repository. Each names the failure it
  prevents; each was paid for once.
- **doc-audit** — a periodic hard look at every document in a project, tracked or not: true to the
  code and the machine, current (plans are the plan as it stands, history archived), each fact in
  one place, shaped so a stranger could draw the system from it, readable in measured budgets,
  nothing private, nothing tied to one installation or one person's settings. It carries
  `check_private.sh`, the privacy check every public project copies into `scripts/` unchanged (a
  project adds its own terms with `scripts/private_terms.sh`), and `check_secrets.sh`, the secret
  scan every project with a gate copies the same way, public or private.

- **build-item** — `/build-item <item-id>`, or the owner asking Claude to build an item by its id
  (never on Claude's own initiative), the owner's side of the loop with their Project
  Manager agent: it reads one agreed work item from the Project Manager's workbench, builds it to
  its acceptance criteria on a branch named for it in the current checkout, runs the repository's
  gates, and hands the diff to fresh read-only readers: `agents/item-reviewer.md` judges it against
  the criteria, a panel of `agents/practice-reviewer.md`, one per lens in
  `skills/build-item/lenses/` that the diff calls for, reads it for practice, and
  `agents/finding-verifier.md` tries to refute what the panel found. It loops on a fail at most
  three times, and ends with a build report written to a dated file in the exports folder the
  Project Manager reads, closed by a line of the session's time and tokens that `usage.py` reads
  from the session's transcript. It never pushes, opens a pull request or writes to the workbench. The
  workbench and exports paths live in `WORKBENCH` and `EXPORTS`, or in
  `${XDG_CONFIG_HOME:-~/.config}/conventions/workbench` and `.../conventions/exports`, one file
  each, outside every project. The lenses are rewritten for a diff from the expert lenses of
  NanoClaw's architect agent template, and `cites.py` is a smaller form of that agent's citation
  check.

A session-start hook reminds Claude to offer the audit when a project with a `CLAUDE.md` or a
`docs/` directory has not had one for 30 days (`DOC_AUDIT_DAYS` changes that). The date of the
last audit is kept per project under `${XDG_STATE_HOME:-~/.local/state}/conventions/doc-audit/`,
outside the project, so it never shows up in a diff.

## Plans

What comes next is in [docs/ROADMAP.md](docs/ROADMAP.md). How this plugin compares with
published agentic-engineering practice is in [docs/survey-2026-09.md](docs/survey-2026-09.md), as
of that date.

## Checks

`scripts/check.sh` runs every gate, locally and in CI: the privacy check and the secret scan (and
that their copies still match the templates), the JSON files parse, shellcheck, codespell, `scripts/check_examples.sh`,
which parses every `python` example in the skills and runs ruff over them with the rules the guide
itself states, and `scripts/test_scripts.sh`, which exercises the scripts, `build-item.sh`
included, in throwaway directories. It needs `uv`; the tools run through `uvx` at pinned versions,
and the secret scanner comes from the scan's own download.

## Installing

```
claude plugin marketplace add Thinmindt/conventions
claude plugin install conventions@conventions
```

## In a project

A project's `docs/STYLE.md` links to the guide instead of carrying a copy:

```
This project follows [the conventions style guide](https://github.com/Thinmindt/conventions/blob/main/skills/python-style/SKILL.md).
```

`scripts/check_private.sh` and `scripts/check_secrets.sh` are the two files a project copies,
unchanged, from `skills/doc-audit/`, and its `scripts/check.sh` runs both. The private terms live
outside the copy. The secret scan runs the scanner pinned in the script, which the first run
downloads into `~/.cache/conventions/`; offline, that first run fails. A false positive the owner
has reviewed goes in the ignore file the script's header names.

## Updating

After a change, bump `version` in `.claude-plugin/plugin.json` and push. Then on each machine:

```
claude plugin marketplace update conventions
claude plugin update conventions@conventions
```

## Writing a skill

A skill's `description` is the only thing Claude reads before deciding whether to load it, so it
is written for that decision and nothing else. First what the skill covers, in the words a task
would use: the things being written, the libraries, the file types. Then `Use when`, naming the
situations. Then, where a near miss is likely, what it does not cover. It does not summarize the
body, and it stays under 1024 characters, the limit Claude Code enforces. The three skills here
are the pattern; a description that reads well but names no situation will not load.
