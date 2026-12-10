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

### Defining class, inherited lookup and super sends {#defining-class-controls}

**Observed on macOS 27.2 arm64.** `BookLeft`, its child and `BookRight` initially find the same `BookBase` record for `-score:`. Their own method lists have no entry for that selector. A fourth subclass defines its own implementation from the start. The runner repeats the baseline sends before making a change. It verifies that `BookLeft`'s `scoreViaSuper:` contains a call to `objc_msgSendSuper2` and invokes that control on the child of `BookLeft`.

| Phase | Base | Left | Left child | Right | Explicit override | Left child via `super` |
| --- | --- | --- | --- | --- | --- | --- |
| Baseline | 6 | 6 | 6 | 6 | 43 | 6 |
| Replace inherited record found through Left | 7 | 7 | 7 | 7 | 43 | 7 |
| Add a local override to Left | 7 | 8 | 8 | 7 | 43 | 7 |
| Restore the base IMP | 6 | 8 | 8 | 6 | 43 | 6 |
| Set the added Left record to the original base IMP | 6 | 6 | 6 | 6 | 43 | 6 |

The previously saved IMP also returned 6 while both replacements were active, without advancing either wrapper counter. The last phase restores the result. A class-local method record still exists on `BookLeft`, and its child still resolves through that record. Each runner invocation starts a fresh process with the original class layout. [Experiment record](../experiments.md#macos)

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

A lookup with `class_getInstanceMethod` includes superclasses. Listing the class's own methods with `class_copyMethodList` identifies where a record is defined. Calling `class_addMethod` on a class with an inherited selector can add a new record on that class. A `super` send preserves the receiver and starts method lookup above the class containing the send. In the fixture the send is defined in `BookLeft`, so it begins in `BookBase` even with a `BookLeftChild` receiver. [APPLE-OBJC-GET-INSTANCE-METHOD](../references.md#apple-objc-get-instance-method) · [APPLE-OBJC-COPY-METHOD-LIST](../references.md#apple-objc-copy-method-list) · [APPLE-OBJC-ADD-METHOD](../references.md#apple-objc-add-method)

The pinned objc4 source contains cache handling for method mutation and addition. The repeated-send fixture checks visible results across those changes, with no private cache inspection. Methods on a class object involve metaclass dispatch. Direct Swift dispatch and forwarding are separate routes. Use runtime APIs and language-level typing, especially for authenticated pointers on applicable ABI variants. [APPLE-OBJC4](../references.md#apple-objc4) · [APPLE-PAC](../references.md#apple-pac)

## Detection

```text
[Fixture-owned expected class, selector and IMP]
                         |
                         v
[Same-process runtime query] ---> [Current method record]
                         |
                  call and counters
```

The fixture can compare the current IMP against its baseline, record the method’s defining class, and check counters for a known invocation. An IMP-only snapshot can report equal destinations after restoration while a subclass-local record still changes how future replacements propagate. This separates a changed binding from evidence of execution. The observer trusts the test process and its runtime API. App instrumentation, an approved swizzle, or a category load can look similar. A snapshot misses a temporary change between observations and says little about direct native calls.

## Lifecycle and comparison

Install and restore only the fixture's own record. Check that it still points to the wrapper before restoring so the test does not overwrite an intervening change. The fixture serializes everything in one thread. A production design must own the lifetime of the replacement and the captured destination, manage concurrent invocations, and define ordering when components share a selector. No concurrent, PAC-specific, exception, or timing measurements were made. Unlike [native entry detours](windows-entry-detour.md), this case changes dispatch metadata rather than the function body.
