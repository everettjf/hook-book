# Android DEX class loading and interface proxies {#android-class-loading}

The same binary class name can designate different types when defined by different class loaders. An interface proxy is a separate indirection: it sends interface calls made on the proxy instance to an invocation handler.

## Origin

**Documented.** Android documents `InMemoryDexClassLoader` from API 26 and the platform's Java `Proxy` API. The JVM specification explains the defining loader as part of class identity. Android's `d8` documentation explains compilation to DEX. Compilation, defining a class, and invoking a method through a proxy are separate stages. [ANDROID-DEX-LOADER](../references.md#android-dex-loader) · [ANDROID-PROXY](../references.md#android-proxy) · [JVM-CLASS-IDENTITY](../references.md#jvm-class-identity) · [ANDROID-D8](../references.md#android-d8)

## Example

**Observed in shell ART on an Android 15 ARM64 emulator.** Two fixture-owned DEX files contain the same provider class name. Two child loaders define distinct classes and share an interface defined by their parent. The providers return 6 and 8. A proxy for the second provider returns 9 and records one invocation. A direct call on that provider again returns 8. The fixture stores the hashes of both DEX artifacts and also verifies that the two class definitions are not interchangeable as instances. [Experiment record](../experiments.md#android-class-loading)

```sh
ANDROID_SERIAL=emulator-5580 sh experiments/android-class-loading/run.sh
```

Set `ANDROID_HOME` and `JAVA_HOME` first. Both DEX artifacts are compiled locally from the fixture. The test runs under a selected emulator's shell, with no APK deployment.

## Mechanism

```text
Name + loader A ---> class A -----> implementation A
Name + loader B ---> class B -----> implementation B
Shared interface -> proxy handler -> selected implementation
Direct reference -----------------> selected provider
```

The defining loader participates in class identity. Delegation matters because a loader may return a parent's class rather than defining its own. In the test only the child DEX files define the provider. The contract interface is visible to both through their parent. Loading a second definition leaves the first definition intact.

The proxy implements the shared interface and receives calls made on that proxy. It forwards to an explicitly held provider reference and preserves the cause of a failed reflective invocation. A caller holding the concrete provider can dispatch without taking the proxy path. Dynamic proxies have interface visibility and signature constraints. The fixture is single-threaded and uses only a scalar result. [ANDROID-PROXY](../references.md#android-proxy)

The alternate input is separately compiled. [Build-time bytecode transformation](android-static-dex.md) changes an artifact before its classes are defined. Runtime redefinition changes a loaded class under a supported runtime interface. Android 14 adds file-based dynamic-code-loading constraints for affected app targets. The shell fixture uses an in-memory loader and does not evaluate that production policy. [ANDROID-DCL14](../references.md#android-dcl14) · [ART method interception](android-art-method.md)

## Detection

```text
[Approved DEX identity and defining loader] ---> [Class identity]
                                                       |
[Known interface call] ------------------> [Proxy handler and provider result]
```

An offline observer can attribute a class definition to a DEX artifact. An authorized in-process observer can identify the actual defining loader and whether the specific receiver is a generated proxy. Only a traced or instrumented call establishes that a handler was used. A same-process observer still trusts the runtime and process holding the objects.

Modular apps, plugin systems and test doubles can legitimately use different loaders and proxies. A matching class name or the presence of a proxy class leaves target invocation and approval open. A method-entry observer may also miss the specific path if it keys on the wrong defining loader.

## Lifecycle and limits

Restore the client to a direct provider reference when the test ends. Release references or terminate the test process as appropriate. This fixture does not measure class unloading, existing APK class-loader behavior, optimized transformations or inspected DEX registration across vendor builds. Compare with [Binder dispatch](android-binder-boundary.md) and [JNI method binding](android-jni-binding.md).
