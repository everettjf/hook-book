# Windows overview {#windows-overview}

Start with the boundary that the call actually crosses. The Windows chapters distinguish a loaded native instruction, a loader-managed import slot, a COM interface pointer, a window callback, a managed code version and an operating-system event. Each exposes different state.

## Follow a call across boundaries

Begin with the [entry detour](techniques/windows-entry-detour.md) to follow a call that reaches a native function entry. Compare its loaded instructions and original-call path with [PE binding](techniques/windows-pe-binding.md), where the caller's import slot and the provider's export address or forwarder are separate evidence. [Prepared hotpatch layout](techniques/windows-hotpatch-layout.md) compares x86 and x64 entry preparation with ARM64 code-section padding. All three require a separate runtime observation to establish an applied change.

Move to [COM](techniques/windows-com-dispatch.md) to ask which interface pointer the caller holds. Use [window subclassing](techniques/windows-window-subclass.md) and [thread message hooks](techniques/windows-message-hook-chains.md) to distinguish a message sent through one window procedure from a queue callback. For managed code, [CLR ReJIT](techniques/windows-clr-rejit.md) puts compiler-generated code versions and inlined copies in the baseline.

## Select evidence for the claim

[Vectored handlers](techniques/windows-vectored-exceptions.md) expose process exception dispatch. [First-chance debug events](techniques/windows-debug-events.md) show how the external debugger can decide whether dispatch reaches that callback. [ETW](techniques/windows-etw.md) measures arrival at a trace consumer. On Windows Server 2025, all three fixture writes succeeded and only the middle event reached the consumer. [Native evidence](experiments.md#windows-etw-native) At the kernel boundary, use [documented callback contracts](techniques/windows-kernel-callbacks.md) and [I/O filters](techniques/windows-io-filters.md) to identify which operation an authorized driver can observe or affect. The [historical chapter](techniques/historical-kernel-dispatch.md) records a separate class of integrity questions.

For a native case, record the exact PE image, architecture, compiler, OS build and policy before interpreting differences in bytes or pointers. For a CLR or driver case, also identify the runtime or WDK contract and the observer's access. The exception fixtures include a native Windows Server 2025 run with observer counts, debugger dispositions and recovery controls. Other fixtures have separate x64 Wine records. [Native exception evidence](experiments.md#windows-exception-native) The [experiment log](experiments.md#windows-compatibility) and [coverage matrix](coverage.md#research-gaps) identify native Windows tests still open.
