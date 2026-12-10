# Windows filesystem, network and device filters {#windows-io-filters}

A Windows filter runs at an attachment point defined by its subsystem. A filesystem create, a network classification, and a request in a device stack are different events with different ownership and timing rules.

## Origin

**Documented.** Microsoft describes minifilter operations through Filter Manager, WFP callouts through the Windows Filtering Platform, NDIS filter modules through NDIS 6.0 and later, and device filter drivers through Windows driver stacks. The source contracts explain supported extension points rather than the first historical implementation of each family. [WIN-MINIFILTER](../references.md#win-minifilter) · [WIN-WFP](../references.md#win-wfp) · [WIN-NDIS](../references.md#win-ndis) · [WIN-DEVICE-FILTER](../references.md#win-device-filter)

## Example

**Planned read-only and pass-through fixtures.** In a test guest write one temporary file on the target volume and one on a volume outside the attachment. Send one test flow to a local endpoint. Record the user-mode completion status independently of any filter. Each proposed observer records only the operation type, relevant attachment identity, and test correlation ID. Run the filesystem and network cases independently. Take a separate baseline after clean teardown.

## Mechanism

```text
File operation ---> Filter Manager instance ---> pre / lower I/O / post ---> outcome
Network flow  ---> WFP selected layer --------> classification or observation
Adapter I/O   ---> NDIS module on binding -----> protocol or miniport path
Device I/O    ---> installed filter object ---> lower driver / completion
```

- A **minifilter** registers callbacks for selected operations. An instance applies to the appropriate attachment. Preoperation and postoperation roles have different rules. A preoperation status can change whether processing continues or whether a postoperation callback is requested.
- A **WFP callout** is associated with a layer and policy. Transport, stream and authorization observations have different records. Identical traffic can be represented differently at those layers.
- An **NDIS filter module** is an instance on a networking binding between protocol and miniport components. Installation alone leaves actual binding and execution open.
- A **device filter** sits above or below a function driver in an applicable device stack and participates in that stack's request and completion contract.

The calling context, ownership of buffer or request data, and time when a decision is returned follow their individual contracts. Treat attachment, operation class and policy as independent fields. Version, architecture and signing characterize the deployed driver and OS. Placement may be as important as callback implementation for explaining visibility. [WIN-MINIFILTER](../references.md#win-minifilter) · [WIN-WFP](../references.md#win-wfp) · [WIN-NDIS](../references.md#win-ndis) · [WIN-DEVICE-FILTER](../references.md#win-device-filter)

## Detection

```text
[Expected filter, instance, layer and volume or adapter]
                     |
                     v
[Authorized inventory] ---> [Registered and attached state]
                                            |
                          [Known operation + callback record + completion]
```

An authorized system observer with access to policy and driver inventory can identify configured or attached filters. Runtime evidence requires correlating a known test operation with the actual callback phase. Check results at the caller independently. The observer trusts inventory interfaces, the artifact identity, and any collector receiving driver records. If the same driver both filters and reports, its record does not independently validate the resulting outcome.

Encryption, caches, policy conditions, offload and traffic routed through another binding can change what a filter sees. Approved backup, network management, security and compatibility drivers can produce similar registration and callback records. A legitimate filter can also return an error under an explicit policy. Use that policy as part of the baseline.

## Lifecycle and limits

Verify attachment, pass-through behavior, removal, pending operations and completion in the same lab. Each framework defines its own unload and teardown obligations. The observer should not infer recovery solely from successful driver removal. **Unverified live.** This chapter provides a source-backed comparison and planned test matrix. It makes no driver timing, interference or OS compatibility measurements. Compare with [Windows kernel callbacks](windows-kernel-callbacks.md) and [iOS packet tunnels](ios-network-extension.md).
