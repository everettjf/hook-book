# Android ART class redefinition and active frames {#android-art-redefinition}

ART class redefinition can change the body that a future invocation executes while an already active frame completes the previous body. A useful experiment controls both invocation times and checks that the class still has the same identity.

## Origin

**Documented.** Android provides ART TI from Android 8.0 and accepts single-class DEX data for class redefinition through JVMTI. The versioned Java SE 21 JVMTI specification describes active frames continuing the original method version while new invocations use the new one. The pinned Android 15 source separately shows ART's obsolete-method handling. This establishes a tooling interface, a specification record and an implementation snapshot. It leaves earlier Dalvik practices open. [ART-TI](../references.md#art-ti) · [ART-REDEFINE](../references.md#art-redefine) · [JVMTI-21-REDEFINE](../references.md#jvmti-21-redefine)

## Example

**Observed on a Google APIs Android 15 ARM64 emulator.** The debuggable app defines and owns `Score`. A worker enters `Score.active(3)` and waits on a latch inside that body. The main thread redefines the same class from a prebuilt DEX asset, checks a new call, then releases the worker. The old call returns `6`, a later call to the same method returns `7`, and a sibling method returns its expected unchanged value of `13` during the replacement check. Applying the original DEX restores both changed call paths to `6`. The transcript identifies the ART APEX, emulator build and both DEX artifacts. [Evidence and tool versions](../experiments.md#android-art-redefinition)

```sh
ANDROID_SERIAL=emulator-5580 sh experiments/android-art-redefinition/run.sh
```

Use an owned API 35 ARM64 emulator and set `ANDROID_HOME` and `JAVA_HOME`. The agent requests the redefinition capability. For this experiment both DEX definitions preserve the class's method shapes and contain only the fixture class.

### Compiler filter and attachment controls {#compiler-filter-controls}

Use `BOOK_ART_FILTERS=1` with the same command to compare the requested filter, the effective filter reported by ART Service, the presence of an executable mapping of the app's ODEX file before agent attachment, and the result of the attachment and method calls.

| APK | Requested filter | Effective filter | Executable app ODEX mapping | Runtime result |
| --- | --- | --- | --- | --- |
| Debuggable | `verify` | `verify` | Absent | Redefinition and recovery succeeded |
| Debuggable | `speed` | `verify` | Absent | Redefinition and recovery succeeded |
| Non-debuggable | `speed` | `speed` | Present | Attachment raised `SecurityException`. The baseline call still returned `6` |

Each case starts a fresh process. The APKs carried byte-identical primary DEX. In the non-debuggable control, the emulator's `oatdump` reported nonzero code sizes for `Score.active`, `Score.sibling` and `Score.value`. The test establishes that the named compiled bodies existed and that the app mapped the file with execute permissions. It leaves instruction-level attribution of the control calls open. [Experiment transcript](../experiments.md#android-art-compiler-filters)

AOSP describes `verify` as verification without AOT compilation and `speed` as broad AOT compilation. The pinned Android 15 ART Service source applies a safe-mode compiler filter to debuggable packages, including shell-initiated compilation. The observed `speed` request yielding an effective `verify` filter matches that policy. In either `verify` run, the absence of an executable app ODEX leaves interpreter and JIT execution as distinct possibilities. [ART-CONFIG](../references.md#art-config) · [ART-SERVICE](../references.md#art-service) · [ART-DEXOPTER-15](../references.md#art-dexopter-15) · [ART-JIT](../references.md#art-jit)

### Sampled AOT and JIT execution {#sampled-compiled-execution}

**Observed on Android 15 API 35 arm64.** A separate non-debuggable APK opted in to shell profiling. The runner installed it once, applied the two effective compiler filters in succession and started a fresh process for each. The same named worker repeatedly invoked a known method through reflection and checked its result. Simpleperf collected user-space instruction samples for the worker TID. The report grouped the sampled instruction addresses by mapped image and symbol. [ANDROID-PROFILEABLE](../references.md#android-profileable) · [ANDROID-SIMPLEPERF-15](../references.md#android-simpleperf-15) · [Experiment transcript](../experiments.md#android-art-aot-sampling)

| Effective compiler filter | Sampled method | Mapping containing the sampled instructions |
| --- | --- | --- |
| `speed` | `SampleActivity.sampleScore` | App `base.odex`, AOT code |
| `verify` | `SampleActivity.sampleScore` | `[JIT app cache]`, JIT code |

~~~text
Same signed APK -> effective speed  -> fresh worker -> sample PC in app ODEX
Same signed APK -> effective verify -> fresh worker -> sample PC in JIT cache
~~~

The samples establish that the named method executed in each mapping during its respective recording window. The sampling and class redefinition fixtures run separately. The execution mode of the held frame in the original experiment remains open.

~~~sh
ANDROID_SERIAL="$EMULATOR_SERIAL" sh experiments/android-art-aot/run.sh
~~~

Use a dedicated API 35 arm64 emulator, the SDK tools and a JDK with Java 8 cross-compilation support. The measured observer used the ordinary ADB shell and the app's manifest opt-in.

## Mechanism

```text
Before    invocation ----> Score supplied by the app loader ----> v1
Boundary                           redefine same Class
After     new invocation -> Score supplied by the app loader ----> v2
          held frame -------------------------------------------> v1
Recovery  new invocation -> Score supplied by the app loader ----> v1
```

The runtime applies a new definition to a selected `Class` instance. The changed body runs on subsequent calls. The worker preserves the original behavior because its frame was already active. In this experiment the main thread can select the original behavior again by redefining with the saved original DEX. The runtime event callback studied in the [ART method entry chapter](android-art-method.md) observes a call without replacing its body. A [second defining loader](android-class-loading.md) creates a different class identity even when the binary name is identical. A [build-time transformation](android-static-dex.md) supplies different code through a different APK on first load. [ART-TI](../references.md#art-ti) · [ART-REDEFINE](../references.md#art-redefine)

## Detection

```text
[Trusted APK, DEX hashes and loader identity]
                         |
                    owned fixture
                         |
[Tooling agent] -> [Redefinition result and synchronized calls]
                         |
                  [v1/v2 outcomes]
```

An authorized in-process agent can report the operation result. The fixture independently verifies typed call results at known points in the transition. It trusts the runtime, tooling and test harness. An offline APK checker can establish the original DEX baseline but has no view of an active frame. Android Studio hot reload, debugging and test instrumentation can produce related version changes. A name-only probe can target a different class loader. An unchanged result can reflect equivalent behavior or an invocation that took another path. To claim AOT or JIT execution for a particular call, correlate that call with actual runtime code or a runtime record that identifies the compiled method version. Package compilation status and an executable mapping do not provide that correlation. [ART-TI](../references.md#art-ti) · [ART-STUDIO](../references.md#art-studio)

## Permission, stability and recovery

The supported app route depends on debuggability, agent loading permissions and requested capabilities. The experiment verifies restoration for new calls in one process, then removes the fixture package. It holds one old frame throughout one version change. Whether the held frame in the redefinition experiment ran through the interpreter or compiled code remains open. The latency of redefinition, exception unwinding across versions, compiled callers, failure with incompatible schema and coverage on physical or vendor devices remain open. [ART-TI](../references.md#art-ti) · [ART-CONFIG](../references.md#art-config)
