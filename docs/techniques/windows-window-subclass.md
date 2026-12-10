# Windows window subclass callbacks {#windows-window-subclass}

A window subclass callback participates in message dispatch for a specific window handle. Its coverage follows that window and message path. A second instance of the same window class can continue to use its ordinary procedure.

## Origin

**Documented.** Microsoft's window-procedure and Common Controls documentation distinguishes instance and class changes and describes the helper chain built around `SetWindowSubclass`, `DefSubclassProc`, and `RemoveWindowSubclass`. The documentation establishes two API models. It does not date the earliest implementation of window subclassing. [WIN-WNDPROC](../references.md#win-wndproc) · [WIN-SUBCLASS](../references.md#win-subclass)

## Example

**Observed on Windows Server 2025 x64 and in Wine 11.0.** The fixture creates two owned message-only windows of one class. Its callback observes a private `WM_APP` message, delegates through the subclass chain, and adds one to the returned result. It forwards an unrelated control message unchanged. Static inspection found imports for registration, lookup, removal, onward dispatch, and sending a window message. The first Wine run, with no application manifest, stopped at `GetWindowSubclass`. Microsoft documents a Common Controls v6 manifest requirement for this API. After embedding that dependency, the Wine run returned 6 before registration, 7 for the selected window, 6 for its sibling, 13 for the control, and 6 after removal. The base callback counted four calls and the subclass counted one. The native MSVC binary carried the same v6 manifest dependency and reproduced all return values and counts. [Native evidence](../experiments.md#windows-messages-native) · [Wine evidence](../experiments.md#windows-subclass)

```sh
sh experiments/windows-window-subclass/run.sh
```

The runner uses an x64 MinGW-w64 toolchain to build the fixture and inspect it. In a matching MinGW, MSYS or Cygwin shell on Windows, it also runs the owned executable.

### Native reproduction {#native-reproduction}

Run the queue and window fixtures from PowerShell on x64 Windows with MSVC and the Windows SDK. The runner extracts the subclass fixture's embedded manifest and checks its Common Controls v6 dependency before executing the program.

~~~powershell
./experiments/windows-messages-native/run.ps1
~~~

## Mechanism

```text
Before   one window ---> original procedure
With     that window -> subclass callback -> DefSubclassProc -> next / original
Sibling  other HWND ------------------------------------------> original
```

The helper API identifies a registration for an `HWND` by the procedure and a pointer-sized subclass ID. It supplies the registration's reference data to the callback. `DefSubclassProc` continues the helper chain. The older instance procedure API instead pairs `SetWindowLongPtr` with an original procedure forwarded through `CallWindowProc`. Code must keep these contracts distinct. [WIN-WNDPROC](../references.md#win-wndproc) · [WIN-SUBCLASS](../references.md#win-subclass)

The supported helper path is restricted to the relevant thread. A callback has the documented calling convention and pointer-width arguments, even when a fixture sends only small integer values. The message's ownership and return semantics matter. A send may be synchronous and can induce reentrancy. The example counts and delegates only the test's own private message. [WIN-SUBCLASS-REMOVE](../references.md#win-subclass-remove)

## Detection

```text
[Expected HWND, procedure, ID and thread] ---> [Owning process query]
                                                    |
[Issued test message] ------------------------------+--> [Callback and original counters]
```

`GetWindowSubclass` is a query for a known callback and ID. Its return value is evidence for that registration in the owning context. It does not enumerate arbitrary callbacks. Verify execution with a known message and independent callback and original-procedure counters. A debugger with appropriate read or trace access can corroborate that route for an identified test window. [WIN-SUBCLASS-GET](../references.md#win-subclass-get)

GUI libraries and accessibility-related components can legitimately supply message observers. A handle may be reused after destruction. Event logs from a different message delivery path, such as another window or a thread-level hook, do not establish that this subclass fired. Neither the callback's presence nor a changed result establishes authorization.

## Lifecycle and limits

Remove the known registration through its owning thread before retiring the callback data. The helper provides no callback reference counting. Confirm removal in the same fixture and issue another private message. An overlapping message or destroyed window needs its own lifetime policy. The checked PE imports establish build-time linkage. Message nesting, concurrent teardown and other native ComCtl32 versions remain open. Compare with [COM interface dispatch](windows-com-dispatch.md), whose observer follows an interface pointer.
