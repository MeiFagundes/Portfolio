"""Read the CI workflow text for static publishing-contract tests.

This is a deliberately small, line-oriented reader for the two shapes the
tests need (a job header with folded scalars and a named step with a literal
``run`` block). It is not a YAML parser and must not be used as one: the
workflow is expected to parse in real YAML/CI, and these helpers only give
the tests access to the exact text that CI will execute.
"""

from pathlib import Path
import re


ROOT = Path(__file__).resolve().parents[2]
WORKFLOW_PATH = ROOT / ".github/workflows/flutter.yml"

_JOB_HEADER = re.compile(r"^  ([A-Za-z0-9_-]+):\s*$")
_SCALAR = re.compile(r"^(\s*)([A-Za-z0-9_-]+):\s*(.*)$")


def workflow_text(path: Path = WORKFLOW_PATH) -> str:
    return path.read_text(encoding="utf-8")


def job(text: str, name: str) -> list[str]:
    """Return the raw lines of one top-level job, including its header line."""
    lines = text.splitlines()
    for index, line in enumerate(lines):
        match = _JOB_HEADER.match(line)
        if match and match.group(1) == name:
            block = [line]
            for following in lines[index + 1:]:
                if _JOB_HEADER.match(following) or (following and not following.startswith(" ")):
                    break
                block.append(following)
            return block
    raise AssertionError(f"job not found in workflow: {name}")


def scalar(lines: list[str], key: str) -> str:
    """Return a single-line or folded (``>-``) job-level scalar value."""
    pattern = re.compile(rf"^(\s*){re.escape(key)}:\s*(.*)$")
    for index, line in enumerate(lines):
        match = pattern.match(line)
        if not match:
            continue
        indent, rest = len(match.group(1)), match.group(2).strip()
        if rest in {"", ">", ">-", "|", "|-"}:
            parts = []
            for following in lines[index + 1:]:
                if not following.strip():
                    continue
                if len(following) - len(following.lstrip(" ")) <= indent:
                    break
                parts.append(following.strip())
            return " ".join(parts)
        return rest
    raise AssertionError(f"scalar not found in job block: {key}")


def needs(lines: list[str]) -> list[str]:
    value = scalar(lines, "needs")
    return [item for item in re.split(r"[\s,\[\]]+", value) if item]


def step(lines: list[str], name: str) -> list[str]:
    """Return the raw lines of the named step inside a job block."""
    header = re.compile(rf"^(\s*)- name:\s*{re.escape(name)}\s*$")
    for index, line in enumerate(lines):
        match = header.match(line)
        if not match:
            continue
        step_indent = len(match.group(1))
        block = [line]
        for following in lines[index + 1:]:
            if not following.strip():
                block.append(following)
                continue
            if len(following) - len(following.lstrip(" ")) <= step_indent:
                break
            block.append(following)
        return block
    raise AssertionError(f"step not found: {name}")


def run_script(lines: list[str], name: str) -> str:
    """Return the dedented ``run`` block of the named step."""
    lines = step(lines, name)
    pattern = re.compile(r"^(\s*)run:\s*(.*)$")
    for index, line in enumerate(lines):
        match = pattern.match(line)
        if not match:
            continue
        indent, rest = len(match.group(1)), match.group(2).strip()
        if rest not in {"|", "|-", ">", ">-"}:
            return rest + "\n"
        collected = []
        for following in lines[index + 1:]:
            if not following.strip():
                collected.append("")
                continue
            following_indent = len(following) - len(following.lstrip(" "))
            if following_indent <= indent:
                break
            collected.append(following)
        while collected and not collected[-1].strip():
            collected.pop()
        body_indent = min(
            len(line) - len(line.lstrip(" ")) for line in collected if line.strip()
        )
        return "\n".join(line[body_indent:] for line in collected) + "\n"
    raise AssertionError(f"run block not found in step: {name}")
