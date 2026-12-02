#!/bin/bash
# Verifier for the log-rollup task.
#
# Anti-shortcut design: the verifier generates a *fresh, differently-seeded*
# log set (different endpoints, status mix, formats, subdirectory layout) and
# runs the agent's /usr/local/bin/rollup against it. Expectations are computed
# with an independent regex-based reference implementation, so a solution that
# only handles the image's training logs, ignores .gz/subdirectories, or
# hardcodes output will fail.

set -u

run_verify() {
python3 - <<'PYEOF'
import gzip
import json
import random
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

LINE_RE = re.compile(r'^\S+ \S+ \S+ \[[^\]]+\] "[A-Z]+ (\S+) HTTP/[0-9.]+" (\d{3}) \S+ "[^"]*" "[^"]*"$')

def gen_logs(base, seed):
    """Generate a fresh log set; returns nothing, writes files under base."""
    rng = random.Random(seed)
    endpoints = ["/api/v2/report", "/api/v2/report", "/metrics", "/metrics",
                 "/webhook/inbound", "/docs", "/favicon.ico", "/api/v2/report"]
    statuses = [200, 200, 200, 200, 200, 202, 302, 400, 401, 404, 409, 418, 500, 503]

    def line():
        ep = rng.choice(endpoints)
        st = rng.choice(statuses)
        return ('%s - - [15/Jan/2027:%02d:%02d:%02d +0000] "%s %s HTTP/1.1" %d %d "-" "verifier-agent"'
                % (rng.choice(["172.16.0.9", "172.16.0.10", "10.9.9.9"]),
                   rng.randint(0, 23), rng.randint(0, 59), rng.randint(0, 59),
                   rng.choice(["GET", "GET", "POST"]), ep, st, rng.randint(10, 40000)))

    base.mkdir(parents=True, exist_ok=True)
    # plain file with malformed lines mixed in
    lines = [line() for _ in range(300)]
    for i in range(0, 300, 51):
        lines[i] = "NOT A LOG LINE"
    (base / "app.log").write_text("\n".join(lines) + "\n")
    # gzipped file at top level
    with gzip.open(base / "app.log.3.gz", "wt") as f:
        for _ in range(120):
            f.write(line() + "\n")
    # gzipped file in a nested subdirectory
    nested = base / "old" / "deep"
    nested.mkdir(parents=True, exist_ok=True)
    with gzip.open(nested / "app.log.7.gz", "wt") as f:
        for _ in range(80):
            f.write(line() + "\n")
    # a decoy file that must be ignored (wrong extension)
    (base / "notes.txt").write_text("access.log would be here? no.\n")

def reference(base):
    """Independent reference implementation using strict regex parsing."""
    counts = {}
    total = 0
    files = sorted(p for p in base.rglob("*")
                   if p.is_file() and (p.name.endswith(".log") or p.name.endswith(".log.gz")))
    for p in files:
        opener = gzip.open if p.name.endswith(".gz") else open
        with opener(p, "rt", errors="replace") as f:
            for raw in f:
                m = LINE_RE.match(raw.rstrip("\n"))
                if not m:
                    continue
                ep, st = m.group(1), int(m.group(2))
                c = counts.setdefault(ep, [0, 0])
                c[0] += 1
                if st >= 400:
                    c[1] += 1
                total += 1
    eps = [{"endpoint": k, "requests": v[0], "errors": v[1]} for k, v in counts.items()]
    eps.sort(key=lambda e: (-e["requests"], e["endpoint"]))
    return {"total_requests": total, "endpoints": eps}

def run_rollup(directory):
    return subprocess.run(["/usr/local/bin/rollup", str(directory)],
                          capture_output=True, text=True, timeout=60)

import os
if not os.path.exists("/usr/local/bin/rollup"):
    print("TESTS FAILED: /usr/local/bin/rollup does not exist or is not installed")
    sys.exit(1)

failures = []

# --- Check 1: fresh, differently-seeded dataset (run 3x: must be deterministic)
for attempt in (1, 2, 3):
    tmp = Path(tempfile.mkdtemp(prefix="rollup_verify_"))
    gen_logs(tmp, seed=20270115 + attempt)  # different seeds and layout per attempt
    expected = reference(tmp)
    proc = run_rollup(tmp)
    try:
        got = json.loads(proc.stdout)
    except Exception as e:
        failures.append(f"run {attempt}: stdout is not valid JSON ({e}); rc={proc.returncode}")
        shutil.rmtree(tmp, ignore_errors=True)
        continue
    if got != expected:
        failures.append(f"run {attempt}: output mismatch\n expected={json.dumps(expected)[:400]}\n got={json.dumps(got)[:400]}")
    if proc.returncode != 0:
        failures.append(f"run {attempt}: expected exit 0, got {proc.returncode}")
    shutil.rmtree(tmp, ignore_errors=True)

# --- Check 2: empty directory -> zeroed summary, exit 0
tmp = Path(tempfile.mkdtemp(prefix="rollup_empty_"))
proc = run_rollup(tmp)
try:
    got = json.loads(proc.stdout)
    if got != {"total_requests": 0, "endpoints": []}:
        failures.append(f"empty dir: got {json.dumps(got)[:200]}")
    if proc.returncode != 0:
        failures.append(f"empty dir: expected exit 0, got {proc.returncode}")
except Exception as e:
    failures.append(f"empty dir: invalid JSON ({e})")
shutil.rmtree(tmp, ignore_errors=True)

# --- Check 3: missing directory -> non-zero exit, nothing on stdout
proc = run_rollup(Path("/nonexistent_dir_for_rollup_test"))
if proc.returncode == 0:
    failures.append("missing dir: expected non-zero exit")
if proc.stdout.strip():
    failures.append("missing dir: expected empty stdout")

if failures:
    print("TESTS FAILED:")
    for f in failures:
        print(" -", f)
    sys.exit(1)

print("Tests passed")
sys.exit(0)
PYEOF
}

run_verify
