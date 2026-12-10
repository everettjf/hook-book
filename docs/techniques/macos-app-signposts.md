# macOS app signposts and trace correlation {#macos-app-signposts}

An app can emit signposts at chosen points in its own code. An external collector can recover those events, and Instruments can pair begin and end records to display intervals. The records describe the boundaries chosen by the app.

## Origin

**Documented.** Apple's Darwin Runtime team presented the OSLog signpost interface and Instruments integration at WWDC 2018. The modern Swift `OSSignposter` API is documented from macOS 12 and iOS 15. The presentation dates public documentation of the original interface. The Swift declaration dates availability of the API used in the example. [APPLE-SIGNPOST-WWDC18](../references.md#apple-signpost-wwdc18) · [APPLE-OSSIGNPOSTER](../references.md#apple-ossignposter)

## Example

**Observed on arm64 macOS 27.2.** An owned command-line fixture computes two results, 6 and 10. In the enabled run it deliberately opens two intervals named `Book work` before closing either one. The first interval has a checkpoint. Each interval uses its own ID, so the first-closed interval can pair with the first-opened interval even when another interval with the same name is still open.

| Fresh launch | Program values | Matching raw events | Matching modeled intervals |
| --- | --- | --- | --- |
| Baseline | 6 and 10 | 0 | 0 |
| Signposts enabled by fixture flag | 6 and 10 | 5 | 2 |
| Baseline restored | 6 and 10 | 0 | 0 |

The runner compiles the fixture once and uses the Instruments Logging template to launch and record it in each phase. It checks program output and process exit separately from the exported raw signposts and interval table. It resolves XML references and compares each matched row's process to the target PID recorded in the trace. [Environment and transcript](../experiments.md#macos-app-signposts)

```sh
sh experiments/macos-app-signposts/run.sh
```

Use a macOS session with Xcode and permission to launch the fixture under Instruments. The recorded run ran without privilege elevation and the command targeted the fixture process.

## Mechanism

```text
Baseline    caller --> score(3), score(5) --> results
Annotated   caller --> score(3), score(5) --> same results
                 | begin, checkpoint, end |
                 v                        v
              unified logging --> Instruments raw rows --> modeled intervals
```

The app controls where each annotation is emitted. `beginInterval` returns state for one matching `endInterval` call. The signpost ID distinguishes overlapping intervals with the same name, subsystem, category and scope. A checkpoint emitted with the same ID remains a point event in the raw trace. The fixture has no change to the callee's binding, entry or implementation. An unannotated caller still reaches the ordinary computation. [APPLE-OSSIGNPOSTER](../references.md#apple-ossignposter) · [APPLE-SIGNPOST-RECORDING](../references.md#apple-signpost-recording)

Keep one interval state per operation and close each interval once, including on error paths. Overlap can occur on one thread, as in the fixture. Cross-thread execution and cancellation introduce separate lifetime requirements for the code that retains and closes the interval state. The two exported tables describe observations at different stages. A raw begin row establishes receipt of the begin marker. A modeled interval also depends on the matching end marker and the collector's pairing logic.

## Detection

```text
[Owned program] ---- emits markers ----> [System collection boundary]
       |                                            |
       +--- independent result               [Instruments recording]
                                                    |
                                            [Export and PID check]
```

The out-of-process observer trusts Instruments, the trace's process identity and the export. The producer controls marker names, IDs and placement. Compare with the exact app build, known inputs, collection configuration and an independent outcome from the same invocation. A matching record establishes collection of an app-authored annotation. A complete pair establishes the collected annotation boundaries. Proving a call took another destination requires separate dispatch evidence.

The same instrumentation is routine in performance diagnostics. A marker can be absent because the code path has no annotation, collection excluded the process or time window, or a begin or end failed to reach the collector. A signpost name alone carries no authorization or intent information. Compare with [Android app trace marks](android-app-trace.md), [Windows ETW collection](windows-etw.md) and [Quartz and DTrace](macos-event-observation.md).

## Lifecycle and limits

The process-local flag changes emission on the next launch. The fixture does not leave a provider or filter installed, and the runner removes the temporary binary and traces. Each run had the same return values. The experiment measures interval pairing and capture, with no claim about overhead, durable logging, behavior on other SDKs or actual iOS collection.
