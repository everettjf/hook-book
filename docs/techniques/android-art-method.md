# Android ART method interception {#android-art-method}

An ART method has a language-level identity and can execute through an interpreter or compiled code. A profiler can observe runtime events. A transformation can also change what future invocations execute. Both require precise identification of the app, class loader and runtime mode.

## Origin

**Documented.** Android documents ART TI from Android 8.0 onward. It exposes JVMTI to authorized native tooling and limits attachment to debuggable apps under the documented application path. The pinned Android Studio ART Tooling snapshot provides a specific implementation that transforms method bodies for entry and exit callbacks. AOSP's Android 15 tag has the runtime redefinition implementation. None of these sources establishes the earliest ART or Dalvik interception. [ART-TI](../references.md#art-ti) · [ART-STUDIO](../references.md#art-studio) · [ART-REDEFINE](../references.md#art-redefine)

## Example

**Observed on an Android 15 ARM64 emulator.** A locally signed fixture invoked `score(3)` before and after enabling documented method-entry events. The return value stayed at `6`. The selected invocation advanced the event counter once. Its sibling left the count unchanged, as did another selected invocation after disabling the event. A non-debuggable twin completed the baseline call and received a `SecurityException` when it tried to attach. [Experiment log](../experiments.md#android)

```sh
ANDROID_SERIAL=emulator-5580 sh experiments/android-art-method/run.sh
```

Set `ANDROID_HOME` and `JAVA_HOME` first and select a dedicated API 35 ARM64 emulator. This fixture preserves the method body and uses observations only. The transformation path in the mechanism diagram describes the sourced implementation family.

## Mechanism

```text
Before   call ---> runtime dispatch ---> original execution
After    call ---> runtime dispatch ---> transformed method
                                                   |
                                            existing body
                                                   v
                                               same result
Trace    authorized event observer <--- runtime event
```

Method-entry events and method-body transformation expose different evidence. A supported transformation changes the method version. The observation API supplies events under its capability and execution contract. These approaches differ from a private runtime-entry modification, which depends on internal layouts. A method name alone is insufficient: use declaring class, signature and defining loader, and account for obsolete method versions if a frame was already active during redefinition. ART source for the pinned tag tracks obsolete methods. [ART-TI](../references.md#art-ti) · [ART-REDEFINE](../references.md#art-redefine)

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

A debuggable app's approved observer can record invocation evidence and compare runtime-visible method state. It trusts the runtime, app build and agent. A profiler or test agent can generate similar events. A system-wide inventory of libraries cannot establish which method was reached. Managed instrumentation can miss alternative loaders, native JNI routes and modes where the expected event is absent.

## Permission, recovery and open results

The documented agent path is for a debuggable app and depends on filesystem and SELinux restrictions. Class loading, proxies, native JNI binding and deployment environments have separate boundaries. Private runtime internals, root environments, Dalvik and vendor builds require evidence specific to them. [ART-TI](../references.md#art-ti)

**Open.** Verify transformed and obsolete method versions separately. Event disablement recovered the observation baseline in this fixture. Recovery of transformed behavior, exception routes, JNI transitions, GC-sensitive lifetimes, concurrency and timing remain open. [Experiment log](../experiments.md#android)
