# iOS Swift dispatch and dynamic replacement {#ios-swift-dispatch}

Swift can call a function directly, dispatch a protocol requirement through a conformance, or resolve an entry through a dynamic replacement mechanism. The language-level name alone does not identify which of those paths the compiler emitted.

## Origin

**Documented.** The Swift project's SIL instruction reference describes witness-method lookup, dynamically replaceable function references, and references from a replacement to its previous implementation. The 2018 Swift Forums pitch is historical design context. The fixture uses the underscored `@_dynamicReplacement(for:)` attribute supported by the tested compiler. An underscored feature can change across releases. [SWIFT-SIL](../references.md#swift-sil) · [SWIFT-REPLACEMENT-PITCH](../references.md#swift-replacement-pitch)

## Example

**Observed on an ARM64 iOS 27.2 simulator.** The fixture executes a direct control, an existential control with two conformances, and a generic control alongside one dynamic function. With the alternate executable, the dynamic result changes from 6 to 7 and both the original and replacement counters are one. Direct and protocol results remain 6 and 6/8. A new baseline launch restores the dynamic result and zero replacement calls. The compiler listing includes a witness lookup and a reference to a previous implementation. [Experiment record](../experiments.md#ios-swift-dispatch)

```sh
BOOK_SIMULATOR_ID=<booted-simulator-id> sh experiments/ios-swift-dispatch/run.sh
```

### Relate SIL to the linked caller {#swift-optimization-controls}

**Observed with Swift 6.4.2 at `-Onone` and `-O`.** The runner inspects the replacement executable for each optimization level, then launches baseline, replacement and restored configurations on iOS Simulator. The existential receives its conformer from a branch driven by the executable's input. The generic call supplies a concrete type at its call site.

| Call | `-Onone` | `-O` |
| --- | --- | --- |
| Existential `viaProtocol` | Opens the existential, then calls through a witness | Keeps the witness call for the selected runtime conformers |
| Generic `viaGeneric(Doubler(), input)` | Calls an unspecialized generic entry with an indirect witness call | Uses a specialization with arithmetic in SIL and no witness lookup in that body |
| Direct `directScore` | Calls a separate native entry | Has the same native address as the generic specialization in this build |
| Dynamic `scoreDynamic` | Calls the replaceable entry and checks for a replacement | Retains the replaceable entry and check |

The optimized executable has both the specialization and direct function symbol at one address, and the native caller reaches that address twice. The unspecialized generic body in the same image still contains a witness call. The known call in `main` uses the specialization. A reader needs the calling instruction to connect a symbol or method body in the file to a particular route. [Fixture transcript](../experiments.md#ios-swift-dispatch)

## Mechanism

```text
Direct     call ----------------------> selected compiled function
Protocol   call ---> witness lookup --> conformance implementation
Dynamic    call ---> replaceable ref -> replacement ---> previous version
```

SIL is Swift's intermediate representation before native code generation. In the fixture, the emitted `witness_method` instruction resolves a protocol requirement via the associated conformance. The compiler can specialize or devirtualize other call sites. A generic constraint, an existential value, and a concrete type can therefore produce different native paths even when the source method name is identical. [SWIFT-SIL](../references.md#swift-sil)

The replacement image contains an explicit association with a declaration marked dynamic. In the fixture's replacement body, a compiler-generated previous dynamic reference reaches the original behavior. Both native replacement builds reference `swift_getFunctionReplacement` from the replaceable entry and `swift_getOrigOfReplaceable` from the previous-implementation thunk. The pinned Swift 6.3 runtime source provides one implementation reference. Its original-call helper sets thread-local state that the replacement check can consume. The measured Apple Swift 6.4.2 build supplies the linked-call and runtime evidence. [SWIFT-REPLACEMENT-RUNTIME](../references.md#swift-replacement-runtime)

The result applies to the explicitly declared dynamic function and its replacement. Ordinary class virtual dispatch, protocol dispatch and an Objective-C message send use separate resolution rules. The compiler and interop mode affect which path executes.

## Detection

```text
[Exact compiler, module and optimization] ---> [SIL and image inspection]
                                                       |
[Known input] --------------------------------> [Original and replacement counters]
```

The offline observer can identify compiler intent in the SIL and exact image. An authorized runtime observer can correlate the declaration, original and replacement counters, and known input. The process self-report has the test process's trust boundary. The exposed declaration may have distinct mangled symbols or reference shapes across module and optimization contexts.

Development tooling and a legitimate alternate build can contain dynamic replacement metadata. A dynamic-function reference alone does not establish selection of a replacement. An optimization that changes the calling path can invalidate a baseline built from a different configuration.

## Lifecycle and limits

For each optimization level, the fixture builds baseline and replacement binaries for the same simulator target. It tests removal by launching the unmodified baseline again. Runtime removal, concurrent activation, physical device policy, ABI stability, and deployment for a signed app remain open. Compare with [Objective-C receiver changes](ios-object-dispatch.md) and [dyld interposition](macos-dyld-interposition.md).
