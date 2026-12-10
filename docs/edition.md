# Editions and errata {#edition}

## 0.2.12 preview

The Windows entry detour chapter adds native x64 function-table lookup and live stack reconstruction. It compares registration and lookup inside a mapped image with the registration lifecycle of a private range. A second executable checks a reconstructed caller against independent register and stack values from its active call chain. [Experiment evidence](experiments.md#windows-x64-unwind-native)

## 0.2.11 preview

The CLR ReJIT chapter measures three managed call paths through recompilation and a target-only revert on x64 Windows and ARM64 macOS. All three target diagnostics recover while both transformed caller diagnostics persist. The experiment records a profiler-free control and the conditions needed to interpret method-load events. [Experiment evidence](experiments.md#clr-rejit-versioning)

## 0.2.10 preview

The Android native debugger chapter adds app-domain execution and an inherited signal-mask control. The owned tracees reproduce the shell control after explicitly unblocking their test signal. [Experiment evidence](experiments.md#android-ptrace-apk)

## 0.2.9 preview

An Android ART profiling fixture records the same method executing from an ODEX mapping under effective `speed` and from the JIT cache under effective `verify`. [Experiment evidence](experiments.md#android-art-aot-sampling)

## 0.2.8 preview

The Android JNI chapter follows one binary name defined by two loaders. Changing and clearing the second class's registration leaves the app-defined class callable. [Experiment evidence](experiments.md#android-jni-defining-loaders)

## 0.2.7 preview

The Android Binder chapter compares failed synchronous replies from workers that exited before and after a confirmed write. A replacement worker reads each request's recorded state. [Experiment evidence](experiments.md#android-binder-effects)

## 0.2.6 preview

The Win32 message chapters add native queue and window callback results. The queue fixture distinguishes peek from removal and records the chain order. The window fixture checks the sibling window and confirms baseline dispatch after subclass removal. [Native evidence](experiments.md#windows-messages-native)

## 0.2.5 preview

The Windows PE chapter adds native evidence that a facade export resolves the caller's IAT into the backing provider. The COM chapter adds native identity, delegation and release controls for an owned wrapper. [Native evidence](experiments.md#windows-dispatch-native)

## 0.2.4 preview

The Windows PE binding chapter adds native delay-load builds with and without unload support. The unload-capable build restored its original slot, rebound on the next call and unloaded again. [Native evidence](experiments.md#windows-delay-native)

## 0.2.3 preview

The Windows entry detour chapter adds native Windows Server 2025 runs at two optimization settings. Both call paths, the original function counts and the sampled entry bytes recovered after disabling the detour. [Native evidence](experiments.md#windows-entry-native)

## 0.2.2 preview

The vectored exception and first-chance debug chapters add Windows Server 2025 execution evidence. The tests correlate the debugger's continuation decisions with the child's callback counts and confirm recovery after the observer is removed or the debug session ends. [Native evidence](experiments.md#windows-exception-native)

## 0.2.1 preview

The Windows ETW chapter adds two native Windows Server 2025 runs of the same owned-provider fixture, with positive delivery and negative controls around enablement. [Native evidence](experiments.md#windows-etw-native)

## 0.2.0 preview

The reading path is grouped by platform. New chapters cover Windows PE binding, macOS Endpoint Security, iOS Network Extension packet tunnels, and Android Binder dispatch. The next group covers COM, dyld interposition, iOS device and signing boundaries, JNI, and Android ELF binding. The PE chapter includes an inspected x64 artifact, the Binder chapter has emulator observations with kernel transaction correlation for a one-way call, the dyld and Android chapters add observed loader and JNI paths, and the Endpoint Security chapter records a discrepancy between the SDK and the public documentation. Later chapters cover Windows window callbacks and CLR ReJIT, Objective-C forwarding, debugger breakpoints, and Android trace marks. The advanced part covers historical kernel integrity, DBI and virtual-machine observation. Windows driver contracts and Android kernel tracing now have dedicated chapters. The iOS part now covers native Swift dispatch, Objective-C receiver and block changes, Mach exception inventory and a simulator debugger stop, and extension requests. Win32 queue hooks and Android DEX loaders have their own chapters and fixtures. This preview adds Windows hotpatch layout and vectored exceptions, macOS event inventory and DTrace authorization, and an Android ART active-frame redefinition experiment. The iOS binding chapter now has simulator evidence for changing and restoring a classic import slot, with a separate importing image as a control. [Coverage and open work](coverage.md)

The DBI chapter adds a Linux process-level Valgrind observation, separate from the host TCG plugin. An Android build-time transformation chapter compares two verified APKs, their DEX bodies and fresh process behavior. A deployment chapter maps Substrate, ElleKit, XposedBridge, Zygisk and rootless packaging to distinct runtime and admission surfaces. The Android ELF chapter adds an ordinary APK fixture with live GOT reads and separate namespace-denial and absence controls. The macOS library-validation chapter adds a live admission and denial test for the same ad hoc signed library. The macOS Network Extension chapter adds a provider deployment map and cross-target SDK controls. The dyld shared-cache chapter compares live image provenance on macOS and iOS Simulator using system and fixture libraries. The Windows entry, vectored exception, window subclass and thread message chapters add x64 Wine execution records. The subclass lab records the manifest-dependent startup result. The PE and COM chapters add compatibility-layer evidence for forwarding, first-call delay resolution and same-apartment interface dispatch.

Four platform overviews guide readers from dispatch points to the conditions required to verify them. The Windows ETW chapter and fixture separate provider status from consumer delivery and record a compatibility-layer collection failure. Native Windows delivery remains open.

The Android Binder fixture now records remote endpoint death, an unlinked-recipient control, and recovery through a new proxy. It tracks service disconnection separately from calls on a stale proxy.

The macOS exception chapter adds a native ARM64 fixture with direct observation of a thread-level Mach message, state reply and resumed call. The companion iOS simulator run independently confirms receipt, continuation and restoration for the simulator build.

The Android ART redefinition chapter adds effective compiler-filter checks, a named AOT artifact comparison and a non-debuggable attachment control using identical primary DEX.

Book search includes code examples and experiment transcripts. Results link to the matching section when one can be identified.

The Android JNI chapter adds an APK run with byte-identical native libraries, wrapper and original-call counts, and an attached-thread class lookup control.

The iOS binding chapter adds an offline device-target comparison of an ordinary arm64 import with an arm64e authenticated import and its consuming stub.

The Windows debug events chapter adds an owned child-process experiment with first-chance receipt, two continuation dispositions and separate process-side callback counts. The results apply to the recorded Wine environment.

The macOS event chapter adds a PID-scoped Quartz registration and an AppKit queue and monitor control. It records the unmatched Quartz posts and the positive local dispatch before, during and after monitoring.

The Android native debug chapter adds an owned-child trace in the Android shell domain, including signal suppression, delivery, detach and a fresh baseline.

The Windows hotpatch layout chapter adds ARM64 object and DLL controls that compare compiler flags, explicit linker padding and input section grouping.

The iOS extension chapter adds a simulator Action extension fixture with checked bundle metadata, two correlated replies, and a cancellation that returns to the activity sheet before the host receives a sheet dismissal.

The macOS app signpost chapter adds an Instruments capture that reconstructs two overlapping intervals with the same name and checks baseline and recovery launches.

The Android method-observation fixture adds thread-scoped entry and exit, including a normal return, an exceptional unwind, an unsubscribed worker and recovery after disablement.

The Windows entry chapter adds four x64 CFG build controls and records which compiler or linker switch affects the call site, image flags and target table.

The macOS dyld interposition experiment now links call stubs to the file fixups and live slot destinations in both classic and chained Mach-O layouts.

The iOS device chapter adds matching device and simulator signing artifacts that distinguish signed entitlement claims, platform tags and nested seal verification.

The Android method tracing chapter compares pinned Dalvik profiling source with an ART capture of normal return and exceptional unwind, including calls outside the recording window.

The Windows entry chapter adds x64 unwind metadata, four synthetic instruction positions in an owned function, and runtime table lookup controls under Wine.

The macOS Objective-C replacement chapter adds a defining-class control that compares inherited and local method records, a super send, a saved IMP and restoration.

The VM observation chapter adds an Apple silicon experiment with permission exits, a neighboring write control, permission restoration and vCPU resume.

The Technique Atlas shows counts for each filter under the current search and keeps its filtered view in the page URL.

The Windows kernel callbacks chapter adds a user-mode control for granted process-handle access, with separate open, duplicate and existing-handle cases.

The iOS Swift chapter compares native call sites for two optimization levels and verifies which routes retain witness lookup or dynamic replacement.

The ETW chapter now explains the compatibility-layer failure using recorded stub diagnostics, a readable file control and Wine 11.0 source.

The Android kernel observation chapter adds paired entry and return probes, a distinct-inode control and teardown evidence on an API 35 emulator.

The Android kernel observation chapter adds a raw tracepoint counter with shell authorization, event filtering, attachment and detach controls.

## 0.1.2 preview

The book is published as an online reference through GitHub Pages.

## 0.1.1 preview

The book content is now available under CC BY 4.0 and the original code under MIT. The website includes the license scope and attribution guidance. [Licensing and attribution](license.md)

## 0.1.0 preview

The preview contains four representative technique chapters, an initial coverage matrix, and a detection method index. It has no compatibility or accuracy claims beyond its recorded evidence. See [the baseline](baseline.md) and [experiment log](experiments.md).
