# How instrumentation reaches a process {#deployment-boundaries}

A framework name can refer to its loader, its interception library, or both. To explain a finding, follow code admission, the callback or dispatch surface, and the actual invocation as separate observations.

## Compare the deployment models

| Model | Where code becomes available | Where to look for an effect |
| --- | --- | --- |
| Explicit library loading | The host opens a library under its loader and signing policy | The reference used by a subsequent call |
| Launch wrapper or early agent | Startup selects a program, runtime or agent configuration | The child process and an eligible dispatch or event path |
| Debugger and profiler | An authorized tool controls or subscribes to the selected process or runtime | A stop, callback, transformed method or code version |
| Compiled-in agent | The app build already contains the agent or a dependency on it | A path through that agent after the host starts |
| Platform extension | The OS activates the extension at a declared integration point | The selected operation, provider callback and outcome |
| Modified-device framework | A particular device and process environment admits the framework or module | The dispatch point reached by the loaded module |

For an owned process, [macOS library admission](techniques/macos-library-validation.md) shows a verified image that one launch admitted and another denied. [Windows CLR profiling](techniques/windows-clr-rejit.md) and [Android ART TI](techniques/android-art-method.md) rely on runtime-specific authorization and capabilities. An [iOS app extension](techniques/ios-app-extension-points.md) receives a host workflow under an extension contract. Admission, configuration and actual invocation can differ in every case.

```text
[Artifact and device state] -> [Launch and admission] -> [Resident code]
                                                            |
                                                    [Selected surface]
                                                            |
                                                    [Observed outcome]
```

## iOS implementation families

Substrate's upstream documentation separates native interception from Objective-C dispatch. The native function API can supply a callable original, with relocation work when moved instructions refer to their original program counter. The message API operates on a class and selector and documents preserving access to the previous implementation, including inheritance and composition concerns. The documented contracts establish two surfaces. They do not establish a supported OS range for a current signed app. [SUBSTRATE-FUNCTION](references.md#substrate-function) · [SUBSTRATE-MESSAGE](references.md#substrate-message)

The pinned ElleKit v1.1.3 snapshot exports compatibility names for both Substrate and libhooker. The source associates those entries with its own native and Objective-C implementations. Seeing a Substrate-named export can therefore identify an interface family without establishing that the binary is Substrate itself. Similarly, counting both compatibility surfaces would count the same underlying native or message-dispatch family twice. Upstream's listed environments and its arm64 assumptions remain claims about the named release. This project did not run those builds. [ELLEKIT-README](references.md#ellekit-readme) · [ELLEKIT-SUBSTRATE](references.md#ellekit-substrate) · [ELLEKIT-LIBHOOKER](references.md#ellekit-libhooker)

Theos uses *rootless* to describe a packaging scheme for modified iOS deployments. Its documented changes include package layout, dependency install names and loader search paths. Those inputs change whether an image can reach a process. They reveal neither the effective privilege of a particular process nor its exact dispatch behavior. A re-signed app, a development-signed app, a simulator fixture and a jailbreak deployment require separate evidence. Record CPU ABI and PAC separately from package layout, signing authority and OS version. [THEOS-ROOTLESS](references.md#theos-rootless) · [iOS signing and device boundaries](ios-device-boundaries.md)

## Android implementation families

Magisk's v24.0 changelog records the introduction of Zygisk. The pinned sample header identifies API version 5 and defines callbacks around app and server process specialization, the stage that applies process-specific identity and restrictions. These are lifecycle and deployment surfaces. The same header separately exposes JNI native-method and PLT registration primitives. Their presence in the header establishes interface availability in that snapshot. A module can participate in specialization without altering a method or using either primitive. [MAGISK-24](references.md#magisk-24) · [ZYGISK-API](references.md#zygisk-api)

The archived XposedBridge ART branch stores method callbacks, connects the first registered callback for a selected method to a native bridge, and dispatches before and after callbacks with a path to the original. Removal at the Java callback-list layer is observable in the source. Restoration of a native entry or release of all runtime state requires separate evidence. The historical bridge includes Dalvik- and ART-specific paths. Its API names do not establish compatibility across new runtimes, successor projects or builds with different inlining and compilation modes. [XPOSED-BRIDGE](references.md#xposed-bridge)

The controlled ART TI experiments use supported [method-entry events](techniques/android-art-method.md) and [class redefinition](techniques/android-art-redefinition.md). They identify specific runtime results under a debuggable app's authority. They do not validate modified-device modules. For related native surfaces, see [JNI native binding](techniques/android-jni-binding.md) and [Android ELF binding](techniques/android-elf-binding.md).

## Use evidence that matches the claim

| Claim | Useful observation | Remaining question |
| --- | --- | --- |
| Code is present | Authorized image or module inventory and versioned artifact identity | Whether a particular dispatch point changed |
| A dispatch point differs | Loaded entry, slot, selector implementation or managed method compared to the exact baseline | Whether an invocation traversed the changed path |
| A call used that path | Controlled call with a debugger stop, trace or independent counter | Whether the change was authorized or malicious |
| A configuration allowed it | Exact signed package, profile or runtime authorization, and active policy | Whether and when the chosen invocation occurred |

In-process measurements depend on the same runtime whose behavior they report. An external observer needs its own authorized access, a version-matched baseline and a reliable association with the selected process and call. An unfamiliar module name or different path can be explained by an approved development tool, compatibility provider or package layout. Signature evidence, App Attest, Play Integrity and device-state signals answer their respective policy questions. They supply no per-call trace of these surfaces.

## Evidence and open work

**Source reviewed.** The named projects were compared using their upstream documentation and pinned source. There is no new live deployment result for a modified device. Device-specific coverage still needs an exact OS build, CPU ABI, package and boot state, runtime build, a controlled unmodified call and a positive lifecycle test. The [framework map](frameworks.md) connects this review with the mechanisms already covered in the book.
