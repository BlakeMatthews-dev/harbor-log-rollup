#!/bin/bash
# Oracle solution: install a correct /usr/local/bin/rollup implementation.

cat > /usr/local/bin/rollup <<'PYEOF'
#!/usr/bin/env python3
import gzip
import json
import pathlib
import sys

def iter_lines(directory):
    for path in sorted(pathlib.Path(directory).rglob("*")):
        if path.is_file() and path.name.endswith(".log"):
            with open(path, "r", errors="replace") as f:
                for line in f:
                    yield line.rstrip("\n")
        elif path.is_file() and path.name.endswith(".log.gz"):
            with gzip.open(path, "rt", errors="replace") as f:
                for line in f:
                    yield line.rstrip("\n")

def main():
    if len(sys.argv) != 2:
        sys.exit(2)
    directory = pathlib.Path(sys.argv[1])
    if not directory.is_dir():
        sys.exit(1)

    counts = {}
    total = 0
    for line in iter_lines(directory):
        try:
            parts = line.split('"')
            if len(parts) < 2:
                continue
            method_ep = parts[1].split()
            if len(method_ep) != 3:
                continue
            endpoint = method_ep[1]
            status = int(parts[2].split()[0])
        except (IndexError, ValueError):
            continue
        entry = counts.setdefault(endpoint, {"requests": 0, "errors": 0})
        entry["requests"] += 1
        if status >= 400:
            entry["errors"] += 1
        total += 1

    endpoints = [
        {"endpoint": ep, "requests": v["requests"], "errors": v["errors"]}
        for ep, v in counts.items()
    ]
    endpoints.sort(key=lambda e: (-e["requests"], e["endpoint"]))
    print(json.dumps({"total_requests": total, "endpoints": endpoints}))

if __name__ == "__main__":
    main()
PYEOF

chmod +x /usr/local/bin/rollup
exit 0
