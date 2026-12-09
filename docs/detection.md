# Detection methodology {#detection}

A marker can identify an instrumentation tool. A state difference can establish a modified surface. A trace can establish execution through that surface. Authorization and intent require additional evidence. Record all five questions separately.

## Choose a baseline that survives loading

Match the exact artifact and architecture. Account for loader relocation, symbol fixups, expected runtime changes, and legitimate overrides. Compare a named image-relative location or runtime identity. Repeated measurements should state when observations were collected and whether the target actually executed between them.

| Evidence | Observer and access | Baseline | Confounder or blind spot |
| --- | --- | --- | --- |
| Entry bytes | Out-of-process debugger with process read access | Exact mapped image and expected patch policy | Debuggers and hotpatches can change bytes. An import change can leave entry bytes intact. |
| Resolved import slot | In-process loader-aware measurement or an authorized debugger | Exact calling image, symbol/provider and binding phase | A legitimate resolver or interposer can choose a different destination. Direct calls stay outside the slot. |
| Objective-C IMP | Runtime API in the process | Class, selector, implementation and phase | A category or approved swizzle can change the result. The process can influence the observer. |
| Managed path | Runtime events from an authorized agent | Exact app build, class loader, method and runtime mode | Profiling and redefinition alter execution conditions. The chosen event may have limited visibility. |
| Execution trace | An authorized debugger, trace provider or instrumented fixture | A known invocation, input, and expected path | Sampling and unavailable providers leave gaps. A modified path can remain idle. |

## Keep the trust boundary visible

```text
[Approved build and policy] ---> [Authorized external observer]
                                            |
                                      read or trace
                                            v
                               [Process and loaded state]
                                            |
                                   optional self-report
```

An observer living in the target process shares its trust boundary. An external observer still trusts the interface that supplies memory or events, the artifact baseline, and the mapping from the observed identity to the build. Kernel and hypervisor viewpoints trade semantic context for a different location of observation. An offline analyzer can establish artifact contents at capture time.

Device integrity, signing and attestation may establish environment or artifact properties according to their contracts. They do not prove whether a particular call traversed an interception point. A branch opcode, module name, or unexpected address also leaves authorization and intent unresolved.

## Interpret silence

Run a positive control, a negative control and a recovery check. A missing event is inconclusive until the fixture establishes call reachability, successful instrumentation, and the expected execution mode. Keep tool attribution, modification, path evidence, authorization, and malicious intent as independent fields in a report.
