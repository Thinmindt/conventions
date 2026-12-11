"""render.py's own decisions, with the browser stubbed.

Browser loads planted pages in a real browser, where one is on PATH, and needs the network.
"""

import base64
import contextlib
import hashlib
import io
import json
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "skills" / "doc-audit"))

import render  # noqa: E402


def run_main(browser_run, args=None, which="chromium"):
    """Run main() on a one-line page with subprocess.run replaced; return (code, stderr, commands)."""
    commands = []

    def fake_run(command, **kwargs):
        commands.append(command)
        return browser_run(command, **kwargs)

    with tempfile.TemporaryDirectory() as folder:
        page = Path(folder) / "page.md"
        page.write_text("One line.\n", encoding="utf-8")
        errors = io.StringIO()
        with mock.patch.object(render.shutil, "which", return_value=which):
            with mock.patch.object(render.subprocess, "run", fake_run):
                with contextlib.redirect_stderr(errors), contextlib.redirect_stdout(io.StringIO()):
                    code = render.main([str(page), folder] if args is None else args)
    return code, errors.getvalue(), commands


def answers(title):
    def browser_run(command, **kwargs):
        stdout = f"<html><head><title>{title}</title></head></html>" if "--dump-dom" in command else ""
        return subprocess.CompletedProcess(command, 0, stdout=stdout, stderr="")

    return browser_run


class Main(unittest.TestCase):
    def test_wrong_arguments_print_the_usage(self) -> None:
        code, errors, _ = run_main(answers("RENDERED 0 100"), args=[])
        self.assertEqual((code, errors.startswith("Usage:")), (2, True))

    def test_no_browser_is_named_as_such(self) -> None:
        with self.assertRaisesRegex(SystemExit, "no browser found"):
            run_main(answers("RENDERED 0 100"), which=None)

    def test_a_page_that_does_not_render_exits_1(self) -> None:
        code, errors, _ = run_main(answers("ERROR Parse error on line 2"))
        self.assertEqual(code, 1)
        self.assertIn("did not render: ERROR Parse error on line 2", errors)

    def test_a_rendered_page_is_screenshot_twice(self) -> None:
        code, _, commands = run_main(answers("RENDERED 1 500"))
        self.assertEqual(code, 0)
        self.assertEqual(sum(any(a.startswith("--screenshot=") for a in c) for c in commands), 2)

    def test_the_page_cannot_read_local_files(self) -> None:
        _, _, commands = run_main(answers("RENDERED 0 100"))
        self.assertNotIn("--allow-file-access-from-files", [a for c in commands for a in c])

    def test_a_browser_that_fails_says_why(self) -> None:
        def browser_run(command, **kwargs):
            raise subprocess.CalledProcessError(1, command, output="", stderr="sandbox refused")

        code, errors, _ = run_main(browser_run)
        self.assertEqual(code, 1)
        self.assertIn("sandbox refused", errors)

    def test_a_browser_killed_without_a_word_gives_its_exit_status(self) -> None:
        def browser_run(command, **kwargs):
            raise subprocess.CalledProcessError(-9, command, output="", stderr="")

        code, errors, _ = run_main(browser_run)
        self.assertEqual(code, 1)
        self.assertIn("-9", errors)

    def test_a_browser_that_never_answers_is_stopped(self) -> None:
        def browser_run(command, **kwargs):
            if kwargs.get("timeout") is None:
                raise AssertionError("no timeout: this call would wait forever")
            raise subprocess.TimeoutExpired(command, kwargs["timeout"])

        code, errors, _ = run_main(browser_run)
        self.assertEqual(code, 1)
        self.assertIn("page.md", errors)


def page_of(text):
    with tempfile.TemporaryDirectory() as folder:
        markdown = Path(folder) / "doc.md"
        markdown.write_bytes(text.encode("utf-8"))
        return render.page(markdown)


class Page(unittest.TestCase):
    def test_a_utf8_document_is_read_as_utf8_where_the_locale_is_not(self) -> None:
        # Red only under a non-UTF-8 locale (Windows before Python 3.15); CI's locale is UTF-8.
        self.assertIn("\\u2014 and \\u0101", page_of("A dash — and ā.\n"))

    def test_a_script_tag_in_the_document_stays_inside_its_source_block(self) -> None:
        text = "Text </script><script>alert(1)</script> more.\n"
        block = page_of(text).split('id="source">')[1].split("</script>")[0]
        self.assertEqual(json.loads(block), text)

    def test_the_page_runs_only_its_own_scripts_and_no_frames(self) -> None:
        html = page_of("Text.\n")
        inline = html.split("<script>")[1].split("</script>")[0]
        digest = base64.b64encode(hashlib.sha256(inline.encode("utf-8")).digest()).decode()
        policy = re.search(r'Content-Security-Policy" content="([^"]*)"', html).group(1)
        expected = f"script-src {render.MARKED} {render.MERMAID} 'sha256-{digest}'"
        self.assertEqual(policy, f"{expected}; frame-src 'none'; object-src 'none'")


BROWSER = next((name for name in render.BROWSERS if shutil.which(name)), None)


@unittest.skipUnless(BROWSER, "no browser on PATH")
class Browser(unittest.TestCase):
    def test_a_planted_handler_cannot_open_a_local_file(self) -> None:
        with tempfile.TemporaryDirectory() as folder:
            secret = Path(folder) / "secret.txt"
            secret.write_text("local-secret-42\n", encoding="utf-8")
            markdown = Path(folder) / "page.md"
            handler = f"if (innerWidth > 900) location = '{secret.as_uri()}'"
            markdown.write_text(
                f'```mermaid\nflowchart LR\n  a --> b\n```\n\n<img src=x onerror="{handler}">\n',
                encoding="utf-8",
            )
            html = Path(folder) / "page.html"
            html.write_text(render.page(markdown), encoding="utf-8")
            size = f"--window-size={render.WIDTH},{render.FIRST_SCREEN}"
            dom = render.chromium(size, "--dump-dom", html.as_uri())
        self.assertNotIn("local-secret-42", dom)
        self.assertIn("RENDERED 1", dom)

    def test_a_planted_refresh_cannot_open_a_local_file(self) -> None:
        with tempfile.TemporaryDirectory() as folder:
            (Path(folder) / "secret.txt").write_text("local-secret-42\n", encoding="utf-8")
            (Path(folder) / "notes.html").write_text(
                '<title>RENDERED 1 600</title>'
                '<script>if (innerWidth > 900) location = "secret.txt";</script>\n',
                encoding="utf-8",
            )
            markdown = Path(folder) / "page.md"
            markdown.write_text(
                "```mermaid\nflowchart LR\n  a --> b\n```\n\n"
                '<meta http-equiv="refresh" content="0; url=notes.html">\n',
                encoding="utf-8",
            )
            html = Path(folder) / "page.html"
            html.write_text(render.page(markdown), encoding="utf-8")
            size = f"--window-size={render.WIDTH},{render.FIRST_SCREEN}"
            dom = render.chromium(size, "--dump-dom", html.as_uri())
        self.assertNotIn("local-secret-42", dom)
        self.assertIn("RENDERED 1", dom)


if __name__ == "__main__":
    unittest.main()
