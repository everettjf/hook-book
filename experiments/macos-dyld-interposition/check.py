from pathlib import Path
import re
import subprocess
import sys


def function_body(report, label):
    return re.search(rf"^{label}:\n((?:0x[^\n]+\n)+)", report, re.MULTILINE).group(1)


def slot_offset(image, caller, chained):
    commands = Path(f"{image}.load.txt").read_text()
    report = Path(f"{image}.fixups.txt").read_text()
    assert ("cmd LC_DYLD_CHAINED_FIXUPS\n" in commands) == chained, image
    if not chained:
        assert "cmd LC_DYLD_INFO_ONLY\n" in commands, image
    image_base = int(re.search(r"segname __TEXT\s+vmaddr (0x[0-9a-fA-F]+)", commands).group(1), 16)

    segment, section, kind = ("__DATA_CONST", "__got", "bind") if chained else (
        "__DATA", "__la_symbol_ptr", "lazy-bind"
    )
    fixup, = re.findall(
        rf"^\s*{segment}\s+{section}\s+(0x[0-9a-fA-F]+)\s+{kind}\s+libBookProvider/_book_score\s*$",
        report, re.MULTILINE,
    )
    assert re.search(r"\bbl\s+_book_score\s*$", function_body(report, caller), re.MULTILINE), image
    stub = function_body(report, "_book_score")
    page = int(re.search(r"adrp\s+x16, [^;]+; (0x[0-9a-fA-F]+)", stub).group(1), 16)
    immediate = re.search(r"ldr\s+x16, \[x16(?:, #(0x[0-9a-fA-F]+))?\]", stub).group(1)
    stub_slot = page + int(immediate or "0", 16)
    assert stub_slot == int(fixup, 16) and re.search(r"\bbr\s+x16\s*$", stub, re.MULTILINE), image
    offset = f"{stub_slot - image_base:#x}"
    print(f"{image}: {segment},{section} {kind} libBookProvider/_book_score "
          f"slot_offset={offset} stub_matches_fixup=1", flush=True)
    for instruction in stub.splitlines():
        print("  " + instruction.rstrip(), flush=True)
    return offset


chained = sys.argv[1] == "fixup_chains"
baseline_slot = slot_offset("baseline", "_main", chained)
caller_slot = slot_offset("interposed", "_main", chained)
wrapper_slot = slot_offset("libBookInterpose.dylib", "_counted_score", chained)
subprocess.run(["./baseline", baseline_slot], check=True)
subprocess.run(["./interposed", caller_slot, wrapper_slot], check=True)
subprocess.run(["./baseline", baseline_slot], check=True)
