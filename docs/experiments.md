# Experiments and environment records {#experiments}

Observations belong to the named fixture and environment. The commands rebuild the fixtures in temporary directories. The linked transcripts record the evidence behind this edition. In Android compiler transcripts, `<ANDROID_HOME>` stands for the SDK installation path on the build host.

## Windows {#windows}

**Observed x64 entry detour and recovery in Wine.** MinGW-w64 GCC 16.2.0 and GNU Binutils 2.47.20260726 built and inspected the fixtures. The `-O0` and `-O2` executables ran using MinHook v1.3.4 in Wine 11.0. Both observed a changed entry, two wrapper calls, an unchanged companion export and restoration of the chosen entry bytes and baseline call results. [Fixture chapter](techniques/windows-entry-detour.md#example)

~~~{.evidence file="windows-entry-detour"}
~~~

### Native Windows entry and recovery controls {#windows-entry-native}

**Observed on Windows Server 2025 Datacenter x64.** The hosted VM ran build 26100 with runner image `20261129.326.1`, MSVC 19.52.37029 and Windows SDK 10.0.26100.0. The process had an administrator token. The executable and owned provider DLL were built under `/Od` and `/O2` with MinHook v1.3.4 at the pinned revision. DUMPBIN listed `book_score` as an import in both builds. Each launch confirmed the two entry paths, preserved the companion export's result, counted two calls through the saved original path and restored the sampled entry bytes and baseline results. Both launches exited successfully. Effective process mitigation policy was not measured.

The transcript contains selected environment, compiler, import and fixture lines from the Actions job on December 10, 2026 UTC. [Native Actions job](https://github.com/everettjf/hook-book/actions/runs/48473310088/job/148902662276) · [Runner image](https://github.com/actions/runner-images/releases/tag/win25-vs2026%2F20261129.326) · [Reproduction](techniques/windows-entry-detour.md#native-reproduction)

~~~{.evidence file="windows-entry-native"}
~~~

### Windows CFG declaration and call-site controls {#windows-cfg-artifact}

**Observed offline** on Darwin ARM64 with Homebrew Clang, LLD and LLVM 23.1.2. The fixture separates compiler CFG metadata from the linked image flags and function table. Only the compiler switch changed the selected indirect call to use the dispatch cell. Only the linker switch supplied a populated function table. In the initial layout, LLD warned that the load-config record ended before `GuardLongJumpTargetCount`. The recorded build extends the fixture structure through that field. The files were inspected without loading or executing them. [Fixture and reproduction](techniques/windows-entry-detour.md#cfg-artifact-controls)

~~~{.evidence file="windows-cfg-artifact"}
~~~

### Windows x64 unwind tables and stack reconstruction {#windows-x64-unwind}

**Observed offline and in Wine 11.0.** MinGW-w64 GCC 16.2.0 and LLVM object tools 23.1.2 built and inspected the x64 artifacts on macOS arm64. The single static unwind record describes a saved register and stack allocation. Four synthetic contexts reconstructed the caller. Testing registration inside the loaded image produced a successful add with no resolved entry; a separate read-only private range was found during registration and absent afterward. The private sample was never executed. The original image functions returned their expected result. [Environment](#windows-compatibility) · [Fixture and reproduction](techniques/windows-entry-detour.md#x64-unwind-controls)

~~~{.evidence file="windows-x64-unwind"}
~~~

### Native Windows x64 unwind and live caller recovery {#windows-x64-unwind-native}

**Observed on Windows Server 2025 Datacenter x64.** The hosted VM ran build 26100 with runner image `20261129.326.1`. Clang 20.1.8 assembled the frames. MSVC 19.52.37029 and Windows SDK 10.0.26100.0 built and linked the C programs with `/O1`. The original assembly object's static function record had one register save and one stack allocation. The ordinary framed and leaf calls returned 6 for input 3.

The native synthetic contexts recovered caller `RIP`, `RSP` and `RBX` at all four static sample points. The added in-image registration reported success while the gap lookup remained absent. In a private read-only range, the equivalent body context recovered the same caller values. Lookup was absent before registration, present during it, and absent after removal. The private range was inspected as data.

The separate live executable captured an active context and completed two unwind steps. The inner test recovered the known resume address and the input value held in `RBX`. The next step recovered the outer resume address, outer stack pointer and original `RBX` passed into the test before the call. The outer frame sets a sentinel in `RBX` that differs from the inner frame's input. The real call returned 6, with one capture. The first attempt at the live runner stopped before execution at a PowerShell syntax error in the output check. The recorded run used the corrected check.

These observations cover a single thread in an owned process. The live fixture uses the no-handler mode and never dispatches an exception. The transcript selects environment, metadata and result lines from the Windows Actions log. [Native Actions job](https://github.com/everettjf/hook-book/actions/runs/48481974138) · [Fixture and reproduction](techniques/windows-entry-detour.md#x64-live-stack-control)

~~~{.evidence file="windows-x64-unwind-native"}
~~~

### Windows compatibility environment {#windows-compatibility}

The Windows compatibility runs in this log use the x86-64 Wine Stable package 11.0_1 on macOS 27.2 (26B123), arm64, with Rosetta available for the x86-64 executable. The package SHA-256 matched the release asset digest `b50dc50ec7f41d58b115a6b685d4d1315ba3c797bd3aa0f49213f2703cb82388`. Each sample ran from a temporary build folder with a dedicated Wine prefix. This environment implements Win32 APIs and produces a separate class of results from the Windows kernel and system libraries. [WINE-MAC-11](references.md#wine-mac-11)

## Windows PE binding {#windows-pe}

**Observed PE inspection and a Wine call outcome.** Apple Clang 21.0.0 and Homebrew LLD and LLVM 23.1.2 built and inspected x64 PE files on a Darwin arm64 host. The executable imports `book_score` from a facade. The facade forwards it to a real export in the provider. The caller object has separate relocations for the imported call and direct local control. The first linker attempt, which supplied no object when building the facade, produced no facade DLL. Linking with a minimal object produced the inspected artifact. Under Wine the program exited successfully after checking the forwarded and direct returns. [Environment](#windows-compatibility) [Fixture chapter](techniques/windows-pe-binding.md#example)

~~~{.evidence file="windows-pe-binding"}
~~~

## Windows delay imports {#windows-delay-load}

**Observed x64 delay binding in Wine.** GNU MinGW-w64 GCC 16.2.0 and Binutils 2.47.20260726 built the test. The executable located the same slot by matching its delay descriptor to the generated import symbol. The provider was absent before the first call and present afterward. A second call shared the resolved slot. The descriptor had no unload IAT, and the unload helper left both the module and slot in place. This negative case concerns the generated artifact and helper. [Fixture chapter](techniques/windows-pe-binding.md#example) · [Environment](#windows-compatibility)

~~~{.evidence file="windows-delay-load"}
~~~

### Native Windows delay-load restoration and rebinding {#windows-delay-native}

**Observed on Windows Server 2025 Datacenter x64.** The hosted VM ran build 26100 with runner image `20261129.326.1`, MSVC 19.52.37029, linker 14.52.37029.0 and Windows SDK 10.0.26100.0. Both builds used the same DLL, the default MSVC delay helper, and one delay-loaded function. Only the build with `/delay:unload` supplied an unload IAT. It restored the initial thunk, unloaded the module, bound again on the next call and cleared the binding a second time. The default build's unsuccessful unload returned control without changing its live slot. The runner used an administrator token and both processes exited successfully.

The transcript contains the environment, linker and compiler versions, the selected DUMPBIN lines and the fixture's complete phase output from December 10, 2026 UTC. The same revision passed the GNU build's existing no-unload control under Wine 11.0. [Native Actions job](https://github.com/everettjf/hook-book/actions/runs/48474141235/job/148905441182) · [Runner image](https://github.com/actions/runner-images/releases/tag/win25-vs2026%2F20261129.326) · [Reproduction](techniques/windows-pe-binding.md#native-delay-import)

~~~{.evidence file="windows-delay-native"}
~~~

## Windows object handle outcome controls {#windows-object-handle-controls}

**Observed in Wine 11.0.** MinGW-w64 GCC 16.2.0 and GNU Binutils 2.47.20260726 built and inspected the x64 user-mode executable. Its five handles all identified the same owned child. Explicit narrow opens and duplicates lacked the right to set priority. A same-access duplicate and the original wide handle retained that operation. The app closed its handles and the child exited with code 23. The first harness revision expected the full granted mask to match the wide request exactly. The measured mask included Wine's `PROCESS_SET_LIMITED_INFORMATION` mapping, so the final harness checks required rights and separately records the full grant. This run supplies the independent user-mode controls for a future kernel experiment. [Environment](#windows-compatibility) · [Chapter and reproduction](techniques/windows-kernel-callbacks.md#object-handle-controls)

~~~{.evidence file="windows-object-handle-controls"}
~~~

## Windows COM interface dispatch {#windows-com-dispatch}

**Observed same-apartment C++ dispatch in Wine.** MinGW-w64 G++ 16.2.0 and GNU Binutils 2.47.20260726 built the x64 fixture. The tests recorded canonical wrapper identity, a distinct provider, unsupported interface rejection, error propagation, delegation counts, the direct control and destruction of both objects after release. [Fixture chapter](techniques/windows-com-dispatch.md#example) · [Environment](#windows-compatibility)

~~~{.evidence file="windows-com-dispatch"}
~~~

### Native Windows PE and COM dispatch {#windows-dispatch-native}

**Observed on Windows Server 2025 Datacenter x64.** The hosted VM ran build 26100 with runner image `20261207.335.1`, MSVC 19.52.37029 and Windows SDK 10.0.26100.0. The PE fixture reused the existing facade definition and provider source. It added loaded-slot and module ownership checks to the original result controls. Both named lookups and the caller's IAT resolved into the provider, and the direct local call remained separate. The COM fixture used the same C++ source as the recorded Wine run. It exercised one thread and a local wrapper with a retained backing interface. The wrapper's two `IUnknown` queries matched, the backing provider's identity was distinct, and release destroyed both objects in the expected order. Both programs exited successfully.

The transcript contains the environment, toolchain, selected PE artifact lines and both fixture outputs from December 10, 2026 UTC. [Native Actions job](https://github.com/everettjf/hook-book/actions/runs/48474901889/job/148907971401) · [Runner image](https://github.com/actions/runner-images/releases/tag/win25-vs2026%2F20261207.335) · [Reproduction](techniques/windows-pe-binding.md#native-pe-forwarder)

~~~{.evidence file="windows-dispatch-native"}
~~~

## macOS {#macos}

**Observed live replacement.** macOS 27.2 (26B123) on arm64, Xcode 27.2 (27B52), macOS SDK 27.2, Apple Clang 21.0.0. Both ARC builds used one thread. The `-O0` and `-O2` runs agreed on baseline, wrapper and original counts, unchanged sibling method and restoration. The inheritance fixture additionally verified the compiled super send, shared superclass lookup, distinct subclass override, saved IMP and restoration of return values without removal of the added method record. [Build and run](techniques/macos-objc-imp.md#example)

~~~{.evidence file="macos-objc-imp"}
~~~

## macOS Endpoint Security {#macos-es}

**Observed SDK contract.** The macOS 27.2 SDK's `ESClient.h` specifies entitlement and TCC requirements and a scoped message lifetime for the handler. Its `ESMessage.h` places availability of `seq_num` at message version 2 or later. Apple's public page says greater than 2. This is a source discrepancy, not a runtime test result. [Chapter and source](techniques/macos-endpoint-security.md#detection)

## macOS library admission under Hardened Runtime {#macos-library-validation}

**Observed live admission and policy refusal.** macOS 27.2 (26B123), arm64, Xcode 27.2 and Apple Clang 21.0.0. The ordinary host, hardened host and fixture library passed standalone signature verification and reported no Team ID. Only the hardened host reported the runtime flag. It rejected the fixture library with a Team ID diagnostic. The ordinary host admitted it before and after the hardened launch. An Apple system library and the host's local function supplied independent controls. The transcript replaces the temporary build path. [Fixture chapter](techniques/macos-library-validation.md#example)

~~~{.evidence file="macos-library-validation"}
~~~

## Apple Network Extension provider surfaces {#apple-networkextension-surfaces}

**Observed compiler acceptance, rejection and macOS type metadata.** Apple Clang 21.0.0, Swift 6.4.2 and Xcode 27.2 built Objective-C and Swift probes against the macOS and iOS Simulator 27.2 SDKs for arm64. Each macOS 26 deployment-target executable printed the expected type on macOS 27.2 (26B123). The iOS Simulator SDK rejected direct use of the packet filter and transparent proxy classes. The Swift compiler rejected the URL filter manager for a macOS 15 target. No provider was created, activated or given traffic. [Fixture chapter](techniques/macos-network-extension.md#example)

~~~{.evidence file="apple-networkextension-surfaces"}
~~~

## Apple dyld shared-cache provenance {#apple-shared-cache}

**Observed artifact and live image metadata.** macOS 27.2 (26B123) and iOS Simulator 27.2 (24B8117), arm64, Xcode 27.2 and Xcode SDKs 27.2. Both target binaries used chained fixups for their selected imports. The macOS and Simulator launches agreed on imported and lookup function addresses. The Simulator's loaded `getpid` image had the macOS platform value with the cache header flag clear, even though the path query returned true. The Simulator's CoreFoundation image had the Simulator platform and the cache flag set. The fixture library was observed only while open in both launches. No backing file or VM region was attributed to a live address. [Fixture chapter](techniques/macos-dyld-shared-cache.md#example)

~~~{.evidence file="apple-shared-cache"}
~~~

## iOS {#ios}

**Observed artifact layout, live slots, classic rebinding and restoration.** Built with the iOS Simulator 27.2 SDK and Apple Clang 21.0.0, deployment target iOS Simulator 17.0, arm64, `-O1`. Chained fixups used `__DATA_CONST/__got` for the provider import. The classic configuration exposed a lazy pointer section. Both baseline programs ran on iOS Simulator 27.2 (24B8117, model iPhone19,3) and reported imported value 6 and local control value 13. The follow-up fixture observed that both slots had resolved to the provider before the first tested call. It rebound only the writable classic slot and verified the wrapper, original provider, independent importing image and restoration. Physical-device support remains open. [Build, inspect and run](techniques/ios-imported-binding.md#example)

### iOS device-target binding artifacts {#ios-device-binding-artifacts}

**Observed offline in two device-target Mach-O files.** The macOS 27.2 (26B123) build used Xcode 27.2 (27B52), iOS SDK 27.2, Apple Clang 21.0.0 and Apple linker 27106.1. Both targets used iOS 17.0 as their deployment minimum and forced chained fixups. The arm64 provider slot was an ordinary bind. The arm64e slot used an authenticated bind with address diversity and the named stub ended in an authenticated branch. The transcript records distinct file hashes, headers, fixups and selected instructions. No physical iOS execution was measured. [Comparison and reproduction](techniques/ios-imported-binding.md#device-target-pointer-authentication)

The original simulator transcript is followed by the separate device-target inspection.

~~~{.evidence file="ios-imported-binding"}
~~~

## Android {#android}

**Observed method entry, normal exit and exceptional unwind.** The dedicated Android 15 API 35 ARM64 Google APIs emulator used system image revision 9, ART APEX version code 350820300, emulator 37.2.13.0, JDK 21.0.12.1, build tools 35.0.1 and NDK 29.0.14206865. The process-wide entry counter advanced for the chosen method and stayed fixed for its sibling and after disablement. With a thread-scoped subscription, the fixture recorded both a normal return and exceptional unwind. Java independently checked the integer result and original exception identity. The worker's call to the same method produced the baseline result without adding selected events. Neither activity-thread path advanced counters after disablement. The non-debuggable twin reached both baseline paths, then received `SecurityException` from the attachment API. The transcript replaces the generated log tag and removes the host toolchain path. [Build and run](techniques/android-art-method.md#example)

~~~{.evidence file="android-art-method"}
~~~

## Android Binder {#android-binder}

**Observed synchronous and one-way dispatch with a kernel trace.** Android 15 API 35 ARM64 Google APIs emulator, system image build 12960925, emulator 37.2.13.0, kernel 6.6.30 with SELinux enforcing, JDK 25.0.4 and SDK build tools 35.0.1. Both services kept the synchronous control results. The local one-way call stayed on its caller's thread with no stub transaction. The remote one-way caller returned before release, both services completed only after release, and the receiver recorded the one-way flag. Kernel submission and receipt matched by transaction ID and the fixture TIDs. The transcript retains the selected event lines and buffer summary. Both bindings were released and the runner checked package removal. [Fixture chapter](techniques/android-binder-boundary.md#example)

### Android Binder lifecycle {#android-binder-lifecycle}

**Observed remote endpoint death and recovery.** A separate run on the same emulator build used a fresh installation of the same fixture. It kept the application client alive while its private worker stopped itself. The client saw the death recipient, service disconnection and failure on the old proxy. A different worker and proxy then returned the baseline score and status. The old proxy remained unusable, the unlinked recipient stayed at zero calls, and the replacement binding and package were removed. The lifecycle run did not collect a kernel trace or test which operations completed during process death. [Reproduction and observation boundaries](techniques/android-binder-boundary.md#example)

The combined transcript contains the earlier dispatch trace followed by the separate lifecycle run.

~~~{.evidence file="android-binder-boundary"}
~~~

### Android Binder worker death before and after a write {#android-binder-effects}

**Observed on the Android 15 API 35 arm64 Google APIs emulator.** System image build 12960925, emulator 37.2.13.0, SDK build tools 35.0.1 and JDK 25.0.4. The ADB shell ran as UID 2000 with SELinux enforcing. The test starts with three absent keys and verifies an ordinary write and reply before invoking the two failure paths. Only the private worker reads or writes the preferences. In each failing case the client observed the death recipient, checked that the old proxy was unusable and read the request key from a new worker. The baseline and post-write values survived worker turnover. The pre-write key remained absent. The test finished by verifying the ordinary score result, unbinding and removing the package.

The transcript contains the emulator and build identifiers and the selected client and worker logs. [Reproduction and measured outcomes](techniques/android-binder-boundary.md#binder-lost-reply)

~~~{.evidence file="android-binder-effects"}
~~~

## Android Dalvik and ART method tracing {#android-method-tracing}

**Observed on ART with a separate Dalvik source review.** The Google APIs Android 15 arm64 emulator used system build 12960925, ART APEX 350820300, emulator 37.2.13.0, JDK 21.0.12.1 and Android build tools 35.0.1. The file reported version 3, dual clocks, the expected PID and no overflow. The parser extracted the six selected records from the main thread and checked their exact ordering. The before and after controls returned their expected values without matching records. The runner removed the app and its private trace. Live Dalvik execution remains open. [Fixture and reproduction](techniques/android-method-tracing.md#example)

~~~{.evidence file="android-method-tracing"}
~~~

## macOS dyld interposition {#macos-dyld}

**Observed load-time interposition.** The local arm64 macOS 27.2 (26B123) host used Xcode 27.2 (27B52), macOS SDK 27.2, and Apple Clang 21.0.0. Apple linker 27106.1 built the same sources with chained and classic fixups. Only the interposed executable linked the replacement library. All six inspected call stubs computed the slot identified in the matching Mach-O fixup record. Both layouts resolved the baseline caller and wrapper-owned slots to the provider, and the interposed caller slot to the wrapper, before and after the selected call. The wrapper and original-provider counts were both one. The separate provider-local control was unchanged, and a fresh baseline launch restored the original result in both layouts. [Fixture chapter](techniques/macos-dyld-interposition.md#example)

~~~{.evidence file="macos-dyld-interposition"}
~~~

## Android JNI binding {#android-jni}

**Observed native registration.** The fixture used Android 15 API 35 ARM64, ART APEX version code 350820300, JDK 21, SDK build tools 35.0.1 and NDK 29.0.14206865. A shell-launched ART process selected the conventional name in the first library and explicit registration in the second. Process restart with the baseline library restored the original result. The two libraries both exported the conventional symbol. [Fixture chapter](techniques/android-jni-binding.md#example)

### Installed JNI application {#android-jni-apk}

**Observed matching native libraries under separate ART launch contexts.** The follow-up used the ARM64 Android 15 emulator (build 12960925), ART APEX version code 350820300, SELinux enforcing, JDK 25.0.4 and the same SDK and NDK versions. The runner verified the APK signature and compared both packaged native libraries with their shell-run versions. Three app processes reproduced the 6, 7 and 6 sequence. The registration run called both the wrapper and original function, and each baseline called only the original. The loader probe recorded a successful Java-originated lookup, an exception from the isolated native-thread lookup of the app class, and two successful controls on the same attached thread. The package was removed. [Chapter and reproduction](techniques/android-jni-binding.md#apk-and-loader-controls)

The transcript preserves the initial shell-only run followed by the separate shell and APK comparison.

~~~{.evidence file="android-jni-binding"}
~~~

### Android JNI registration with two defining loaders {#android-jni-defining-loaders}

**Observed on the Android 15 API 35 arm64 emulator.** The run used system image build 12960925, ART APEX version code 350820300, emulator 37.2.13.0, SDK build tools 35.0.1, NDK 29.0.14206865 and JDK 25.0.4. The APK and separate DEX were built from matching class bytes. The APK asset matched the shell DEX and the native libraries matched the shell libraries. The additional phase ran under an app UID with SELinux enforcing. It compared the two class objects, exercised both definitions at every phase and verified removal of just the second binding. The original shell and APK cases also passed, and the runner removed the package.

The transcript preserves the build and emulator lines and the selected APK phase. [Reproduction](techniques/android-jni-binding.md#jni-two-defining-loaders)

~~~{.evidence file="android-jni-defining-loaders"}
~~~

## Android ELF binding {#android-elf}

**Observed artifacts and native execution.** NDK 29.0.14206865 targeted aarch64 and API 28, with execution on the same Android 15 API 35 ARM64 emulator. One executable called the matching provider in its fixture directory. An alternate provider produced a different result. The control remained unchanged and a fresh launch after restoring the first provider returned the baseline. [Fixture chapter](techniques/android-elf-binding.md#example)

~~~{.evidence file="android-elf-binding"}
~~~

## Android APK namespace and live ELF binding {#android-apk-namespace}

**Observed packaged provider binding and namespace decisions.** An arm64-v8a target-SDK-35 APK ran on the Android 15 Google APIs emulator (build 12960925) with SELinux enforcing. SDK build tools 35.0.1, NDK 29.0.14206865 and the Android Studio JDK 25.0.4 built the fixture. The transcript retains the binary hashes, relocation, image mapping permissions, calls and loader diagnostics. The installation paths are normalized. A class-loader namespace denied access to an existing private system library. Public `liblog.so` loaded, and the absent-library control produced a distinct error. All three packages were uninstalled after their runs. [Fixture chapter](techniques/android-elf-binding.md#example)

~~~{.evidence file="android-apk-namespace"}
~~~

## Windows window subclass callbacks {#windows-subclass}

**Observed PE inspection, a manifest failure and compatibility recovery.** The first build imported the expected APIs but failed at `GetWindowSubclass` in Wine. The revised fixture embeds the documented Common Controls v6 dependency and completes with the requested behavior, sibling and control values, and registered then removed callback. [Environment](#windows-compatibility) [Fixture chapter](techniques/windows-window-subclass.md#example)

~~~{.evidence file="windows-window-subclass"}
~~~

## CLR JIT call and inline baseline {#clr-jit}

**Observed code generation.** .NET SDK 10.0.401 and .NET Core runtime 10.0.12 on ARM64 macOS, optimized build, tiered compilation disabled. The listing shows a single call instruction and one single-block inlinee. The test returned 13 for input 3. No ReJIT or profiler attachment was performed. [Fixture chapter](techniques/windows-clr-rejit.md#example)

~~~{.evidence file="clr-jit-boundary"}
~~~

## CoreCLR ReJIT target and caller versioning {#clr-rejit-versioning}

**Observed on ARM64 macOS and x64 Windows Server 2025.** The upstream .NET 10.0.0 fixture sources were compiled against the recorded SDKs and run on CoreCLR 10.0.12 and 10.0.16, respectively. The application and native profiler are both the pinned upstream test. The local harness connects the build and starts three owned processes: baseline, profiled and fresh baseline. It leaves tiered compilation, JIT stress and minopts disabled in each process. [CLR-REJIT-PROFILEE](references.md#clr-rejit-profilee) · [CLR-REJIT-PROFILER](references.md#clr-rejit-profiler)

The profiler-free controls intentionally reach the upstream test's failed ReJIT assertion. The managed exit value is 1234, exposed as 210 by the macOS process status and 1234 by the Windows process status, and all six original target lines are present. Each profiled process exercises all three phases and exits 100, the upstream test's success code. All three target paths recover after revert. The direct and nested caller diagnostics still contain transformed text. This is a partial recovery finding even though the upstream assertion succeeds.

The fixture uses a startup profiler. It does not measure active frames, throughput, debugger or event collection, per-target revert status or explicit recovery of the modified callers. The initial macOS build failed outside the upstream test harness because the standalone build lacked the Minipal include, configuration and link dependencies. The local CMake wrapper supplies these when building on ARM64 macOS.

With a .NET SDK that can target .NET 10, a .NET 10 runtime, CMake and a native compiler, run the wrapper against a clean checkout of the pinned revision. Full outputs are written to the supplied output directory.

```sh
python3 experiments/clr-rejit/run.py <dotnet-runtime-checkout> tmp/clr-rejit
```

[Windows runner log and full output artifact](https://github.com/everettjf/hook-book/actions/runs/48480413385)

~~~{.evidence file="clr-rejit"}
~~~

## macOS Objective-C forwarding {#macos-forwarding}

**Observed forwarding.** macOS 27.2 (26B123), arm64, SDK 27.2 and Apple Clang 21.0.0. The `-O0` and `-O2` builds each observed the direct control, one fast redirect and one full forwarding invocation, four backing calls, and a final direct control. [Fixture chapter](techniques/macos-objc-forwarding.md#example)

~~~{.evidence file="macos-objc-forwarding"}
~~~

## macOS debugger stop {#macos-breakpoint}

**Observed breakpoint.** macOS 27.2 (26B123), arm64, Apple Clang 21.0.0, LLDB 2103.0.34.407. The owned executable stopped at one resolved symbolic location. Argument value 3 was visible in the debugger. With the breakpoint disabled, the process completed with the same values as both debugger-free baseline runs. The experiment checks the debugger's stop report rather than classifying exception-port delivery. [Fixture chapter](techniques/macos-breakpoints.md#example)

~~~{.evidence file="macos-breakpoint"}
~~~

## Apple Mach exception delivery {#macos-mach-exception-delivery}

**Observed actual delivery, reply and recovery.** On macOS 27.2 (26B123), arm64, with Xcode 27.2 (27B52), macOS SDK 27.2 and Clang 21.0.0, the fixture's receive thread decoded one exception message for its own main thread. The registered but idle control produced no messages, and the trap produced one message with a matching program counter. The main thread resumed at the fixed continuation and returned the baseline result. The runner checked that clearing the action restored zero valid breakpoint ports for that thread. [Native macOS reproduction](techniques/macos-mach-exception-delivery.md#example)

**Separately observed on iOS Simulator.** The same host also ran the fixture built with the iOS Simulator 27.2 SDK for an arm64 simulator target. The selected runtime was iOS 27.2 (24B8117), model `iPhone19,3`. Both builds generated the server interface from the macOS SDK. The Mach-O build commands distinguish `MACOS` from `IOSSIMULATOR`. The simulator run reproduced the registration, idle control, one message, successful reply and restored state without LLDB. [Simulator reproduction](techniques/ios-mach-exception-observation.md#direct-message-delivery)

~~~{.evidence file="apple-mach-exception-delivery"}
~~~

## Android app trace {#android-app-trace}

**Observed app trace capture.** Android 15 API 35 ARM64 emulator, Google APIs image revision 9, JDK 21 and Android SDK build tools 35.0.1. The run log and the collected marker share a process ID. Trace status was enabled only for the selected run, while score and control output agreed across all three. Only the matching marker and fixture logs are shown. [Fixture chapter](techniques/android-app-trace.md#example)

~~~{.evidence file="android-app-trace"}
~~~

## Valgrind application instrumentation in Linux {#linux-dbi-lackey}

**Observed process-level instrumentation.** QEMU 11.1.2 uses HVF on macOS 27.2 (26B123) arm64 to boot Alpine 3.22.8 with Linux 6.12.115-0-virt. Apple Clang 21.0.0 and LLD 23.1.2 build the static ARM64 test ELF. Valgrind 3.25.1 uses its Lackey tool inside the guest. Two controlled paths give the same results in each plain and instrumented pair. The symbol-selected target count and stores to the two addresses distinguish the paths. An initial local package install was refused because it would not persist after reboot. An explicit local install into the disposable RAM filesystem completed the experiment. [Fixture chapter](techniques/dynamic-binary-instrumentation.md#example)

~~~{.evidence file="linux-dbi-lackey"}
~~~

## Apple silicon Hypervisor write permission exits {#apple-hypervisor-exits}

**Observed on Apple M6 (Mac18,5), macOS 27.2 (26B123).** Xcode 27.2 (27B52), macOS SDK 27.2, Apple Clang 21.0.0 and 16 KiB host pages. The permitted control stores a word and reaches the guest's hypercall. Read-only permission produces separate exits for two words on the same page and leaves both unchanged. The host resumes the second store after restoring permissions and repeats the original writable case. A process without the entitlement receives `HV_DENIED`. The fixture destroys its vCPU and VM and verifies VM recreation. [Fixture and reproduction](techniques/vm-introspection.md#apple-hypervisor-exits)

~~~{.evidence file="apple-hypervisor-exits"}
~~~

## QEMU translation and guest memory {#qemu-observation}

**Observed in a disposable synthetic guest.** QEMU 11.1.2 TCG and plugin API 7 on the Darwin arm64 host, with Apple Clang 21.0.0 and LLVM objcopy 23.1.2. A single emulated x86 vCPU loaded one of two small test boot images. The host used QMP to acquire one byte of guest physical memory before execution and after pausing at the fixture's ready signal. In each instrumented run the plugin recorded one translation and two executions at the selected store PC. Removing the plugin from a fresh run with the same baseline image preserved the guest marker and final value. [Translation chapter](techniques/dynamic-binary-instrumentation.md#example) · [VM observation chapter](techniques/vm-introspection.md#example)

~~~{.evidence file="qemu-observation"}
~~~

## Android eBPF syscall counter {#android-ebpf-counter}

**Observed on a Google APIs Android 15 API 35 ARM64 userdebug emulator.** Kernel 6.6.30 at build revision `dd9c02ccfe27`, emulator 37.2.13.0 and NDK 29.0.14206865. The regular shell received `EACCES` on map creation with no matching AVC recovered. The root ADB fixture created a map and loaded the program. The counter advanced for the owning process's `gettid`, stayed fixed for the other syscall and child-process controls, and held after the attachment closed. The fixture executable was removed and non-root ADB was restored. [Fixture and reproduction](techniques/android-kernel-observation.md#android-ebpf-counter)

~~~{.evidence file="android-ebpf-counter"}
~~~

## Android tracefs entry and return probes {#android-tracefs-uprobes}

**Observed on a Google APIs Android 15 API 35 ARM64 userdebug emulator.** Kernel 6.6.30 with build identifier in the transcript, emulator 37.2.13.0, NDK 29.0.14206865 and SELinux enforcing. The trace instance reports two records written and two retained. Entry input 3 and return value 6 came from the same PID. The kernel reported no extra probe records for the sibling call or the copy with another inode. Disabled and post-removal runs returned 6 without matching events. The runner removed its probe definitions, private trace instance and both executables. [Fixture and reproduction](techniques/android-kernel-observation.md#android-tracefs-uprobes)

~~~{.evidence file="android-tracefs-uprobes"}
~~~

## Android kernel scheduling observation {#android-kernel-observation}

**Observed on an Android 15 API 35 ARM64 Google APIs emulator.** Kernel 6.6.30 with SELinux enforcing, SDK build tools 35.0.1 and JDK 21. The selected `sched` trace includes a context switch to the same main-thread identifier as the app's captured mark. The shown events are samples tied to the specific run. The app results remained stable before and after capture. No probe or custom eBPF program was loaded. [Chapter and reproduction](techniques/android-kernel-observation.md#example)

~~~{.evidence file="android-kernel-observation"}
~~~

## Android native signal stops {#android-ptrace-signals}

**Observed owned-child signal delivery and detach.** On Android 15 API 35 ARM64 Google APIs emulator build 12960925, Linux 6.6.30, SELinux enforcing and `u:r:shell:s0` as UID 2000, the plain child control took three signals. In the traced child the parent suppressed the first, delivered the second, and detached before the third. The tracee verified the matching handler counts and changed `TracerPid`. A fresh plain launch repeated the baseline and the device directory was removed. [Chapter and reproduction](techniques/android-ptrace-signals.md#example)

~~~{.evidence file="android-ptrace-signals"}
~~~

### Android app-domain owned-child signal tracing {#android-ptrace-apk}

**Observed on the Android 15 API 35 arm64 emulator.** The run used system image build 12960925, Linux 6.6.30, emulator 37.2.13.0, SDK build tools 35.0.1, NDK 29.0.14206865 and JDK 25.0.4. SELinux was enforcing. Both variants launched an identical native executable from the APK's installed directory. Its `untrusted_app` context and UID matched the launcher in each run. The first APK attempt stopped at the untraced baseline with zero handler calls. Follow-up runs measured a blocked `SIGUSR1` in the launched executable, explicitly unblocked it in each child and verified plain delivery, suppression, delivery after continuation and detach. Both APK installs were removed. The shell-domain regression also passed and cleaned up its executable. [Reproduction and controls](techniques/android-ptrace-signals.md#app-domain-control)

~~~{.evidence file="android-ptrace-apk"}
~~~

## iOS Swift dispatch {#ios-swift-dispatch}

**Observed simulator dispatch and compiler output.** Xcode 27.2, Apple Swift 6.4.2, Simulator SDK 27.2 and ARM64 iOS runtime 27.2 (24B8117). Both optimized and unoptimized cases preserved the direct, existential and generic control results. The checker correlates SIL in the linked replacement build with native calls and symbol addresses. The optimized generic specialization shares its native address with the direct control. Both replacement builds reached the replacement and previous implementation once each. A fresh baseline launch returned the original result for each optimization level. [Fixture chapter](techniques/ios-swift-dispatch.md#example)

~~~{.evidence file="ios-swift-dispatch"}
~~~

## iOS Objective-C class and block dispatch {#ios-object-dispatch}

**Observed receiver and method changes.** Apple Clang 21.0.0, Simulator SDK 27.2 and ARM64 iOS runtime 27.2 (24B8117). The class-change case affected a single object; the block-backed IMP affected two instances of its class while the other-class control returned its original result. Both cases restored the original behavior. [Fixture chapter](techniques/ios-object-dispatch.md#example)

~~~{.evidence file="ios-object-dispatch"}
~~~

## iOS Mach exception inventory and debugger stop {#ios-mach-exception-inventory}

**Observed inventory and a debugger stop.** Simulator SDK and ARM64 runtime 27.2 (24B8117), Xcode 27.2, Apple Clang 21.0.0 and LLDB 2103.0.34.407. Both ordinary runs returned zero valid task and thread breakpoint ports. In the attached launch the task returned one valid breakpoint port and the thread again returned zero. LLDB reported one hit at the controlled call with argument 3. Disabling the breakpoint let both calls and a local control complete with the baseline results. The transcript replaces host paths, the temporary binary name and local PID with placeholders. [Fixture chapter](techniques/ios-mach-exception-observation.md#example)

~~~{.evidence file="ios-mach-exception-inventory"}
~~~

## iOS signing and platform artifact controls {#ios-signing-artifacts}

**Observed offline** on macOS 27.2 (26B123) arm64 with Xcode 27.2 (27B52), Swift 6.4.2, XcodeGen 2.46.0 and both iOS SDKs at 27.2. An app and its embedded extension were built from the same sources for the device and simulator targets. The signer used ad hoc signatures on temporary artifacts. Changing one host claim changed the CDHash while leaving the observed host `Info.plist` and `__TEXT,__text` unchanged. Changing only the nested display-name field caused verification failures in both scopes. Restoring the exact original plist bytes recovered both checks. The transcript does not contain a provisioning decision or a device launch. [Chapter and reproduction](ios-device-boundaries.md#offline-signing-controls)

~~~{.evidence file="ios-signing-artifacts"}
~~~

## iOS Action extension lifecycle {#ios-app-extension}

**Observed in the iOS Simulator.** Xcode 27.2 (27B52), XcodeGen 2.46.0 and the arm64 iOS Simulator 27.2 SDK and runtime (24B8117). The embedded extension's metadata and ad hoc signature passed offline checks. The UI test verified a dismissal without selection, two replies with matching tokens and a PID different from the host, and a selected cancellation that returned to the activity sheet without completing the host operation. Both the app and test runner were removed after the run. [Fixture chapter and reproduction](techniques/ios-app-extension-points.md#example)

An earlier build using a generic activity item displayed the extension but failed the input assertion. The final build uses an explicit text item provider. A separate early test expected cancellation to finish the host's activity. Its assertion timed out while the host still showed its pending status. The recorded test verifies the sheet and host state independently.

~~~{.evidence file="ios-app-extension"}
~~~

## Windows message hooks {#windows-message-hooks}

**Observed PE imports and same-thread queue dispatch in Wine.** The two callbacks each saw one non-removing peek and one removal for the selected message. The removal notified callback 2 before callback 1. The fixture retrieved both message types and a subsequent private message after unhooking both callbacks. [Environment](#windows-compatibility) [Fixture chapter](techniques/windows-message-hook-chains.md#example)

~~~{.evidence file="windows-message-hooks"}
~~~

### Native Win32 queue and window callbacks {#windows-messages-native}

**Observed on Windows Server 2025 Datacenter x64.** The hosted VM ran build 26100 with runner image `20261129.326.1`, MSVC 19.52.37029, linker 14.52.37029.0 and Windows SDK 10.0.26100.0. One fixture observed a single posted message in the non-removing and removal phases, followed by successful unhook and ordinary retrieval. The other fixture checked the extracted Common Controls v6 manifest, delivered a private synchronous message to two owned windows, and measured the target's subclass registration, delegation and removal. The sibling and unrelated message controls kept their baseline values. Both processes exited successfully.

The transcript contains the environment, toolchain, manifest check and fixture output from December 10, 2026 UTC. [Native Actions job](https://github.com/everettjf/hook-book/actions/runs/48475625132/job/148910342430) · [Runner image](https://github.com/actions/runner-images/releases/tag/win25-vs2026%2F20261129.326) · [Reproduction](techniques/windows-window-subclass.md#native-reproduction)

~~~{.evidence file="windows-messages-native"}
~~~

## Android DEX loading and proxies {#android-class-loading}

**Observed loader identity and proxy dispatch.** API 35 ARM64 Google APIs emulator, ART APEX version code 350820300, JDK 21 and SDK build tools 35.0.1. Each test-only loader defined the same named class from a different artifact. The generated interface proxy called an explicit handler once; a subsequent direct call kept the provider's own result. [Fixture chapter](techniques/android-class-loading.md#example)

~~~{.evidence file="android-class-loading"}
~~~

## Windows hotpatch-ready layout {#windows-hotpatch-layout}

**Observed x86 and x64 PE artifacts.** Apple Clang 21.0.0 and Homebrew LLD and LLVM 23.1.2 built and inspected prepared and ordinary images on Darwin ARM64. The export location and first instruction of the short function changed in the prepared build. The arithmetic control kept its initial instruction. This command did not load or patch a Windows image. [Chapter and reproduction](techniques/windows-hotpatch-layout.md#example)

### Windows ARM64 hotpatch layout {#windows-arm64-hotpatch}

**Observed offline with Apple Clang 21.0.0, LLD 23.1.2 and LLVM object tools 23.1.2.** The appendix to the x86 and x64 transcript records ARM64 CodeView flags, the rejected size-less option, export RVAs and unchanged first instructions. With the same 16-byte linker setting, a shared input section only moves the two entries together. Splitting the sections also changes the gap between the functions. The runner checks the original x86 and x64 entry behavior across the same run. [ARM64 comparison](techniques/windows-hotpatch-layout.md#arm64-layout-controls)

~~~{.evidence file="windows-hotpatch-layout"}
~~~

## Windows vectored exceptions {#windows-veh}

**Observed x64 PE imports and vectored exception dispatch in Wine.** The observer count changed only in the registered phase. The original terminal handler completed all three raised exceptions. [Environment](#windows-compatibility) [Chapter and reproduction](techniques/windows-vectored-exceptions.md#example)

~~~{.evidence file="windows-veh"}
~~~

## Windows first-chance debug events {#windows-debug-events}

**Observed x64 debug events and callback ordering in Wine 11.0.** Two plain launches each returned from both raises with counts 1 and 2. The debug loop handled marker 1 and passed marker 2 to process dispatch. Both raises returned, and the child's cumulative callback counts were 0 and 1. The event loop observed a successful exit and no last-chance event for the test codes. The runner also checked the PE imports. [Compatibility environment](#windows-compatibility) · [Chapter and reproduction](techniques/windows-debug-events.md#example)

~~~{.evidence file="windows-debug-events"}
~~~

### Native Windows exception dispatch and recovery {#windows-exception-native}

**Observed on Windows Server 2025 Datacenter x64.** The GitHub-hosted VM ran build 26100 with runner image `20261207.335.1`, MSVC 19.52.37029 and Windows SDK 10.0.26100.0. The runner used an administrator token. The vectored handler fixture's observer ran once during registration, and all three raises reached the original terminal handler. In the debugger fixture, both test signals reached the debugger at first chance on the child's initial thread. The child returned from both raises after the debugger marked the first handled and passed the second to the process handler. It reported one callback and successful removal. The two untraced children each reported two callbacks. All children exited successfully. The last launch measures recovery in a fresh process.

The transcript contains the environment, compiler and fixture lines from the Actions job on December 10, 2026 UTC. It covers the owned child and the two software exceptions used in the fixture. [Native Actions job](https://github.com/everettjf/hook-book/actions/runs/48472570430/job/148900171961) · [Runner image](https://github.com/actions/runner-images/releases/tag/win25-vs2026%2F20261207.335) · [Reproduction](techniques/windows-debug-events.md#native-reproduction)

~~~{.evidence file="windows-exception-native"}
~~~

## Windows ETW collection {#windows-etw}

**Observed x64 PE imports and a collection failure under Wine 11.0.** The isolated fixture's provider, session controls and three writes returned success. The provider query remained false, no ETL file was present, and the consumer could not open a trace. A diagnostic follow-up records zero provider configuration notifications, a readable non-ETL control and filtered Wine stub messages. Fixed handles and error behavior match the pinned Wine source. The runner preserves exit status 7 from the reader failure. The three-marker receipt test did not run in Wine. [Compatibility environment](#windows-compatibility) · [Chapter and reproduction](techniques/windows-etw.md#example)

~~~{.evidence file="windows-etw"}
~~~

### Native Windows Server ETW delivery {#windows-etw-native}

**Observed in two x64 runs.** The GitHub-hosted Windows Server 2025 Datacenter VM ran build 26100 with runner image `20261129.326.1`, MSVC 19.52.37029 and Windows SDK 10.0.26100.0. The test process had an administrator token. Both launches registered the owned provider, attempted all three markers, received one enable and one disable notification, and stopped the session with zero reported events lost. The ETL consumer read only marker 2 in both launches. It closed the reader successfully, and each provider registration was released. The runner deleted each ETL after reading it and removed its temporary directory.

The transcript retains the fixture's output and the compiler and environment lines from the Actions job. Its timestamp is December 10, 2026 in UTC. [Actions job](https://github.com/everettjf/hook-book/actions/runs/48471869131/job/148897818804) · [Runner image](https://github.com/actions/runner-images/releases/tag/win25-vs2026%2F20261129.326) · [Reproduction](techniques/windows-etw.md#example)

~~~{.evidence file="windows-etw-native"}
~~~

## macOS app signpost collection {#macos-app-signposts}

**Observed on arm64 macOS 27.2 (26B123).** Apple Swift 6.4.2, macOS SDK 27.2 and Instruments 27.2 (27B52) without privilege elevation. One compiled program ran three times. All runs returned 6 and 10. The enabled run exported five raw events and two modeled intervals. All matching rows belonged to the launched process, and the interval IDs matched the raw begin and end pairs. The two other launches produced no matching rows. The transcript contains the checked output and selected fields from the raw export. [Fixture and reproduction](techniques/macos-app-signposts.md#example)

~~~{.evidence file="macos-app-signposts"}
~~~

## macOS event inventory and trace permission {#macos-event-observation}

**Observed inventory status and trace initialization failure.** The macOS 27.2 ARM64 host (26B123) and matching SDK returned success for a count-only Core Graphics event-tap query. DTrace probe listing in the same unprivileged session exited with a privilege error and emitted a SIP warning. No privilege or system policy changes were made. [Chapter and reproduction](techniques/macos-event-observation.md#example)

### macOS PID tap and AppKit dispatch controls {#macos-pid-event-controls}

**Observed tap state and in-app control delivery.** The follow-up used the same macOS host build, Xcode 27.2 (27B52), Apple Clang 21.0.0 and the macOS 27.2 SDK. The PID-scoped listen-only tap was created and queried as enabled. Both preflight checks returned false, and the tagged PID-directed mouse-move events produced zero matching tap callbacks and zero matching AppKit queue deliveries in the bounded calls. Direct AppKit queue posts were dequeued before, during and after the tap lifetime, and its separate local monitor ran only while installed. The fixture removed the monitor, disabled and invalidated the tap, and treated disable notifications separately from event callbacks. [Fixture and reproduction](techniques/macos-event-observation.md#pid-and-appkit-controls)

The transcript preserves the original inventory run followed by the separate dispatch experiment.

~~~{.evidence file="macos-event-observation"}
~~~

## Android build-time bytecode transformation {#android-static-dex}

**Observed artifact transformation and fresh APK execution.** The Android 15 API 35 ARM64 Google APIs emulator used system build 12960925 and ART APEX version code 350820300. JDK 25.0.4 built the transformer and compiled the app source to Java 8 class files. SDK build tools 35.0.1 emitted DEX and signed both owned APKs with one test key. The transcript includes class and DEX hashes, method disassembly, matching signer certificate digests, score and sibling values, and removal of the fixture. [Fixture chapter](techniques/android-static-dex.md#example)

~~~{.evidence file="android-static-dex"}
~~~

## Android ART live class redefinition {#android-art-redefinition}

**Observed on an Android 15 API 35 ARM64 Google APIs emulator.** The ART APEX reported version code 350820300. The saved transcript includes the system build, JDK, build tools, NDK and DEX hashes. A latch held a worker in the first method body during redefinition. Old and new calls returned different values, and reapplying the original DEX restored future calls. The fixture APK was absent from the emulator after the runner exited. [Chapter and reproduction](techniques/android-art-redefinition.md#example)

### Android ART compiler filter controls {#android-art-compiler-filters}

**Observed package compilation and attachment boundaries.** The follow-up used Android 15 build 12960925, the same ART APEX version code 350820300, emulator 37.2.13.0 and JDK 27.0.1.0.3. Both debuggable cases used effective `verify` and passed the redefinition and restoration checks. The non-debuggable APK used effective `speed`, contained the same primary DEX, and had three named compiled method bodies in the ODEX file. The app observed an executable mapping before the documented attachment API raised `SecurityException`, then called the baseline method again successfully. The runner verified package removal. It did not attribute a specific frame to machine code in any case. [Chapter and reproduction](techniques/android-art-redefinition.md#compiler-filter-controls)

The transcript includes the initial experiment followed by the separate compiler-filter controls.

~~~{.evidence file="android-art-redefinition"}
~~~

### Android ART instruction samples from AOT and JIT code {#android-art-aot-sampling}

**Observed on the Android 15 API 35 arm64 Google APIs emulator.** The system image was build 12960925 with ART APEX version code 350820300, emulator 37.2.13.0, SDK build tools 35.0.1, JDK 25.0.4 and the image's Simpleperf binary. ADB ran as UID 2000 with SELinux enforcing. Both launches used the same locally signed APK, which enabled shell profiling while keeping the app non-debuggable. The runner applied each compiler filter before launching a new process. It recorded `cpu-clock:u` samples and selected the worker by TID when generating the report. The named method had instruction samples in the app ODEX for `speed` and in the JIT app cache for `verify`. Both workers confirmed the expected result. The runner deleted its sampling file and removed the fixture package. [Reproduction](techniques/android-art-redefinition.md#sampled-compiled-execution)

~~~{.evidence file="android-art-aot"}
~~~
