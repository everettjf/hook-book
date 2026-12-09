# Windows native entry detour {#windows-entry-detour}

An entry detour changes the initial instructions of a loaded function. A caller can reach the function through an import or an independently resolved pointer. Both paths see the change if they reach the same entry.

## Origin

**Documented.** Hunt and Brubacher described Microsoft Detours for Win32 x86 at USENIX in July 1999. That paper gives a dated implementation and discusses prior binary rewriting. It does not establish the first use of entry patching. The Detours 4.0.1 snapshot provides a separate implementation record. PE supplies the image and import format. Windows process mitigation APIs describe policies that may affect implementation. [WIN-1999](../references.md#win-1999) · [WIN-DETOURS](../references.md#win-detours) · [WIN-PE](../references.md#win-pe)

## Example

**Planned Windows fixture.** Put a separately compiled `score(x)` function in a test library and feed it `3`. The baseline returns `6`. In the instrumented case, a wrapper is expected to call the saved original exactly once and add `1`. An unchanged sibling function provides a negative control. Build a debug configuration first and add an optimized build separately. These values are expectations for a proposed fixture.

## Mechanism

```text
Before   caller ---> original entry ---> original body
After    caller ---> changed entry ----> wrapper
                                          |
                            optional saved original
                                          v
                                      trampoline ---> original body
```

An entry detour owns part of a native instruction stream. A trampoline represents the displaced work and transfers control back to the remainder. Replaying bytes at another virtual address can change the meaning of relative operands. A library must preserve whole instruction boundaries, calling convention, registers, stack alignment, return values, and exception semantics. The original entry now dispatches to the wrapper. Calling that entry again from the wrapper can recurse.

The 1999 paper covers x86. The later implementation distinguishes machine architectures and tracks participating threads during transactions. Review target CPU, image build, compiler optimization, thread lifecycle, address range constraints, unwind metadata, and cache synchronization for the specific release. A direct path to a different entry, an inlined body, or code in another process does not traverse the changed entry. [WIN-DETOURS](../references.md#win-detours)

Dynamic-code policy can restrict generation of dynamic code or modification of existing executable code. Control Flow Guard (CFG) constrains protected indirect calls. Its applicability depends on the call site and target. Neither policy bit establishes a particular runtime control flow. [WIN-DYNAMIC](../references.md#win-dynamic) · [WIN-CFG](../references.md#win-cfg)

## Detection

```text
[Exact PE image + patch policy] ---> [Authorized debugger]
                                           |
                                      bytes and trace
                                           v
                                  [Process entry and body]
```

An authorized debugger can compare an image-relative entry against the exact loaded build after accounting for expected relocation and patching. A branch difference establishes a code difference. An execution trace of one known input can establish whether that invocation traversed the wrapper. Debugger breakpoints, sanctioned hotpatching, and approved instrumentation can yield changes. A same-process checker has limited independence, and an entry-only checker misses changed import slots or other equivalent call paths.

## Validation and recovery

**Unverified.** No Windows guest with a confirmed toolchain was available. A future run should capture exact build and policy, entry baseline, wrapper and original counters, unchanged sibling, and recovery. Quiesce callers before retirement of any state and verify restored entry behavior after teardown. Timing and unwind behavior need separate tests. [Experiment log](../experiments.md#windows)
