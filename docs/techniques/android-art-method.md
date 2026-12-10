# Android ART method interception {#android-art-method}

An ART method has a language-level identity and can execute through an interpreter or compiled code. A profiler can observe runtime events. A transformation can also change what future invocations execute. Both require precise identification of the app, class loader and runtime mode.

## Origin

**Documented.** Android documents ART TI from Android 8.0 onward. It exposes JVMTI to authorized native tooling and limits attachment to debuggable apps under the documented application path. The pinned Android Studio ART Tooling snapshot provides a specific implementation that transforms method bodies for entry and exit callbacks. AOSP's Android 15 tag has the runtime redefinition implementation. None of these sources establishes the earliest ART or Dalvik interception. [ART-TI](../references.md#art-ti) · [ART-STUDIO](../references.md#art-studio) · [ART-REDEFINE](../references.md#art-redefine)

## Example

**Observed on an Android 15 ARM64 emulator.** A locally signed fixture invoked `score(3)` before and after enabling documented method-entry events. The return value stayed at `6`. The selected invocation advanced the event counter once. Its sibling left the count unchanged, as did another selected invocation after disabling the event. A non-debuggable twin completed the baseline call and received a `SecurityException` when it tried to attach. [Experiment log](../experiments.md#android)

```sh
ANDROID_SERIAL=emulator-5580 sh experiments/android-art-method/run.sh
```

Set `ANDROID_HOME` and point `JAVA_HOME` to a JDK with `include/jvmti.h`. The recorded run uses JDK 21 and a dedicated API 35 ARM64 emulator. This fixture preserves the method body and uses observations only. The transformation path in the mechanism diagram describes the sourced implementation family.

### Thread-scoped entry and exit {#thread-scoped-entry-and-exit}

After the global entry check, the agent disables the global subscription. It then enables both entry and exit for the activity thread. The runtime subscription selects a thread. The callbacks separately filter on the exact `jmethodID` for `score(int)`. The Java caller verifies normal results and checks that it catches the same exception object thrown by the fixture method.

| Call | Caller outcome | New entry | New normal exit | New exceptional exit |
| --- | --- | --- | --- | --- |
| Activity thread, `score(3)` | Returned 6 | 1 | 1 | 0 |
| Activity thread, `score(-1)` | Caught the original exception | 1 | 0 | 1 |
| Worker thread, `score(3)` | Returned 6 | 0 | 0 | 0 |
| Activity thread after disablement, one call of each kind | Returned 6 and caught the original exception | 0 | 0 | 0 |

**Observed on the same Android 15 ARM64 build.** The agent read the normal return as a JNI integer and recorded the exceptional pop flag separately. The runner verified package removal after testing both debuggable and non-debuggable builds. [Experiment record](../experiments.md#android)

## Mechanism

```text
Before   call ---> runtime dispatch ---> original execution
After    call ---> runtime dispatch ---> transformed method
                                                   |
                                            existing body
                                                   v
                                               same result
Trace    method entry --> original body --> return or unwind
                 |                               |
                 +-----> authorized observer <---+
```

Method-entry events and method-body transformation expose different evidence. A supported transformation changes the method version. The observation API supplies events under its capability and execution contract. These approaches differ from a private runtime-entry modification, which depends on internal layouts. A method name alone is insufficient: use declaring class, signature and defining loader, and account for obsolete method versions if a frame was already active during redefinition. ART source for the pinned tag tracks obsolete methods. [ART-TI](../references.md#art-ti) · [ART-REDEFINE](../references.md#art-redefine)

JVMTI uses separate capabilities and event switches for method entry and exit. Global and per-thread enablement are additive. A global subscription can therefore still deliver an event on a thread that lacks its own subscription. A normal exit supplies the method's return value. An exceptional exit sets `was_popped_by_exception`, and the return-value field is undefined in that case. The pinned ART implementation delivers the exceptional event through a separate unwind path. It preserves the pending exception across a callback that leaves no replacement exception. The fixture's callback only updates counters. [JVMTI-21-METHOD-EXIT](../references.md#jvmti-21-method-exit) · [JVMTI-21-EVENT-MODE](../references.md#jvmti-21-event-mode) · [ART-JVMTI-EVENTS-15](../references.md#art-jvmti-events-15)

**Inference.** Inlining can remove a separate native call boundary. The dispatch path and state transition matter more than the source-level name. AOT, JIT, interpreter execution and runtime deoptimization can yield different observations. Event enablement itself can influence execution. Record the Android release, ART module/build, ABI, package flags, runtime capability results and compilation state before comparing. [ART-CONFIG](../references.md#art-config)

## Detection

```text
[Known APK + loader identity + controlled input]
                         |
                         v
[Authorized tooling] ---> [Runtime events and method version]
                                         |
                                  observed path
```

A debuggable app's approved observer can record invocation evidence and compare runtime-visible method state. It trusts the runtime, app build and agent. A profiler or test agent can generate similar events. A system-wide inventory of libraries cannot establish which method was reached. Managed instrumentation can miss alternative loaders and paths outside the selected method and thread. Under recursion or concurrent use, counts alone cannot pair an entry and exit. Keep the thread and call nesting or independent correlation in the trace. In this fixture each observed call finishes before its assertions run, and the worker executes while the activity thread waits.

## Permission, recovery and open results

The documented agent path is for a debuggable app and depends on filesystem and SELinux restrictions. Class loading, proxies, native JNI binding and deployment environments have separate boundaries. Private runtime internals, root environments and vendor builds require evidence specific to them. The [Dalvik and ART method tracing chapter](android-method-tracing.md) compares the older profiling implementation with a trace from the measured ART runtime. See the [historical XposedBridge and Zygisk comparison](../deployment-boundaries.md#android-implementation-families). [ART-TI](../references.md#art-ti)

Event disablement recovered the observation baseline. The JVMTI specification warns that entry and exit callbacks can affect performance. This fixture observes two controlled threads and measures no overhead. Exceptions caught inside the method, JNI transitions, GC-sensitive lifetimes, concurrency across several active callers and attribution to compiled code remain open. A [separate redefinition experiment](android-art-redefinition.md) measures an active obsolete frame and restored calls. [JVMTI-21-METHOD-EXIT](../references.md#jvmti-21-method-exit) [Experiment log](../experiments.md#android)
