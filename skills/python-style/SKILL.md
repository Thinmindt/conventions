---
name: python-style
description: The Python style guide for every project, plus the rule for design documents. Covers naming over narration, what a comment may say, docstrings, logging, interfaces versus internals (including hardware behind a boundary), errors, tests, tooling (one gate script, lint ratchets, noqa reasons), how to write a design document (DESIGN.md: the decisions as evidence under the mechanisms they shaped, with diagrams) so it is still true months later and can be read whole, how to keep a roadmap the plan as it stands, and how to write any project document for a person (one question per document, shape first, one home per fact, examples kept true by tests, a glossary, measured budgets, a cold read). Use before writing or reviewing Python in any project, before code that talks to hardware, and before writing or editing a README, design document or roadmap in any project. A project's docs/STYLE.md links here; never copy the guide into a project.
---

# Python Style Guide

Conventions for writing and reviewing Python in every project. Ruff and mypy enforce the
mechanical parts; this document covers the judgment they cannot.

The guiding idea: **the code should say what it does, and comments should say what the code
cannot.** Most style debates resolve once you ask which of those two a line is doing.

---

## Naming over narration

A comment that explains what the next line does is a missing name. Extract a predicate or
introduce a constant instead — names cannot drift from the code the way comments can.

```python
# avoid
# The previous job is still running and still owns the handle.
if self._worker is not None and self._worker.is_alive():
    return None

# prefer
if self._previous_job_is_still_running():
    return None
```

The same applies to literals. A number that needs a comment wants a constant:

```python
# avoid
sock.settimeout(5.0)  # give the remote end time to answer

# prefer
CONNECT_TIMEOUT_SECONDS = 5.0
sock.settimeout(CONNECT_TIMEOUT_SECONDS)
```

Prefer small, well-named helpers over long functions punctuated by section comments. If you
find yourself writing `# --- validation ---`, that block is a function.

## Comments

Comments describe **current behavior**, not the reasoning that produced it. Keep them short.
Assume the reader is busy, competent, and already looking at the code.

Write one when the code cannot state the fact itself:

- surprising behavior of a third-party call
- a constraint the code must respect
- a non-obvious consequence a caller needs to know

Do not write:

- what the next line does — name it instead
- why an alternative was rejected
- measurements, benchmarks, or history

```python
# avoid
# Two calls would consume two separate requests, so the frames would be
# different exposures and the loop would run at half rate (measured 15 vs 30/s).
arrays, _ = camera.capture_arrays(["main", "lores"])

# prefer
"""Both streams from one request."""
```

Rationale, benchmarks and rejected alternatives go in a **design document**, read once rather
than re-read on every visit to the file. A comment beginning "deliberately", "we used to", or
"this would otherwise" is describing a decision and belongs there.

The exception is a `noqa`, which needs its reason inline to be reviewable. Keep it to a clause.

## Design documents

The design document is where the reasoning lives, and it has a failure mode of its own: being
written from the vantage point of the day it was written. An entry is read months later by
someone who was not there, so each one gives three things and nothing else:

- **What** the decision is, in present tense, as a fact about the code.
- **Why** — the measurement, the failure mode, or the constraint. This is the part a reader
  cannot recover from the code.
- **When**, as a date on the decision: `**Draining happens off-thread** (2026-08-29).` It says
  how fresh the measurement is and gives `git log` a handle.

Then the rules that follow from that:

- **Never write a pending state.** "Still to be confirmed once the cooler is fitted" is false
  within a week and nothing flags it. Pending work goes in the roadmap, where an unchecked box
  *is* the status.
- **A rejected alternative is a fact about the world, not a story about the code.** "Two
  `capture_array` calls run at 15 fps", not "we used to make two calls". The first stays true
  after the function is renamed; the second is git's job, and it ages.
- **An incident is evidence, not narrative.** "A detector started by hand stays down after a
  power cut until a person notices; one such gap cost 4.5 h" carries everything the reader
  needs. The date of the incident, who noticed and what happened next do not.
- **Sample size is part of the measurement.** "From one visit" or "from 22 clips" is what lets
  the next person decide whether to trust the number or re-measure.

The test is the same one as for comments, one level up: would the sentence still be true and
still be useful if the reader had no idea when it was written?

An entry is one decision; a project makes a hundred, and the order they were made in is the
worst order to read them in. The document's shape:

- **Sections are mechanisms, in the order the data flows.** Each is one thing the system does
  and opens with how that works today: a paragraph a stranger could draw the mechanism from,
  and a picture where there is a flow, a state machine or more than one thread. The entries
  follow as the evidence under it.
- **A principle is stated once**, where it governs; an entry that applies it says so in a
  clause. The same reason written under five entries reads as five facts and drifts as five.
- **An entry holds a measurement or a failure.** A decision whose whole reason fits in a
  sentence is a clause in its mechanism's opening, not an entry.
- **Pictures are text in the document**, Mermaid in a fenced block, so they diff, are reviewed
  and render where the document is read. Long labels over many steps go top to
  bottom; a chain of short labels, broken across lines, reads left to right. Either way the
  page width decides, so render it there. A box or an arrow is a claim about the
  code, checked like a sentence, and a picture is checked by rendering it and looking, since a
  diagram that does not parse or cannot be read passes every text check.
- **Evidence gets a document of its own when it outgrows its summary.** The design document
  stays the map, readable in minutes: each mechanism's summary, with its picture, ends with a
  link to its decisions in `docs/design/<domain>.md`. There each decision is a heading carrying
  its date, under a contents list, so the list reads as a run of dated claims: a tier between a
  summary and its evidence, and GitHub's outline navigates it.
- **Reorganize in steps a reviewer can check:** the moves alone first, proved by comparing the
  paragraphs before and after; then the openings, as pure additions; then the merges, where
  every deletion stands on its own.

## Plans

The roadmap is the plan as it stands today: what is decided, what is next, what is open. It is
the one document allowed a pending state, because an unchecked box *is* the status.

- **A feature starts as a roadmap entry** that says what, how, and **done means**: what a check
  or a person will see when it is finished. Write the entry and the code on one branch, entry
  first, so the box is ticked by the change that earns it.
- **Finished work leaves.** A done item, the history behind a decision and a measurement that
  fed a decision already made move verbatim to an archive beside the roadmap, under the same
  heading, with the date they moved.
- **Section numbers never change.** Commit messages and the design document cite them; the
  archive keeps the history under the number, and the roadmap keeps the plan.
- A to-do list of things only the owner can do follows the same rule: open items only, done
  ones in its archive.
- **It opens with where things stand**: what is built, what is under way, and what each open
  item waits on, as the items themselves state it, in a picture where there are chains. A
  reader should not need the whole file to learn what is next.

## Written for a person

Truth and currency are not enough: a document is read by someone who was not there, often in a
hurry, and one they cannot follow is as good as missing.

- **Each document answers one question, and says which.** The README: what is this for, and how
  do I use it. The design document: how does it work, and why. The roadmap: what is next. An
  agent guide: how do I work here without breaking anything.
- **The shape first, then depth on demand.** Each document opens with the whole of its subject,
  readable in five minutes: what it is for, a picture, the main parts. Each part then unfolds a
  layer at a time; the complexity of the domain sets how deep, not the order things were written
  in.
- **One home per fact, where a reader would look for it.** A higher layer may summarize what a
  deeper one states, as long as it points there. Two full statements in two homes drift apart.
- **Concrete before abstract.** Show each artifact a reader meets, a file's contents, a row, a
  log line, as the code writes it, and keep it true with a test that fails when the code moves.
- **Evidence keeps its size.** A failure or a measurement that justifies a decision keeps its
  numbers and date: "blocked for 3 h 46 min while the host's own heartbeat stayed green".
  Generality removes whose setup it was and what happened next, not how big it was.
- **One word for one thing, defined once**, in a glossary the documents link to. The product's
  own words win, and spelling is American, the same in prose and in code.
- **Budgets for the summary tiers, measured rather than guessed.** A README, a design
  document's map and a roadmap's opening keep sentences averaging no more than about 22 words,
  prose paragraphs under 150, a list for an enumeration and prose for an argument; a roadmap
  item, which carries a spec and its done-means, gets 250. The evidence below a summary may run
  as long as its topic needs, though a paragraph still splits where its argument turns. The
  doc-audit skill carries the script that measures them.
- **The register follows the tier.** The top of a README speaks to the person with the problem,
  in their words: "your cat", what the system does for them before how it does it, a principle
  with one reason, and no figure in the prose, since a figure's home is a settings table or the
  evidence, where a test pins it. An aside that matters is a sentence; one that does not is cut.
  The vocabulary is the subject's own, used without apology: the reader is assumed capable. A
  procedure below that, an install or a calibration, is one claim a sentence, with a reason only
  where the sentence collapses without it. The evidence, and a guide for agents, are written to
  be checked: every claim pinned, every edge case named. Who reads a paragraph sets its register,
  not who wrote it.
- **Read it cold.** A document nobody new has read is untested. After a large change, have
  someone without the context, a person or an agent started with no memory, read the opening for
  five minutes and write down what they could not answer; then answer it in the document.

## Docstrings

One line if one line does it. Say what the thing is for; add a second paragraph only for a
consequence the caller must know — what blocks, what raises, what runs on another thread.

Do not restate the signature. Types already do that, and the type checker enforces them.

```python
def capture(self) -> tuple[Frame, Frame]:
    """Both streams from one request. Blocks until the next frame."""
```

## Logging

Use a module-level logger; never `print()` in application code.

```python
log = logging.getLogger(__name__)
```

`print()` is block-buffered when stdout is not a terminal, so under a service manager the
buffered lines are lost if the process is killed rather than exiting cleanly. Logging also
gives levels, timestamps, and module names for free.

- **Lazy formatting.** `log.info("Saved %s", path)`, not `log.info(f"Saved {path}")`. The
  arguments are not rendered when the level is disabled.
- **`log.exception(...)` inside `except`.** It attaches the traceback and takes no exception
  argument.
- **Configure the root at `WARNING`, and raise only your own loggers to `INFO`.** A blanket
  `INFO` root switches on every third-party library, and chatty dependencies bury your output.

Standalone scripts whose output *is* the product are the one place `print()` is right. Say so
in the script's docstring so it does not look like an oversight.

## Interfaces versus internals

A leading underscore is a claim that nothing outside the class touches this. The moment another
class calls it, that claim is false — rename it. A private method with external callers is
worse than a public one, because it tells readers a boundary exists where it does not.

**Hardware sits behind a boundary.** Code that talks to a device — a camera, a sensor, a GPIO
pin, an accelerator — lives in one module per implementation, behind an interface the rest of
the program depends on. Build for the hardware you have, as the first implementation rather than
the only one: a replacement camera, a cheaper board or a second unit should be a new module, not
an edit through the whole program. Everything specific to the device (its sensor modes, formats,
frame rates, quirks) stays inside its implementation, and the docs name it as that
implementation, not as a requirement of the project. Enforce the boundary with the linter: ban
the device library's imports everywhere except its implementation, and test the rest of the
program against a fake of the interface.

```toml
[tool.ruff.lint]
extend-select = ["TID251"]

[tool.ruff.lint.flake8-tidy-imports.banned-api]
"picamera2".msg = "only the camera implementation module may import picamera2"

[tool.ruff.lint.per-file-ignores]
"src/capture/picamera2_camera.py" = ["TID251"]
```

**An outside service is optional and spoken to in a plain protocol.** A heartbeat monitor, an
alerting service or a remote store is configured by a setting, usually a URL, and reached
through the plainest protocol that does the job (an HTTP GET, SMTP), so any service that speaks
it will do. With the setting empty the feature is off and the program runs as before. The docs
say that the service is set up outside the project, and name one only as an example, never as a
requirement.

## Errors and exceptions

Catch what you can act on. A bare `except Exception` is defensible at a process boundary or in a
loop that must not die, and suspicious anywhere else.

Choose the log level by whether the failure is expected:

- **Unexpected** — a catch-all, a cleanup path, a bug: `log.exception(...)`, because the stack
  is the useful part.
- **Anticipated** — a full disk, a missing file, a refused connection: `log.error(...)` with the
  error text. A traceback for a condition you predicted is noise, and at volume it is expensive.

Raise with a clear message at the raise site. A bespoke exception class is worth it when callers
need to catch that specific failure, not merely to satisfy a linter.

## Tests

**Assert something that would fail if the behavior were deleted.** A test asserting only that a
call did not raise usually passes forever, including after the feature is removed. Check the
output, the state, or the side effect.

**Mutation-check a regression test once.** Reintroduce the bug and confirm the test fails. A
regression test that never failed has not been shown to work.

**An invariant a document states gets a test.** "Never logged", "never on the capture thread",
"refused at startup": a sentence in a README or a design document is a promise, and without a
test that fails when it breaks, the code drifts from it unnoticed. Write the test when you write
the sentence, and cover every case the sentence names, not only the one in front of you: a README
that lists three URL formats has promised all three.

**Fakes honor the real contract.** When production code starts calling a new method, the fake
grows it too. A fake that has silently diverged tests a shape that does not exist — and the
symptom is often an exception inside a worker thread rather than a clean failure.

**Bound your waits.** Join threads and poll conditions with a timeout, and assert on the result.
`assert not thread.is_alive()` after an unbounded join is a tautology, and a regression hangs the
suite instead of failing it. Give the whole suite a timeout too.

**Patch the name the code looks up.** A subclass binds its base class at import time, so
patching the base in its module changes nothing for a subclass that already exists. Patch the
class the code under test constructs, where it constructs it.

**Keep manual and hardware scripts out of collection by name.** A script named `check_*.py`
matches none of pytest's globs, so it cannot be collected by accident. `norecursedirs` is not
enough: it suppresses directory walking and does nothing for an explicitly named path.

**Never read a streaming or infinite response through a buffering test client.** It reads to
the end, the end never comes, and the suite hangs with no failure. Build the response in a
request context and take what you need from the generator directly.

**A layout is verified by looking at it.** No gate can see a page. Render it at a phone size and
a desk size, read the screenshots, and only then call the change done.

**Prove a comment-only change with the AST.** Parse each file before and after, strip the
docstrings, and compare `ast.dump`. Equal dumps mean no behavior changed.

## Tooling

Every commit must pass the linter, the formatter check, the type checker, and the tests.

**One script runs every gate, and CI runs that same script,** in the order that fails fastest.
A gate that only CI runs is found after the push; one that only a laptop runs drifts.

**Lint the shell and spell-check everything.** Shell scripts go through shellcheck and every
tracked file through codespell, as gates like any other. Pin both and install them without
root — as dev dependencies, or through `uvx` (`uvx --from shellcheck-py==<version> shellcheck`,
`uvx codespell==<version>`) — so every machine and CI run the same version.

**Adopt lint rules by measuring, not by reputation.** Turn a rule on, look at what it actually
flags, and decide. Rules that report nothing today still cost nothing and guard the future;
rules that report a hundred things need a plan, not a bulk `noqa`.

**Treat complexity as a ratchet.** Set the limit at the current worst function so new complexity
must be extracted rather than absorbed. Raise it deliberately, never to silence a warning.

**Exempt tests where the rule does not fit.** In test code the literals often *are* the expected
values, `assert` is the mechanism, and fixtures are unused by design. Exempting those is honest;
it is not license to leave every literal bare, because a number that is a *threshold* rather than
an expected value still wants a name.

**Every `noqa` carries its reason.** A bare code records only that someone silenced it.

```python
app.run(host="0.0.0.0", port=port)  # noqa: S104 -- LAN-only by design, see the README
```

If you cannot write the reason in a clause, you probably should not be suppressing the rule.
