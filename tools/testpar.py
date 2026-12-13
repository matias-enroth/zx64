#!/usr/bin/env python3
"""testpar: make test's checks spread over the computer's cores.

    tools/testpar.py [-j N]

First build.py --check-zx64 (zx64's bytes as blessed). Then, N at a time
(the CPU count without -j), each a process of its own: simulate.py,
sim128vic.py, the Ultimate's unit tests, and sim128.py's checks a unit at
a time (sim128.py --units: one check, or the ones that share a session).
Last, sim128.py's summing-up checks (pic_mvd_slots, pic_left_down) over
what all its units counted. Each unit's
lines are printed as it ends, then one summary; the exit status is 1 if
anything failed.

The longest units start first: build/obj/test-times.json keeps each
unit's time from the last run (new units count as long). Plain
subprocesses, so the same on Linux and macOS.
"""
import json
import os
import re
import subprocess
import sys
import tempfile
import time
from concurrent.futures import ThreadPoolExecutor, as_completed

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TIMES = os.path.join(ROOT, "build", "obj", "test-times.json")
PY = sys.executable


def run(argv):
    """argv from ROOT: (exit status, its output, seconds)."""
    t = time.time()
    p = subprocess.run(argv, cwd=ROOT, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True,
                       errors="replace")
    return p.returncode, p.stdout, time.time() - t


def main():
    jobs = os.cpu_count() or 1
    args = sys.argv[1:]
    if args[:1] == ["-j"] and len(args) == 2 and args[1].isdigit():
        jobs = max(1, int(args[1]))
    elif args:
        sys.exit("usage: tools/testpar.py [-j N]")
    start = time.time()

    rc, out, _ = run([PY, "tools/build.py", "--check-zx64"])
    print(out, end="")
    if rc:
        sys.exit(1)

    rc, out, _ = run([PY, "tools/sim128.py", "--units"])
    if rc:
        print(out, end="")
        sys.exit(1)
    tmp = tempfile.mkdtemp(prefix="testpar-")
    states = []
    units = {"simulate.py": [PY, "tools/simulate.py"],
             "sim128vic.py": [PY, "tools/sim128vic.py"],
             "test_ultimate.py": [PY, "-m", "unittest", "extras/ultimate/test_ultimate.py"]}
    for i, line in enumerate(out.split("\n")):
        if line.strip():
            states.append(os.path.join(tmp, f"state{i}.json"))
            units["sim128.py " + line] = [PY, "tools/sim128.py", "--checks", *line.split(), "--state", states[-1]]

    try:
        with open(TIMES) as f:
            was = json.load(f)
    except (OSError, ValueError):
        was = {}
    order = sorted(units, key=lambda k: -was.get(k, 1e9))

    times, bad, seen = {}, [], [0, 0, 0]        # seen: checks ok, failed, skipped

    def show(out):
        lines = [ln for ln in out.split("\n") if ln.strip() and ln != "all passed"]
        seen[0] += sum(ln.startswith("ok ") for ln in lines)
        seen[1] += sum(ln.startswith("FAIL ") for ln in lines)
        seen[2] += sum(int(m.group(1)) for ln in lines for m in [re.search(r"; (\d+) skipped: ", ln)] if m)
        print("\n".join(lines), flush=True)

    with ThreadPoolExecutor(jobs) as pool:
        running = {pool.submit(run, units[k]): k for k in order}
        for done in as_completed(running):
            k = running[done]
            rc, out, secs = done.result()
            times[k] = round(secs, 1)
            show(out)
            if rc:
                bad.append(k)

    rc, out, _ = run([PY, "tools/sim128.py", "--summaries", *states])
    show(out)
    if rc:
        bad.append("sim128.py --summaries")
    for p in states:
        if os.path.exists(p):
            os.remove(p)
    os.rmdir(tmp)

    os.makedirs(os.path.dirname(TIMES), exist_ok=True)
    with open(TIMES, "w") as f:
        json.dump(times, f, indent=0, sort_keys=True)
    took = time.time() - start
    slow = max(times, key=times.get)
    print(f"\n{seen[0] + seen[1]} checks ({seen[1]} failed) and the unit tests, {len(units) + 1} units on {jobs} "
          f"cores in {took:.0f} s (the longest {slow}, {times[slow]:.0f} s): "
          + ("all passed" if not bad else f"FAILED in {', '.join(bad)}")
          + (f"; {seen[2]} skipped: their games aren't in games/" if seen[2] else ""))
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
