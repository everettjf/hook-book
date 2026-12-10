# macOS debugger breakpoints and exception observation {#macos-breakpoints}

A debugger breakpoint asks the debugging stack to stop when a selected location executes. The stop reason and frame can establish that control reached a point within the debugger's observation model. They do not by themselves establish a permanent change to a function's behavior.

## Origin

**Documented.** The LLDB tutorial distinguishes logical breakpoints from their resolved locations. Apple's pinned XNU header identifies the Mach breakpoint exception class. Those sources describe the debugger abstraction and a platform exception type. The header is a versioned implementation reference rather than a build match for the fixture. [LLDB-GUIDE](../references.md#lldb-guide) · [XNU-EXCEPTIONS](../references.md#xnu-exceptions)

## Example

**Observed on macOS 27.2 ARM64.** An authorized LLDB session launched the fixture and created a breakpoint by symbol. The first scoring call stopped at location 1.1 with argument 3. The debugger reported one hit. After disabling the breakpoint, the process resumed and returned the baseline output for both scoring calls and the local control. A new process without the debugger printed the same output. [Experiment record](../experiments.md#macos-breakpoint)

```sh
sh experiments/macos-breakpoint/run.sh
```

## Mechanism

```text
Baseline  owned caller ---> function ---> result
Observed  owned caller ---> resolved breakpoint ---> debugger stop
                                      |
                                    resume
                                      v
                                   function ---> result
```

A logical breakpoint can resolve to zero, one or several actual locations. Resolution changes as modules load, names are matched and debug information becomes available. Source breakpoints and function-name breakpoints need not designate the first instruction. The fixture's resolved location was reported inside the function. A software breakpoint typically relies on a trap instruction, while a hardware breakpoint can use processor facilities. Treat the chosen implementation, ABI, number of locations, and debugger view of memory as separate facts. The experiment did not read or classify the trapping instruction. [LLDB-GUIDE](../references.md#lldb-guide)

On macOS, permissions and signing influence debugging access. Similar terms on other platforms do not establish identical delivery. Windows exposes exceptions through its [debug-event stream](windows-debug-events.md). iOS needs the appropriate development-device, simulator and authorization context. An Android managed-debug event and a native debugger stop describe different layers. [WIN-DEBUG-EVENTS](../references.md#win-debug-events) · [iOS device boundaries](../ios-device-boundaries.md)

## Detection

```text
[Expected build, symbol and test input] ---> [Authorized debugger]
                                                    |
                                           stop reason and frame
                                                    v
                                            [Selected process]
```

Capture the process and thread, module and symbol identity, input, stop reason and hit count. The observer trusts symbolication and the debugger's platform access. A known later output confirms what happened after resuming. A pause can perturb timing, concurrent behavior and live-system timeouts. Conditional breakpoints, user stepping, legitimate debugger activity and exception handling can produce similar stop records. An inlined or unexecuted call may leave no stop even when a symbolic breakpoint appears configured.

## Lifecycle and limits

Disable or remove the test breakpoint and verify both a continued execution and a separately launched baseline. Do not infer restored code bytes from unchanged return values. The fixture leaves hardware breakpoints, and cross-platform exception policies outside its measured scope. A separate [Mach exception message fixture](macos-mach-exception-delivery.md) measures registration, receipt and continuation. Compare with [native entry detours](windows-entry-detour.md), which redirect rather than pause the selected path.
