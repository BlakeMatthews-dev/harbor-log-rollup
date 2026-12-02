FROM python:3.12-slim

# Install training data: a small set of Combined Log Format files (plain + gzipped).
# The verification step in test.sh generates a *different* seeded log set, so a
# solution must actually parse logs, not memorize the files baked into the image.

RUN mkdir -p /opt/app/logs/archive

COPY <<'PYEOF' /tmp/gen_logs.py
import gzip
import random
from pathlib import Path

random.seed(42)

ENDPOINTS = [
    "/api/orders", "/api/orders", "/api/orders",
    "/api/users", "/api/users",
    "/api/products",
    "/health", "/health",
    "/static/logo.png",
    "/login",
]
IPS = ["10.0.0.%d" % n for n in range(2, 60)] + ["192.168.1.%d" % n for n in range(2, 12)]
METHODS = ["GET", "GET", "GET", "POST", "PUT"]

def status_for(endpoint):
    if endpoint == "/health":
        return random.choice([200, 200, 200, 200, 500])
    return random.choice([200, 200, 200, 201, 204, 301, 400, 403, 404, 500])

def make_line():
    ep = random.choice(ENDPOINTS)
    st = status_for(ep)
    return '%s - - [02/Dec/2026:10:%02d:%02d +0000] "%s %s HTTP/1.1" %d %d "https://ref.example/" "%s"' % (
        random.choice(IPS), random.randint(0, 59), random.randint(0, 59),
        random.choice(METHODS), ep, st, random.randint(80, 90000),
        random.choice(["curl/8.5.0", "Mozilla/5.0", "python-requests/2.31"])
    )

logs_dir = Path("/opt/app/logs")

# access.log : 400 lines, a few malformed lines mixed in
lines = [make_line() for _ in range(400)]
for i in range(0, 400, 97):
    lines[i] = "CORRUPTED GARBAGE LINE"
(logs_dir / "access.log").write_text("\n".join(lines) + "\n")

# access.log.1.gz : 250 lines
with gzip.open(logs_dir / "access.log.1.gz", "wt") as f:
    for _ in range(250):
        f.write(make_line() + "\n")

# archive/access.log.2.gz : 150 lines in a subdirectory (tests recursion)
with gzip.open(logs_dir / "archive" / "access.log.2.gz", "wt") as f:
    for _ in range(150):
        f.write(make_line() + "\n")
PYEOF

RUN python3 /tmp/gen_logs.py && rm /tmp/gen_logs.py && chmod -R a+rX /opt/app/logs

# Ensure default tooling the task allows for is present
RUN apt-get update && apt-get install -y --no-install-recommends gzip coreutils && rm -rf /var/lib/apt/lists/*
