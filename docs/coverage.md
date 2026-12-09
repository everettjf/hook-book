# Platform coverage {#coverage}

**Chapter** links to a sourced case study. Remaining items are **candidates** unless linked evidence states a specific claim. Separate rows describe coverage dimensions, not a count of distinct techniques. A blank research result leaves the question open.

| Dispatch layer | Windows | macOS | iOS | Android |
| --- | --- | --- | --- | --- |
| Native user mode | [Entry detour](techniques/windows-entry-detour.md), hotpatch | Inline entry | Inline entry under device policy | Native inline entry by ABI |
| Loader and binding | PE IAT, EAT, delay imports | dyld interposition, Mach-O rebinding, cache, chained fixups | [Import slot](techniques/ios-imported-binding.md), dyld and authenticated fixups | ELF GOT/PLT, bionic namespaces |
| Object and interface | COM, Win32 subclassing | [Objective-C IMP](techniques/macos-objc-imp.md), isa, forwarding, blocks | Objective-C dispatch and block variants | JNI function tables, Binder proxies |
| Language runtime | CLR profiling and ReJIT | Swift dynamic replacement | Swift and Objective-C dispatch | [ART methods](techniques/android-art-method.md), Dalvik, JNI binding, ART TI |
| Exceptions and debug | VEH, breakpoints, instrumentation callbacks | Mach exceptions | Debug facilities by entitlement and device | ptrace and debugger policy |
| Supported events and filters | Win32 chains, process/thread/image, object and registry callbacks, minifilter, WFP, NDIS, device filters | Event taps, Endpoint Security, Network Extension, DTrace | App extensions, Network Extension | Binder boundaries, ftrace, eBPF and probe facilities |
| Historical kernel | SSDT, IRP, IDT, MSR, code patches | kext, kernel dispatch modifications | Jailbreak-era kernel variants | Historical kernel changes, kprobes/uprobes where supported |
| Dynamic binary instrumentation | User-space translation | User-space translation | Simulator vs. device instrumentation | ABI and vendor-specific coverage |
| Virtualization | VMI and guest semantics | Hypervisor and guest constraints | Simulator distinction; device VMI open | Emulator vs. physical guest visibility |

## Platform boundaries

- **Windows.** Track PE binding, loaded code, object dispatch and documented driver callback contracts separately. Start the next evidence pass with IAT, exports, and delay imports in the PE specification, then map mitigation policy to actual processes. [WIN-PE](references.md#win-pe)
- **macOS.** Dispatch changes and supported event interfaces expose different state. Endpoint Security and Network Extension have separate contracts. Attribute Objective-C and dyld behavior to the measured ABI, runtime snapshot, and exact image.
- **iOS.** Evaluate simulator, physical development device, signed distribution build, and changed device trust separately. System signing rules and authenticated pointer formats influence different stages of loading and execution. [IOS-SIGNING](references.md#ios-signing) · [APPLE-PAC](references.md#apple-pac)
- **Android.** Verify API level, ABI, ART build, package state and kernel or vendor configuration. Binder IPC and linker namespaces have Android-specific contracts. Desktop Linux observations cannot establish Android compatibility. [ART-TI](references.md#art-ti) · [ANDROID-LINKER](references.md#android-linker) · [ANDROID-BINDER](references.md#android-binder)

## Adjacent topics

| Category | Windows | macOS | iOS | Android |
| --- | --- | --- | --- | --- |
| Code loading and agents | Launch wrappers, debugger and profiler agents | Launch/in-process instrumentation | Development instrumentation, re-signed and jailbreak/rootless environments | Embedded JVMTI, Zygisk deployment research |
| Rewrite and indirection | PE rewrite, COM proxies | Mach-O rewrite, proxies and forwarding | Mach-O rewrite and extensions | DEX transformation, class loaders and Java proxies |
| Observation | ETW | DTrace and event providers | Development traces | Perfetto and runtime or kernel events |

## Research gaps

First close Windows live reproduction, iOS live slot provenance, and ART method-version verification. Then add PE import and delay-load chapters, Apple supported-event contracts specific to each platform, and Android Binder and native binding. Historical kernel cases need archived primary sources plus an OS-era applicability record. DBI and virtualization need well-defined guest/host or translator/original baselines.
