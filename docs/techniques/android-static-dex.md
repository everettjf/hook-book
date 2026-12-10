# Android build-time bytecode transformation {#android-static-dex}

A build can change the bytecode supplied to Android before the app is installed. The runtime then defines the class from the changed artifact. This produces different behavior without changing a previously loaded method.

## Origin

**Documented.** The Java Class-File API provides class file parsing, generation and transformation. Android's `d8` compiles Java bytecode into Dalvik Executable (DEX) bytecode. The AOSP DEX reference documents class definitions, method metadata and the storage of executable code. These sources describe different artifacts and establish the contract for this specific pipeline. [JAVA-CLASSFILE-25](../references.md#java-classfile-25) · [ANDROID-D8](../references.md#android-d8) · [ANDROID-DEX-FORMAT](../references.md#android-dex-format)

## Example

**Observed on an API 35 ARM64 emulator.** A Java 8 target build produces one fixture class and its caller. A JDK 25 host transformer changes one integer return in the original `Score.value(I)I` class file. It preserves the existing multiplication and adds one to the result before return. The caller's class file is byte-for-byte identical in both build inputs. Each input goes through `d8`, packaging and signing.

The DEX disassembly shows the added integer addition only in the selected method. The sibling method keeps its original code and returns `13`. Fresh installs return `6`, `7` and `6` as the runner selects the original, changed and original APK. Both APK signatures verify and report the same test signer certificate digest. Both the class-file hashes and the DEX hashes differ. [Experiment log](../experiments.md#android-static-dex)

```sh
ANDROID_SERIAL="$EMULATOR_SERIAL" sh experiments/android-static-dex/run.sh
```

Set `ANDROID_HOME` and `JAVA_HOME` to the tested SDK and a JDK with the Class-File API. Use a dedicated API 35 ARM64 emulator. The temporary APKs contain only the fixture's own code.

## Mechanism

```text
Baseline   source -> original class file -> d8 -> original DEX -> load -> result
Changed    source -> original class file -> transform return
                                              |
                                              v
                                             d8 -> changed DEX -> load -> result
```

The transformer matches the owning class, method name and descriptor. It inserts code while the previous result is on the JVM operand stack, preserves the original computation, and verifies the new class file. The method's external signature is unchanged. `d8` translates this stack-based code to register-based DEX instructions. The example rewrites the input class file. A direct DEX rewriter would instead have to preserve DEX-specific structures such as register counts, branch targets, try blocks and indexed references. [JAVA-CLASSFILE-25](../references.md#java-classfile-25) · [ANDROID-DEX-FORMAT](../references.md#android-dex-format)

A separately loaded class, a copy already inlined into an independently built caller, or a path with no call to the selected method can behave differently. R8 optimization, desugaring and build variants influence what code reaches the final DEX. The experiment uses `d8` without an R8 shrinking pass. The restoration comes from installing the original artifact in a fresh process. [ART class redefinition](android-art-redefinition.md) changes a definition that is already live, while [class loading](android-class-loading.md) can introduce a second definition with a distinct defining loader.

## Detection

```text
[Approved build inputs and signing identity]
                       |
          [Independent artifact comparison]
                       |
           [Class, descriptor, DEX code]
                       |
           [Known input and outcome]
```

An offline observer needs access to the exact built APK and an approved baseline for its build variant. Compare the DEX digest and the selected method body, along with the signer and the validation result. A package signature authenticates the signed artifact under its signing scheme. Two different artifacts can carry valid signatures from the same signer, as seen here. Generated code, desugaring, coverage instrumentation and compiler changes can explain byte differences. A result comparison supplies execution evidence only for that invocation. [ANDROID-APK-V2](../references.md#android-apk-v2) · [Detection methodology](../detection.md)

An authorized runtime observer can identify the loaded class and compare a controlled outcome with the baseline. It needs a matching package, process, defining loader and method. In-process signals share the trust of the app and runtime. An offline body comparison leaves JIT and AOT execution paths, runtime replacement and calls that chose another class outside its view.

## Lifecycle and limits

The lab verifies its own APKs after signing, installs each into a clean package state and removes the package after the call. A deployment must preserve the supported signing and update policy and retire stale code and related state. This single-method example uses one app process per run. It does not test in-place package updates, methods with complex control flow or exception handlers, direct DEX rewriting, optimized caller coverage, or physical-device behavior.
