# Windows first-chance debug events {#windows-debug-events}

An external debugger can receive a Windows exception before the process's own handlers. The debugger's continuation decision determines whether that exception proceeds to process-side handling. A debug event, a handler call and a resumed thread are distinct observations.

## Origin

Microsoft documents first-chance and last-chance exception notifications, the `DEBUG_EVENT` record and the status passed to `ContinueDebugEvent`. The vectored exception documentation places process-side callbacks after the debugger's first chance and before stack unwinding. These sources establish the interface and ordering. They leave the original introduction of the broader mechanism outside this chapter's historical scope. [WIN-DEBUG-EXCEPTIONS](../references.md#win-debug-exceptions) · [WIN-DEBUG-CONTINUE](../references.md#win-debug-continue) · [WIN-VEH](../references.md#win-veh)

## Example

**Observed on Windows Server 2025 x64 and in Wine 11.0.** The parent runs three new instances of the same owned executable. Each child registers a callback that accepts only the lab's continuable software exception, emits the same exception code with markers 1 and 2, and prints the cumulative callback count after each `RaiseException` returns.

| Launch | Continued marker 1 | Continued marker 2 | Child callback counts |
| --- | --- | --- | --- |
| Plain baseline | Process handler | Process handler | 1, 2 |
| Debug child | Debugger marks handled | Debugger passes to process handler | 0, 1 |
| Plain recovery | Process handler | Process handler | 1, 2 |

The debug loop received two first-chance records for the child's initial thread. The selected markers distinguish them from the separate startup breakpoint. The child resumed after both raises, removed its handler, and exited cleanly. The debugger observed no last-chance event for either marker. A new plain child reproduced the baseline. The native Windows and Wine runs recorded the same selected callback counts and continuation outcomes. [Native evidence](../experiments.md#windows-exception-native) · [Wine evidence](../experiments.md#windows-debug-events)

```sh
sh experiments/windows-debug-events/run.sh
```

Use an x64 MinGW-w64 toolchain. The runner executes the PE in a Windows shell or under an explicitly selected Wine environment. On other hosts it checks the PE imports only. The program starts its own debuggee with `DEBUG_ONLY_THIS_PROCESS` and leaves external attach permissions and protected processes outside the experiment.

### Native reproduction {#native-reproduction}

Use PowerShell and the MSVC x64 tools on Windows. The script builds both fixtures in a temporary directory. It checks the observer counts and the full sequence of debugger and child outputs, including the fresh baseline launch after the debug session. The measured runner used an administrator token. Launch under a restricted token remains open.

~~~powershell
./experiments/windows-exception-native/run.ps1
~~~

## Mechanism

```text
Plain  RaiseException -> process callback -> return to caller

Debug  RaiseException -> first-chance debug event -> debugger continues
                                          |
          DBG_CONTINUE -------------------+--> return to caller
          DBG_EXCEPTION_NOT_HANDLED -------+--> process callback -> return to caller
```

`WaitForDebugEvent` supplies the process, thread and copied exception record. A debugger uses `ContinueDebugEvent` on that event. `DBG_CONTINUE` marks the exception handled. `DBG_EXCEPTION_NOT_HANDLED` at first chance lets process-side exception handling proceed. If the process cannot handle an exception and the debugger subsequently declines at last chance, Windows can terminate the debuggee. The fixture exercises only handled continuable exceptions and leaves that last-chance path open. [WIN-DEBUG-EVENTS](../references.md#win-debug-events) · [WIN-DEBUG-EXCEPTIONS](../references.md#win-debug-exceptions) · [WIN-DEBUG-CONTINUE](../references.md#win-debug-continue)

The program checks the event's process, the selected exception code and marker, the initial thread and the order of the test events. The process-side callback separately checks the code and marker and resumes the owned test call when the event reaches it. The parent continues the exit event, waits for the child to finish and checks its result. It closes the documented event file handles and its own process and thread handles. It bounds waiting and can terminate its own stalled fixture. [WIN-DEBUG-EVENTS](../references.md#win-debug-events)

## Detection

```text
[Child process]             [External debugger]           [Reviewed evidence]
 known raises and returns -> process, thread and code -> join by marker and launch
 separate callback count     recorded disposition         validate both outcomes
```

A debugger with rights over the child can show receipt and its selected disposition. A cooperative child can show callback execution and continuation. Neither observation alone proves both. Start with a known exception and a plain launch. Match the exception code, payload, thread and launch before attributing an absent callback to the disposition. A callback can also be absent when its registration failed or the expected call never happened.

Normal debugging tools routinely handle breakpoints and may change which process-side handlers see other exceptions. A first-chance event or a missing callback does not establish code modification, unauthorized activity or intent. Compare the [process-side handler experiment](windows-vectored-exceptions.md), the [macOS debugger stop](macos-breakpoints.md) and the [Apple Mach exception message experiment](macos-mach-exception-delivery.md). Their observers sit at different boundaries.

## Lifecycle and limits

The fixture starts and exits a new process for each phase. Its recovery baseline measures a fresh launch after the debug session. Attach and detach on a running process, WOW64 exception context, protected targets, scheduler effects, and timing under a native Windows debugger require separate observations.
