# macOS Objective-C forwarding and proxies {#macos-objc-forwarding}

An unresolved Objective-C message can be redirected to another receiver or represented as an invocation for a proxy to handle. Both paths can reach the same provider without changing its implementation pointer.

## Origin

**Documented.** Apple documents fast forwarding on `NSObject` through `forwardingTargetForSelector:` and full invocation processing through `NSProxy`, `methodSignatureForSelector:`, and `forwardInvocation:`. The interface documentation establishes the dispatch model. It does not determine the first version of each implementation. [APPLE-OBJC-FAST](../references.md#apple-objc-fast) · [APPLE-OBJC-PROXY](../references.md#apple-objc-proxy)

## Example

**Observed on macOS 27.2 ARM64.** A fixture owns a provider that doubles 3, a fast forwarder that selects the provider, and a full proxy that invokes the provider and adds one. Direct and fast calls returned 6. The full proxy returned 7. A second direct call returned 6. The provider logged four calls, while each forwarding route logged one. The results agreed at `-O0` and `-O2`. [Experiment record](../experiments.md#macos-forwarding)

```sh
sh experiments/macos-objc-forwarding/run.sh
```

## Mechanism

```text
Direct  receiver lookup ---> provider implementation
Fast    unresolved selector ---> alternate receiver ---> provider
Full    unresolved selector ---> method signature ---> invocation ---> provider
                                                              |
                                                    proxy selects result
```

The fast hook returns a new receiver for an unrecognized selector. Message delivery resumes for that receiver. The full proxy provides the method signature and can process an invocation representing the arguments and return. The fixture handles only one scalar signature. A mismatched signature can misinterpret arguments or the return value. Unsupported selectors should follow the runtime's normal failure or forwarding contract. [APPLE-OBJC-FAST](../references.md#apple-objc-fast) · [APPLE-OBJC-PROXY](../references.md#apple-objc-proxy)

Forwarding operates where ordinary dispatch has not supplied a method. A different object or selector can take a different path. The same receiver can also implement its own methods that bypass the proxy route. The fast route can recurse if the replacement ultimately redirects to the same receiver. Holding a strong backing reference defines object lifetime for this fixture. For asynchronous use, verify invocation ownership, reference retention and thread requirements separately.

## Detection

```text
[Expected receiver class and selector] ---> [Known message]
                                                |
                                  [Fast callback / full invocation counter]
                                                |
                                      [Provider counter and result]
```

A fixture observer with in-process access can exercise a known selector and compare provider and dispatch counters. Trace an authorized invocation if independent evidence is needed. A query that finds a class method implementation can miss the per-receiver forwarding decision. Check the receiver, selected method, actual provider and any dynamic resolver before interpreting evidence.

Legitimate proxies, dependency injection, remote objects and framework adapters can produce forwarding routes. A forwarded message does not establish replacement of an IMP. Its absence does not rule out a direct wrapper method or a runtime implementation change. [Objective-C IMP replacement](macos-objc-imp.md)

## Lifecycle and limits

Remove the test wrapper by giving subsequent callers the original provider and releasing the wrapper after outstanding calls complete. This example uses a single thread, a scalar result and no delayed invocation storage. The direct-again control covers the provider path after both observations. Retained invocations, exception propagation, structure returns, arm64e, and Swift bridges remain separate validation cases.
