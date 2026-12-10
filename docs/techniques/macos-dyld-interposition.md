# macOS dyld load-time interposition {#macos-dyld-interposition}

A Mach-O library can declare a replacement for an imported symbol. When the participating images load, dyld can resolve selected references to that replacement. The producer's local code path can still execute the original implementation.

## Origin

**Documented.** Apple's dyld-1160.6 source shows the `DYLD_INTERPOSE` declaration and the runtime's processing of interpose entries. The tag is a pinned reference for the implementation model. The test host used a newer macOS release. This chapter does not assign an invention date to interposition. [APPLE-DYLD-INTERPOSE](../references.md#apple-dyld-interpose) · [APPLE-DYLD-STATE](../references.md#apple-dyld-state)

## Example

**Observed on macOS 27.2.** The baseline program and a second test executable link against a fixture-owned provider. The second executable also has a normal link dependency on a fixture-owned interposer library. The baseline calls `book_score(3)` and returns 6. The second executable reaches a wrapper, which calls the original, adds one, and records one wrapper call. An independent provider counter records one original call. The provider's separate local path returns 6 in both. A fresh baseline execution returns the original result again. [Experiment log](../experiments.md#macos-dyld)

```sh
sh experiments/macos-dyld-interposition/run.sh
```

### From file binding to live call {#file-and-live-binding}

**Observed on macOS 27.2 arm64.** The runner builds the baseline, interposed caller and replacement library twice. It selects chained fixups with `-fixup_chains` and classic dyld bind opcodes with `-no_fixup_chains`. For each caller it finds the file record for `_book_score`, verifies a call to the symbol stub, and decodes the stub's `adrp` and `ldr` to identify the exact slot consumed by its branch. It subtracts the preferred `__TEXT` address to obtain the offset used for the runtime read.

| Layout | File slot and binding | Baseline caller slot | Interposed caller slot | Wrapper's own slot |
| --- | --- | --- | --- | --- |
| Chained | `__DATA_CONST,__got`, bind to provider | Provider | Wrapper | Provider |
| Classic | `__DATA,__la_symbol_ptr`, lazy-bind to provider | Provider | Wrapper | Provider |

The live helper adds the offset to the base of the owning image, checks the pointer section bounds, and uses `dladdr` to identify the exact entry address. Each live slot had the listed target both before the first explicit `book_score` call and afterward. The classic file's lazy-bind record describes the file representation. The test already saw a final destination at its first snapshot and did not observe when resolution occurred. The runner checks result and call counters in both builds and repeats the baseline in a new process. [APPLE-DLADDR](../references.md#apple-dladdr) · [Experiment log](../experiments.md#macos-dyld)

## Mechanism

```text
Baseline   caller import ---> loader binding ---> provider
Interposed caller import ---> loader binding ---> replacement ---> provider
Control    provider function ---> direct local work
```

The declaration encodes a replacement and the referenced original in an interposing section. The pinned dyld source forms interpose tuples from a replacement rebase and a replacee binding before it applies the other fixups. It handles chained and classic records separately and tracks the declaring image. The interposed caller and the wrapper in the fixture request the same provider symbol in the file, but their loaded slots have different destinations. The fixture relies on its linked interposer's own call to the referenced provider remaining callable. Under the observed build, the wrapper and provider counters and the return value identify that path. The output Mach-O put the section in `__DATA_CONST`, despite the source's section declaration using `__DATA`. Inspect the linked file when locating an actual section. [IOS-DYLD](../references.md#ios-dyld) · [APPLE-DYLD-INTERPOSE](../references.md#apple-dyld-interpose) · [APPLE-DYLD-STATE](../references.md#apple-dyld-state)

The provider control uses a direct local function. A reference without a participating binding follows its own path. Use the exact native signature for both references. A wrapper may recursively enter itself if it resolves the wrong destination or if different interposers compose unexpectedly. The result covers one load order and two fixup layouts for the same sources.

Record platform, binary format, image dependencies, CPU ABI and signing policy. [Hardened Runtime library validation](macos-library-validation.md) can constrain which libraries may load. A signed distribution application, a shared-cache symbol or an authenticated pointer can have different applicability from this arm64 test. [APPLE-LIB-VALIDATION](../references.md#apple-lib-validation) · [APPLE-PAC](../references.md#apple-pac)

## Detection

```text
[Exact link artifacts and dependency policy] ---> [Artifact review]
                                                         |
                                                   expected mapping
                                                         v
[Fixture trace and return values] <------------- [Observed execution]
```

The artifact observer can identify a declared interposer and its dependencies. It trusts the exact binaries, and it needs only file access. Static presence establishes intent in the supplied build. Next correlate the file record with the consuming instruction and read the matching loaded address. Compare the destination image and entry to the intended build. The slot snapshot establishes its value at the sampled time. The harness records a known call, result and wrapper counter to establish the executed route. Both are test-process measurements. An authorized external trace can independently correlate invocation with code in the replacement image.

A library loaded as approved instrumentation can provide the same signals. A section can be present while an individual invocation takes a provider-local direct route. A check limited to function-entry bytes can miss loader-selected replacements entirely.

## Lifecycle and limits

The fixture uses separate process launches as baseline, interposed, and restored phases. Its evidence does not establish that removing a library from a running process would undo binding changes safely. Keep mappings and any saved provider addresses within image lifetimes. A [separate read-only cache fixture](macos-dyld-shared-cache.md) compares image provenance on macOS and Simulator. Cached-image interposition, multiple interposers, arm64e, protected processes and performance require separate tests. Compare with [iOS imported-symbol rebinding](ios-imported-binding.md), which focuses on the state of a particular loaded slot.
