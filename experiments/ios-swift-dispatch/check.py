from pathlib import Path
import re
import sys


optimized = sys.argv[1] == "-O"
sil = Path("replacement.sil").read_text()
native = Path("replacement.native").read_text()
symbols = {}
for address, _, name in re.findall(r"^(\w+) (\w) ([_$\w]+)$", Path("replacement.symbols").read_text(),
                                    re.MULTILINE):
    symbols[name] = int(address, 16)


def native_body(name):
    match = re.search(rf"^{re.escape(name)}:\n((?:[0-9a-f]+\t[^\n]*\n)+)", native, re.MULTILINE)
    assert match, name
    return match.group(1)


def sil_body(name):
    match = re.search(rf"^sil[ \t]+[^@\n]*@{re.escape(name)} :[^\n]+\{{\n(.*?)^\}}", sil,
                      re.MULTILINE | re.DOTALL)
    assert match, name
    return match.group(1)


def matching_lines(body, pattern):
    return re.findall(rf"^.*{pattern}.*$", body, re.MULTILINE)


def require_lines(body, pattern, count):
    lines = matching_lines(body, pattern)
    assert len(lines) == count, (pattern, lines)
    for line in lines:
        print(line.rstrip())


prefix = "$s17BookSwiftDispatch"
existential = prefix + "11viaProtocolySiAA13ScoreProvider_p_SitF"
generic = prefix + "10viaGenericySix_SitAA13ScoreProviderRzlF"
direct = prefix + "11directScoreyS2iF"
dynamic = prefix + "12scoreDynamicyS2iF"
replacement = prefix + "16scoreReplacementyS2iF"

print("SIL existential witness and dynamic references")
require_lines(sil_body(existential), r"= open_existential_addr\b", 1)
require_lines(sil_body(existential), r"= witness_method .*#ScoreProvider.score", 1)
require_lines(sil_body("main"), r"= dynamic_function_ref @" + re.escape(dynamic), 1)
require_lines(sil_body(replacement), r"= prev_dynamic_function_ref @" + re.escape(replacement), 1)
print("Native routes")
main = native_body("_main")
require_lines(main, r"\bbl\s+_" + re.escape(existential) + r"\s*$", 2)
require_lines(native_body("_" + existential), r"\bblr\b", 1)
require_lines(main, r"\bbl\s+_" + re.escape(dynamic) + r"\s*$", 1)
require_lines(native_body("_" + dynamic), r"stub for: _swift_getFunctionReplacement$", 1)
require_lines(native_body("_" + replacement + "TI"), r"stub for: _swift_getOrigOfReplaceable$", 1)

if optimized:
    specialized, = [symbol[1:] for symbol in symbols if symbol.startswith("_" + generic) and "Doubler" in symbol]
    body = sil_body(specialized)
    assert "smul_with_overflow_Int64" in body and "witness_method" not in body, body
    require_lines(sil_body("main"), r"= function_ref @" + re.escape(specialized), 1)
    address = symbols["_" + specialized]
    assert address == symbols["_" + direct]
    assert not matching_lines(main, r"\bbl\s+_" + re.escape(generic) + r"\s*$")
    require_lines(main, r"\bbl\s+_(?:" + re.escape(direct) + "|" + re.escape(specialized) + r")\s*$", 2)
    print(f"optimized generic=specialized_arithmetic shared_native_address={address:#x} direct_calls=2")
else:
    require_lines(sil_body(generic), r"= witness_method .*#ScoreProvider.score", 1)
    require_lines(main, r"\bbl\s+_" + re.escape(generic) + r"\s*$", 1)
    require_lines(native_body("_" + generic), r"\bblr\b", 1)
    assert symbols["_" + generic] != symbols["_" + direct]
    print("unoptimized generic=indirect_witness distinct_native_entry=1")
