# macOS Mach exception message delivery {#macos-mach-exception-delivery}

A thread-level Mach exception action can deliver a selected exception to a message receiver. Registering the action, receiving a message and successfully resuming the trapped thread are three observable checkpoints.

## Origin

The pinned XNU thread interface declares the mask, port, behavior and thread-state flavor used to register or query an action. The pinned Mach Interface Generator (MIG) definition describes the state-carrying exception message and reply. The pinned kernel source shows exception triage and delivery for that implementation revision. The fixture used the MIG definition shipped in its macOS SDK. The source snapshot explains the interface and routing design without establishing the runtime build's exact implementation or the date of the mechanism's introduction. [XNU-THREAD-PORTS](../references.md#xnu-thread-ports) · [XNU-MACH-EXC](../references.md#xnu-mach-exc) · [XNU-EXCEPTION-ROUTING](../references.md#xnu-exception-routing)

## Example

**Observed on macOS 27.2 ARM64.** The native command-line fixture has one assembly function with two named entry points. The ordinary entry adds four to its input and returns. The test entry executes a deliberate breakpoint instruction immediately before that same addition. With no exception action the runner calls only the ordinary entry and observes `7` for input `3`.

A receiver thread waits on the new port. Before exercising the breakpoint, the runner confirms that the selected thread has exactly the configured action. An ordinary call then returns `13` with zero received messages. The test entry triggers one `EXC_BREAKPOINT` message carrying `ARM_THREAD_STATE64` and the expected program counter. The receiver replies with the program counter moved to the ordinary entry, where input `3` again produces `7`. After clearing the action and releasing the rights, the same thread reports zero valid breakpoint ports and returns `7` through the ordinary entry. [Raw environment and output](../experiments.md#macos-mach-exception-delivery)

```sh
sh experiments/apple-mach-exception-delivery/run.sh
```

Use an ARM64 Mac with the macOS SDK, compiler and MIG tool selected by Xcode. The fixture configures its own thread without attaching a debugger or acquiring another process's task port. The example was built for arm64 with optimization disabled. A separately built [iOS simulator run](ios-mach-exception-observation.md#direct-message-delivery) used the same host and recorded a distinct target and runtime. Physical iOS and arm64e state handling remain open. [iOS device conditions](../ios-device-boundaries.md)

## Mechanism

```text
Ordinary call -> addition -> return
                     ^
                     |
Owned trap -> thread exception action -> receiver -> state reply
                     trapped thread waits                 |
                     +------------------------------------+
```

The fixture registers only `EXC_MASK_BREAKPOINT` for the calling thread. It uses `EXCEPTION_STATE` with `MACH_EXCEPTION_CODES` and requests the ARM64 general-purpose thread state. The receiver and the trapping thread are distinct so the receiver can reply while the caller waits. The message includes an exception class, code and state flavor. The receiver checks the endpoint, class, state size and exact trap address before moving the program counter to the fixed, adjacent continuation. It leaves the input register and the rest of the copied state intact. The experiment does not write executable memory. [XNU-MACH-EXC](../references.md#xnu-mach-exc) · [XNU-THREAD-PORTS](../references.md#xnu-thread-ports)

In the pinned routing source the kernel can also consult task and host actions, depending on delivery outcomes. This experiment measures successful delivery to one thread action. It does not exercise fallback or rejection, multiple trapping threads, inherited actions, or receiver failure. Generalizing the continuation across architectures or binaries requires separate ABI and instruction evidence. [XNU-EXCEPTION-ROUTING](../references.md#xnu-exception-routing)

## Detection

```text
[Thread action inventory]      [Private message receiver]      [Owned caller]
 mask, port and flavor ------> exception and trapped PC ----> output after reply
 self-query trust              same-process receiver trust     same fixture
```

The inventory identifies the configured action for the requested scope and mask. The receiver shows actual delivery of the expected exception and program counter. The matching return after the reply confirms that the fixture reached the continuation. The observer in this lab is part of the measured process. For independent evidence, use an authorized observer with access appropriate to the target and record which facts it saw directly. A port name is local to a Mach port namespace and does not establish an owner's identity across processes.

The idle call is a negative control for confusing a registered action with a delivered message. Routine debuggers and crash handlers can register actions. A registration can remain idle, serve a different exception class, or exist at another scope. A debugger frame is evidence of a stop, while a receiver transcript gives evidence about a selected message. Neither observation supplies authorization or intent on its own. Compare [the LLDB stop](macos-breakpoints.md#detection) and [iOS simulator inventory](ios-mach-exception-observation.md#detection).

## Lifecycle and limits

The receiver handles one request. The fixture refuses an existing valid thread action, so clearing its own action restores the initial no-valid-port condition. It does not replace or restore a pre-existing handler. It releases the rights returned by queries and the rights it allocated. A ten-second process alarm bounds a stalled lab. No timing, failure recovery for production code, or simultaneous exception handling was measured.
