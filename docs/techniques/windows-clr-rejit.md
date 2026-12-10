# Windows CLR profiling and ReJIT {#windows-clr-rejit}

ReJIT asks a running CLR to compile a new version of a managed method. A profiler can supply different intermediate language (IL) for that compilation. The active call path depends on which versions and callers the runtime is executing.

## Origin

**Documented.** Microsoft documents `ICorProfilerInfo4::RequestReJIT` and `ICorProfilerCallback4::GetReJITParameters` from .NET Framework 4.5. The newer `RequestReJITWithInliners` interface documents an explicit operation for reprocessing inliners. CoreCLR v8.0.0 supplies a pinned implementation record. Interface support and exact code-version behavior remain properties of the runtime being measured. [CLR-REJIT](../references.md#clr-rejit) · [CLR-REJIT-PARAMS](../references.md#clr-rejit-params) · [CLR-INLINERS](../references.md#clr-inliners) · [CLR-REJIT-SRC](../references.md#clr-rejit-src)

## Example

**Observed CoreCLR baseline.** A test assembly builds two scoring methods and calls both. Under .NET 10.0.12 on ARM64 macOS, the optimized caller contained one call instruction and reported one single-block inlinee. The call result was 13 for input 3. That result establishes a visible distinction between a surviving call and an inline copy for this configuration. No profiler was attached. [CLR-JIT-GUIDE](../references.md#clr-jit-guide) · [Experiment record](../experiments.md#clr-jit)

```sh
sh experiments/clr-jit-boundary/run.sh
```

**Planned ReJIT phase.** On Windows, use a test profiler to request a version that records method entry while preserving the return value. Correlate the compile result and version records with the surviving and inlined call paths.

## Mechanism

```text
Baseline  caller ------> runtime selects original native code
Request   profiler ----> module + method token ----> ReJIT compilation
Observed  caller ------> runtime selects the new native version
Control   active frame -> completes with the code already executing
```

The profiler must enable ReJIT as specified during initialization and use the supported profiler callbacks. Module identity and metadata token identify the requested method definition. The CLR controls compilation and code version selection. A request is distinct from completion, and completion is distinct from a particular caller selecting the compiled version. Record JIT state, tiered compilation, generics, and the exact runtime and profile when interpreting changes. [CLR-REJIT](../references.md#clr-rejit) · [CLR-REJIT-PARAMS](../references.md#clr-rejit-params)

Existing inlined code can preserve an older behavior without taking the separately compiled callee's entry. On a runtime implementing `RequestReJITWithInliners`, the operation extends the request to inliners. Profiling an app's startup, monitoring a runtime, and substituting IL are distinct actions. A loaded profiler can perform any subset of them. [CLR-INLINERS](../references.md#clr-inliners)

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

Tiering, diagnostic profilers, sanctioned hot reload, and optimized inline copies can also change what code is present or observed. Keep provenance, actual execution, and authorization separate. A timing difference has several possible causes and is an inadequate version marker by itself.

## Recovery and limits

`RequestRevert` returns per-method status values. Record these and verify future invocations. Microsoft's contract says a frame already executing finishes its current version. A clean process restart provides a separate original baseline. Record deployment and profiler ownership, and account for callbacks in progress during teardown. **Unverified ReJIT.** The CoreCLR JIT baseline has run. Windows CLR profiling, transformed method execution and an inliner replay remain open. Compare with [Android ART method interception](android-art-method.md). [CLR-REVERT](../references.md#clr-revert)
