# Windows kernel process, object and registry callbacks {#windows-kernel-callbacks}

Windows drivers can register callbacks through named kernel subsystems. Process creation, image mapping, handle operations and registry operations have different contracts, even when a single product subscribes to all of them.

## Origin

**Documented.** The Windows Driver Kit describes process notifications through `PsSetCreateProcessNotifyRoutineEx`, thread and image notifications through their separate routines, object callbacks through `ObRegisterCallbacks`, and registry callbacks through `CmRegisterCallbackEx`. That is the current interface lineage for the surfaces considered here. It leaves earlier undocumented variants and invention dates open. [WIN-PROCESS-NOTIFY](../references.md#win-process-notify) · [WIN-THREAD-NOTIFY](../references.md#win-thread-notify) · [WIN-IMAGE-NOTIFY](../references.md#win-image-notify) · [WIN-OB-CALLBACK](../references.md#win-ob-callback) · [WIN-CM-CALLBACK](../references.md#win-cm-callback)

## Example

**Planned driver fixture.** Use an authorized lab guest with an approved test driver and a user harness that launches a known executable, loads a named fixture DLL, and accesses a fixture-owned registry key. Record the Windows build, architecture, driver identity, policies and callback registration outcomes. Give each operation an independent success record in the harness. Compare notification-only operation, a separate approved policy test if needed, and a clean post-unregister execution. An ordinary function call within an existing process provides a negative control for process and image notifications.

### Handle creation, duplication and granted access {#object-handle-controls}

**Documented.** Object Manager registration identifies an object type and operation set. Microsoft's pinned sample registers process and thread create-handle and duplicate-handle operations independently and saves the registration handle for removal. For each operation, its preoperation callback reads the original request and the current desired mask from the relevant structure. The preoperation interface can remove documented modifiable rights. A postoperation callback receives the operation status and can inspect the result fields when applicable. Registration belongs to an approved signed kernel image, and the registration API documents altitude collisions and signing rejection. [WIN-OB-CALLBACK](../references.md#win-ob-callback) · [WIN-OB-SAMPLE](../references.md#win-ob-sample) · [WIN-OB-PRE-CREATE](../references.md#win-ob-pre-create) · [WIN-OB-PRE-DUPLICATE](../references.md#win-ob-pre-duplicate) · [WIN-OB-POST](../references.md#win-ob-post)

```text
Object operation --> preoperation --> authorization and handle result --> postoperation
caller request       desired mask     status and granted access         observation
                                                                    |
Authorized user harness <--- query resulting handle + operation result
```

**Observed in Wine 11.0, user mode.** An owned child waits on a fixture event. The parent opens handles to that child and duplicates one with an explicit narrow mask or with `DUPLICATE_SAME_ACCESS`. The harness verifies the PID through each handle, reads its granted mask with `NtQueryObject`, and requests the same normal priority used when starting the child. This exercises the consumer side of an access-control experiment. [WIN-QUERY-OBJECT](../references.md#win-query-object) · [WIN-DUPLICATE-HANDLE](../references.md#win-duplicate-handle) · [WIN-PROCESS-PRIORITY](../references.md#win-process-priority) · [Experiment record](../experiments.md#windows-object-handle-controls)

| Operation | Granted mask | Wait on running child | Set normal priority |
| --- | --- | --- | --- |
| Open with `PROCESS_SET_INFORMATION` | `0x00103200` | Timed out | Succeeded |
| Open without that right | `0x00101000` | Timed out | Access denied |
| Duplicate wide handle with explicit narrow mask | `0x00101000` | Timed out | Access denied |
| Duplicate wide handle with same access | `0x00103200` | Timed out | Succeeded |
| Reuse original wide handle | `0x00103200` | Timed out | Succeeded |

The wide request was `0x00101200`. The additional `0x2000` grant in the recorded run matches the pinned Wine mapping for `PROCESS_SET_LIMITED_INFORMATION`. The fixture checks the rights it needs and records the full mask. It closes the five test handles and confirms that the child exits normally after its gate is released. No kernel callback was registered. [WINE-PROCESS-ACCESS](../references.md#wine-process-access)

```sh
BOOK_WINE="$WINE_EXECUTABLE" WINEPREFIX="$TEST_PREFIX" sh experiments/windows-object-handle-controls/run.sh
```

The runner uses x64 MinGW-w64. Its native execution path requires a compatible Windows shell and remains unverified. For a driver-backed follow-up, correlate an open or duplicate operation and its target object with preoperation input, postoperation outcome and the user's observed access. Keep the same-access duplicate and the pre-existing handle as distinct controls.

## Mechanism

```text
  process or thread lifecycle ----> OS event delivery ------> registered observer
  image mapped -------------------> OS event delivery ------> registered observer
  handle or registry operation ---> subsystem callback -----> operation outcome
```

| Surface | Observable object | Contract boundary |
| --- | --- | --- |
| Process | Create or exit notification | The creation structure supplied for the relevant callback includes a status field that can affect creation. |
| Thread | Thread creation or deletion | A lifecycle notification concerns the identified process and thread. |
| Image | An executable image is mapped | A mapping event leaves execution of a particular export unproven. |
| Object | Selected create or duplicate handle operations | Windows calls only for the registered object type and operation. |
| Registry | Operations at the configuration manager | The notification class and registration determine timing and available data. |

A driver's callback can observe or participate in a decision only within its interface. Process creation is an example where a callback with notification in its name can still affect the result. The supported outcome comes from its **specific** creation contract. That capability does not transfer to thread or image notifications. [WIN-PROCESS-CREATE](../references.md#win-process-create) · [WIN-IMAGE-NOTIFY](../references.md#win-image-notify)

Callbacks execute with kernel context and IRQL, ownership and ordering constraints specific to the API. The driver must preserve operation semantics, handle registration failure and treat reentrant calls as possible where the originating subsystem allows them. This mechanism requires an authorized driver deployment. Signing, code-integrity policy and supported API versions are separate applicability conditions.

## Detection

```text
[Approved driver identity + registration results] ---> [Policy inventory]
                        |                                      |
[Controlled operation and outcome] --------------------> [Callback evidence]
```

A kernel or approved management observer can record driver identity and policy, depending on the interfaces available. An instrumented fixture can confirm registration and a matching callback record for a known operation. The observer trusts the OS and the driver supplying the record, and should correlate with an independent outcome from the harness. Module presence alone does not establish the registered operation, callback invocation or its effect.

Legitimate endpoint security products and diagnostic drivers can produce similar evidence. An image notification can result from a mapping that never runs a tested function. An existing handle may avoid a watched create or duplicate operation. Observer silence can reflect the chosen operation, phase, or configuration. A narrowed grant or an access-denied operation can also arise from an explicit narrow request or ordinary access policy. To attribute it to a callback, obtain a corresponding callback record from an authorized kernel-side observer and match the operation and target identity.

## Lifecycle and limits

Use each API's explicit unregister function and documented callback-drain semantics. The process routine documents that removal waits for its in-flight notifications. Do not infer the same contract for other registrations. Verify that test operations still complete and stop producing fixture callback records after teardown. **Unverified live.** No Windows driver was built, installed or executed for this chapter. Compare with [I/O filters](windows-io-filters.md) and [Endpoint Security](macos-endpoint-security.md), whose boundaries have separate operation and observer rules.
