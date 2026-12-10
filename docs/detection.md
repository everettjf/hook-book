# Detection methodology {#detection}

A marker can identify an instrumentation tool. A state difference can establish a modified surface. A trace can establish execution through that surface. Authorization and intent require additional evidence. Record all five questions separately.

## Choose a baseline that survives loading

Match the exact artifact and architecture. Account for loader relocation, symbol fixups, expected runtime changes, and legitimate overrides. Compare a named image-relative location or runtime identity. Repeated measurements should state when observations were collected and whether the target actually executed between them.

| Evidence | Observer and access | Baseline | Confounder or blind spot |
| --- | --- | --- | --- |
| Entry bytes | Out-of-process debugger with process read access | Exact mapped image and expected patch policy | Debuggers and hotpatches can change bytes. An import change can leave entry bytes intact. |
| Resolved import slot | In-process loader-aware measurement or an authorized debugger | Exact calling image, symbol/provider and binding phase | A legitimate resolver or interposer can choose a different destination. Direct calls stay outside the slot. |
| Objective-C IMP | Runtime API in the process | Class, selector, implementation and phase | A category or approved swizzle can change the result. The process can influence the observer. |
| Managed path | Runtime events from an authorized agent | Exact app build, class loader, method and runtime mode | Profiling and redefinition alter execution conditions. The chosen event may have limited visibility. |
| Execution trace | An authorized debugger, trace provider or instrumented fixture | A known invocation, input, and expected path | Sampling and unavailable providers leave gaps. A modified path can remain idle. |

## Keep the trust boundary visible

```text
[Approved build and policy] ---> [Authorized external observer]
                                            |
                                      read or trace
                                            v
                               [Process and loaded state]
                                            |
                                   optional self-report
```

An observer living in the target process shares its trust boundary. An external observer still trusts the interface that supplies memory or events, the artifact baseline, and the mapping from the observed identity to the build. Kernel and hypervisor viewpoints trade semantic context for a different location of observation. An offline analyzer can establish artifact contents at capture time.

Device integrity, signing and attestation may establish environment or artifact properties according to their contracts. They do not prove whether a particular call traversed an interception point. A branch opcode, module name, or unexpected address also leaves authorization and intent unresolved.

## Interpret silence

Run a positive control, a negative control and a recovery check. A missing event is inconclusive until the fixture establishes call reachability, successful instrumentation, and the expected execution mode. Keep tool attribution, modification, path evidence, authorization, and malicious intent as independent fields in a report.

## Where to look for a particular claim {#method-index}

| Question | Evidence to collect | Worked example |
| --- | --- | --- |
| Which library did the caller request? | Import metadata, symbol name or ordinal, and declared forwarders or relocations from the exact file | [PE import and export binding](techniques/windows-pe-binding.md#detection) · [Android ELF binding](techniques/android-elf-binding.md#detection) |
| Did an eligible runtime binding change? | Exact caller image, binding phase, expected provider, and an authorized observation of the resolved destination | [iOS import-slot observation](techniques/ios-imported-binding.md#detection) · [macOS file and live binding](techniques/macos-dyld-interposition.md#file-and-live-binding) · [Android ELF and APK namespaces](techniques/android-elf-binding.md#detection) |
| Was the image admitted for this process? | Exact file and process policy, recorded load attempt, loader result and independent call evidence where applicable | [macOS library validation](techniques/macos-library-validation.md#detection) |
| Which loaded image owns the selected address? | Resolved address, live image, Mach-O platform and cache flag, checked against a version-matched baseline | [Apple dyld shared cache](techniques/macos-dyld-shared-cache.md#detection) |
| Did an Objective-C method change in the receiver’s class or in a superclass? | Class-local method list, inherited lookup, current IMP and controlled sends across the hierarchy | [Objective-C defining-class controls](techniques/macos-objc-imp.md#defining-class-controls) |
| Did a message reach a different receiver or proxy? | Receiver and selector or interface, original provider, and an independent per-invocation record | [Objective-C forwarding](techniques/macos-objc-forwarding.md#detection) · [COM interface dispatch](techniques/windows-com-dispatch.md#detection) |
| Did a remote transport carry an invocation? | Service or destination identity, client and server evidence, and a transport or stub observation | [Binder application dispatch](techniques/android-binder-boundary.md#detection) |
| Did a particular instruction execute? | Resolved location, process, thread, frame, and stop reason for a controlled call | [macOS LLDB breakpoint](techniques/macos-breakpoints.md#detection) · [iOS simulator breakpoint and port inventory](techniques/ios-mach-exception-observation.md#detection) |
| Did a registered thread action receive a selected exception? | Exact mask, scope, exception class and program counter, plus the outcome of the reply | [macOS Mach exception messages](techniques/macos-mach-exception-delivery.md#detection) |
| What binding schema did an iOS image request? | Exact Mach-O subtype, chain format, provider and authentication fields, and the stub that consumes the slot | [Device-target import artifacts](techniques/ios-imported-binding.md#device-target-pointer-authentication) |
| Did a collector receive the selected event? | Subscription or trace configuration, event identity, collection interval, sequence or clock context and any loss indicators | [Endpoint Security](techniques/macos-endpoint-security.md#detection) · [Android app tracing](techniques/android-app-trace.md#detection) · [Windows ETW](techniques/windows-etw.md#detection) · [macOS signposts](techniques/macos-app-signposts.md#detection) |
| Did the shipped method body change between builds? | Approved variant, signed APK, DEX digest and versioned method disassembly | [Android static transformation](techniques/android-static-dex.md#detection) |
| Which compilation evidence is available for this app? | Requested and effective compiler filters, named compiled methods, process mappings and call-specific execution evidence | [Android ART compiler filter controls](techniques/android-art-redefinition.md#compiler-filter-controls) |
| Did an observed Java method return or unwind? | Exact method identity, event scope, exit flag and independent caller outcome | [ART thread-scoped method events](techniques/android-art-method.md#thread-scoped-entry-and-exit) · [Android method trace file](techniques/android-method-tracing.md#detection) |
| Did a Swift caller use a witness, specialization or replaceable entry? | Linked call site, native destination, SIL and a known invocation across matched build variants | [Swift optimization controls](techniques/ios-swift-dispatch.md#swift-optimization-controls) |
| Did the runtime select a particular method version? | Method identity, runtime code version, inlining state and entry evidence from the same call | [CLR ReJIT](techniques/windows-clr-rejit.md#detection) · [ART redefinition](techniques/android-art-redefinition.md#detection) |
| Did device or deployment authorization hold? | Effective signature claims, provisioning when applicable, and device policy that produced an actual authorization decision | [iOS device boundaries](ios-device-boundaries.md#separate-detection-claims) · [Offline signing controls](ios-device-boundaries.md#offline-signing-controls) |
| Did a selected flow traverse a network extension? | Authorized configuration, request identity, provider verdict and separate endpoint receipt | [macOS Network Extension](techniques/macos-network-extension.md#detection) · [iOS packet tunnel](techniques/ios-network-extension.md#detection) |
| Did a kernel callback or filter observe an operation? | Exact registered operation, attachment or instance, issued operation, callback phase, and independent completion | [Windows kernel callbacks](techniques/windows-kernel-callbacks.md#detection) · [Object handle controls](techniques/windows-kernel-callbacks.md#object-handle-controls) · [Windows I/O filters](techniques/windows-io-filters.md#detection) |
| Did a translator observe execution? | Guest or original instruction address, execution callback granularity, and translator configuration | [Dynamic binary instrumentation](techniques/dynamic-binary-instrumentation.md#detection) |
| Did a guest access trigger a page permission exit? | Guest mapping, exception class, access address, vCPU PC and independent data observation | [Apple Hypervisor exit controls](techniques/vm-introspection.md#apple-hypervisor-exits) |
| What did guest memory contain? | Known physical address or validated translation and an acquisition state, with a separate execution record where the claim needs one | [Virtual-machine introspection](techniques/vm-introspection.md#detection) |
| What caller context can be reconstructed from an x64 PC? | Exact PC, matching static or active function table, known register and stack state, and phase in the prolog or epilog | [Windows unwind controls](techniques/windows-entry-detour.md#x64-unwind-controls) |
| Does a particular Windows caller contain a CFG check? | Exact PE, decoded caller, dispatch reference and separate image and target metadata | [Windows CFG artifact controls](techniques/windows-entry-detour.md#cfg-artifact-controls) |
| Does the file reserve an entry for hotpatching? | Compiler and linker configuration, input code sections, matching export RVA and first decoded instruction | [Windows hotpatch layout](techniques/windows-hotpatch-layout.md#detection) |
| Did a debugger receive and handle a first-chance exception? | Initial thread, exception identity, recorded continuation disposition and an independent process callback count | [Windows first-chance events](techniques/windows-debug-events.md#detection) |
| Did a selected kernel event reach an eBPF counter? | Exact attachment, accepted program, aggregation key, independent workload and pre-attachment and post-detach controls | [Android eBPF raw tracepoint counter](techniques/android-kernel-observation.md#android-ebpf-counter) |
| Did a user-space probe observe the selected ELF function? | Exact mapped file, executable file offset, trace enablement, process identity and entry or return values | [Android uprobe controls](techniques/android-kernel-observation.md#android-tracefs-uprobes) |
| Did an Android tracer change signal delivery? | Owned task, wait stop, signal metadata, continuation and handler count | [Android ptrace](techniques/android-ptrace-signals.md#detection) |
| Did process exception dispatch reach a callback? | Exception code, debugger disposition when applicable, callback count and terminal result | [Windows vectored exceptions](techniques/windows-vectored-exceptions.md#detection) |
| Was an event tap listed or a probe visible? | Inventory and enabled state, authorization, known event and independent receiver or collector record | [Quartz and DTrace](techniques/macos-event-observation.md#detection) |
| Did a remote Binder endpoint become unusable? | Callback on a retained proxy, failure on the old proxy, and any replacement connection checked separately | [Android Binder lifecycle](techniques/android-binder-boundary.md#proxy-and-service-connection-lifetimes) |

## Write the finding at the strength of the evidence

In the Binder fixture, the same-process call returned 6 and incremented the method counter. The score-transaction counter stayed at zero. The worker-process call returned 6 and incremented both. These observations support execution through the application's two different dispatch paths. The follow-up correlated the remote one-way submission and receipt. A separate completion gate proved that receipt and client return could precede service completion. [Binder experiment](experiments.md#android-binder)

In the Android trace fixture, the app reported tracing enabled and completed a known action. The collector recorded a matching begin marker from the same process. The baseline runs completed the action while reporting tracing disabled. This supports selected marker collection for the tested configuration. It leaves the complete interval length and the visibility of unmarked calls open. [Android trace experiment](experiments.md#android-app-trace)
