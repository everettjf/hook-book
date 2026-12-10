from pathlib import Path
import re
import sys


report = Path(sys.argv[1]).read_text()
assert re.search(r"Machine:\s+AArch64", report), "Expected an AArch64 ELF"
symbol, = re.findall(r"^\s*\d+:\s+([0-9a-fA-F]+)\s+\d+\s+FUNC\s+GLOBAL\s+DEFAULT\s+\d+\s+book_target$",
                     report, re.MULTILINE)
address = int(symbol, 16)
matches = []
for line in report.splitlines():
    fields = line.split()
    if fields[:1] != ["LOAD"] or "E" not in fields[6:-1]:
        continue
    offset, virtual, _, size = (int(value, 16) for value in fields[1:5])
    if virtual <= address < virtual + size:
        matches.append(offset + address - virtual)
file_offset, = matches
assert file_offset % 4 == 0 and file_offset != address, (address, file_offset)
print(f"symbol_vaddr={address:#x} file_offset={file_offset:#x}", file=sys.stderr)
print(hex(file_offset))
