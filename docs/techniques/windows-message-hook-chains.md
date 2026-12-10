# Windows thread message hook chains {#windows-message-hook-chains}

A Win32 message hook observes a stage of message processing for a selected thread and hook type. A queue-retrieval hook and a subclass callback on a particular window use different dispatch points.

## Origin

**Documented.** Microsoft describes install, chaining, and removal through `SetWindowsHookEx`, `CallNextHookEx` and `UnhookWindowsHookEx`. The `GetMsgProc` reference defines the callback contract for `WH_GETMESSAGE`. The documentation provides current scope and API constraints. It is not a record of the earliest Win32 hook implementation. [WIN-HOOK-SET](../references.md#win-hook-set) · [WIN-HOOK-GETMSG](../references.md#win-hook-getmsg) · [WIN-HOOK-REMOVE](../references.md#win-hook-remove)

## Example

**Observed in Wine.** The x64 fixture posts a private message to its own thread queue. The Windows test installs two same-thread `WH_GETMESSAGE` callbacks, forwards their notifications down the chain, retrieves the private message and an independent control, and then removes both callbacks. The static executable imports match those operations. On Wine 11.0, both hooks observed the selected retrieval once and reported successful removal. The unrelated message was retrieved, and the private message could still be retrieved after cleanup. Windows callback and cleanup behavior remain to be measured. [Experiment record](../experiments.md#windows-message-hooks)

```sh
sh experiments/windows-message-hooks/run.sh
```

The runner cross-builds and inspects the fixture using MinGW-w64. A compatible Windows shell or an explicitly supplied Wine executable and dedicated prefix can run the executable. This example has no global hook.

## Mechanism

```text
Baseline   owned thread queue ---> GetMessage / PeekMessage ---> retrieved message
Observed   owned thread queue ---> hook chain ----------------> retrieved message
                                         |
                               observer A and observer B
```

The system invokes the callback at a hook-type-specific point. For `WH_GETMESSAGE`, that is retrieval by the message APIs. A message can be peeked without being removed. A detector must distinguish those phases before interpreting multiple callbacks as multiple actions. Calls through `CallNextHookEx` preserve the chain contract. Negative callback codes have forwarding requirements. [WIN-HOOK-GETMSG](../references.md#win-hook-getmsg)

A hook for the current process's own thread can have its callback in the executable. Scope, hook type, process architecture, desktop boundaries and messaging policy affect broader use. The API can deliver different events on different threads depending on supported hook type and context. Treat those conditions individually and avoid mapping a thread-scoped fixture to global coverage. A direct window message and the corresponding window procedure need not traverse this queue-retrieval stage. [WIN-HOOK-SET](../references.md#win-hook-set) · [Window subclass callbacks](windows-window-subclass.md)

## Detection

```text
[Known thread ID, queued marker and retrieval phase]
                          |
                          v
[Cooperative fixture] ---> [Retrieval result and per-callback counters]
```

The fixture observer can pair successful registration with a known message and a callback counter. It can separately verify that retrieval still works after removal. An authorized debugger can corroborate the chain for a selected process and thread. The observer trusts the thread, retrieval API and callback ownership. Legitimate diagnostics and accessibility software can also install hooks. A window receiving a message does not establish that a particular queue hook processed it.

## Lifecycle and limits

Remove registrations through their returned handles. Microsoft documents that another thread may still be executing a callback after removal returns in some cases. Keep callback data alive as required until outstanding work completes. The fixture is intentionally same-thread and only checks its own chain. Windows versions, app models, cross-thread routes and runtime timing remain open. [WIN-HOOK-REMOVE](../references.md#win-hook-remove)
