# Compare interception points {#compare}

| Technique | State that can change | Path outside that surface | Evidence in this edition |
| --- | --- | --- | --- |
| [Windows entry detour](techniques/windows-entry-detour.md) | Loaded entry instructions | Inlined code | x64 call counters and restored bytes on Windows Server 2025 and Wine |
| [macOS Objective-C IMP replacement](techniques/macos-objc-imp.md) | A method implementation pointer | A previously captured IMP | Local runtime replacement |
| [iOS import rebinding](techniques/ios-imported-binding.md) | A resolved slot in one caller image | A direct same-image call or a separate importing image | Simulator slot observations, classic replacement and restoration |
| [Android ART interception](techniques/android-art-method.md) | Runtime event state or method version | Another class definition or dispatch path | Emulator method entry, normal return and exceptional unwind with a thread control |
| [Windows first-chance debug events](techniques/windows-debug-events.md) | External debugger disposition | An ordinary call without an exception event | Windows Server 2025 and Wine debug events, callback counts and recovery |
| [Windows ETW collection](techniques/windows-etw.md) | Provider enablement and session delivery | Uninstrumented work or activity outside the session filters | Windows Server 2025 file collection and a Wine 11.0 failure control |
| [Windows PE binding](techniques/windows-pe-binding.md) | Caller IAT or provider export resolution | A local direct call | Windows Server 2025 forwarder, loaded IAT and delay reload, plus Wine controls |
| [macOS Endpoint Security](techniques/macos-endpoint-security.md) | Client subscription or authorization decision | An in-process method call | SDK and public interface review |
| [macOS Network Extension](techniques/macos-network-extension.md) | Configured flow, packet, DNS, routing or URL surface | Request outside the eligible path | SDK controls and runtime type metadata |
| [iOS packet tunnel](techniques/ios-network-extension.md) | Selected system routing and provider state | A deliberately excluded route | Primary sources |
| [Android Binder dispatch](techniques/android-binder-boundary.md) | Selected stub and service path | A local-interface call without remote transport | Local and remote calls, one-way trace, proxy death and persisted side effects |
| [Windows COM dispatch](techniques/windows-com-dispatch.md) | Selected interface pointer and method | A direct backing interface | Windows Server 2025 and Wine identity, delegation and reference release |
| [macOS dyld interposition](techniques/macos-dyld-interposition.md) | Load-time binding to a replacement | A provider-local direct call | Live wrapper and provider counters |
| [Apple dyld shared cache](techniques/macos-dyld-shared-cache.md) | Image selection and binding baseline | A separately loaded fixture dylib or independently resolved address | macOS and Simulator live image, path and header comparison |
| [macOS library admission](techniques/macos-library-validation.md) | Loader decision and explicit symbol visibility | Host-local direct call | Verified signatures and live admission or refusal |
| [Android JNI binding](techniques/android-jni-binding.md) | Managed native-method destination | A direct native call | Shell and APK binding, alternate defining loaders and live unregistration |
| [Android ELF binding](techniques/android-elf-binding.md) | Selected provider and relocation state | Direct local call | Shell and APK calls, live slot and namespace outcomes |
| [Windows window callbacks](techniques/windows-window-subclass.md) | Instance message chain | Sibling window of the same class | Windows Server 2025 and Wine callback and removal controls |
| [Windows CLR ReJIT](techniques/windows-clr-rejit.md) | CLR method code version | Already active frame or inline copy | JIT baseline, transformed target execution and caller markers persisting after target revert |
| [macOS Objective-C forwarding](techniques/macos-objc-forwarding.md) | Receiver choice and invocation processing | A direct provider message | Fast and full forwarder counts |
| [macOS Mach exception messages](techniques/macos-mach-exception-delivery.md) | Selected thread action and exception reply state | Ordinary calls or exceptions outside the mask | Native message, trapped PC and baseline recovery |
| [macOS breakpoints](techniques/macos-breakpoints.md) | Debugger stop configuration | Nonmatching or unexecuted location | LLDB frame and resumed behavior |
| [macOS app signposts](techniques/macos-app-signposts.md) | App-authored point and interval records | Unannotated work and uncollected records | Process-correlated raw records and two same-name intervals |
| [Android method tracing](techniques/android-method-tracing.md) | Runtime-authored method transitions in one collection window | Calls outside the window or unavailable runtime events | ART file with entry, return and unwind, plus pinned Dalvik source |
| [Android trace marks](techniques/android-app-trace.md) | Collection of the emitted annotation | Unannotated work | Process-correlated ATrace begin record |
| [Windows kernel callbacks](techniques/windows-kernel-callbacks.md) | OS notification, object or registry operation | In-process function without the selected operation | Primary sources |
| [Windows I/O filters](techniques/windows-io-filters.md) | Registered instance, layer or device attachment | Unselected attachment | Primary sources |
| [Android ptrace signals](techniques/android-ptrace-signals.md) | Native signal-delivery stop and tracer continuation | An untraced task | Shell and app-domain wait, signal masks and detach |
| [Android kernel observation](techniques/android-kernel-observation.md) | Selected kernel and app events | A layer with no selected event | Scheduler correlation, ELF probe records and a separate eBPF syscall counter |
| [Dynamic binary instrumentation](techniques/dynamic-binary-instrumentation.md) | Translation and executed instruction observation | Unobserved path or a different accelerator | TCG dispatch counts and Linux Lackey calls, stores and outcomes |
| [VM introspection](techniques/vm-introspection.md) | Host view of paused guest memory | State outside the mapped acquisition | QMP reads and separate Apple silicon write-fault and resume controls |
| [Historical kernel dispatch](techniques/historical-kernel-dispatch.md) | Identified kernel dispatch state | A different dispatch mechanism | Dated investigation and platform sources |
| [Windows message hook chains](techniques/windows-message-hook-chains.md) | Thread queue observation stage | A synchronous message taking another path | Windows Server 2025 and Wine peek, chain order and post-removal retrieval |
| [iOS Swift dispatch](techniques/ios-swift-dispatch.md) | Replaceable function reference | Direct or protocol control | SIL, arm64 calls and simulator counters across two optimization levels |
| [iOS Objective-C class and block dispatch](techniques/ios-object-dispatch.md) | Receiver class or shared method IMP | Other class or unaffected instance | Simulator replacement and restoration |
| [iOS Mach exceptions](techniques/ios-mach-exception-observation.md) | Configuration for one mask and scope | Other scopes or classes | Own-task and thread inventory plus LLDB breakpoint stop |
| [iOS app extensions](techniques/ios-app-extension-points.md) | Activated extension workflow | A host action that never selects the extension | iOS Simulator Action extension packaging, correlated replies and cancellation |
| [Android DEX loading and proxies](techniques/android-class-loading.md) | Defining loader and selected receiver | A directly held provider reference | Emulator class identity and handler counter |
| [Windows hotpatch layout](techniques/windows-hotpatch-layout.md) | Image entry and preceding padding | Call through another entry or inline copy | x86 and x64 artifact comparison |
| [Windows vectored exceptions](techniques/windows-vectored-exceptions.md) | Process exception callback | Event consumed by a debugger or earlier handler | Windows Server 2025 and Wine observer and continuation counts |
| [macOS Quartz and DTrace](techniques/macos-event-observation.md) | Routed event or selected tracing probe | Event outside the selected surface | Tap state and AppKit control delivery, with Quartz event delivery and DTrace capture open |
| [Android build-time transformation](techniques/android-static-dex.md) | Bytecode in the installed DEX artifact | Different method or loader, or a separate optimized copy | Verified signatures, disassembly and fresh APK comparison |
| [Android ART redefinition](techniques/android-art-redefinition.md) | Definition of the selected loaded class | Old active frame or another defining loader | Versioned results and restoration on emulator |

Choose the test according to the claim. Byte and pointer comparisons answer whether a surface differs from a baseline. A trace or fixture counter answers whether a particular invocation reached that surface. The experimental evidence here covers different claims on each platform.
