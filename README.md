# harbor-log-rollup

A sample task for [Terminal-Bench 4.x](https://github.com/harbor-framework/terminal-bench)
(Harbor format), authored as a work sample for AI-agent-evaluation task authoring.

## Files

| File | Purpose |
|------|---------|
| `instruction.md` | The task shown to the agent |
| `task.toml` | Task metadata, timeouts, resource limits |
| `Dockerfile` | Environment: `python:3.12-slim` + seeded training logs (plain, gzip, nested gzip, malformed lines) |
| `solve.sh` | Oracle solution: installs `/usr/local/bin/rollup` |
| `test.sh` | Deterministic verifier |

## Task summary

The agent must build `/usr/local/bin/rollup`, a CLI that recursively aggregates
Combined-Log-Format access logs (`*.log` and `*.log.gz`) into a JSON summary
with per-endpoint request/error counts, exact sort order, malformed-line
tolerance, empty-directory and missing-directory behavior.

## Verifier design (anti-shortcut)

- The verifier generates a **fresh, differently-seeded log set** on every run
  (different endpoints, status mix, directory layout, and a decoy file), so
  hardcoding or overfitting to the image's training logs fails.
- Expected values come from an **independent regex-based reference parser**
  inside `test.sh`, not from reusing the oracle's parsing logic.
- Main check is executed **3 times** (different seeds) to require
  deterministic behavior, plus an empty-directory check and a
  missing-directory exit-code check.

## Validation results

- Oracle (`solve.sh`) → verifier: **passed 3/3 consecutive runs** (`Tests passed`, exit 0)
- No-solution negative check → verifier reports
  `TESTS FAILED: /usr/local/bin/rollup does not exist or is not installed`, exit 1

Reproduce locally:

```bash
docker build -t harbor-log-rollup .
docker run --rm -v "$PWD:/task:ro" harbor-log-rollup bash -c "bash /task/solve.sh && bash /task/test.sh"
```
