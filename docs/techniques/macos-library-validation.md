# macOS library loading and Hardened Runtime admission {#macos-library-validation}

Loading an image gives a process access to code it can call. Interception requires a separate change in dispatch or execution. An admission experiment tests the first condition and can help identify why a later observation never occurs.

## Origin

**Documented.** Apple's archived dynamic-loader manual describes `dlopen`, its handle and symbol visibility options. The archived Code Signing Guide records the Apple or same-Team-ID library validation rule. The Hardened Runtime documentation describes the current capability and default library validation. These sources date documented contracts and leave the first implementation of dynamic loading out of scope. [APPLE-DLOPEN](../references.md#apple-dlopen) · [APPLE-CODESIGN-GUIDE](../references.md#apple-codesign-guide) · [APPLE-HARDENED-RUNTIME](../references.md#apple-hardened-runtime) · [APPLE-LIB-VALIDATION](../references.md#apple-lib-validation)

## Example

**Observed on macOS 27.2 arm64.** Two copies of the same executable and a local dylib are ad hoc signed. Only one executable has the Hardened Runtime flag. Standalone signature verification succeeds for all three files. No signature reports a Team ID. Neither executable declares the fixture library as a launch-time dependency.

The ordinary executable explicitly opens the fixture library and calls an exported function that returns `7`. The hardened executable is denied when it opens the same library. The loader reports a Team ID policy failure. The Apple system-library control succeeds in both launches. The host's own function returns `6` before and after the attempt in both cases. A second ordinary launch repeats the successful result. [Experiment record](../experiments.md#macos-library-validation)

```sh
sh experiments/macos-library-validation/run.sh
```

The runner signs only temporary artifacts that it builds. The provider has no constructor and executes its scoring path only through the explicit lookup and call.

## Mechanism

```text
[Owned host dlopen] -> [Loader and process policy] -> [Admitted image or error]
                                                        |
                                               [Explicit symbol lookup]
                                                        |
                                                  [Fixture call]

[Host local function] --------------------------------> [Original result]
```

`dlopen` supplies an image handle under the loader's dependency and scope rules. `RTLD_LOCAL` limits how the image participates in subsequent symbol lookup. `dlsym` with that handle gives the fixture a typed destination. The fixture calls through that pointer and keeps the handle live until the call completes. Its direct host path stays outside that reference. [APPLE-DLOPEN](../references.md#apple-dlopen)

Library validation is evaluated for the loading context and image. Successful signature verification of a standalone file does not establish that a particular process will admit it. Apple's rule allows Apple-signed images or code with the process's Team ID when validation applies. Two ad hoc signatures without a Team ID do not demonstrate the same-team allowed case. The runtime diagnostic and the unchanged system-library control distinguish this fixture's policy result from a missing file or a disabled loader. [APPLE-CODESIGN-GUIDE](../references.md#apple-codesign-guide) · [APPLE-LIB-VALIDATION](../references.md#apple-lib-validation)

The same separation applies to process startup dependencies, explicitly opened libraries, and agents admitted through a documented runtime. A launch wrapper changes how a process starts. An agent has its own authorization and lifetime. To establish interception after admission, examine the specific reference, method or instruction that changes. See [dyld interposition](macos-dyld-interposition.md) and [Android ART tooling](android-art-method.md) for examples tied to separate dispatch contracts.

## Detection

```text
[Offline signature evidence + expected process policy]
                          |
                    compare with
                          |
[Loader result] -> [Loaded image and resolved address] -> [Observed call]
```

An offline observer can verify the exact artifacts and compare their flags and identities with the deployment baseline. It needs read access to those files. A cooperative runtime observer can capture the exact load attempt and diagnostic. An external observer needs authorized visibility into the target's image or loader events. Compare the expected host and library identities, launch configuration, OS build and ABI. An observed library in the process supports a presence claim. A controlled call or trace is needed for dispatch.

Legitimate application plug-ins, system dependencies and approved tooling can supply identical load signals. A loader failure can also arise from a missing dependency, architecture mismatch or different authorization rule. A single diagnostic belongs to the recorded input and policy. A read-only cache or image inventory omits attempted loads that failed. [Apple shared-cache provenance](macos-dyld-shared-cache.md)

## Lifecycle and limits

Keep the image open while callers hold its function pointers. The fixture closes admitted handles after their last call and measures restoration through a fresh ordinary launch. It does not time the load or prove that every reference vanished after `dlclose`. The same-team Developer ID case, notarized deployment, protected third-party processes, arm64e pointer use, and unload with concurrent callers require separate evidence. Physical iOS uses separate [signing and device authorization](../ios-device-boundaries.md).
