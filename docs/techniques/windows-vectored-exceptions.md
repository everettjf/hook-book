# Windows vectored exception handlers {#windows-vectored-exceptions}

A vectored exception handler (VEH) is an in-process callback for exception dispatch. It can observe a matching exception and pass the decision onward. Its position is separate from an individual stack frame and from a debugger's first-chance notification.

## Origin

**Documented.** The Win32 registration API is listed for desktop clients from Windows XP and servers from Windows Server 2003. Matt Pietrek described the XP beta implementation in the September 2001 issue of MSDN Magazine. The article dates that documented Windows implementation and uses x86 examples. [WIN-VEH](../references.md#win-veh) · [WIN-VEH-ADD](../references.md#win-veh-add) · [WIN-VEH-2001](../references.md#win-veh-2001)

## Example

**Observed on Windows Server 2025 x64 and in Wine 11.0.** The fixture raises the same private continuable exception in three phases. It begins with only a terminal handler, adds an observer before that handler, and removes the observer for the final call. Both environments recorded cumulative observer counts of `0,1,1` and three terminal continuations. The final call confirms that the removed observer did not run and that the original handler still resumed execution. [Native evidence](../experiments.md#windows-exception-native) · [Wine evidence and PE import check](../experiments.md#windows-veh)

```sh
sh experiments/windows-veh/run.sh
```

The runner builds and inspects the PE with MinGW-w64 and runs the fixture under its supported Windows shells or an explicitly supplied Wine executable and dedicated prefix. [Run both native exception fixtures with MSVC](windows-debug-events.md#native-reproduction).

## Mechanism

```text
Exception -> debugger first chance, if present -> process dispatch
Baseline                                             |
                                             terminal handler
Observer phase                                       |
                                             observing handler
                                                 | continue search
                                                 v
                                             terminal handler
```

The documented API can place a callback at the front or end of the process handler order. The fixture's observer matches the private exception code and continues the search. The original terminal handler then resumes the continuable fixture event. If a debugger consumes a first-chance event, the process handler cannot observe that path. An event that reaches the process can also be consumed by an earlier vectored handler. A normal call that raises no exception never reaches this surface. Frame-based exception handling and the vectored continue handler API are distinct stages. [WIN-VEH](../references.md#win-veh) · [WIN-VEH-ADD](../references.md#win-veh-add) · [WIN-VEH-ABI](../references.md#win-veh-abi)

## Detection

```text
[Owned process] -> [Registration handle and fixture counter]
                                    |
                            compare event phases
                                    |
[Authorized debugger] -> [First-chance notification and disposition]
```

In-process telemetry can pair the registration handle with a callback counter and a terminal outcome. It trusts the expected executable and the code recording those results. A debugger can confirm the first-chance signal and its own disposition, with authorization to attach. It needs separate evidence for the later callback. Crash reporters and debugging tools legitimately register handlers. A callback that has never received a matching event can still be registered, and the image's imports alone establish capability. [WIN-VEH-ADD](../references.md#win-veh-add) · [WIN-DEBUG-EVENTS](../references.md#win-debug-events)

## ABI, lifetime and recovery

The callback uses the Windows callback ABI and receives an exception record and context. A handler can run during failure handling, so code that allocates memory or takes a lock poses reentrancy risks. The sample changes only counters, on one thread. The API documentation warns that unloading a DLL leaves its registered callback behind. Unregister before unloading it and account for callbacks already in flight. This fixture measures neither callback latency nor concurrent teardown. [WIN-VEH-ABI](../references.md#win-veh-abi) · [WIN-VEH-ADD](../references.md#win-veh-add)
