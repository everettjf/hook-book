# iOS Network Extension packet tunnel providers {#ios-network-extension}

A packet tunnel provider receives traffic routed into its configured virtual interface. It runs under an iOS extension contract and can carry those packets through an approved tunnel. Its scope comes from routing and provider configuration.

## Origin

**Documented.** Apple's technote TN3134 records provider types, packaging, and deployment restrictions. It dates the iOS packet tunnel app-extension contract to iOS 9.0 and says per-app mode requires a managed device. The technote itself was first published in September 2022. The provider API defines the packet-flow object. This is a supported system extension point, distinct from a third-party code-loading mechanism. [APPLE-NE-DEPLOY](../references.md#apple-ne-deploy) · [APPLE-NE-TUNNEL](../references.md#apple-ne-tunnel)

## Example

**Planned controlled-network fixture.** Sign an app and its packet tunnel extension for an explicitly authorized device. Use two test-owned endpoints and record a request identifier, selected routes, the provider-session state, and server receipt. Include one destination that is part of the intended tunnel route and one that the test config leaves outside. Repeat after stopping the provider. Verify the expected reachability through the app and servers independent of the packet observer. Keep real user traffic outside this fixture.

## Mechanism

```text
Baseline   app flow ---> system routing -----------------> destination
Active     app flow ---> selected route ---> tunnel provider ---> tunnel peer
Control    app flow ---> excluded route -----------------> destination
```

The containing app and the provider extension have separate roles. Under the packet tunnel contract, the system supplies a virtual interface and a packet-flow API. The provider's tunnel transport carries traffic to its peer. The control path uses the framework's configuration and lifecycle. App proxies, content filters, DNS proxies and packet tunnels expose different units of observation and have different deployment tables. The [macOS provider comparison](macos-network-extension.md) includes SDK controls for classes unavailable on iOS. An app extension such as a share action has a different host request and lifecycle. [APPLE-NE-DEPLOY](../references.md#apple-ne-deploy) · [APPLE-NE-TUNNEL](../references.md#apple-ne-tunnel) · [APPLE-APP-EXT](../references.md#apple-app-ext)

Required conditions include an applicable entitlement, valid signing and packaging, matching device and OS versions, and a permitted active configuration. Record device management separately from binary CPU architecture and from which routes are selected. A simulator test does not establish which signing and deployment conditions hold on a physical device. [APPLE-NE-ENTITLEMENT](../references.md#apple-ne-entitlement) · [IOS-SIGNING](../references.md#ios-signing)

## Detection

```text
[Approved profile and route baseline] ---> [Configuration observer]
                                                   |
                                            expected traffic
                                                   v
[App request ID] ---> [Provider packet record] ---> [Test server record]
```

An authorized configuration observer can report which provider and networking policy are active. A matched same-run packet observation and test-server receipt can support an execution claim for a selected flow. A provider-side packet capture has the trust boundary of that provider and its OS-supplied interface. An independent server record has the trust boundary of that server and covers only traffic it receives. Encrypted payloads remain subject to their protocol protections.

Normal VPN operation and enterprise-managed per-app routing can explain why traffic changes interface. Provider activation alone establishes neither observation of a particular flow nor malicious intent. An excluded route, reconnect, or address-family difference can explain gaps. Test IPv4 and IPv6 as separate cases if both are relevant.

## Lifecycle and limits

Record startup and stop completion, app and provider identity, route restoration, and server reachability for the two controlled destinations. Treat reconnect and provider replacement as state transitions. Report the data plane and configuration plane separately when one is unavailable. **Unverified live.** No entitled iOS hardware deployment or network measurements are recorded. [Import-slot rebinding](ios-imported-binding.md) works at an intra-process call boundary and answers a different question.
