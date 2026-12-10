# Windows CLR profiling and ReJIT {#windows-clr-rejit}

ReJIT asks a running CLR to compile a new version of a managed method. A profiler can supply different intermediate language (IL) for that compilation. The active call path depends on which versions and callers the runtime is executing.

## Origin

**Documented.** Microsoft documents `ICorProfilerInfo4::RequestReJIT` and `ICorProfilerCallback4::GetReJITParameters` from .NET Framework 4.5. The newer `RequestReJITWithInliners` interface documents an explicit operation for reprocessing inliners. CoreCLR v8.0.0 supplies a pinned implementation record. Interface support and exact code-version behavior remain properties of the runtime being measured. [CLR-REJIT](../references.md#clr-rejit) · [CLR-REJIT-PARAMS](../references.md#clr-rejit-params) · [CLR-INLINERS](../references.md#clr-inliners) · [CLR-REJIT-SRC](../references.md#clr-rejit-src)

## Example

**Observed CoreCLR baseline.** A test assembly builds two scoring methods and calls both. Under .NET 10.0.12 on ARM64 macOS, the optimized caller contained one call instruction and reported one single-block inlinee. The call result was 13 for input 3. That result establishes a visible distinction between a surviving call and an inline copy for this configuration. No profiler was attached. [CLR-JIT-GUIDE](../references.md#clr-jit-guide) · [Experiment record](../experiments.md#clr-jit)

```sh
sh experiments/clr-jit-boundary/run.sh
```

**Source-reviewed ReJIT fixture.** The .NET 10.0.0 upstream test warms three paths in its own process: one eligible for direct inlining, one with a delegate call, and one with a nested inline chain. Its profiler supplies a replacement string literal in the IL. The test checks for three target markers after the recompile and zero target markers after the revert. The preserved calls to the output helper make each phase visible. [CLR-REJIT-PROFILEE](../references.md#clr-rejit-profilee) · [CLR-REJIT-PROFILER](../references.md#clr-rejit-profiler)

Each inliner can carry its own marker. The pinned test requests recompilation that includes inliners, then asks to revert only the target. Its assertion after revert looks only for the target marker. An upstream report records caller markers that persisted on Windows after the target marker disappeared. A complete recovery check would test each affected caller against its own baseline. The report supplies a configuration-specific counterexample to treating target recovery as graph-wide recovery. [CLR-REJIT-PROFILEE](../references.md#clr-rejit-profilee) · [CLR-REJIT-REVERT-REPORT](../references.md#clr-rejit-revert-report)

**Observed recompile and target-only revert.** The pinned test ran on x64 Windows Server 2025 with CoreCLR 10.0.16 and on ARM64 macOS with CoreCLR 10.0.12. Each of the three paths emitted the original target diagnostic before the request, the transformed target diagnostic after recompile, and the original target diagnostic after revert. The direct and nested caller markers persisted. The delegate path kept its original caller banner. Both profiler-free runs exercised the method and emitted only original diagnostics. [Experiment record](../experiments.md#clr-rejit-versioning)

## Mechanism

```text
Before                caller original ----> target original
                           or
                      caller with inline copy of the original target

ReJIT with inliners  caller recompiled --> target recompiled
                                   \-----> caller marker

Target-only revert   caller recompiled --> target original
                                   \-----> caller marker still visible
```

The profiler must enable ReJIT as specified during initialization and use the supported profiler callbacks. Module identity and metadata token identify the requested method definition. The CLR controls compilation and code version selection. A request is distinct from completion, and completion is distinct from a particular caller selecting the compiled version. Record JIT state, tiered compilation, generics, and the exact runtime and profile when interpreting changes. [CLR-REJIT](../references.md#clr-rejit) · [CLR-REJIT-PARAMS](../references.md#clr-rejit-params)

Existing inlined code can preserve an older behavior without taking the separately compiled callee's entry. On a runtime implementing `RequestReJITWithInliners`, the operation extends the request to inliners. Profiling an app's startup, monitoring a runtime, and substituting IL are distinct actions. A loaded profiler can perform any subset of them. [CLR-INLINERS](../references.md#clr-inliners)

### Runtime and deployment boundaries

A native profiler must match the target process architecture and implement the callback interfaces used by the running CLR. .NET Framework 4.5 documents the original ReJIT interfaces. The pinned CoreCLR example queries `ICorProfilerInfo10` for the inliner-aware variant. Verify the available interface on the actual host and distinguish startup profiling from attach support. CoreCLR can admit a configured profiler on startup through a library path, with registry-based lookup also available on Windows. The diagnostics switch gates supported profiler, debugger, and EventPipe facilities. Record the profiler identity, diagnostics policy, runtime build, and process architecture together. [CLR-REJIT](../references.md#clr-rejit) · [CLR-INLINERS](../references.md#clr-inliners) · [CLR-PROFILING-CONFIG](../references.md#clr-profiling-config)

The `RequestReJIT` contract advises scheduling the request on a profiler-created thread because the operation can suspend the runtime and trigger garbage collection. Treat request acknowledgement, per-method errors, successful native code generation, and entry into that code as separate observations. For a rewritten body, preserve the intended IL stack behavior, exception regions, and metadata scope. Work in a callback or added method body can introduce reentrancy and latency. This chapter reports no latency measurements. [CLR-REJIT](../references.md#clr-rejit) · [CLR-REJIT-PROFILER](../references.md#clr-rejit-profiler)

## Detection

```text
[Approved module and tokens + CLR configuration]
                           |
                           v
[Authorized runtime observer] ---> [Compile and code version records]
                                              |
                                   [Known invocation marker]
```

An approved profiler or debugger can record code-version events and correlate them with a fixture. The observer trusts the runtime's records and the loaded module identity. A caller trace or in-method marker helps establish that one invocation entered the observed version. A management inventory of profiler settings describes intended configuration. It cannot prove a call reached an instrumented method.

An out-of-process Windows collector with permission to consume the target's runtime events can record method-load events using the JIT keyword. Where the event version carries `ReJITID`, keep it with the process, runtime instance, method and module identities, and code range. This inventory can correlate a sampled native instruction pointer with a reported code version if both records cover the same lifetime. It depends on the runtime emitting the events, complete collection, and matching the reported range at sampling time. A method load is code-generation evidence. An unsampled invocation, an unobserved inlined body, and the operator's authorization remain outside that evidence. [CLR-METHOD-EVENTS](../references.md#clr-method-events) · [ETW collection](windows-etw.md)

Tiering, diagnostic profilers, sanctioned hot reload, and optimized inline copies can also change what code is present or observed. Keep provenance, actual execution, and authorization separate. A timing difference has several possible causes and is an inadequate version marker by itself.

## Recovery and limits

`RequestRevert` returns per-method status values. Record these and verify future invocations. Microsoft's contract says a frame already executing finishes its current version. A clean process restart provides a separate original baseline. Record deployment and profiler ownership, and account for callbacks in progress during teardown. The upstream fixture passes no per-method status buffer to its revert call. The result therefore establishes recovery for the observed target calls only. A follow-up should record each status, observe concurrent active frames, and explicitly revert the affected callers before checking them again. This run uses a startup profiler with tiering disabled and applies to the recorded runtime and environment. Compare with [Android ART method interception](android-art-method.md). [CLR-REVERT](../references.md#clr-revert)
