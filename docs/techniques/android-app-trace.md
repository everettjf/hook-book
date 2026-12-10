# Android app trace marks and the system trace boundary {#android-app-trace}

An Android trace mark annotates a specific execution interval. When the app is selected and capture is active, the trace can show that the marker ran. Its existence does not establish an unannotated path or a change to function dispatch.

## Origin

**Documented.** Perfetto's ATrace documentation distinguishes app annotations, Android system categories and collection through ftrace. Android's app tracing API predates Perfetto. Perfetto combines trace sources and buffers into an observation session. The fixture uses the Android ATrace command for the text artifact. The Perfetto docs describe how the same marker family appears as trace slices in a different capture front end. [PERFETTO-ATRACE](../references.md#perfetto-atrace) · [PERFETTO-SYSTEM](../references.md#perfetto-system)

## Example

**Observed on an Android 15 ARM64 emulator.** A private test app logs the result of a score call and a second control. The harness launches three fresh processes before, during and after an ATrace session scoped to the app. The app reports whether tracing is enabled. The selected run reports a begin marker under the corresponding process ID. All three runs returned 6 and 8 for the score and control. The capture log does not claim a measured duration. [Experiment record](../experiments.md#android-app-trace)

```sh
ANDROID_SERIAL=emulator-5580 sh experiments/android-app-trace/run.sh
```

Use a dedicated API 35 ARM64 emulator because the fixture starts and stops a system trace session.

## Mechanism

```text
Baseline  app call -----------------------> result
Traced    app call ---> annotated section -> result
                             |
                         app marker
                             v
                 Android trace capture ---> recorded event
```

Managed code uses `android.os.Trace` for annotations. The native API has corresponding tracing entry points. A capture configuration selects sources and eligible apps or categories. A begin record is evidence that the named mark was emitted and collected. To claim a timed interval, establish the matching end and sort within the correct clock and thread domain. Ordinary trace markers annotate work, while policy callbacks and interceptors can change execution. [PERFETTO-ATRACE](../references.md#perfetto-atrace)

Record the Android build, trace configuration, app identity, enabled status and capture timestamps. Access to extra kernel events depends on device policy, kernel support and the caller. A host or other process must have appropriate trace access. The fixture uses a debuggable APK and no root-specific privileges. Production and vendor devices can expose different data sources.

## Detection

```text
[Issued test action] ---> [App run log]
                                 |
                        process and timing
                                 v
[Configured collector] ---> [Trace marker and source]
```

A trusted collector can record a selected marker, given sufficient buffer and a valid observation interval. The app decides when to emit it. Correlating an independent test action and expected result helps separate a missed trace mark from a missed invocation. Unselected apps, capture timing, dropped packets or buffer overwrite, and clock or process re-use can produce gaps. Application requests, performance tooling, or debug builds can legitimately emit identical kinds of events.

To show a particular Binder transport path or ART method version, use evidence designed for that question. A trace marker can be one part of the correlation. [Binder dispatch](android-binder-boundary.md) · [ART method events](android-art-method.md)

## Lifecycle and limits

Stop the scope-limited session, confirm that independent test behavior persists, and verify tracing reports disabled again in the test app. The fixture removes its throwaway APK and uses only the selected marker as evidence. It does not measure overhead, arbitrary kernel probes, eBPF policy, handler changes, or event loss across Android builds.
