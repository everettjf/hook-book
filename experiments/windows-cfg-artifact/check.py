from pathlib import Path
import re


def read(stem, suffix):
    return Path(f"{stem}.{suffix}").read_text()


def field(pattern, report):
    return int(re.search(pattern, report, re.MULTILINE).group(1), 0)


def call_site(disassembly, export):
    body = re.search(rf"^[0-9a-f]+ <{export}>:\n(.*?)(?:\n\n|\Z)",
                     disassembly, re.MULTILINE | re.DOTALL).group(1)
    calls = re.findall(r"^\s*[0-9a-f]+:\s+callq\s+(.+)$", body, re.MULTILINE)
    call, = calls
    return call


def verify_object(name, guarded):
    report = read(name, "object.txt")
    assert ("Name: .gfids$y " in report) == guarded, name
    relocation = re.search(r"IMAGE_REL_AMD64_REL32 __guard_dispatch_icall_fptr ", report)
    assert bool(relocation) == guarded, name
    print(f"object={name} gfids_section={int(guarded)} guard_dispatch_relocation={int(guarded)}")


def verify_image(name, compiler_guard, linker_guard):
    report = read(name, "pe.txt")
    disassembly = read(name, "dis.txt")
    linker_map = read(name, "map")
    assert "Machine: IMAGE_FILE_MACHINE_AMD64" in report, name
    assert "IMAGE_DLL_CHARACTERISTICS_DYNAMIC_BASE" in report, name
    has_guard_flag = "IMAGE_DLL_CHARACTERISTICS_GUARD_CF" in report
    assert has_guard_flag == linker_guard, name
    flags = field(r"GuardFlags \[ \((0x[0-9a-fA-F]+)\)", report)
    assert bool(flags & 0x100) == (compiler_guard or linker_guard), name
    assert bool(flags & 0x400) == linker_guard, name
    image_base = field(r"ImageBase: (0x[0-9a-fA-F]+)", report)
    dispatch_cell = field(r"GuardCFCheckDispatch: (0x[0-9a-fA-F]+)", report)
    symbols = {symbol: int(rva, 16) for rva, symbol in
               re.findall(r"^(\w+)\s+00000000\s+0\s+(\w+)\s*$", linker_map, re.MULTILINE)}
    fid_block = re.search(r"GuardFidTable \[\n(.*?)\n\]", report, re.DOTALL)
    fid_rvas = [int(value, 16) - image_base for value in fid_block.group(1).split()] if fid_block else []
    assert len(fid_rvas) == field(r"GuardCFFunctionCount: (\d+)", report), name
    expected = []
    if linker_guard:
        expected = ["indirect_call", "direct_call", "double_input", "increment_input"]
        if not compiler_guard:
            expected.append("offset_input")
    assert fid_rvas == sorted(symbols[symbol] for symbol in expected), (name, fid_rvas)

    indirect = call_site(disassembly, "indirect_call")
    if compiler_guard:
        assert "(%rip)" in indirect and f"# {dispatch_cell:#x}" in indirect, (name, indirect)
    else:
        assert indirect.strip() == "*%rax", (name, indirect)
    direct = call_site(disassembly, "direct_call")
    assert int(direct.split()[0], 16) == image_base + symbols["offset_input"], (name, direct)

    route = "guard_dispatch_cell" if compiler_guard else "register_rax"
    print(f"{name}: header_guard={int(has_guard_flag)} guard_flags={flags:#x} "
          f"fid_count={len(fid_rvas)} indirect={route} direct=offset_input")
    print(f"  indirect callq {indirect}; direct callq {direct}")
    for rva in fid_rvas:
        symbol, = [symbol for symbol in expected if symbols[symbol] == rva]
        print(f"  fid_rva={rva:#06x} {symbol}")


verify_object("baseline", False)
verify_object("guarded", True)
verify_image("neither", False, False)
verify_image("compiler_only", True, False)
verify_image("linker_only", False, True)
verify_image("both", True, True)
