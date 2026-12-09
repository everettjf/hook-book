# macOS Objective-C implementation replacement {#macos-objc-imp}

The Objective-C runtime can associate a method record on a class with a different implementation pointer, called an IMP. Message dispatch through that record then selects the replacement. A caller that already saved an IMP can continue to call it directly.

## Origin

**Documented.** Apple's public Objective-C runtime exposes `method_setImplementation`. The objc4-928.3 snapshot shows the method update and corresponding cache handling. It establishes behavior for that source revision. The exact first use or appearance of this style of swizzling remains open. [APPLE-OBJC](../references.md#apple-objc) · [APPLE-OBJC4](../references.md#apple-objc4)

## Example

The fixture owns a class named `BookCounter` with the method `-score:`. Its original implementation doubles the integer. A single-threaded test installs a typed wrapper through the runtime API, calls the original through a saved IMP, and adds one to the result. A sibling selector checks that the change is local to the chosen record.

```sh
sh experiments/macos-objc-imp/run.sh
```

**Observed.** The ARM64 macOS run returned `6` before replacement, `7` through the wrapper, `6` through the saved IMP, and `6` after restoration. A sibling method stayed at `13`. Exact build information and counters are in the [experiment log](../experiments.md#macos).

## Mechanism

```text
Before   message ---> class + selector lookup ---> original IMP
After    message ---> class + selector lookup ---> wrapper IMP
                                                     |
                                              typed saved IMP
                                                     v
                                                 original IMP
Control  direct invocation of saved IMP --------> original IMP
```

The API changes a method record. It leaves the original function body in place. A callable IMP needs the correct signature, including receiver and selector, argument types, return convention, and object ownership where applicable. Sending the same message from the wrapper could select the wrapper again. The fixture calls the saved implementation with its own exact scalar signature.

Check the defining class. Looking up an inherited method can return its superclass record. Mutating it can affect sibling classes that also use the inherited implementation. A subclass override or direct IMP call changes coverage. Methods on a class object involve metaclass dispatch. Direct Swift dispatch and forwarding are separate routes. Use runtime APIs and language-level typing, especially under pointer authentication on applicable ABI variants. The local run is limited to arm64 and a single thread. [APPLE-OBJC](../references.md#apple-objc) · [APPLE-OBJC4](../references.md#apple-objc4) · [APPLE-PAC](../references.md#apple-pac)

## Detection

```text
[Fixture-owned expected class, selector and IMP]
                         |
                         v
[Same-process runtime query] ---> [Current method record]
                         |
                  call and counters
```

The fixture can compare the current IMP against its baseline and check counters for a known invocation. This separates a changed binding from evidence of execution. The observer trusts the test process and its runtime API. App instrumentation, an approved swizzle, or a category load can look similar. A snapshot misses a temporary change between observations and says little about direct native calls.

## Lifecycle and comparison

Install and restore only the fixture's own record. Check that it still points to the wrapper before restoring so the test does not overwrite an intervening change. The fixture serializes everything in one thread. A production design must own the lifetime of the replacement and the captured destination, manage concurrent invocations, and define ordering when components share a selector. No concurrent, PAC-specific, exception, or timing measurements were made. Unlike [native entry detours](windows-entry-detour.md), this case changes dispatch metadata rather than the function body.
