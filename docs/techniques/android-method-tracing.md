# Android Dalvik and ART method tracing {#android-method-tracing}

Android's method tracer records managed method transitions while an app runs a profiling session. A trace can distinguish a normal return from a frame removed by an exception. The record describes a runtime observation of the frame. It carries no replacement method body or native return instruction address.

## Origin

**Documented.** Android exposes app-initiated method tracing through `android.os.Debug`. The pinned Android 4.4.4 Dalvik sources show the native start and stop interface, interpreter tracing macros and buffered record writer. The Android 15 ART source has a separate implementation of method entry, return and unwind listeners. The tagged source trees date those implementations. They leave the earliest use of Android method tracing open. [ANDROID-DEBUG-METHOD-TRACE](../references.md#android-debug-method-trace) · [DALVIK-VMDEBUG-44](../references.md#dalvik-vmdebug-44) · [DALVIK-TRACE-ACTIONS-44](../references.md#dalvik-trace-actions-44) · [DALVIK-PROFILE-44](../references.md#dalvik-profile-44) · [ART-TRACE-15](../references.md#art-trace-15)

## Example

**Observed on Android 15 ARM64.** The fixture calls one method before recording and another after stopping. Between them it records an ordinary return and an exception crossing its throwing method's frame. An outer method catches the original exception and returns normally. An authorized shell uses `run-as` to retrieve the file from the owned debuggable app's private directory. [Experiment record](../experiments.md#android-method-tracing)

| Method | Independently checked result | Records on the main thread |
| --- | --- | --- |
| `beforeTrace` | Returned 6 | No matching record |
| `normalReturn` | Returned 6 | Entry, return |
| `exceptionalExit` | Threw the fixture exception seen by its caller | Entry, unwind |
| `catchFixtureException` | Caught the same object and returned true | Entry, return |
| `afterTrace` | Returned 6 | No matching record |

Use an owned API 35 ARM64 emulator. Set `ANDROID_HOME` and `JAVA_HOME` to the Android SDK and JDK. The runner compiles and signs a test APK, checks the recorded process ID against the fixture log and verifies removal of the package at the end.

```sh
ANDROID_SERIAL=emulator-5580 sh experiments/android-method-tracing/run.sh
```

## Mechanism

```text
Before:   caller --> normal method --> return
Recording: caller --> normal method --> return
                    |               |
                    entry           exit pair --> trace buffer
           caller --> throwing method --> caller's catch
                     |               |
                     entry           unwind --> trace buffer
```

In Dalvik 4.4.4, the interpreter macros test a per-thread interpreter submode before adding an entry, exit or unwind record to the VM's method-trace state. The file writer reserves a record through an atomic update to the shared buffer position. A record includes a thread ID, a method identity with the action in its low two bits, and clock deltas according to the chosen clock mode. The traced methods still execute their original bodies. This is a source observation for the pinned Dalvik version. [DALVIK-TRACE-ACTIONS-44](../references.md#dalvik-trace-actions-44) · [DALVIK-PROFILE-44](../references.md#dalvik-profile-44)

In the pinned Android 15 ART implementation, method listeners provide the events. The observed runtime wrote a version 3 nonstreaming file with a text method and thread dictionary followed by a binary `SLOW` header and 14-byte dual-clock records. The experiment reads the dictionary for the selected class and method signatures, masks out the action bits, and checks the sequence on the main thread. The numeric method words belong to this particular capture. ART also has other formats and a sampling mode with different evidence about discrete calls. [ART-TRACE-15](../references.md#art-trace-15) · [ANDROID-DEBUG-METHOD-TRACE](../references.md#android-debug-method-trace)

## Detection

```text
[Owned process: actual return or caught exception]
          |
          +--> [Runtime trace writer] --> [Private file] --> [Authorized reader]
                                           PID, format and record identity
```

An offline reader trusts collection provenance, the runtime and the association between the app log and trace file. Compare the build, process, named method signature and collection window to the known workload. The trace supports an entry and a particular way of leaving a method. Use the app's result or exception identity when the claim concerns what the caller received. A method label alone gives no authorization or intent information.

Ordinary profiling can produce the same events. Work before start or after stop can run successfully without appearing. Buffer exhaustion, runtime tracing support, format mismatch and a non-executed path also matter when interpreting silence. A no-overflow flag establishes the recorded buffer status. It cannot provide instruction-level coverage or show which version of an optimized frame executed. For per-thread callback subscriptions and captured normal return values, see [ART JVMTI method events](android-art-method.md#thread-scoped-entry-and-exit). For app-authored annotations sent to a system collector, see [Android app trace marks](android-app-trace.md).

## Lifecycle and limits

The fixture stops tracing in a `finally` block and only reads the file after the app reports completion. Tracing can change the workload and timing. The six matched events are a correctness observation, with no timing or throughput result. The fixture reader checks the exact fixed-width version 3 layout. Live Dalvik, alternate ART formats, sampling, JIT or AOT attribution, and concurrent workload coverage remain open.
