# macOS Endpoint Security events and authorization {#macos-endpoint-security}

Endpoint Security lets an authorized macOS client receive reports about selected operating-system events. For authorization events the client can also participate in the system's decision. Its event stream answers questions about operations the system reports.

## Origin

**Documented.** Apple shipped Endpoint Security in macOS 10.15 and presented the client model, permissions, and event lifecycle at WWDC20. The SDK headers give the version and availability of individual events or fields. The framework is a supported policy and observation interface. It does not modify a target function body. [APPLE-ES-WWDC](../references.md#apple-es-wwdc)

## Example

**Planned authorized fixture.** Launch a test-owned executable that prints a unique per-run token. Use a notification-only Endpoint Security client to collect the subscribed execution event. Compare the reported executable identity and launch interval with the harness output. Then execute an in-process function that emits another token but starts no new executable. The independent harness verifies that both actions occurred. A later authorization test can use a disposable isolated system and a single test executable with an explicit allow policy.

## Mechanism

```text
Base          execution request ---> OS operation ---> result
Notification execution request ---> OS operation ---> result
                                          |
                                     reported event
                                          v
                                      ES client
Authorization request ---> system authorization ---> OS outcome
                                      ^     |
                                      |     v
                                    reply  ES client
```

Subscribe to specific event types. A notification records an event under its contract and takes no authorization response. An authorization request includes a deadline and requires the supported response for that type. Cache policy and muting influence which requests or observations reach a client. A callback that is too slow can affect reliability, so record handler latency and queue health before interpreting missing records. [APPLE-ES-WWDC](../references.md#apple-es-wwdc) · [APPLE-ES-DEADLINE](../references.md#apple-es-deadline)

The observer's deployment needs the Endpoint Security entitlement and system permissions, including Full Disk Access under Apple's documented client path. Record TCC authorization, signing state and client-creation results separately. A system extension is one deployment model. An event's availability also depends on OS version. The SDK used for this review was macOS 27.2. This review did not establish physical host coverage for every supported architecture.

## Detection

```text
[Known fixture execution and identity] ---> [Correlation]
                                                 ^
                                                 |
[macOS event source] ---> [Entitled ES client] ---+
                           subscription, gaps
```

A client trusts the operating-system event source, its subscription and mute configuration, the interpretation of message fields, and the correlation of event identity with the test. Preserve a per-client and per-event-type baseline for `seq_num` and a per-client baseline for `global_seq_num` where available. Compare within a continuous client interval. The public `seq_num` page and the macOS 27.2 SDK header use different wording for the minimum message version. This book leaves that boundary unresolved. Use the installed SDK contract and verify it on the target release before making a version-specific claim. [APPLE-ES-SEQ](../references.md#apple-es-seq)

Sequence gaps can support a message-loss finding. Silence can also result from unselected event types, muting, caching, a missing or terminated client, or the operation never taking the selected path. Legitimate launches and authorized changes can generate the same type of event. No execution event directly identifies an in-process implementation replacement. Pair process-level evidence with a separate observation of a specific method if the question concerns that dispatch. [Objective-C IMP replacement](macos-objc-imp.md)

## Lifecycle and limits

Check the API's ownership rules before retaining a callback message or handing it to another thread. Record version-specific result codes, stop subscriptions and release the client when the fixture concludes. Confirm the independent harness still runs after observer removal. **Unverified live.** The local SDK headers were inspected. No live test with entitled client, no denied-operation test, and no latency or drop-rate measurement are recorded.
