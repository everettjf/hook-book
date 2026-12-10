# iOS Mach-O imported-symbol rebinding {#ios-imported-binding}

An imported call can use a pointer populated by the loader for one Mach-O image. Rebinding changes what an eligible slot points to. Scope follows the importing image and the call sites that use its slot.

## Origin

**Documented.** Identify three records separately. Mach-O and dyld define the loader structures. Apple’s dyld-1160.6 header documents the chained-fixups representation. The pinned fishhook revision is an implementation example that walks selected data segments and indirect symbol pointer sections. It does not establish an invention date or support for every chained pointer format. [IOS-DYLD](../references.md#ios-dyld) · [IOS-FISHHOOK](../references.md#ios-fishhook)

## Example

**Observed on an arm64 iOS Simulator.** Two initial executables use the same provider and a local negative control. Both return `6` through the imported call and `13` through the local control with input `3`. The artifact inspection identifies a chained `__DATA_CONST/__got` bind and a classic `__DATA/__la_symbol_ptr` lazy-bind record.

The live fixture then reads the selected slot in each layout. Both slots already point to the provider before the fixture first invokes it. In the classic build, the fixture replaces its own slot with a wrapper. The wrapper calls the saved destination and adds one. That call returns `7`, while a separate importing dylib still returns `6`. The wrapper runs once. The provider counter advances from one to three during these calls and reaches four after the original slot is restored. The chained case reads the resolved slot and verifies the baseline call. [Experiment log](../experiments.md#ios)

```sh
BOOK_SIMULATOR_ID="$SIMULATOR_ID" sh experiments/ios-imported-binding/run.sh
```

Set `SIMULATOR_ID` to a booted simulator identifier. Omit the environment variable for build and inspection alone. The separate `run-rebind.sh` runner repeats only the live binding observations.

### Device-target pointer authentication {#device-target-pointer-authentication}

A separate build uses the same two source files and the iOS device SDK, with an ordinary arm64 build as the control for an arm64e build. Both binaries report the `IOS` platform and contain `LC_DYLD_CHAINED_FIXUPS`. The imported function reaches a named stub and the local function has a direct call in both builds. The difference is in the provider's slot and the stub that consumes it. [Artifact transcript](../experiments.md#ios-device-binding-artifacts)

| Device target | Provider import slot | Chained pointer format | Provider stub |
| --- | --- | --- | --- |
| arm64 | `__DATA_CONST/__got`, ordinary bind | `DYLD_CHAINED_PTR_64_OFFSET` | Loads target, then `br` |
| arm64e | `__DATA_CONST/__auth_got`, authenticated bind | `DYLD_CHAINED_PTR_ARM64E_USERLAND24` | Uses slot address, then `braa` |

For the arm64e slot, the decoder reports instruction key A (`IA`), address diversity enabled and a constant discriminator of zero. The matched stub forms the slot address in one register, loads the target from it and uses that address as the modifier in the authenticated branch. The linker writes the import ordinal and authentication metadata into the on-disk chain. The loader uses a resolved target and the slot's authentication scheme at runtime. The recorded raw file value is an encoded fixup. It cannot serve as a baseline for byte equality with a loaded pointer. [IOS-DYLD](../references.md#ios-dyld) · [CLANG-POINTER-AUTH-21](../references.md#clang-pointer-auth-21)

```sh
sh experiments/ios-imported-binding/run-device-artifacts.sh
```

This inspection requires Xcode with the iOS device SDK. The artifacts establish which binding and branch the toolchain emitted. Installation, runtime slot state, authentication outcomes and rebinding on a physical device remain open.

## Mechanism

```text
Before   image A call ---> A import slot ---> provider
After    image A call ---> A import slot ---> wrapper
                                                |
                                          saved destination
                                                v
                                             provider
Control  image B call ---> B import slot ---> provider
```

The fixture locates its slot by taking the difference between the preferred fixup address and the corresponding section address from the same executable. It adds that offset to the loaded section start and checks that it fits within that section. In the classic case, the test changes only an aligned slot in its own writable `__DATA` section. It uses a function pointer with the same calling convention and argument and return types. Calls are sequential and the provider stays loaded across all three phases.

Keep three snapshots distinct. The file encodes imports or fixups. The loaded slot contains a resolved pointer associated with a particular loader phase. An applicable wrapper can preserve a callable provider destination. A symbol name by itself cannot identify the live destination or its provider. Another image can have its own binding. Calls within a provider, direct calls, cached pointers, and compiler substitutions may stay outside the selected slot.

Classic indirect-symbol sections and chained fixups describe different representations. In the captured classic artifact, a rebase and a lazy-bind record both refer to the selected slot. That metadata describes work available to the loader. It does not guarantee the slot will still point at a stub helper when application code first inspects it. In the observed launch the slot already held the provider. The cause and timing of that earlier resolution were outside the measurement. Inspect the emitted relocation format, authentication requirements, segment protection and binding phase for the exact binary. arm64 hardware alone does not identify the arm64e ABI or the rules of an authenticated slot. Apple's signing requirements constrain which code can load, and pointer authentication constrains how certain pointers can be used. The simulator runs cover classic writable rebinding and a read-only observation of the resolved chained slot. The device-target artifact adds a static authenticated layout. Physical-device loading and use of that layout still require runtime evidence. [IOS-DYLD](../references.md#ios-dyld) · [IOS-SIGNING](../references.md#ios-signing) · [APPLE-PAC](../references.md#apple-pac)

## Detection

```text
[Exact signed image + expected provider and phase]
                         |
                         v
[Authorized measurement] ---> [Loaded image + resolved slot]
                                        |
                                  selected call
```

Static inspection establishes the import and call site. The cooperative simulator process resolves pointer ownership with `dladdr` and independently checks wrapper and provider execution with fixture counters. An out-of-process observer would require authorized access to the same image and slot, plus independent call evidence for a route claim. The observer should record the caller image, provider and load phase. Legitimate interposition, image changes or resolver behavior can shift a baseline. A same-process query shares the process's trust boundary. An offline import table cannot prove the live value, and a slot snapshot cannot prove the call traversed it.

For an offline review of an authenticated slot, compare the exact CPU subtype, import provider and ordinal, chain format, authentication fields and consuming stub with the approved binary. Both builds in this lab legitimately differ despite using the same source and symbol. At runtime the observer needs the matching loaded image, the storage location and an independent call observation. A valid branch authentication result alone gives no judgment about code-signing approval, interception or intent. [CLANG-POINTER-AUTH-21](../references.md#clang-pointer-auth-21) · [IOS-SIGNING](../references.md#ios-signing)

## Device and lifecycle boundaries

Development-signed apps, the simulator, re-signed artifacts, and jailbroken/rootless devices require separate compatibility records. App and network extension points have separate contracts and permission boundaries. Treat signatures and entitlements as independent fields from slot format and ownership. Do not infer device rights from simulator behavior.

The same-process fixture restores the recorded provider pointer and calls through the restored path before exiting. An unloaded provider makes a saved pointer stale. Concurrent modification would need a defined transition for threads already using the slot and a lifecycle that keeps both destinations callable. There are no concurrency, unwind, performance or protected-slot modification measurements. Physical-device signing, live authenticated bindings and tool-specific support remain open. Loader-declared [dyld interposition](macos-dyld-interposition.md) changes eligible bindings through a separate loader contract. The [shared-cache comparison](macos-dyld-shared-cache.md) illustrates why the path, resolved address and loaded header each matter.
