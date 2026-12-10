# iOS Objective-C class changes and block-backed IMPs {#ios-object-dispatch}

Changing the class recorded for one Objective-C object can change which implementation its messages reach. Replacing an implementation on a class method record with a block-backed IMP can affect multiple instances using that record. The two changes have different scopes.

## Origin

**Documented.** Apple's Objective-C runtime describes `object_setClass`, `imp_implementationWithBlock` and `imp_removeBlock`. The open-source objc4-928.3 runtime offers one pinned implementation reference, and Apple's Blocks ABI specifies block representation and capture conventions. The experiment below was built with a newer SDK. [APPLE-OBJECT-CLASS](../references.md#apple-object-class) · [APPLE-IMP-BLOCK](../references.md#apple-imp-block) · [APPLE-IMP-REMOVE](../references.md#apple-imp-remove) · [APPLE-OBJC4](../references.md#apple-objc4) · [CLANG-BLOCKS](../references.md#clang-blocks)

## Example

**Observed on an ARM64 iOS 27.2 simulator.** A fixture changes a test object to a test-owned subclass that adds no instance storage. It returns 7, while a sibling of the original class returns 6. Restoring the first object's class restores 6. In the second case, two instances of a separate class both return 8 through a block-backed IMP. A different class still returns 6. The fixture restores the original implementation and releases the block binding. [Experiment record](../experiments.md#ios-object-dispatch)

```sh
BOOK_SIMULATOR_ID=<booted-simulator-id> sh experiments/ios-object-dispatch/run.sh
```

## Mechanism

```text
Class change   one object ---> new class lookup ---> subclass override ---> original via super
Block method   two objects --> shared class record ---> block-backed IMP
Control        other class ---> ordinary method implementation
```

An object class change alters the class used to resolve messages. The fixture uses a deliberate, compatible subclass and checks the outcome through the public runtime. An equal instance size is only one condition. Equal sizes alone cannot establish compatible ivars, object lifetimes, memory management, or runtime invariants. A subclass override can call its superclass implementation directly through `super`. [APPLE-OBJECT-CLASS](../references.md#apple-object-class)

A block-backed IMP adapts a block with a receiver and the method's remaining arguments. The block signature omits the implicit selector that a C IMP receives. The replacement in the fixture uses an exact scalar signature and keeps count in captured state. Before releasing the block-backed IMP, the fixture restores the original method and ensures no call remains active. A block used directly as a delegate or callback is another path with its own lifetime and call site. [APPLE-IMP-BLOCK](../references.md#apple-imp-block) · [APPLE-IMP-REMOVE](../references.md#apple-imp-remove)

## Detection

```text
[Expected object identity and runtime class] ---> [Class lookup]
[Expected method slot and direct control] -----> [Runtime IMP observation]
                                                      |
                                               [Known message result]
```

A cooperative observer can compare the object's actual runtime class and selected implementation before and after a known message. Preserve both the receiver identity and method signature. Class-name comparisons cannot distinguish all referents. A same-process observer trusts the monitored runtime, while an authorized debugger still needs exact architecture and pointer representation to interpret a destination.

Foundation observation machinery, framework subclasses, and app-owned block methods can produce expected differences. A class-wide IMP comparison may miss an object moved to a distinct class. A per-object comparison can miss another object using the modified method. Trust claims about intent require authorized policy and separate evidence.

## Lifecycle and limits

The example uses one thread, owned classes, scalar arguments, and explicit restoration. Retained blocks, concurrent operations, tagged pointers, compatibility and pointer authentication need platform-specific treatment. The simulator results supply no arm64e or real-device validation. Compare with [macOS IMP replacement](macos-objc-imp.md) and [Objective-C forwarding](macos-objc-forwarding.md).
