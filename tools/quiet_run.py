"""Runs a command (usually a Godot test or build) and prints only the lines that matter.

Godot tests print a PASS line for every check, and the engine adds its own start-up and warning lines. Read in full
by Claude, that is thousands of tokens per test for no gain. This keeps the whole output in a log file and prints
only failures, errors and the result line, plus the end of the output when something went wrong.

    python tools/quiet_run.py -- <godot> --headless --path "Godot Project/my-world" --script res://tools/test_layout.gd

The full output goes to tools/.quiet_logs/<name>.log (ignored by git), so nothing is lost: read it when the short
version is not enough. The exit code is the command's own.
"""

import os
import re
import subprocess
import sys

# Lines worth showing even when everything passed.
KEEP = re.compile(r"FAIL|ERROR|RESULT|Parse Error|Invalid|Assertion|Exception|Traceback|timed out|"
                  r"Put your own save back|save", re.IGNORECASE)
# Lines that look like problems but are routine engine noise.
NOISE = re.compile(r"^\s*at: |ObjectDB instances leaked|resources still in use at exit|"
                   r"^Godot Engine v|^OpenGL API|^Vulkan|^WARNING: .*(deprecated|is not a valid UID)")
TAIL_ON_FAILURE = 30


def main() -> int:
    args = sys.argv[1:]
    if args and args[0] == "--":
        args = args[1:]
    if not args:
        print(__doc__)
        return 2
    name = "run"
    for a in args:
        m = re.search(r"([\w-]+)\.(gd|py)$", a.replace("\\", "/"))
        if m:
            name = m.group(1)
    log_dir = os.path.join(os.path.dirname(os.path.abspath(__file__)), ".quiet_logs")
    os.makedirs(log_dir, exist_ok=True)
    log_path = os.path.join(log_dir, name + ".log")

    proc = subprocess.run(args, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    text = proc.stdout.decode("utf-8", errors="replace")
    with open(log_path, "w", encoding="utf-8") as f:
        f.write(text)
    lines = text.splitlines()

    shown = [l for l in lines if KEEP.search(l) and not NOISE.search(l)]
    passes = sum(1 for l in lines if l.startswith("PASS"))
    failed = proc.returncode != 0 or any(l.startswith("FAIL") or "RESULT FAILED" in l for l in lines)
    # A PASS line can still mention "save"; drop those so a clean run stays short.
    shown = [l for l in shown if not l.startswith("PASS")]
    if len(shown) > 80:
        shown = shown[:40] + ["... (%d more, see the log)" % (len(shown) - 80)] + shown[-40:]

    print("%s: %d lines of output, %d PASS, exit %d. Full log: %s"
          % (name, len(lines), passes, proc.returncode, log_path))
    for l in shown:
        print(l)
    if failed:
        # The end of the output usually says what went wrong; PASS lines there add nothing.
        tail = [l for l in lines if not l.startswith("PASS")][-TAIL_ON_FAILURE:]
        print("--- last %d non-PASS lines ---" % len(tail))
        for l in tail:
            print(l)
    return proc.returncode


if __name__ == "__main__":
    sys.exit(main())
