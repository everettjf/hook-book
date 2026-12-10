# Windows PE import and export binding {#windows-pe-binding}

A Portable Executable can name one DLL in its imports and ultimately call code in another. Explain a binding by following the importing image, the requested name or ordinal, and the provider selected at that stage of resolution.

## Origin

**Documented.** Microsoft's PE/COFF specification describes the import directory, import lookup table, import address table (IAT), export address table (EAT), and forwarded exports. Microsoft's C++ documentation describes delay loading through the linker and its helper. These sources establish the file-format and toolchain contracts. The earliest use of IAT or EAT modification is a separate historical question. [WIN-PE](../references.md#win-pe) · [WIN-DELAYLOAD](../references.md#win-delayload)

## Example

**Observed in an artifact and in Wine.** A test executable imports `book_score` from `facade.dll`. The facade exports that name as a forwarder to `provider.book_score`. The provider exports code at an image-relative address. The caller object records an import-symbol relocation for one call and a separate direct call to its local control. Under Wine, the process exited successfully after checking that the forwarded call returned `6` and the direct local call returned `13`.

```sh
sh experiments/windows-pe-binding/run.sh
```

The script uses Clang, `lld-link`, `llvm-readobj`, `llvm-objdump`, and `strings`. Set `LLVM_READOBJ` and `LLVM_OBJDUMP` if the LLVM utilities are outside the shell path. See the [artifact and environment record](../experiments.md#windows-pe).

**Observed delay load in a separate fixture.** The x64 GNU build has a delay import directory and no ordinary import for its provider. Before the first call, the DLL is absent and the slot points into the caller image. The first call returns `6`, loads the provider and changes the slot to point into it. The second call returns `8` and leaves the slot unchanged. This build has no unload IAT. Its unload helper returns failure, the provider stays loaded, and the slot retains the resolved address. [Experiment record](../experiments.md#windows-delay-load)

```sh
sh experiments/windows-delay-load/run.sh
```

The GNU runner uses MinGW-w64 GCC, `dlltool` and `objdump`. It can execute under its supported Windows shells or with an explicit `BOOK_WINE` and dedicated `WINEPREFIX`. The forwarded-import runner also accepts Wine. The original forwarder and GNU delay-import results were recorded in Wine 11.0. [GNU-DLLTOOL](../references.md#gnu-dlltool) · [Compatibility environment](../experiments.md#windows-compatibility)

### Native PE forwarder and loaded IAT {#native-pe-forwarder}

**Observed on Windows Server 2025 x64.** DUMPBIN listed `book_score` under the caller's imports from `facade.dll` and identified the facade's export as a forwarder to `provider.book_score`. The caller had no direct import from `provider.dll`. During execution, `GetProcAddress` on the facade and provider returned the same address. The IAT slot matched that address, and the slot's destination mapped to the provider. The forwarded call returned 6 and the direct local control returned 13. [WIN-DUMPBIN-IMPORTS](../references.md#win-dumpbin-imports) · [WIN-GETPROC](../references.md#win-getproc) · [Native evidence](../experiments.md#windows-dispatch-native)

The file-declared provider name and the live address describe different stages of resolution. A slot pointing into the provider is the expected baseline for this build. The fixture reads the table and performs both calls without modifying either DLL. Run the native PE and COM fixtures from PowerShell on x64 Windows with MSVC and the Windows SDK.

~~~powershell
./experiments/windows-dispatch-native/run.ps1
~~~

### Native delay-import restoration {#native-delay-import}

**Observed on Windows Server 2025 x64.** Two executables share the same source and provider DLL. Both use `/DELAYLOAD:bookdelay.dll`. The second adds `/delay:unload`. DUMPBIN classifies the provider under delay imports in both images. At runtime the program matches the descriptor's IAT RVA to the linker-generated slot and reads it before and after each operation. [WIN-DUMPBIN-IMPORTS](../references.md#win-dumpbin-imports) · [Native transcript](../experiments.md#windows-delay-native)

| Phase | Default MSVC build | MSVC build with `/delay:unload` |
| --- | --- | --- |
| Before the first call | DLL absent and slot points into caller | Same |
| First and second call | DLL mapped, slot points into provider, returns 6 and 8 | Same |
| Explicit unload request | Helper reports failure, DLL stays mapped and slot retains the bound value | Helper succeeds, DLL disappears and slot equals its original value |
| Call after successful unload | Outside this control | DLL reloads, slot points into provider and call returns 10 |
| Final cleanup | Process exits with DLL still mapped | Second unload succeeds and restores the slot again |

The test checks that rebinding changes the slot away from the initial thunk. It does not rely on the provider taking a new address on reload. Run the fixture from PowerShell on x64 Windows with MSVC and the Windows SDK.

~~~powershell
./experiments/windows-delay-native/run.ps1
~~~

## Mechanism

```text
Resolution    caller import ---> facade EAT ---> forwarder ---> provider EAT
Execution     caller callsite -> caller IAT -------------------> provider code
Changed slot  caller callsite -> caller IAT ---> wrapper ------> saved provider
Direct path   caller callsite --------------------------------> local code
```

The IAT belongs to an importing image. In a normal import, the loader resolves the requested name or ordinal and populates the IAT with the selected address. Code generated to use that slot will follow its current value. Another image has its own imports. A call through a separately captured function pointer or a direct call may use a different dispatch path. [WIN-PE](../references.md#win-pe)

The EAT belongs to the exporting DLL. A named export maps to an ordinal and then to a slot in that table. An EAT entry is a relative virtual address (RVA). Within the export-directory range it describes a forwarder string. Outside that range it describes an exported address. A new lookup such as `GetProcAddress` and an already populated import slot are different observations. An export change can affect later resolution while earlier captured destinations remain in use. [WIN-PE](../references.md#win-pe) · [WIN-GETPROC](../references.md#win-getproc)

For an MSVC delay-loaded import, the normal first invocation goes through helper machinery that can load and resolve the DLL on demand. The initial thunk, the resolved slot, and the state after supported delay unload are separate phases. Microsoft documents an optional unload configuration that restores the delay IAT to its original form. The GNU fixture uses a separately implemented helper. The pinned MinGW-w64 source tracks modules for delay unload when the descriptor supplies an unload IAT. This table holds the entries used to restore the initial state. Its absence explains why the recorded GNU run had no supported unload transition. Preserve phase and DLL lifetime when comparing a saved destination. [WIN-DELAYLOAD](../references.md#win-delayload) · [MINGW-DELAYIMP](../references.md#mingw-delayimp)

## Detection

```text
[Approved image and provider identities] ---> [Offline artifact parser]
                           |
                    expected resolution
                           v
[Authorized debugger] ---------- read ------> [Loaded IAT slot]
                      --------- trace ------> [Controlled dispatch]
```

An offline parser can identify what a file requested, what a provider declared, and whether an apparent provider uses a forwarder. A debugger with authorized read access can compare the slot in the loaded process against the expected provider identity and symbol for the observed phase. Compare image-relative locations under address randomization. Verify executable versus data exports and identify the target architecture independently of its symbol name.

A facade can legitimately point into a different module. Delay-load thunks and tools using the documented helper can legitimately change the slot over time. A pointer difference supports a state claim only after those expectations are accounted for. Trace a known test call to make a path claim. A consistent IAT can coexist with a changed function entry or with a call path that avoids the slot.

## Lifecycle and limits

Record the compiler, linker, architecture, import mode, loaded module lifetimes, and relevant indirect-call policy. Loading, unloading, duplicate provider names, and concurrent resolutions can invalidate a pointer baseline. An equivalent cooperative wrapper would keep a typed reference to the expected provider and verify behavior after withdrawal. Do not claim that restoring a pointer also restores an unloaded DLL or already issued calls. The second call in each build confirms one stable bound phase. The native reload sequence measures the original import route with a single provider and no additional module references. It leaves concurrent first calls, other ABI and policy conditions, additional references, and performance open. [WIN-CFG](../references.md#win-cfg) · [Entry detours](windows-entry-detour.md)
