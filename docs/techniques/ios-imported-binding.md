# iOS Mach-O imported-symbol rebinding {#ios-imported-binding}

An imported call can use a pointer populated by the loader for one Mach-O image. Rebinding changes what an eligible slot points to. Scope follows the importing image and the call sites that use its slot.

## Origin

**Documented.** Identify three records separately. Mach-O and dyld define the loader structures. Apple’s dyld-1160.6 header documents the chained-fixups representation. The pinned fishhook revision is an implementation example that walks selected data segments and indirect symbol pointer sections. It does not establish an invention date or support for every chained pointer format. [IOS-DYLD](../references.md#ios-dyld) · [IOS-FISHHOOK](../references.md#ios-fishhook)

## Example

The binary fixture builds an arm64 iOS Simulator executable and a local provider library. It retains a call to an imported symbol and a separate same-image function as a negative control. The inspection captures header, import, indirect-symbol and disassembly output. The files were built and inspected on a Mac, then run unmodified in the iOS Simulator.

```sh
sh experiments/ios-imported-binding/run.sh
```

Both unmodified executables returned `6` through the imported call and `13` through the local control with input `3`. To repeat the baseline, set `BOOK_SIMULATOR_ID` to the ID of a booted matching simulator. See the [experiment log](../experiments.md#ios) for the inspected artifact and follow-up.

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

Keep three snapshots distinct. The file encodes imports or fixups. The loaded slot contains a resolved pointer associated with a particular loader phase. An applicable wrapper can preserve a callable provider destination. A symbol name by itself cannot identify the live destination or its provider. Another image can have its own binding. Calls within a provider, direct calls, cached pointers, and compiler substitutions may stay outside the selected slot.

Classic indirect-symbol sections and chained fixups describe different representations. Inspect the emitted relocation format, authentication requirements, segment protection and binding phase for the exact binary. arm64 hardware alone does not identify the arm64e ABI or the rules of an authenticated slot. Apple's signing requirements constrain which code can load, and pointer authentication constrains how certain pointers can be used. A simulator result leaves both physical-device signing policy and authenticated layouts open. [IOS-DYLD](../references.md#ios-dyld) · [IOS-SIGNING](../references.md#ios-signing) · [APPLE-PAC](../references.md#apple-pac)

## Detection

```text
[Exact signed image + expected provider and phase]
                         |
                         v
[Authorized measurement] ---> [Loaded image + resolved slot]
                                        |
                                  selected call
```

Static inspection establishes the import and call site. The simulator baseline confirms the fixture reaches the expected provider behavior. A live authorized debugger or cooperative process would be needed to measure the slot after binding and connect it to an actual call. The observer should record the caller image, provider and load phase. Legitimate interposition, image changes or resolver behavior can shift a baseline. A same-process query shares the process's trust boundary. An offline import table cannot prove the live value, and a slot snapshot cannot prove the call traversed it.

## Device and lifecycle boundaries

Development-signed apps, the simulator, re-signed artifacts, and jailbroken/rootless devices require separate compatibility records. App and network extension points have separate contracts and permission boundaries. Treat signatures and entitlements as independent fields from slot format and ownership. Do not infer device rights from simulator behavior.

A live experiment should use a test-owned binding, validate wrapper and provider counters, exercise another call site, and verify restored state with concurrent calls quiesced. Any saved provider pointer has an image and lifetime dependency. Live slot modification, restoration, timing, physical-device compatibility and PAC remain open.
