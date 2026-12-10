# Frameworks and mechanisms {#frameworks}

The listed implementations have different dispatch and deployment surfaces. The map covers the cited snapshot or interface.

| Project or interface | Mechanism covered here | Deployment boundary | Primary evidence |
| --- | --- | --- | --- |
| Microsoft Detours | [Windows native entry detour](techniques/windows-entry-detour.md) | Instrumentation in the target process | [WIN-DETOURS](references.md#win-detours) |
| MinHook | [Windows native entry detour](techniques/windows-entry-detour.md) | Same-process x86/x64 entry and trampoline | [MINHOOK-TRAMPOLINE](references.md#minhook-trampoline) · [MINHOOK-HOOK](references.md#minhook-hook) |
| Apple Objective-C runtime | [Implementation replacement](techniques/macos-objc-imp.md) | Public runtime API in the same process | [APPLE-OBJC](references.md#apple-objc) |
| fishhook | [Mach-O import-slot rebinding](techniques/ios-imported-binding.md) | Library used inside the selected process | [IOS-FISHHOOK](references.md#ios-fishhook) |
| Android Studio ART Tooling | [Managed method instrumentation](techniques/android-art-method.md) through method-body transformation | JVMTI agent in a debuggable app | [ART-STUDIO](references.md#art-studio) |
| Apple Endpoint Security | [Process and system event contracts](techniques/macos-endpoint-security.md) | Entitled macOS client with system approval | [APPLE-ES-WWDC](references.md#apple-es-wwdc) |
| Apple Network Extension | [iOS packet tunnel provider](techniques/ios-network-extension.md) and [macOS filters and proxies](techniques/macos-network-extension.md) | Provider-specific packaging, entitlement and active policy | [APPLE-NE-DEPLOY](references.md#apple-ne-deploy) |
| Android AIDL | [Binder proxy and stub dispatch](techniques/android-binder-boundary.md) | Generated glue in a service and client | [ANDROID-AIDL](references.md#android-aidl) |
| Apple dyld interposition | [Loader-declared replacement](techniques/macos-dyld-interposition.md) | Participating images in one process | [APPLE-DYLD-INTERPOSE](references.md#apple-dyld-interpose) |
| Apple dyld explicit loading | [Library admission and lookup](techniques/macos-library-validation.md) | Owned host, signing rule and handle lifetime | [APPLE-DLOPEN](references.md#apple-dlopen) · [APPLE-LIB-VALIDATION](references.md#apple-lib-validation) |
| Apple dyld shared cache | [Image provenance and binding baseline](techniques/macos-dyld-shared-cache.md) | Active cache and loaded image state in an authorized process | [APPLE-CACHE-LAYOUT](references.md#apple-cache-layout) · [APPLE-CACHE-API](references.md#apple-cache-api) |
| Android bionic | [Native ELF import binding](techniques/android-elf-binding.md) | Android loader and namespace policy | [BIONIC-RELOC](references.md#bionic-reloc) |
| Android ART and JNI | [Explicit native registration](techniques/android-jni-binding.md) | Native library owned by the measured Java or Kotlin application | [ANDROID-JNI](references.md#android-jni) |
| CLR profiling interface | [Managed method recompilation](techniques/windows-clr-rejit.md) | Authorized profiler in an applicable CLR | [CLR-REJIT](references.md#clr-rejit) |
| Apple Mach exception RPC | [Thread-level message delivery](techniques/macos-mach-exception-delivery.md) | Owned thread, permitted state flavor and reachable receiver | [XNU-MACH-EXC](references.md#xnu-mach-exc) |
| LLVM LLDB | [Debugger stop observation](techniques/macos-breakpoints.md) | Authorized debugger and owned process | [LLDB-GUIDE](references.md#lldb-guide) |
| Android ATrace and Perfetto | [App marks and system tracing](techniques/android-app-trace.md) | Session configuration and OS policy | [PERFETTO-ATRACE](references.md#perfetto-atrace) |
| Windows WDK callbacks and filters | [Kernel notifications](techniques/windows-kernel-callbacks.md) and [I/O filters](techniques/windows-io-filters.md) | Authorized driver and specified operation or layer | [WIN-PROCESS-NOTIFY](references.md#win-process-notify) · [WIN-MINIFILTER](references.md#win-minifilter) |
| Android native debugging interface | [ptrace signal-delivery stops](techniques/android-ptrace-signals.md) | Owned tracee and permitted Android domain | [ANDROID-BIONIC-PTRACE](references.md#android-bionic-ptrace) |
| Android ftrace and platform eBPF | [Kernel events and aggregation](techniques/android-kernel-observation.md) | Authorized collector, kernel interface and device policy | [ANDROID-BPF](references.md#android-bpf) |
| DynamoRIO and Valgrind | [Process DBI implementation families](techniques/dynamic-binary-instrumentation.md) | Matching runtime, architecture and process deployment | [DYNAMORIO-2003](references.md#dynamorio-2003) · [VALGRIND-2007](references.md#valgrind-2007) |
| QEMU TCG and QMP | [Translated instructions](techniques/dynamic-binary-instrumentation.md) and [guest memory](techniques/vm-introspection.md) | Host-owned software emulation and monitor | [QEMU-TCG-PLUGIN](references.md#qemu-tcg-plugin) · [QEMU-QMP](references.md#qemu-qmp) |
| Apple Swift compiler and runtime | [Native Swift dispatch and replacement](techniques/ios-swift-dispatch.md) | Owned compiler fixture and eligible declaration | [SWIFT-SIL](references.md#swift-sil) |
| Apple app extension framework | [Extension request handling](techniques/ios-app-extension-points.md) | Containing bundle and system-selected host workflow | [APPLE-APP-EXT](references.md#apple-app-ext) |
| Android class loading and Java proxies | [Separate DEX definitions and interface dispatch](techniques/android-class-loading.md) | Defining loader and client-owned receiver | [ANDROID-DEX-LOADER](references.md#android-dex-loader) · [ANDROID-PROXY](references.md#android-proxy) |
| Microsoft hotpatch compiler and linker options | [Build-time preparation of function entries](techniques/windows-hotpatch-layout.md) | Image build and architecture contract | [WIN-HOTPATCH-COMPILER](references.md#win-hotpatch-compiler) · [WIN-HOTPATCH-LINKER](references.md#win-hotpatch-linker) |
| Microsoft ETW | [Provider events and trace collection](techniques/windows-etw.md) | Provider and session configuration with collector access | [WIN-ETW](references.md#win-etw) |
| Windows Debug API | [First-chance event receipt and continuation](techniques/windows-debug-events.md) | Owned debuggee and event loop | [WIN-DEBUG-CONTINUE](references.md#win-debug-continue) |
| Win32 vectored exception API | [Process-level exception callbacks](techniques/windows-vectored-exceptions.md) | Callback registered in the process | [WIN-VEH](references.md#win-veh) |
| AppKit local event monitor | [In-app event dispatch](techniques/macos-event-observation.md#pid-and-appkit-controls) | Own application and matching dispatch path | [APPLE-APPKIT-MONITOR](references.md#apple-appkit-monitor) |
| Core Graphics and DTrace | [Quartz event routing and provider probes](techniques/macos-event-observation.md) | Independent event and tracing permission models | [APPLE-QUARTZ-TAP](references.md#apple-quartz-tap) · [APPLE-SIP-RUNTIME](references.md#apple-sip-runtime) |
| Java Class-File API and Android D8 | [Build-time bytecode transformation](techniques/android-static-dex.md) | Owned build inputs, DEX generation and package signing | [JAVA-CLASSFILE-25](references.md#java-classfile-25) · [ANDROID-D8](references.md#android-d8) |
| Android ART TI | [Same-class DEX redefinition](techniques/android-art-redefinition.md) | Agent capability in a debuggable app | [ART-REDEFINE](references.md#art-redefine) |
| Cydia Substrate | [Native entry and Objective-C message interception](deployment-boundaries.md#ios-implementation-families) | In-process API under the deployment environment's separate rules | [SUBSTRATE-FUNCTION](references.md#substrate-function) · [SUBSTRATE-MESSAGE](references.md#substrate-message) |
| ElleKit v1.1.3 | [Native and Objective-C implementation with compatibility exports](deployment-boundaries.md#ios-implementation-families) | Named arm64 release and a distinct device or host policy | [ELLEKIT-SUBSTRATE](references.md#ellekit-substrate) · [ELLEKIT-LIBHOOKER](references.md#ellekit-libhooker) |
| Theos rootless scheme | [Packaging and dependency search-path conventions](deployment-boundaries.md#ios-implementation-families) | Modified-device package layout | [THEOS-ROOTLESS](references.md#theos-rootless) |
| Magisk Zygisk | [Process specialization lifecycle with distinct JNI and PLT helpers](deployment-boundaries.md#android-implementation-families) | Magisk-managed Android process startup | [MAGISK-24](references.md#magisk-24) · [ZYGISK-API](references.md#zygisk-api) |
| Archived XposedBridge | [Managed method callback dispatch](deployment-boundaries.md#android-implementation-families) | Runtime-specific historical bridge | [XPOSED-BRIDGE](references.md#xposed-bridge) |

The modified-device rows record source evidence. Each still needs release-, device- and runtime-specific observations. Current per-platform DBI tool compatibility also remains open.
