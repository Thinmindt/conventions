---
name: doc-audit
description: A hard look at every document in a project — tracked docs, local notes, to-do lists, agent memory and the install instructions of companion repos — so that each is true to the code and the machine, current (plans are the plan as it stands, history archived), stated once in the place it is most useful, shaped so a stranger could draw the system from it, readable by a person in a hurry, safe to publish, and free of one installation's or one person's settings. Use when the session-start reminder says an audit is due, when asked, or, scoped to the documents it touches, before a branch that changes documents goes to the owner. During other work, when you notice a document that contradicts the code or the machine, a plan that is no longer the plan, a fact stated in two places, a design document whose entries read in the order they were written, or a private or installation-specific detail in a tracked file, say so and offer this audit; do not start it unasked.
allowed-tools: Bash(bash ${CLAUDE_SKILL_DIR}/doc-audit.sh *), Bash(python3 ${CLAUDE_SKILL_DIR}/readability.py *)
---

# Documentation audit

Documents rot quietly: the code moves on, a plan is half done, a number was true on the day it
was measured, and a fact written in two places is soon true in one. This audit finds that rot and
fixes it, once enough has changed rather than by accident. Every document should come out of it:

1. **True** — it matches the code, the data and the machine as they are today.
2. **Current** — a plan is the plan as it stands; finished work and history have moved out.
3. **In one place** — each fact lives where it is most useful, and everywhere else points there.
4. **Safe to publish** — nothing private in a tracked file or a commit.
5. **General** — nothing depends on one installation's hardware or one person's settings.
6. **Shaped** — it can be read whole: its sections are the mechanisms, each opened by how it
   works, with a picture where words would need a dozen entries.
7. **Readable** — a stranger gets its shape in five minutes, and its prose stays inside the
   budgets python-style sets.

## Take inventory first

List every document before judging any of them, because the stale ones are usually the ones
nobody opens:

- **Tracked:** `git ls-files '*.md'`, plus prose that ships in code (docstrings, comments,
  templates, unit files, scripts' usage text).
- **Untracked:** `git status --ignored --short`, looking for notes such as `CLAUDE.local.md`,
  private `docs/` files and to-do lists.
- **Agent memory:** the project's memory directory, if the agent keeps one. Memories go stale
  like any other document, and a stale one is repeated with confidence.
- **Companion repositories** the docs send a reader to: plugins, kits, templates. Their install
  instructions are part of this project's documentation.

An untracked document has no copy off the machine unless something makes one. Note how each is
backed up, and report any that is not.

## The project's own rules

Read the project's agent guide (`CLAUDE.md`) for documentation rules of its own — how its
roadmap is numbered, what must be backed up after an edit, which pages need a screenshot — and
apply them alongside the checks below. Run every check script the project has; its privacy
check in particular (below) is where project-specific private terms are defined.

## The checks

Run each check over each document. Fix what is yours to fix; collect what is not for the report.

**True.** Verify, do not trust. Every claim that something is built, installed, running,
measured, merged or pushed is checked against the code, the database, the service or the
remote. Every reference must resolve: file paths, functions, classes, settings and their
defaults, commands, section numbers, links. Try install and clone instructions as a stranger
would, without your credentials (`git ls-remote https://…` needs none for a public repository).
Where two documents disagree, reality decides, not the newer document.

**Current.**

- A plan or a to-do list holds only what is open; the rest moves verbatim to its archive, as
  python-style's "Plans" says.
- Numbers that decay — counts, free space, versions, "as of" snapshots — are re-measured and
  dated, or replaced by how to measure them.
- A design document states decisions, never a pending state (see python-style, "Design
  documents").

**In one place.** Decide where each fact belongs, the place a reader would look for it, then
make every other mention a pointer, or a summary at a higher layer that points there:

| document | holds |
|---|---|
| source comments | what the code cannot say; spartan, present tense |
| design document | why the code is as it is: the decision, its reason, its date |
| roadmap and its archive | the plan as it stands; what was done and why it changed |
| agent guide (`CLAUDE.md`) | the traps an agent must not fall into, and how to work here |
| README | what a stranger needs to install and use it |
| local notes (`CLAUDE.local.md`) | this machine and its owner |
| to-do list and its archive | what only the owner can do |
| agent memory | only what none of the above records |

Two statements of one fact are a contradiction waiting to happen: keep the one in the right home
and cut or point the other. Rationale found in a source comment moves to the design document.

**Shaped.** Read the document whole before any entry of it, and ask whether a stranger could
draw the system from it. For a design document the shape is python-style's ("Design
documents"): sections are the mechanisms in the order the data flows, each opening with how it
works today and a picture where there is a flow, a state machine or more than one thread; a
principle is stated once; an entry holds a measurement or a failure. The signs of the opposite:
entries in the order they were written, one reason repeated under several entries, a section
that is a third of the document and a grab-bag, a mechanism with a flow and no picture of it. A
picture is a set of claims: each box and arrow is checked against the code like a sentence, and
the picture is rendered and looked at, as a page change is.

`render.py`, beside this skill, renders a Markdown file as GitHub shows it, diagrams included,
and screenshots its first screen and the whole page. Read the images, not just its report that
every diagram rendered:

```
python3 ${CLAUDE_SKILL_DIR}/render.py docs/DESIGN.md ~/rendered
```

It needs chromium and the network, and takes a minute or two a page. The output goes under the
home folder because a snap-packaged chromium cannot see the host's `/tmp`.

**Readable.** Measure every tracked document with the script beside this skill, the summary
tiers first and the evidence after `--detail`:

```
python3 ${CLAUDE_SKILL_DIR}/readability.py README.md docs/*.md --detail docs/design/*.md
```

It reports the average sentence, the long ones and every paragraph over budget, with its line. The
budgets are python-style's ("Written for a person") and bind the summary tiers: there a number
over budget is a finding, and the fix is a shorter sentence, a list, a paragraph split where its
argument turns, or detail moved down a tier, never the evidence cut. Evidence after `--detail` is
measured for information; long sentences belong there, not above it.

Beside the numbers, read the top tier's prose for its register: a sentence out of the register
python-style's "The register follows the tier" sets is a finding there.

Then read each document's opening as a stranger would, rendered (above): does it say which
question it answers, does it show the whole shape before the parts, is there an example of each
artifact it describes, and are its words the glossary's? After a large change, run a cold read:
an agent started with no memory of the project reads the opening for five minutes and lists what
it could not answer, and each answer goes into the document.

**Safe to publish.** Look for everything python-traps' "A public repository" keeps out of tracked
files and commits; anything private moves to a gitignored file. If it has already been pushed,
report it; rewriting pushed history is the owner's decision.

Every public project carries the check that enforces this, `scripts/check_private.sh`, copied
unchanged from `check_private.sh` in this skill's directory and run first by the project's gate
script. It fails when a term appears in a tracked or about-to-be-added file, or in the author,
committer or message of a commit no remote has yet. Its terms come from two places:

- `.private-terms`, gitignored, one per line, in the main checkout: the addresses, hostnames and
  tokens of this installation. Add to it whenever a new one turns up.
- `scripts/private_terms.sh`, tracked and optional: the project's own rule for terms that live
  elsewhere, printed one per line. CatDetector's prints the cats' names from `CAT_NAMES` in
  `.env`, so the names are private without being written down twice.

In a main checkout or a fresh clone, CI's included, the check passes with no list and says it
skipped. In a linked worktree it reads both places in the main checkout too, adds what it finds to
the worktree's own, and fails where it cannot tell what is private:

- **No list in either checkout.** The owner puts a `.private-terms` in the main checkout. Whether it
  may be empty is their decision, so ask; never add one to make the gate pass. An empty one in the
  worktree does not count.
- **The worktree has a `private_terms.sh` and the main checkout does not.** When the default branch
  has the script, the main checkout is behind: ask the owner to bring it up to date. A new script is
  added on a branch in the main checkout, not in a worktree.
- **The main repository is bare,** so there is no main checkout to read.

Anywhere, it fails and says what failed when git, a search or `private_terms.sh` fails or a list
cannot be read.

If the project's copy has drifted from the template, bring it back and move the difference into
`private_terms.sh`. A project with no copy gets one as part of the audit.

Every project with a gate script, public or private, also carries `scripts/check_secrets.sh`,
copied unchanged from `check_secrets.sh` in this skill's directory and run by the gate after the
privacy check where there is one. It scans the same files and the unpushed commits with the
scanner pinned in the script, by version and hash, which the first run downloads (offline, that
first run fails). A project with no copy gets one as part of the audit, and a drifted copy is
brought back. A finding is a secret until the owner says otherwise: an entry in the ignore file
the script's header names is the owner's decision, so a proposed one goes under "Needs the
owner", never into the file to make the gate pass.

**General.** A stranger with different hardware and different settings should be able to follow
every tracked document. Look for:

- Rules that hold only because of one person's settings, and examples with real names
  (python-traps, "Nothing tracked may depend on one person's settings").
- Installation-specific values written as if universal (a device model, a count, a network
  service, a screen size). Make them configuration with a documented default, or state the
  requirement every installation must meet, and say which choices would change how well the
  project works.
- One installation's own record: its counts, progress, free space, incidents, hardware and
  services, and phrasing such as "this installation's" or "the owner's". It goes in a gitignored
  local note (python-traps, "Tracked files are written for a stranger"); err on the side of
  sharing less.
- Evidence cut down in the name of generality. A measurement or an incident that justifies a
  decision keeps its numbers and its date (python-style, "Written for a person"); generality
  removes whose setup it was, not how big it was.
- Hardware outside its boundary (python-style, "Hardware sits behind a boundary"). Every
  device library should be importable only inside its implementation, with the linter enforcing
  it; grep for its imports elsewhere, and for device-specific values (models, modes, formats,
  sizes) in code or docs that are not that implementation's.

**Consistent with the conventions.** Comments and docstrings follow python-style; design entries
give what, why and when; a project's `docs/STYLE.md` links to the python-style guide rather than
carrying a copy of it, which would drift. A project that makes the readability budgets a gate
copies `readability.py` into `scripts/` unchanged, as it does `check_private.sh`, and imports
`measure()` in a test; its copy matches this skill's.

## How to run it

- Tracked changes go on a branch and follow the project's review rules; never push, merge or
  restart anything as part of the audit. Untracked documents are edited in place and backed up
  the way the project backs them up.
- Keep the commands read-only while verifying: query, list and grep; do not start services.
- When text moves to an archive, prove nothing was lost: every line of the old file appears in
  the new file or the archive, or is a rewrite you can name.
- When a document is reorganized, do it in commits a reviewer can check: the moves alone,
  proved the same way; then the additions; then the merges, where each deletion stands on its
  own.
- Run the project's checks before committing.

## Report

Group the findings:

- **Fixed**, each with its file. This group is published in a commit message, so a line about
  something private says what kind of thing it was and which file it was in, never the thing itself.
- **Needs the owner:** decisions, hardware, anything needing their credentials or sudo, history
  rewrites.
- **Questions** the audit could not answer from the code, the data or the machine.

Give measurements with their date. Only "Fixed" is ever committed. "Needs the owner" and
"Questions" can hold what no public repository may carry, so they stay out of every commit message
and out of the pull request's text. Once every fix and move is committed:

1. Write the whole report to `DOC_AUDIT_REPORT` in the folder
   `git rev-parse --path-format=absolute --git-common-dir` prints. That is the main checkout's git
   folder, so the report is never committed and is still there when a worktree is removed.
2. Give the owner "Needs the owner" and "Questions" in the session, in full. The commit waits until
   they have been given.
3. Write a second file beside it, `DOC_AUDIT_COMMIT`: a subject line, a blank line and the "Fixed"
   group, nothing else.
4. Record the audit in a commit of its own, the audit's last. Its last line is the trailer
   `doc-audit.sh mark` prints, which is what the session-start reminder looks for:

   ```
   bash ${CLAUDE_SKILL_DIR}/doc-audit.sh mark
   git commit --allow-empty -F <DOC_AUDIT_COMMIT's path> --trailer "<the line mark printed>"
   ```

5. Run the project's `scripts/check_private.sh` again, before anyone pushes: it reads the messages
   of unpushed commits, and this one is new. On a hit in this commit, correct `DOC_AUDIT_COMMIT` and
   run the `git commit` line again with `--amend` added. On a hit in an earlier unpushed commit,
   rewrite that commit. One more commit would leave the text in the history either way. Then run
   the check again, until it passes.

`--allow-empty` makes the commit with nothing staged, so an audit that found nothing to fix is
recorded the same way. If the project squash-merges, the trailer has to end the squash commit's
message, or main never sees the audit: the same line anywhere else in a message records nothing.

## Between audits

A branch that changes documents gets this audit's checks, scoped to the documents it touches,
before it goes to the owner, the way a branch that changes code gets a code review. Outside
build-item, whose review reads every diff it builds, a document change does not get a code
review. A code change does not skip one because it also edits a document.

The reminder at session start comes when `DOC_AUDIT_CHANGED_LINES` lines (default 2000) or more
of tracked files have changed since the last audit commit, working tree included, or when no
audit commit is reachable. Code counts as well as documents: documents rot most when the code
moves and they stand still. Untracked documents are outside git's view, so nothing triggers on
them; they are checked whenever an audit runs for any other reason. A project outside git gets no
reminder, since an audit there cannot be recorded. The reminder says it cannot tell when git
refuses the repository, in a shallow clone whose cut hides the audit commit, and in a partial
clone, where counting would fetch from the remote.

The default is the size of a large feature or a few small ones, a judgment rather than a
measurement, since one line can put a document out of date and no count says which. Set it per
project by how the audits feel: too much found means lower, nothing found means higher. Between
audits, drift you notice while working is fixed if it is in a file you are already changing and
mentioned otherwise, with an offer to run this audit.
