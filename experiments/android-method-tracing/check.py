from pathlib import Path
from struct import unpack_from
import sys


data = Path(sys.argv[1]).read_bytes()
keys, marker, binary = data.partition(b"*end\n")
assert marker and binary[:4] == b"SLOW", "Expected a nonstreaming method trace"
version, offset = unpack_from("<HH", binary, 4)
assert version == 3, f"Unsupported trace version {version}"
assert offset == 32, offset
record_size, = unpack_from("<H", binary, 16)
assert record_size == 14, record_size

lines = keys.decode("utf-8").splitlines()
assert lines[:2] == ["*version", str(version)], lines[:2]
thread_start = lines.index("*threads")
method_start = lines.index("*methods")
metadata = dict(line.split("=", 1) for line in lines[2:thread_start])
assert metadata["vm"] == "art" and metadata["pid"] == sys.argv[2], metadata
assert metadata["data-file-overflow"] == "false", metadata
threads = dict(line.split("\t", 1) for line in lines[thread_start + 1:method_start])
signatures = {
    "beforeTrace": "(I)I",
    "normalReturn": "(I)I",
    "exceptionalExit": "()V",
    "catchFixtureException": "()Z",
    "afterTrace": "(I)I",
}
methods = {}
for line in lines[method_start + 1:]:
    key, owner, name, signature, *_ = line.split("\t")
    if owner.replace("/", ".") == "org.hookbook.methodtrace.MainActivity" and name in signatures:
        assert signature == signatures[name], (name, signature)
        methods[int(key, 16)] = name

assert (len(binary) - offset) % record_size == 0, "Partial binary record"
expected = {
    "beforeTrace": [],
    "normalReturn": ["entry", "return"],
    "exceptionalExit": ["entry", "unwind"],
    "catchFixtureException": ["entry", "return"],
    "afterTrace": [],
}
actions = {0: "entry", 1: "return", 2: "unwind"}
observed = {name: [] for name in expected}
sequence = []
raw = []
for cursor in range(offset, len(binary), record_size):
    tid, encoded_method = unpack_from("<HI", binary, cursor)
    method = methods.get(encoded_method & ~3)
    if method in expected:
        assert threads[str(tid)] == "main", (tid, method)
        action = actions[encoded_method & 3]
        observed[method].append(action)
        sequence.append(f"{method}:{action}")
        raw.append((tid, encoded_method, method, action))

assert observed == expected, observed
assert sequence == [
    "normalReturn:entry", "normalReturn:return", "catchFixtureException:entry",
    "exceptionalExit:entry", "exceptionalExit:unwind", "catchFixtureException:return",
], sequence
print(f"trace_version={version} clock={metadata['clock']} record_bytes={record_size} "
      f"vm={metadata['vm']} pid_matches=1 overflow={metadata['data-file-overflow']}")
print("main thread: " + " ".join(sequence))
for tid, encoded, method, action in raw:
    print(f"  thread_id={tid} method_word={encoded:#010x} {method}:{action}")
print("outside trace: beforeTrace=0 afterTrace=0")
