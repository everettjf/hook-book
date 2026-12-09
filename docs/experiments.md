# Experiments and environment records {#experiments}

Observations belong to the named fixture and environment. The commands rebuild the fixtures in temporary directories. The linked transcripts record the evidence behind this edition.

## Windows {#windows}

**Unverified.** No confirmed Windows guest and toolchain were available. The next test needs a pinned Windows build, architecture, compiler, policy state, wrapper and original counters, and a post-detach trace.

## macOS {#macos}

**Observed live replacement.** macOS 27.2 (26B123) on arm64, Xcode 27.2 (27B52), macOS SDK 27.2, Apple Clang 21.0.0. Both ARC builds used one thread. The `-O0` and `-O2` runs agreed on baseline, wrapper and original counts, unchanged sibling method and restoration. [Build and run](techniques/macos-objc-imp.md#example)

~~~{.evidence file="macos-objc-imp"}
~~~

## iOS {#ios}

**Observed binary inspection and unmodified simulator execution.** Built with the iOS Simulator 27.2 SDK and Apple Clang 21.0.0, deployment target iOS Simulator 17.0, arm64, `-O1`. Chained fixups used `__DATA_CONST/__got` for the provider import. The classic configuration exposed a lazy pointer section. Both had a separate direct call to the local control. Both ran unmodified on iOS Simulator 27.2 (24B8117, model iPhone19,3) and reported imported value 6 and local control value 13. The resolved slot itself, slot mutation and physical device support remain open. [Build and inspect](techniques/ios-imported-binding.md#example)

~~~{.evidence file="ios-imported-binding"}
~~~

## Android {#android}

**Observed method-entry events.** The dedicated Android 15 API 35 ARM64 Google APIs emulator used system image revision 9, ART APEX version code 350820300, emulator 37.2.13.0, JDK 21, build tools 35.0.1 and NDK 29.0.14206865. A debuggable app's counter advanced on its chosen method, stayed unchanged on its sibling, and stayed unchanged after disabling events while the selected method continued to return the baseline value. Its non-debuggable twin reached the call and raised `SecurityException` when requesting attachment. This run leaves transformation, optimized execution modes, and physical-device coverage open. [Build and run](techniques/android-art-method.md#example)

~~~{.evidence file="android-art-method"}
~~~
