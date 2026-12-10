# iOS Mach exception observation and debugger boundaries {#ios-mach-exception-observation}

A Mach exception registration describes which endpoint can receive a selected exception class. A debugger stop supplies a separate observation about one execution. An arm64 iOS Simulator fixture can correlate both while keeping the application and debugger under the same test owner.

## Origin

**Documented.** The pinned XNU task and thread interfaces describe exception-port queries. The exception types identify the breakpoint mask. A separate XNU implementation snapshot shows how ordinary thread exceptions can reach thread, task and host exception handlers. It describes the routing design for that source revision. Physical iOS debugging has its own authorization rules, including signing and applicable Developer Mode requirements. [XNU-TASK-PORTS](../references.md#xnu-task-ports) · [XNU-THREAD-PORTS](../references.md#xnu-thread-ports) · [XNU-EXCEPTIONS](../references.md#xnu-exceptions) · [XNU-EXCEPTION-ROUTING](../references.md#xnu-exception-routing) · [APPLE-DEV-MODE](../references.md#apple-dev-mode)

## Example

**Observed on an ARM64 iOS 27.2 simulator.** In the ordinary launch, the task query returned one entry with zero valid breakpoint ports and the current thread returned no entries. A second launch started suspended so that LLDB could attach to the fixture before it ran. In that launch the task query returned one valid breakpoint port, while the current thread again returned no entries.

The debugger reported a stop in the test function with argument `3` and recorded one hit. The fixture's two calls and separate local control ended with the expected outputs `7`, `9` and `13` after the breakpoint was disabled and execution resumed. A fresh launch without LLDB matched the first launch's queries and outputs. [Experiment record](../experiments.md#ios-mach-exception-inventory)

```sh
BOOK_SIMULATOR_ID="$SIMULATOR_ID" sh experiments/ios-mach-exception-inventory/run.sh
```

Set `SIMULATOR_ID` to a booted arm64 iOS simulator. LLDB attaches only to the executable that the test runner starts.

### Direct message delivery {#direct-message-delivery}

A separate ARM64 simulator-target executable registered a receiver for its own thread and ran without LLDB. An ordinary call returned `13` after registration with zero received messages. The deliberate breakpoint delivered one `EXC_BREAKPOINT` carrying the expected program counter and `ARM_THREAD_STATE64`. A state reply let the thread continue to the ordinary code and return `7`. Clearing the registration restored the zero-valid-port baseline. [Environment and transcript](../experiments.md#macos-mach-exception-delivery)

```sh
BOOK_SIMULATOR_ID="$SIMULATOR_ID" sh experiments/apple-mach-exception-delivery/run.sh
```

The runner generates the message server from the macOS SDK's MIG definition and compiles the resulting server and fixture with the iOS Simulator SDK. It records the binary's simulator platform and the selected runtime. This experiment measures a thread-level action in a simulator process on the recorded macOS host. It leaves signed physical-device delivery and arm64e state policy open.

## Mechanism

```text
Inventory   Baseline task query -> no valid breakpoint port
            Attached task query -> one valid breakpoint port

Execution   initial SIGSTOP -> continue -> named function breakpoint
                                         -> disable -> continue -> normal outputs
```

A query selects exception classes by mask and returns information about the requested scope. An entry can exist without a valid port right. The fixture compares counts and releases the returned rights rather than using a local port name to infer ownership. The task-level count changed for the debug launch even though the thread-level count stayed the same.

In the pinned implementation, ordinary exception triage can consult thread, then task, then host actions, depending on availability and delivery results. The LLDB experiment does not trace the kernel's internal selection or decode the Mach messages. The separate receiver experiment decodes only its own thread-level request. The earlier suspension stop is visible as `SIGSTOP` and is separate from the selected function's breakpoint. [XNU-EXCEPTION-ROUTING](../references.md#xnu-exception-routing) · [Debugger workflow](macos-breakpoints.md) · [Native macOS message delivery](macos-mach-exception-delivery.md)

## Detection

```text
[Exact launch environment and scope] ---> [Own-task or authorized observer]
                                                      |
                                   [Mask, entries, valid rights] + [separate stop evidence]
```

A self-query can confirm that the requested mask returned a particular configured state. The process and runtime supplying that view are part of the trust boundary. An authorized debugger or system diagnostic can provide independent observations according to its access. Use the same process, thread, exception class, launch context and time when comparing. A routine crash reporter or debug launcher can legitimately account for an exception registration.

The attach-run comparison correlates a task registration with an independent controlled stop. To observe a particular message directly, the second fixture records its private receiver, the expected trap location and a successful continuation. Those results concern its own test action, while the LLDB receiver remains outside that observation. A registered endpoint can remain idle for the entire run. Normal crash reporting and development sessions can produce a registration. Scope, mask, authorization and stop reason all matter when evaluating an unfamiliar process.

## Lifecycle and limits

The application releases returned send rights and its thread right. LLDB disables the breakpoint before continuing the process to completion. A separate launch establishes a clean baseline again. The LLDB experiment does not inventory the same process after debugger detachment, time the stop, inspect alternative masks or exercise competing handlers. The receiver fixture clears its own thread action and releases its local port rights. A physical development device needs its own authorized app, delivery evidence and recovery observation. [iOS device boundaries](../ios-device-boundaries.md)
