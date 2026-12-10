# macOS Network Extension filtering and proxy boundaries {#macos-network-extension}

A Network Extension can act at a socket flow, a packet, a DNS exchange, a routed tunnel interface or a URL request. Each boundary has its own configuration and evidence. The same successful client request can traverse different paths.

## Origin

**Documented.** Apple's TN3134 lists the packaging and minimum deployment versions for each provider. It first appeared in September 2022, and the August 2025 revision added the URL-filter deployment table. TN3120 defines supported packet tunnel uses and points content filtering, DNS handling and transparent proxying toward their respective contracts. These records document shipped interfaces and deployment guidance. They do not establish the first use of these interception patterns. [APPLE-NE-DEPLOY](../references.md#apple-ne-deploy) · [APPLE-NE-EXPECTED](../references.md#apple-ne-expected)

## Example

**Observed at build and metadata level.** Xcode 27.2 built six small macOS programs that retrieve Objective-C class or Swift type metadata without creating providers. All six ran on macOS 27.2 arm64 and printed the corresponding type name. The iOS Simulator SDK accepted the flow filter, DNS proxy, packet tunnel and URL-filter types and rejected the packet filter and transparent proxy as unavailable on iOS. The Swift URL-filter probe was also rejected when built with macOS 15.0 as its deployment target and no availability guard. [Experiment record](../experiments.md#apple-networkextension-surfaces)

```sh
sh experiments/apple-networkextension-surfaces/run.sh
```

A live follow-up needs two owner-controlled endpoints. Keep the unselected destination as a negative control. Capture the active configuration, which callback consumed the test request, the callback decision and independent endpoint receipt. Repeat after stopping the provider. The compile and metadata experiment leaves system authorization and that data-plane test open.

## Mechanism

| Surface | Unit of observation or decision | Applicable macOS packaging in TN3134 |
| --- | --- | --- |
| Flow filter | A new flow and data requested under the flow verdict | System extension from 10.15 |
| Packet filter | A packet presented to a filter callback | System extension from 10.15 |
| DNS proxy | An eligible DNS flow | System extension from 10.15 |
| Transparent proxy | A matching network flow selected by rules | App Store app extension or system extension from 10.15 |
| Packet tunnel | An IP packet routed to the tunnel interface | App Store app extension from 10.11 or system extension from 10.15 |
| URL filter | An eligible URL request evaluated by the system | App extension from 26.0 |

These are deployment minima. A newer class or method on the same surface can have its own API availability. TN3134 distinguishes the user-context lifetime of an app extension from the global context of a system extension. Packaging, entitlements, signing, policy approval and active configuration each need their own check. [APPLE-NE-DEPLOY](../references.md#apple-ne-deploy) · [APPLE-NE-ENTITLEMENT](../references.md#apple-ne-entitlement)

```text
Baseline   test client -> ordinary network path -> endpoint

Filter     test client -> flow or packet verdict -> allowed path or drop
Proxy      test client -> eligible DNS or network flow -> proxy destination
Tunnel     test client -> selected IP route -> virtual interface -> tunnel peer
URL        eligible URL request -> OS policy lookup -> request or rejection
```

A flow filter can permit or deny a flow and can request delivery of data for a further decision. A packet filter gets packet bytes under its callback contract and can allow, drop or delay the selected packet. Keep the callback's buffer and context within their documented lifetimes. Even when both filters are deployed, a verdict at one evaluation point has its own scope. [APPLE-NE-CONTENT](../references.md#apple-ne-content) · [APPLE-NE-PACKET-FILTER](../references.md#apple-ne-packet-filter) · [APPLE-NE-EXPECTED](../references.md#apple-ne-expected)

For transparent proxying, an unclaimed flow can proceed directly to its original destination. Apple's flow-copying documentation gives different behavior for an app proxy or DNS proxy that declines an offered flow. A DNS proxy receives eligible DNS flows. It does not imply visibility into an application's internal cache, every encrypted resolver or every connection to a literal IP. A packet tunnel carries IP traffic on its selected routes to a tunnel peer. Apple treats system-wide content filtering as a separate use case. [APPLE-NE-TRANSPARENT](../references.md#apple-ne-transparent) · [APPLE-NE-FLOW-COPY](../references.md#apple-ne-flow-copy) · [APPLE-NE-EXPECTED](../references.md#apple-ne-expected)

The URL filter applies at supported URL request APIs such as WebKit and `URLSession`, with a participation API for other clients. The documented architecture uses an on-device Bloom filter and a private information retrieval (PIR) lookup when needed. The Bloom filter can quickly exclude URLs outside its set, while a possible match requires a second check. This policy decision is distinct from trying to reconstruct an HTTPS URL from arbitrary packet bytes. [APPLE-NE-URL](../references.md#apple-ne-url)

## Detection

```text
[Authorized configuration observer] -> enabled provider and rules
[Test client request] -> chosen surface -> provider or OS verdict
                                   |
                        [Independent endpoint outcome]
```

The configuration observer can establish deployment and policy state with suitable administrative access. A cooperative provider can report the eligible flow or packet and what it decided, subject to its logging policy and data-access restrictions. An endpoint under separate control can report whether it received the request. Correlate them using a controlled request identifier, endpoint and collection interval. Observer access to its own logs cannot establish all network activity.

A DNS lookup without a subsequent connection, a transparent proxy's direct fallback, excluded tunnel routes or use of a different URL request API can all explain otherwise surprising telemetry. Network policy installed by a VPN, enterprise access tool or parental-control app can produce comparable signals. An authorized verdict is a separate finding from evidence that the selected request was blocked.

## Lifecycle and limits

Record the target OS and provider bundle, whether it runs in user or global context, route or match rules, both address families if relevant, and actual activation. When removing a test configuration, verify restored reachability for its selected and excluded destinations. Track pending flow operations and delayed packets across stop, rule reload and disconnect. The probe did not activate providers, validate entitlements, generate traffic or measure overhead. A runtime test requires an authorized signed deployment. For a distinct routing comparison see the [iOS packet tunnel chapter](ios-network-extension.md).
