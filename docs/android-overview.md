# Android overview {#android-overview}

Select the Android boundary that owns the call. A managed call depends on ART and the defining class loader. A native call can pass through JNI or a bionic-managed import. A service request can cross Binder. Each requires a different baseline and observer.

## Start with a managed call and follow it outward

Read [ART method interception](techniques/android-art-method.md) for an owned-app method-entry observation and a non-debuggable attachment control. [Live class redefinition](techniques/android-art-redefinition.md) separates an already active frame from later invocations and shows why a requested package compiler filter alone cannot identify the frame’s execution mode. [Class loading and proxies](techniques/android-class-loading.md) shows why a class name and method name alone leave the defining loader and receiver unspecified. Use [build-time transformation](techniques/android-static-dex.md) to study a change made before package installation and process startup.

At the native boundary, compare [JNI registration](techniques/android-jni-binding.md) with [ELF binding and bionic namespaces](techniques/android-elf-binding.md). The JNI fixture compares shell ART and a signed APK using the same native libraries, and checks what changes when a native thread looks up an app class. A namespace denial and an absent library have separate controls in the APK experiment. For calls to another service, follow [Binder dispatch](techniques/android-binder-boundary.md) and distinguish a local interface path from a transaction through the driver. The lifecycle run tests a dead remote proxy and its replacement using the same service binding.

## Tie observation to the Android build and collector

[Dalvik and ART method tracing](techniques/android-method-tracing.md) compares historical runtime source with an ART trace of normal and exceptional exits. [App trace marks](techniques/android-app-trace.md) show the relationship between code in the app and the served trace. [Kernel observation](techniques/android-kernel-observation.md) records a scheduling case from a specific emulator. Kernel interfaces, permitted probes and vendor policy vary by device and build. [Native ptrace stops](techniques/android-ptrace-signals.md) compares debugger decisions and signal handlers in a measured Android shell context. Desktop Linux instrumentation has its own evidence record.

Capture the Android API and build, CPU ABI, app debuggability, runtime and compilation mode, loader context and observer permissions where relevant. [Deployment boundaries](deployment-boundaries.md#android-implementation-families) covers frameworks that change how code reaches a process. Use the [experiment log](experiments.md) and [coverage matrix](coverage.md#research-gaps) to distinguish measured emulator behavior from pending native backend, vendor device and compilation-mode comparisons.
