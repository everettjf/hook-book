# macOS dyld shared cache and image provenance {#macos-dyld-shared-cache}

A dyld shared-cache path can belong to the cache even when the address returned for a symbol is associated with a different image representation. For a binding investigation, check the import, the resolved address and its live image separately.

## Origin

**Documented.** Apple's cache layout notes describe grouping dylib segments into cache mappings, placing mappings according to their access permissions and splitting some caches into multiple files. The pinned dyld source implements a path membership query alongside functions for observing loaded images. The SDK defines `MH_DYLIB_IN_CACHE` as an image-header flag and identifies platform values in `LC_BUILD_VERSION`. These records document the format and public interfaces for particular revisions. They leave the earliest shared-cache design out of scope. [APPLE-CACHE-LAYOUT](../references.md#apple-cache-layout) · [APPLE-CACHE-API](../references.md#apple-cache-api) · [APPLE-CACHE-LOADER](../references.md#apple-cache-loader)

## Example

**Observed on macOS 27.2 and iOS Simulator 27.2, both arm64.** Each build has chained imports for `getpid` and `CFGetTypeID`. The test compares imported function references with `dlsym` results, associates the destinations with loaded images through `dladdr`, and checks known function results. A local dylib provides the uncached control.

| Launch and destination | Platform in the image header | Cache path query | Cache flag | Filesystem lookup |
| --- | --- | --- | --- | --- |
| macOS `getpid` | macOS | Yes | Set | Present |
| macOS `CFGetTypeID` | macOS | Yes | Set | Absent |
| Simulator `getpid` | macOS | Yes | Clear | Present |
| Simulator `CFGetTypeID` | iOS Simulator | Yes | Set | Absent |
| Fixture dylib | Matches each executable | No | Clear | Present |

The local dylib returned `6` for input `3` in each launch. It appeared in the process's image enumeration only while open. Its file still existed after `dlclose`. [Experiment record](../experiments.md#apple-shared-cache)

```sh
BOOK_SIMULATOR_ID="$SIMULATOR_ID" sh experiments/apple-shared-cache/run.sh
```

Omit the simulator variable to run only the macOS fixture. The runner inspects artifacts and loads its own dylib through the ordinary loader. Its system-library inspection is read-only.

## Mechanism

```text
[Caller Mach-O import] -> [Resolved function address] -> [Loaded image]
                                                          |
                                              [Header flag and platform]

[Image path] -> [Cache membership query]
             -> [Independent filesystem lookup]
```

The shared cache is an image source and mapping arrangement used by the loader. An executable's `LC_DYLD_CHAINED_FIXUPS` describes fixups in that executable. Cache mapping and slide metadata organize addresses within a cache image set. Those are separate representations, and the executable's load command cannot identify the backing of a particular resolved address. [APPLE-CACHE-LAYOUT](../references.md#apple-cache-layout) · [IOS-DYLD](../references.md#ios-dyld)

The pinned path query delegates to a cache path lookup. A positive path result says something about the active cache's names. The live header comes from the image associated with the particular address queried. On the observed Simulator, the `getpid` result had the macOS platform identifier with the cache header flag clear. We did not map the backing pages to a specific file or cache mapping. Simulator results cannot establish how a physical iOS device resolves the same import. [APPLE-CACHE-IMPLEMENTATION](../references.md#apple-cache-implementation) · [APPLE-CACHE-LOADER](../references.md#apple-cache-loader)

This matters to both [load-time interposition](macos-dyld-interposition.md) and [import-slot rebinding](ios-imported-binding.md). For either, a call must use the affected reference for interception to occur. An independently resolved pointer or an already bound reference can follow a separate path. Cache membership alone specifies neither which references are eligible nor which provider a particular invocation reaches.

## Detection

```text
[Exact OS build, platform and architecture]
                     |
[Offline artifact] -> import and declared provider
[Authorized live observer] -> address, image and header
[Controlled invocation] -> call path evidence
```

An offline observer can inspect the caller, its fixup format and an authorized cache artifact from the expected build. An in-process observer can classify `dladdr` results and compare addresses. It trusts the process and loader that supply those results. An authorized process-external observation requires access to the mapped state and a reliable baseline for that OS and image set. A direct-call trace or a distinct wrapper counter would still be needed to demonstrate a particular redirection.

Legitimate simulator bridges, cache build changes, re-exports or observation of different binding phases can alter the reported provider. A failed filesystem lookup for a framework is consistent with ordinary cache use in this experiment. A successful lookup still does not show which file or mapping supplied the address. [Detection methodology](../detection.md)

## Lifecycle and limits

The controlled library is loaded locally, called through a typed pointer and closed before the temporary file is removed. The fixture discards the pointer without calling it after close. A retained reference or a loader decision can preserve an image beyond a particular `dlclose`. The enumeration runs without concurrent library operations in this fixture. Protected processes, native x86_64 and physical iOS, authenticated slots, VM backing attribution, interposition of a cached system image and performance remain untested here. [APPLE-CACHE-API](../references.md#apple-cache-api)
