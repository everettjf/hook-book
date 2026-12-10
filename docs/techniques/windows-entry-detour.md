# Windows native entry detour {#windows-entry-detour}

An entry detour changes the initial instructions of a loaded function. A caller can reach the function through an import or an independently resolved pointer. Both paths see the change if they reach the same entry.

## Origin

**Documented.** Hunt and Brubacher described Microsoft Detours for Win32 x86 at USENIX in July 1999. That paper gives a dated implementation and discusses prior binary rewriting. It does not establish the first use of entry patching. The Detours 4.0.1 snapshot provides a separate implementation record. PE supplies the image and import format. Windows process mitigation APIs describe policies that may affect implementation. [WIN-1999](../references.md#win-1999) · [WIN-DETOURS](../references.md#win-detours) · [WIN-PE](../references.md#win-pe)

## Example

**Observed on Windows Server 2025 x64 and in Wine 11.0.** The x64 PE fixture calls its own DLL's integer function through an ordinary import and a pointer independently obtained with `GetProcAddress`. Both return `6` for input `3`. With a MinHook entry detour enabled, the wrapper calls the saved trampoline and adds one. Both calls return `7`, and the companion export consistently returns `13`. After disabling, both calls return `6` and the eight sampled entry bytes equal the baseline. The original function adds two to its call count per phase, including the two calls through the trampoline. The MSVC `/Od` and `/O2` builds agreed with each other and with the recorded MinGW-w64 `-O0` and `-O2` Wine runs. [Native experiment](../experiments.md#windows-entry-native) · [Wine experiment](../experiments.md#windows)

```sh
BOOK_MINHOOK_DIR="$MINHOOK_CHECKOUT" sh experiments/windows-entry-detour/run.sh
```

Use the pinned MinHook v1.3.4 checkout and MinGW-w64. The runner executes in a compatible Windows shell, cross-builds on Unix, or runs using a supplied `BOOK_WINE` executable and dedicated `WINEPREFIX`. The Wine run was measured on macOS arm64. [MINHOOK-TRAMPOLINE](../references.md#minhook-trampoline) · [WINE-MAC-11](../references.md#wine-mac-11)

### Native reproduction {#native-reproduction}

Use PowerShell on x64 Windows with MSVC and the same pinned MinHook checkout. The fixture builds its executable and DLL in a temporary directory. DUMPBIN checks the ordinary import for each build. The program checks both call routes, the companion export, the wrapper and original counters, and eight sampled bytes at the target entry. [WIN-DUMPBIN-IMPORTS](../references.md#win-dumpbin-imports)

~~~powershell
./experiments/windows-entry-native/run.ps1 -MinHookDirectory $MinHookCheckout
~~~

The counters and bytes are recorded inside the test process. An authorized external debugger can provide an independent view of a selected call.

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

In the measured MinHook implementation, the trampoline builder decodes instructions and accounts for relative operands on x64. The library holds saved bytes for restoration. The 1999 Detours paper covers x86. The later implementation distinguishes machine architectures and tracks participating threads during transactions. Review target CPU, image build, compiler optimization, thread lifecycle, address range constraints, unwind metadata, and cache synchronization for the specific release. A direct path to a different entry, an inlined body, or code in another process does not traverse the changed entry. [WIN-DETOURS](../references.md#win-detours) · [MINHOOK-TRAMPOLINE](../references.md#minhook-trampoline) · [MINHOOK-HOOK](../references.md#minhook-hook)

Dynamic-code policy can restrict generation of dynamic code or modification of existing executable code. Control Flow Guard (CFG) constrains protected indirect calls. Its applicability depends on the call site and target. Neither policy bit establishes a particular runtime control flow. [WIN-DYNAMIC](../references.md#win-dynamic) · [WIN-CFG](../references.md#win-cfg)

### Control Flow Guard artifact controls {#cfg-artifact-controls}

**Documented.** The compiler instruments eligible indirect calls. The linker can record image-level Guard attributes and candidate target RVAs in the PE load configuration. On a supporting AMD64 system, the loader can install a dispatch helper that checks a destination and then transfers control to it. The protected surface is the instrumented call site and its destination. A distinct question is what instructions are present at the destination entry. [WIN-CFG](../references.md#win-cfg) · [WIN-CFG-PE-METADATA](../references.md#win-cfg-pe-metadata) · [WIN-CFG-COMPILER](../references.md#win-cfg-compiler)

```text
Ordinary indirect call: caller --> register destination
Guarded AMD64 call:     caller --> dispatch cell --> runtime check --> destination
Offline observation:    caller instructions + load configuration + target table
```

**Observed offline.** Clang and LLD 23.1.2 built the same x64 source with independent compiler and linker switches. A volatile pointer table selects one of two local functions. A second exported caller always uses a direct call to a separate local function. The checker matches the compiler's COFF sections and relocations, the linked PE flags and sorted target RVAs, and both call instructions.

| Enable CFG at | Image Guard bit | Load-config CFG instrumented bit | Target entries | Observed indirect call |
| --- | --- | --- | --- | --- |
| Neither stage | Clear | Clear | 0 | Through `RAX` |
| Compiler only | Clear | Set | 0 | Through the dispatch cell |
| Linker only | Set | Set | 5 | Through `RAX` |
| Both stages | Set | Set | 4 | Through the dispatch cell |

The direct control still calls `offset_input` in all four files. The linker-only build includes that symbol in the target table. The build with both switches omits it. The pinned LLD implementation uses relocations as a conservative source of candidate functions for objects without compiler CFG metadata. It uses the compiler's `.gfids$y` records for guarded objects and also considers exports. These file observations explain why the image Guard bit or target count alone leaves call-site coverage unresolved. [LLD-COFF-CFG-WRITER](../references.md#lld-coff-cfg-writer) · [Experiment record](../experiments.md#windows-cfg-artifact)

```sh
sh experiments/windows-cfg-artifact/run.sh
```

Put `clang-cl`, `clang`, `lld-link`, `llvm-readobj` and `llvm-objdump` on `PATH`. The runner creates temporary PE32+ inspection fixtures with null dispatch cells and no DLL entry point. Native validation of loader initialization, effective process policy and acceptance of a selected call remains open.

### Unwind coverage at an x64 instruction address {#x64-unwind-controls}

**Documented.** An x64 `RUNTIME_FUNCTION` entry describes a code range and points to unwind information. The prolog codes describe the stack and saved registers at specific instruction offsets. The unwinder accounts for which prolog operations have completed and follows a separate rule in the epilog. A genuine leaf function can lack a function-table entry. For eligible dynamically generated code, the runtime can register metadata separately from the PE's static table. [WIN-X64-UNWIND](../references.md#win-x64-unwind) · [WIN-RTL-LOOKUP-FUNCTION](../references.md#win-rtl-lookup-function) · [WIN-RTL-ADD-FUNCTION](../references.md#win-rtl-add-function)

```text
Current RIP --> function-table lookup --> unwind record and position
Current RSP + saved registers --------> reconstructed caller context
```

**Observed on Windows Server 2025 and Wine 11.0.** A fixture function saves `RBX`, reserves 32 bytes and restores both before returning. The COFF record describes the save at offset 1 and the allocation at offset 5. A separate leaf control has no entry. The runner uses a synthetic register and stack context at four known addresses in the framed function. `RtlVirtualUnwind` recovers the expected caller `RIP`, caller `RSP` and `RBX` from all four.

| Sample point | Stack operations already completed |
| --- | --- |
| Entry | Neither operation |
| After the push | `RBX` saved |
| Body | `RBX` saved and 32 bytes reserved |
| Epilog at the pop | 32 bytes released, `RBX` still on stack |

A second control has the same instructions and no static entry. On both tested environments, adding a function table for its address inside the image succeeded and lookup still returned no entry. The pinned Wine implementation returns the result of the image-table search when a loaded image table is available. The Windows result establishes the lookup outcome on the measured build. The public API documents the dynamic list and active-table lookup, without specifying precedence for this overlap. In the separate private read-only sample, lookup found the dynamically registered entry, the body context unwound correctly, and removing the table restored the absent lookup. The sample page was used as data for the unwinder. Ordinary calls were exercised on the original image functions. The supported removal API accepts the original registration array. Keep that array and its referenced metadata valid while any observer can use the registration. [WIN-RTL-DELETE-FUNCTION](../references.md#win-rtl-delete-function) · [WIN-RTL-VIRTUAL-UNWIND](../references.md#win-rtl-virtual-unwind) · [WINE-X64-UNWIND](../references.md#wine-x64-unwind) · [Experiment record](../experiments.md#windows-x64-unwind)

```sh
BOOK_WINE="$WINE_EXECUTABLE" WINEPREFIX="$TEST_PREFIX" sh experiments/windows-x64-unwind/run.sh
```

The compatibility runner uses an x64 MinGW-w64 compiler with LLVM object tools. For the native Windows reproduction, install the MSVC x64 build tools and put `clang` and `llvm-readobj` on `PATH`. The runner selects the x64 MSVC environment before building.

### Live x64 stack control {#x64-live-stack-control}

The second native executable captures the thread context from a helper called by a framed assembly routine. The inner frame saves `RBX` and uses it to hold the input. The outer frame places a distinct sentinel in `RBX` and passes that value and its stack pointer into the test before calling. Two `RtlVirtualUnwind` steps use live addresses and stack contents. The first resolves the helper back to the inner frame and checks the expected resume address and the input in `RBX`. The second checks the outer frame's known resume address, stack pointer and preserved `RBX`. Ordinary execution then returns 6 for input 3. [WIN-RTL-CAPTURE-CONTEXT](../references.md#win-rtl-capture-context) · [Native experiment record](../experiments.md#windows-x64-unwind-native)

```text
Active call chain     outer frame --> inner frame --> capture helper
Unwind observations   helper      --> inner frame --> outer frame
Independent checks    inner resume, outer resume, outer RSP and RBX, normal return value
```

```powershell
./experiments/windows-x64-unwind/run-native.ps1
```

The fixture uses a same-process observer on its own thread and the no-handler unwind mode. It measures metadata lookup and caller reconstruction without raising an exception or installing a detour. Exception propagation through an active detour and concurrent removal remain open.

## Detection

```text
[Exact PE image + patch policy] ---> [Authorized debugger]
                                           |
                                      bytes and trace
                                           v
                                  [Process entry and body]
```

An authorized debugger can compare an image-relative entry against the exact loaded build after accounting for expected relocation and patching. A branch difference establishes a code difference. For a stack observation, compare the exact program counter and stack state to the expected prolog and available unwind metadata. An unmatched address may belong to a true leaf, newly registered code, or an incomplete capture. A sanctioned runtime such as a JIT can legitimately supply its own tables. An execution trace of one known input can establish whether that invocation traversed the wrapper. Debugger breakpoints, sanctioned hotpatching, and approved instrumentation can yield changes. A same-process checker has limited independence, and an entry-only checker misses changed import slots or other equivalent call paths. For stack-based detection, use an externally acquired thread context and approved matching image where the observer can read the thread's registers, stack and mapped metadata. Record whether the observer can resolve runtime-published function tables. Incomplete access can yield a shorter or misleading walk. A single reconstructed frame does not establish whether a redirection was authorized.

An offline observer with the exact PE and a matching decoder can check image Guard declarations, target RVAs and the calling instruction independently. A legitimate mixed build can contain guarded and ordinary call sites. A trusted process-policy query and call-specific runtime observation are needed for conclusions about enforcement. Compare the runtime destination entry with the approved build before drawing conclusions about changes to that entry. [WIN-CFG-PE-METADATA](../references.md#win-cfg-pe-metadata)

## Validation and recovery

The fixtures exercise calls on one thread and compare the known entry inside their own process. They check recovery before uninitializing MinHook. The native run used the recorded VM's ordinary launch configuration. The separate unwind controls cover metadata lookup and caller reconstruction. Effective mitigation state, a debugger trace, timing, exception propagation through the installed detour, concurrent teardown and effects outside the sampled entry bytes remain open. [Native experiment](../experiments.md#windows-entry-native) · [Wine experiment](../experiments.md#windows)
