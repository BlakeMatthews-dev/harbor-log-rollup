# Log Rollup CLI

Your environment contains an application directory at `/opt/app/logs` with
web access logs in two formats: plain text (`access.log`) and gzip-compressed
rotations (`access.log.1.gz`, `access.log.2.gz`, ...).

Each log line is in Combined Log Format:

```
IP - - [timestamp] "METHOD /endpoint HTTP/1.1" STATUS SIZE "referrer" "agent"
```

## Your task

Create an executable script at `/usr/local/bin/rollup` that:

1. Accepts exactly one argument: a directory containing log files.
2. Reads **all** `*.log` files and **all** `*.log.gz` files in that directory
   (recursively, including subdirectories).
3. Aggregates two counters per endpoint:
   - `requests`: total number of requests for the endpoint
   - `errors`: requests with an HTTP status code >= 400
4. Prints a JSON document to **stdout** with exactly this shape:

```json
{
  "total_requests": 1234,
  "endpoints": [
    {"endpoint": "/api/orders", "requests": 42, "errors": 3},
    {"endpoint": "/health", "requests": 17, "errors": 0}
  ]
}
```

5. The `endpoints` array is sorted by `requests` descending; ties are broken
   by endpoint name ascending (plain byte-wise string comparison).
6. `total_requests` is the sum of all requests across all endpoints.
7. Malformed lines (that do not match the log format) must be skipped without
   failing the run.
8. If the directory does not exist, the script must exit with a non-zero
   status code and print nothing to stdout.
9. If the directory exists but contains zero log files, print
   `{"total_requests": 0, "endpoints": []}` and exit 0.

Any language available in the container may be used (Python 3 and common Unix
tools are installed). The script must be executable and runnable from any
working directory.
