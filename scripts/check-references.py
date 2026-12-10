#!/usr/bin/env python3
"""Check transport and redirects for the reference catalog without changing it."""

import csv
import json
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import subprocess
import sys
from threading import Semaphore
from urllib.parse import urlsplit


def main():
    root = Path(__file__).resolve().parents[1]
    sources = json.loads((root / "catalog/book.json").read_text())["sources"]
    hosts = {urlsplit(source["url"]).hostname: Semaphore(3) for source in sources}

    def check(source):
        url = source["url"]
        with hosts[urlsplit(url).hostname]:
            result = subprocess.run(
                ["curl", "--silent", "--show-error", "--location", "--proto-redir", "=https",
                 "--connect-timeout", "6", "--max-time", "18", "--max-redirs", "8",
                 "--output", "/dev/null", "--write-out", "%{http_code}\t%{url_effective}", url],
                capture_output=True, text=True,
            )
        status, _, effective_url = result.stdout.partition("\t")
        return (
            source["id"], url, status, effective_url, result.returncode,
            " ".join(result.stderr.split()),
        )

    output = csv.writer(sys.stdout, delimiter="\t", lineterminator="\n")
    output.writerow(("id", "requested", "status", "final", "curl_exit", "detail"))
    failures = 0
    with ThreadPoolExecutor(max_workers=10) as pool:
        for record in pool.map(check, sources):
            output.writerow(record)
            failures += record[4] != 0 or not record[2].startswith("2")
    return int(failures > 0)


if __name__ == "__main__":
    sys.exit(main())
