# Windows hotpatch-ready function layout {#windows-hotpatch-layout}

A compiler and linker can prepare a function entry for a later code update. An analyst who sees reserved space or a NOP has learned something about the build. A separate runtime comparison is needed to establish that an update changed the loaded entry.

## Origin

**Documented.** Microsoft's x86 compiler option `/hotpatch` constrains the first instruction and prevents internal branches to that first instruction. The separate linker option `/FUNCTIONPADMIN` reserves space at the start of functions. Microsoft documents default linker allocations of five bytes on x86 and six on x64, and describes x64 and ARM64 compilation separately from the x86 switch. These documents establish a toolchain contract. They leave the earliest use and the internals of Windows servicing outside their scope. [WIN-HOTPATCH-COMPILER](../references.md#win-hotpatch-compiler) · [WIN-HOTPATCH-LINKER](../references.md#win-hotpatch-linker)

The two Microsoft Learn pages word the compiler prerequisite differently. The linker page's general remarks name `/hotpatch`. The compiler page explicitly limits that switch to x86 and describes x64 and ARM64 as treated as hotpatchable while still requiring linker preparation. Apply the compiler page's architecture-specific wording when reading the general linker remarks. The follow-up below tests Clang and LLD on ARM64. An MSVC ARM64 artifact comparison remains open. [WIN-HOTPATCH-COMPILER](../references.md#win-hotpatch-compiler) · [WIN-HOTPATCH-LINKER](../references.md#win-hotpatch-linker)

## Example

**Observed offline.** Two modes build the same tiny DLL and inspect its exports and instructions. On x86 and x64, the `book_short` export moves from RVA `0x1000` to `0x1010` in the prepared image. A one-byte return becomes a two-byte NOP followed by the return. The `book_score` control keeps its initial arithmetic instruction. These are results from Clang and LLD, including their own padding and alignment. RVA means relative virtual address, measured from the image base. [Evidence and tool versions](../experiments.md#windows-hotpatch-layout)

```sh
sh experiments/windows-hotpatch-layout/run.sh
```

The runner uses Clang, LLD, and LLVM binary tools. Put them on the executable search path or set `LLVM_OBJDUMP` and `LLVM_READOBJ` to the installed binaries.

### ARM64 compiler and linker controls {#arm64-layout-controls}

A separate ARM64 build cross-compiles the same two functions. For the measured Clang and LLD versions, the empty function still starts with the four-byte `ret` instruction and the arithmetic control starts with `lsl`. The compiler-only flag changed neither instruction nor export location. The ARM64 objects carry the CodeView `S_COMPILE3` hotpatch flag both with and without the explicit compiler option. LLD rejects `/functionpadmin` without a size for this target. [Complete artifact record](../experiments.md#windows-arm64-hotpatch) · [CLANG-HOTPATCH-2022](../references.md#clang-hotpatch-2022) · [LLD-COFF-PAD-ARG](../references.md#lld-coff-pad-arg)

| ARM64 input and link option | `book_short` RVA | `book_score` RVA |
| --- | --- | --- |
| Shared input code section, no padding option | `0x1000` | `0x1004` |
| Shared section, compiler flag alone | `0x1000` | `0x1004` |
| Shared section, linker requests 16 bytes | `0x1010` | `0x1014` |
| Separate function sections, no padding option | `0x1000` | `0x1004` |
| Separate sections, linker requests 8 bytes | `0x1010` | `0x101C` |
| Separate sections, linker requests 16 bytes | `0x1020` | `0x1034` |

When the two functions share an input section, the padded output still puts the second entry immediately after the first function's return. With separate function sections, the additional space appears between them as well. LLD's pinned writer applies the padding request to eligible code chunks before aligning them and assigning RVAs. Its object reader uses the CodeView flag. The zero-filled words in these gaps disassemble as `udf`, while the export addresses still identify the original instructions. For this toolchain, reconstruct the actual input grouping and output layout when evaluating the space before a particular function. [LLD-COFF-PADDING](../references.md#lld-coff-padding) · [LLD-COFF-OBJECT-FLAGS](../references.md#lld-coff-object-flags)

## Mechanism

```text
Baseline image   [export] ---> [return]
Prepared image   [export] ---> [entry NOP] ---> [return]
                    [padding before entry]
```

The exact interception surface is the prepared entry reached by a call to the function. Padding and entry constraints give an update implementation a predictable place to manage an entry change. In this fixture execution would still encounter the original return after the NOP. A later updater would have to define how the old target or behavior is exposed, how updates interact with threads already in the function, and how the change is reversed. The image alone supplies none of those guarantees. [WIN-HOTPATCH-COMPILER](../references.md#win-hotpatch-compiler) · [WIN-HOTPATCH-LINKER](../references.md#win-hotpatch-linker)

An inline copy or a separate entry avoids the selected location. Calls via an import are relevant only when that binding ultimately reaches this entry. An unprepared [entry detour](windows-entry-detour.md) has a different evidence baseline because it starts from an ordinary instruction stream. [WIN-PE](../references.md#win-pe)

## Detection

```text
[Exact trusted build] ---> [Export RVA, entry bytes, layout]
                                       |
                                    compare
                                       |
[Authorized memory view] -> [Loaded entry] -> [Owned execution check]
```

An offline observer needs the artifact and a matching trusted build, including architecture, linker and configuration. A live observer needs authorized read access to the target image and the exact servicing version. Use the image identity and export RVA to locate the comparison and account for loader changes where applicable. NOPs, alignment and authorized servicing can explain byte differences. A separate trace with controlled input can show whether a call reached the changed entry. [WIN-PE](../references.md#win-pe) · [Detection methodology](../detection.md)

## Applicability and recovery

**Open.** The fixture creates files in a temporary directory and removes them on exit. It requires no Windows process access. Actual servicing state, signature and policy constraints, unwind behavior, thread safety, cache coherence, reversal and latency of an applied update each need separate evidence. These runs establish artifact layouts for the tested toolchains and targets.
