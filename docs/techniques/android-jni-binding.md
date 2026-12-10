# Android JNI native method binding {#android-jni-binding}

The Java Native Interface (JNI) maps a managed native declaration to code in a library. Name-based lookup and explicit registration can select different implementations for the same declaration in separate runs.

## Origin

**Documented.** The JNI specification defines native method registration and an ordered interface function table. Android's JNI guidance describes its loading conventions and recommends explicit registration during `JNI_OnLoad` for most applications. The specification is an interface contract. Android's implementation, managed runtime mode, and particular app build are separate evidence. [JNI-21](../references.md#jni-21) · [ANDROID-JNI](../references.md#android-jni)

## Example

**Observed in a shell-launched ART process.** The fixture compiles one DEX class with `score(int)` and two NDK libraries. Both libraries export the conventional JNI name. The registration variant also declares a separate native entry during `JNI_OnLoad`. Fresh emulator processes returned 6, 7, and 6 for the baseline, registered, and restored runs. The unrelated managed control returned 13 each time. The registration variant's wrapper delegates to the fixture's original function. [Experiment log](../experiments.md#android-jni)

```sh
ANDROID_SERIAL=emulator-5580 sh experiments/android-jni-binding/run.sh
```

Use a dedicated API 35 arm64 emulator, the Android SDK and the named NDK release. Set `JAVA_HOME` to a JDK with Java 8 cross-compilation support. The default mode runs under the emulator's shell context.

### APK and loader controls {#apk-and-loader-controls}

Set `BOOK_JNI_APK=1` to test the same two compiled native libraries from both shell ART and an installed, signed APK. The runner compares each archive member with its shell counterpart byte for byte. The application loads one library by name per fresh process. The APK logged a non-shell UID, an application `PathClassLoader` and the same 6, 7, 6 sequence. The conventional function ran once in every app phase. Only the registered phase added one wrapper call. A managed input-derived control in the shell and the app's managed control in the APK both returned 13. [APK and shell transcript](../experiments.md#android-jni-apk)

The application also tests two lookup contexts. A JNI call made from the managed class resolves the app class and compares it with the caller's class object. In a new native thread attached with `AttachCurrentThread`, the same lookup returns no class and leaves an exception pending. The fixture clears that expected exception, verifies that `java.lang.Object` still resolves, and calls the app's static control using a global class reference created on the Java-originated call. The native thread detaches before exit. The Java-originated call joins it and then releases the reference. This isolates a class lookup failure from a failure to attach or to use JNI services. [ANDROID-JNI](../references.md#android-jni) · [JNI-21](../references.md#jni-21)

## Mechanism

```text
Name binding  managed declaration ---> runtime lookup -------> named native entry
Registration  managed declaration ---> registered function --> wrapper ---> named entry
Other path    native caller --------------------------------> direct native call
JNI services  native code ---> JNIEnv function table -------> VM service
```

Registration associates the declaring class, method name and JVM descriptor with a native implementation. The descriptor `(I)I` denotes one integer parameter and an integer return type. The native ABI for this ordinary JNI method also includes the thread's JNI environment and a class reference for this static method. Instance natives receive an object reference. The function signature and class loader must match the intended declaration. During `JNI_OnLoad`, Android supplies the loader context for the library load, which is how the registration variant finds its target class. A fresh attached native thread without a Java frame uses a different lookup context. The explicitly passed global reference identifies an existing class independently of a fresh name lookup. [ANDROID-JNI](../references.md#android-jni) [JNI-21](../references.md#jni-21) · [ANDROID-JNI](../references.md#android-jni)

The `JNIEnv` interface governs calls in the opposite direction, from native code into VM services. It is associated with a thread. JNI checking modes can use an alternate table, so multiple valid table addresses can exist. A detector aimed at one registered native method and a detector checking the JNI service table answer different questions. A direct native call or invocation under another defining loader can fall outside the chosen observation. [ANDROID-JNI](../references.md#android-jni)

## Detection

```text
[Approved DEX and dependency identity] ---> [Offline inspection]
                          |
                     issued test call
                          v
[Fixture result] <--- [managed-to-native boundary] ---> [authorized trace]
```

The binary observer can verify an exported symbol even when explicit registration directs calls through a different code address. Couple static evidence with observed inputs and return values, or with an authorized trace and an exact runtime and class identity. An application-level check trusts the process supplying counters. An external observer also needs the runtime and ABI context to interpret what it sees.

Legitimate registration, compiler and linker changes, and JNI checking modes can explain a different binding or table. Absence of a conventional export does not rule out a registered method. Static symbol inspection cannot identify the active registration by itself.

## Lifecycle and limits

Record target API, ART build, ABI, declaring loader, library identity, and registration result. Follow exception handling, thread and reference lifetime rules. The fixture restores baseline by starting a fresh process that loads the baseline library. It does not exercise unregistering a live mapping, replacing a live production method, alternate defining loaders or CheckJNI. The app result covers the recorded package and emulator. System apps, vendor changes and physical devices need separate evidence. Compare with [ART method events](android-art-method.md) and [ELF symbol binding](android-elf-binding.md).
