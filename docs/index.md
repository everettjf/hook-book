# Spear & Shield {#home}

**The Hook Book**

A call can pass through a function entry, an import slot, a method lookup, or an operating-system event interface. Where you observe a call determines what you can prove about it.

[Read the foundations](foundations.md) · [Browse the Technique Atlas](atlas.md) · [Check platform coverage](coverage.md)

## Start here

Read [Foundations](foundations.md) and [Detection methodology](detection.md), followed by [How instrumentation reaches a process](deployment-boundaries.md). These chapters explain how to identify a dispatch point, compare it with a baseline, and verify that a call actually used it.

| Part | Chapters |
| --- | --- |
| Windows | [Overview](windows-overview.md) · [Native entry detours](techniques/windows-entry-detour.md) · [PE import and export binding](techniques/windows-pe-binding.md) · [COM dispatch](techniques/windows-com-dispatch.md) · [Window callbacks](techniques/windows-window-subclass.md) · [Message hook chains](techniques/windows-message-hook-chains.md) · [CLR ReJIT](techniques/windows-clr-rejit.md) · [Kernel callbacks](techniques/windows-kernel-callbacks.md) · [I/O filters](techniques/windows-io-filters.md) · [Hotpatch-ready layout](techniques/windows-hotpatch-layout.md) · [Vectored exceptions](techniques/windows-vectored-exceptions.md) · [First-chance debug events](techniques/windows-debug-events.md) · [ETW collection](techniques/windows-etw.md) |
| macOS | [Overview](macos-overview.md) · [Objective-C implementation replacement](techniques/macos-objc-imp.md) · [Endpoint Security](techniques/macos-endpoint-security.md) · [dyld interposition](techniques/macos-dyld-interposition.md) · [Shared cache and image provenance](techniques/macos-dyld-shared-cache.md) · [Library validation](techniques/macos-library-validation.md) · [Objective-C forwarding](techniques/macos-objc-forwarding.md) · [Debugger stops](techniques/macos-breakpoints.md) · [Mach exception delivery](techniques/macos-mach-exception-delivery.md) · [Quartz and DTrace](techniques/macos-event-observation.md) · [Network Extension](techniques/macos-network-extension.md) · [App signposts](techniques/macos-app-signposts.md) |
| iOS | [Overview](ios-overview.md) · [Signing and device policy](ios-device-boundaries.md) · [Mach-O import rebinding](techniques/ios-imported-binding.md) · [Swift dispatch](techniques/ios-swift-dispatch.md) · [Objective-C class and block dispatch](techniques/ios-object-dispatch.md) · [Exception observation](techniques/ios-mach-exception-observation.md) · [App extension lifecycle](techniques/ios-app-extension-points.md) · [Packet tunnels](techniques/ios-network-extension.md) |
| Android | [Overview](android-overview.md) · [ART method interception](techniques/android-art-method.md) · [Binder dispatch](techniques/android-binder-boundary.md) · [JNI binding](techniques/android-jni-binding.md) · [ELF binding](techniques/android-elf-binding.md) · [App trace marks](techniques/android-app-trace.md) · [Kernel tracing](techniques/android-kernel-observation.md) · [Native ptrace stops](techniques/android-ptrace-signals.md) · [DEX loading and proxies](techniques/android-class-loading.md) · [ART class redefinition](techniques/android-art-redefinition.md) · [Build-time bytecode transformation](techniques/android-static-dex.md) · [Dalvik and ART method tracing](techniques/android-method-tracing.md) |
| Advanced observation | [Dynamic binary instrumentation](techniques/dynamic-binary-instrumentation.md) · [VM introspection](techniques/vm-introspection.md) · [Historical kernel dispatch](techniques/historical-kernel-dispatch.md) |

Finish with [Compare interception points](compare.md) to relate the four platforms. The [framework map](frameworks.md) connects implementations to mechanisms. The [experiment log](experiments.md) identifies which results came from a running process, binary, or SDK review. The [edition record](edition.md) tracks scope and corrections.
