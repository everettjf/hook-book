# Android ELF import binding and linker namespaces {#android-elf-binding}

An Android native binary can call a function through its Procedure Linkage Table (PLT). The dynamic linker resolves the corresponding relocation and selects a provider. The calling object, ABI and namespace help determine which provider is eligible.

## Origin

**Documented.** ELF specifies relocation records. The processor ABI defines architecture-specific relocation types. AOSP documents how Android's dynamic linker groups and isolates libraries, and the Android 15.0.0_r1 bionic snapshot shows its relocation handling. These are different levels of evidence. An ELF record alone does not define Android namespace policy. [ELF-RELOC](../references.md#elf-reloc) · [ANDROID-ABIS](../references.md#android-abis) · [ANDROID-LINKER](../references.md#android-linker) · [BIONIC-RELOC](../references.md#bionic-reloc)

## Example

**Observed on an API 35 ARM64 emulator.** A test-owned NDK executable has a `DT_NEEDED` dependency on `libBookElf.so`, a runpath of `$ORIGIN`, and an AArch64 `JUMP_SLOT` relocation for `book_elf_score`. Two libraries share the dependency name but return different values. Their three fresh-process runs returned 6, 7, and 6 while the direct local control returned 13. The executable and both libraries are in an isolated fixture directory. [Experiment log](../experiments.md#android-elf)

```sh
ANDROID_SERIAL=emulator-5580 sh experiments/android-elf-binding/run.sh
```

Set `ANDROID_HOME` first. With no `ANDROID_SERIAL`, the script builds and inspects the ELF artifacts without running them.

**Observed in an ordinary APK on the same API 35 emulator.** The app loads an owned JNI caller through `System.loadLibrary`. The caller has a `DT_NEEDED` dependency on its separately packaged provider. Fresh installations use the same caller binary, with the initial provider, the alternate provider and then the initial provider again. The imported result is `6`, `7` and `6` respectively. A direct local call returns `13` each time.

The APK build extracts the address offset of its own `JUMP_SLOT` relocation, and the JNI fixture reads that slot from its loaded image. In every phase the slot matches an independent symbol lookup from the owning provider, and the mapping containing the slot is `r--p`. An app-side attempt to open public `liblog.so` succeeds. The shell verifies that a selected private platform library exists. The APK's own loading attempt reports that the library is inaccessible in its class-loader namespace. A deliberately missing library reports that it was not found. [APK experiment log](../experiments.md#android-apk-namespace)

```sh
ANDROID_SERIAL="$EMULATOR_SERIAL" sh experiments/android-apk-namespace/run.sh
```

Set `ANDROID_HOME` and `JAVA_HOME`. The runner uses a dedicated API 35 ARM64 emulator, signs only its own test packages, and removes them after each phase.

## Mechanism

```text
Imported   caller ---> PLT stub ---> resolved GOT slot ---> provider
Alternate  same caller in a new process ---> slot -------> alternate provider
Control    caller ---------------------------------------> local function
```

A PLT entry is a code stub used by a calling object. A Global Offset Table (GOT) slot can carry a resolved pointer that the stub uses. The relocation ties that slot to a symbol and an ABI-specific operation. Some code generation paths take other routes, including direct calls or separate address relocations. Both fixtures use `BIND_NOW`, a `JUMP_SLOT` relocation and read-only-after-relocation (RELRO) linker options. The shell executable observes process-start resolution. The APK observes resolution after the JNI caller and its dependency have loaded. Both keep the live slot unchanged. [ELF-RELOC](../references.md#elf-reloc) · [BIONIC-RELOC](../references.md#bionic-reloc)

Use the actual namespace and loading context when resolving a provider. Android's namespace configuration can isolate same-named libraries or expose a selected subset across links. Android has documented changes in symbol lookup, library access, and `DT_RUNPATH` over API levels. A shell-launched executable differs from an APK's class-loader-controlled native library environment. The pinned Android 15 native loader documentation describes passing the Java class loader to native library loading and selecting the corresponding linker namespace. Which platform or vendor libraries are visible can also vary with package type and device configuration. [ANDROID-NATIVELOADER](../references.md#android-nativeloader) [ANDROID-LINKER](../references.md#android-linker) · [BIONIC-NDK-CHANGES](../references.md#bionic-ndk-changes)

## Detection

```text
[Expected caller + ELF relocations + namespace policy]
                            |
                            v
[Offline manifest] ---> [Expected provider identity]
                            |
                    authorized live check
                            v
[Loaded maps and slot] ---> [Known invocation evidence]
```

File access is enough to identify the relocation, dependency and direct call. That observer sees what the file asks for. An authorized debugger or cooperative fixture can attribute a loaded destination to a particular mapping and provider build. Load bias, RELRO state, namespace configuration and the ABI must belong to the same experiment. The APK fixture combines a loaded-image-relative read of the selected slot, the permissions of its own mapping and the return value of a known invocation. It establishes one selected reference and outcome in each launch. A readable mapping alone cannot establish the authorization or intent of a provider change.

Approved library substitution or namespace selection can change the provider without changing the executable. Legitimate code paths that avoid the PLT explain incomplete visibility. Establishing that a mapping differs from policy and deciding whether it is malicious require distinct evidence.

## Lifecycle and limits

Retain the provider while any captured function pointer is used. Test library load, resolution and cleanup as separately observable phases. Restoring the original file for a new process demonstrates a reproducible baseline. The APK evidence uses successive fresh installs. Direct loading from an APK without extraction, other Java loaders, vendor namespaces, distinct ABI builds, existing-process replacement and concurrency require separate evidence. Compare with [Windows PE import binding](windows-pe-binding.md) and [Android JNI binding](android-jni-binding.md).
