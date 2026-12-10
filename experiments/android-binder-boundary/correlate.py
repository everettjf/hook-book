import re
import sys
from pathlib import Path


def fields(line):
    return dict(re.findall(r"\b(\w+)=(-?[a-fA-F0-9x]+)\b", line))


def sender(line, tid):
    return re.search(rf"-{tid}\s+(?:\(.*?\)\s+)?\[", line) is not None


def transaction_matches(lines, invocation):
    return [
        line
        for line in lines
        if "binder_transaction:" in line
        and sender(line, invocation["callerTid"])
        and (values := fields(line)).get("dest_proc") == invocation["service"]
        and values.get("reply") == "0"
        and int(values.get("code", "-1"), 16) == int(invocation["code"])
        and int(values.get("flags", "0"), 16) & 1
    ]


log, trace, tag = sys.argv[1:]
entries = Path(log).read_text().splitlines()
lines = Path(trace).read_text().splitlines()
buffer_line = next(
    (line for line in lines if "entries-in-buffer/entries-written:" in line), ""
)
buffer_counts = re.search(r":\s*(\d+)/(\d+)", buffer_line)
if not buffer_counts or buffer_counts[1] != buffer_counts[2]:
    raise SystemExit(f"Trace buffer may have overwritten entries: {buffer_line}")
if any("LOST " in line and " EVENTS" in line for line in lines):
    raise SystemExit("The trace reports lost events")
print(buffer_line)
calls = {
    scope: fields(next(line for line in entries if f"{tag}: {scope} oneway " in line))
    for scope in ("local", "remote")
}
local = transaction_matches(lines, calls["local"])
remote = transaction_matches(lines, calls["remote"])
if local or len(remote) != 1:
    raise SystemExit(f"Unexpected matching submissions: local={len(local)} remote={len(remote)}")

transaction = fields(remote[0])["transaction"]
received = [
    line
    for line in lines
    if "binder_transaction_received:" in line
    and fields(line).get("transaction") == transaction
    and sender(line, calls["remote"]["receiverTid"])
]
if len(received) != 1:
    raise SystemExit(f"Unexpected receiver match count for transaction {transaction}: {len(received)}")
print(remote[0].strip())
print(received[0].strip())
print("Correlated oneway kernel events: local=0 remote_submission=1 remote_receipt=1")
