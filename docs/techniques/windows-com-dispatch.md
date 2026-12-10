# Windows COM interface dispatch {#windows-com-dispatch}

A COM caller invokes a method through an interface pointer. A wrapper that supplies its own interface pointer can observe calls made through that pointer and delegate them to the original object.

## Origin

**Documented.** Microsoft's COM reference describes interface pointers, method tables, and the rules of `IUnknown`. Those contracts establish dispatch, identity, and reference management. Apartment rules define when a call uses a proxy. The sources do not establish the first use of a COM wrapper for interception. [WIN-COM-IFACE](../references.md#win-com-iface) · [WIN-COM-QI](../references.md#win-com-qi) · [WIN-COM-APARTMENT](../references.md#win-com-apartment)

## Example

**Observed on Windows Server 2025 x64 and in Wine 11.0.** An x64 PE uses `CoInitializeEx` to establish a single-threaded apartment. Its own test code constructs a provider and a separate wrapper, each implementing `IScore` and `IStatus`. The wrapper retains the backing `IScore`. Wrapped and direct score calls both return `6`, but only the wrapped route increments the wrapper counter. The wrapper's status interface returns `13`. A wrapped call with a null result pointer preserves the provider's `E_POINTER` error.

The wrapper's two interfaces return the same canonical `IUnknown`. The provider returns a different identity. An unsupported interface query fails. After releasing the wrapper and its queried interfaces, the retained direct provider reference still returns `6`. Final release destroys the provider. The native and Wine runs recorded the same identity, call and release results. [Native evidence](../experiments.md#windows-dispatch-native) · [Wine evidence](../experiments.md#windows-com-dispatch) · [WIN-COINIT](../references.md#win-coinit)

```sh
sh experiments/windows-com-dispatch/run.sh
```

The runner builds with MinGW-w64. It can run in a supported Windows shell or under a supplied `BOOK_WINE` executable and dedicated `WINEPREFIX`. [Run the native MSVC fixture](windows-pe-binding.md#native-pe-forwarder).

## Mechanism

```text
Original   client ---> original interface pointer ---> method slot ---> implementation
Wrapped    client ---> wrapper interface pointer ----> wrapper method
                                                           |
                                                    retained interface
                                                           v
                                                    original method
Remote     client ---> proxy interface --------------> marshaled call
```

The interface pointer identifies a view of a particular object. Calls through this view follow its table of methods. One object can expose multiple interfaces with different interface pointers. Its own supported interfaces must agree on the canonical `IUnknown` identity. `QueryInterface` obtains a supported interface and returns a reference that the caller eventually releases. [WIN-COM-IFACE](../references.md#win-com-iface) · [WIN-COM-QI](../references.md#win-com-qi)

A wrapper declares its own identity and supported interfaces, then holds the backing reference. A supported aggregation design has controlling-`IUnknown` rules of its own. Returning arbitrary backing interface pointers from a wrapper may let clients take a direct route or break its intended object identity. Another mechanism can change a function-table entry in an existing implementation. This chapter's example uses a separate object and no such modification.

Calls spanning apartments can involve a proxy and marshaling. Respect the interface's calling convention, parameter layout, HRESULT and out-parameter semantics. Record the apartment model, CPU ABI, and whether the implementation is in-process. A proxy, an adjustment thunk, or a different IID can legitimately lead to a different destination. [WIN-COM-APARTMENT](../references.md#win-com-apartment)

## Detection

```text
[Approved component + interface identity + apartment]
                          |
                          v
[Authorized observer] ---> [Interface pointer and slot]
                                   |
                              exercised call
                                   v
                           [Wrapper and backing counters]
```

A cooperative observer records how it obtained the interface, the IID, and the expected object identity. A debugger with permission to observe the process can associate a known interface slot with an image or wrapper. Use the exact component build and apartment to interpret the address. A trace or counters establish that a particular call took that route. A pointer observed through one interface says little about other interfaces.

Legitimate marshaling, aggregation, component version changes and test decorators can explain pointer differences. Same-process observations share the target's trust boundary. An external observer still needs a trustworthy mapping from the observed object to its expected registration and build.

## Lifecycle and limits

Release through the interface contract, keep the backing reference valid while calls can execute, and prevent wrapper logic from recursively re-entering its own factory or interface. The wrapper should preserve error and out-parameter behavior and document its threading assumptions. This run uses one thread and direct in-process construction. It does not activate a registered COM class, modify a vtable, use a proxy, or enter another apartment. Registered activation, cross-apartment marshaling, aggregation and overhead remain open. Compare with [Objective-C implementation replacement](macos-objc-imp.md), which changes dispatch on a runtime method record.
