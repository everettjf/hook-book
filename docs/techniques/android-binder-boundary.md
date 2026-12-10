# Android Binder application dispatch boundary {#android-binder-boundary}

Binder transports a method-shaped request between processes. A local interface can take a direct path in the same process. Those cases can return the same answer while leaving different transaction evidence.

## Origin

**Documented.** AOSP describes Binder's proxy, kernel-mediated transaction and server endpoint model. The Android Interface Definition Language (AIDL) defines interfaces and generates language-specific glue. Android's application documentation describes the bound-service use case. These sources establish different layers of the system. They do not identify the first Binder interceptor. [ANDROID-BINDER](../references.md#android-binder) · [ANDROID-AIDL](../references.md#android-aidl) · [ANDROID-IBINDER](../references.md#android-ibinder)

## Example

**Observed on an Android 15 ARM64 emulator.** A private local service and a private worker-process service share one AIDL interface. Both return `6` from `score(3)` and `13` from `status()`. The local service reports zero score transactions at its stub, while the worker reports one. Each implementation counts one score invocation.

The follow-up uses the same declared `oneway` method in both deployments. The receiver records entry and waits behind a completion gate. The local call runs on the calling thread and cannot return while that gate is closed. In the remote case the client returns with the gate still closed, the receiver is a different thread and process, and the stub records `FLAG_ONEWAY`. Both receivers complete after the control thread releases the gate. This experiment demonstrates ordering through the gate without using elapsed time as evidence. [Experiment log](../experiments.md#android-binder)

```sh
BOOK_BINDER_TRACE=1 ANDROID_SERIAL="$EMULATOR_SERIAL" sh experiments/android-binder-boundary/run.sh
```

Set `ANDROID_HOME` and `JAVA_HOME` and select an owned API 35 ARM64 emulator. Omit `BOOK_BINDER_TRACE` to run the application controls alone. Optional tracing needs authorized shell collection and Python 3 to match the kernel records with the app's TIDs and transaction code.

In a separate lifecycle run, the client registered two death recipients on the live remote proxy and unlinked one before asking the fixture worker to stop its own process. The remaining recipient ran and the service connection reported disconnection. A ping to the old proxy returned false and a synchronous call raised `DeadObjectException`. The same active binding later supplied a different proxy and worker PID. The new worker returned the original values, while the old proxy still raised the same exception. The removed recipient had zero calls at the final check. [Lifecycle transcript](../experiments.md#android-binder-lifecycle)

To reproduce this scenario, use `BOOK_BINDER_LIFECYCLE=1` in place of `BOOK_BINDER_TRACE=1`. Both modes use the same private worker service and the lifecycle run needs no kernel trace access.

## Mechanism

```text
Local     client ---> local interface ---------------------> implementation
Remote    client ---> proxy ---> Binder driver ---> stub ---> implementation
Wrapped   client ---> proxy ---> Binder driver ---> stub ---> wrapper ---> implementation
```

Generated or hand-written glue serializes a remote call, sends the transaction, and dispatches the code at the service endpoint. A local interface associated with the same descriptor can be returned directly through the local-interface path. The service method can run without the remote transport when such a direct path exists. A proxy or a stub is a distinct observation surface from the managed method itself. [ANDROID-IBINDER](../references.md#android-ibinder) · [ANDROID-AIDL](../references.md#android-aidl)

For a synchronous remote invocation, the client waits for a reply. One-way calls change the reply contract while still requiring a receiver to do the work. In a local AIDL call the generated interface can resolve directly to the service object and the call remains synchronous even for a one-way declaration.

```text
Local   caller enters service on its own thread -> gate opens -> caller returns
Remote  caller submits -> caller can return while the gate stays closed
        receiver dequeues -> service enters -> gate opens -> service completes
```

Remote submission, receiver delivery and completion have different checkpoints. Here the receiver deliberately waits for a test-only control call to open the gate. Threading, reentrancy, identity, and process death all influence what is safe to infer from call ordering. For an app-owned wrapper, preserve method semantics, return and error behavior, and caller validation at the service boundary. [ANDROID-AIDL-APP](../references.md#android-aidl-app) · [ANDROID-BINDER-THREADS](../references.md#android-binder-threads)

Record API level, ABI, process layout, and AIDL backend. Permissions and filtering depend on the deployment, manifest and service, with platform policy applying to privileged or system services. The fixture has private components under one test app and requires no system service instrumentation.

### Proxy and service connection lifetimes

```text
Client process                   Binder transport and app framework

old proxy ---------------------> worker A (serves baseline request)
  death recipient <------------- worker A exits
  synchronous call ------------> DeadObjectException

active service binding <-------- onServiceDisconnected
                       <-------- onServiceConnected with a different Binder
new proxy ---------------------> worker B (serves recovery request)
```

`linkToDeath` tracks one remote Binder. A same-process Binder cannot produce this notification for a surviving client. The recipient can run on a Binder thread, while the ordinary `ServiceConnection` callbacks used here run on the app's main thread. Keep the proxy alive while observing it and coordinate callbacks with call sites. A successful unlink removes the recipient. An unlink that races the endpoint's death can report that notification has happened or is pending. The fixture synchronizes through a queue and latches and does not assert an order between its two death-related notifications. [ANDROID-IBINDER](../references.md#android-ibinder) · [ANDROID-BINDER-DEATH](../references.md#android-binder-death) · [ANDROID-SERVICE-CONNECTION](../references.md#android-service-connection)

A disconnection can leave the service binding active. Use the new Binder supplied when the service connects again. The distinct `onBindingDied` callback requires the app to unbind and bind again. After a failed call, determine whether an operation was retriable before repeating it. A transport failure alone cannot establish whether the server performed an operation before it exited. This lab retries only its known score and status controls on a replacement worker. [ANDROID-SERVICE-CONNECTION](../references.md#android-service-connection) · [ANDROID-DEAD-OBJECT](../references.md#android-dead-object)

## Detection

```text
[Known test request] ---> [Client evidence]
                                  |
                             correlation
                                  v
[Authorized OS trace] ---> [Transaction] <--- [Service stub mark]
                                                     |
                                              handler counter
```

An app-side observer can document entry into its own service implementation. A trace observer with suitable platform access can report a remote transport event when that event is available. The service-side implementation and the kernel trace sit at distinct trust boundaries. In this run the authorized shell's `binder_driver` trace captured a submission from the remote caller's TID with the expected destination PID, transaction code and one-way flag. A receive event with the same transaction ID ran on the service TID. The local control was also observed to enter the service, without a matching kernel transaction. The trace buffer reported equal entries captured and written. That check reduces ambiguity from buffer overwrite during this capture. The receive event alone leaves application completion, authorization and intent unresolved. [ANDROID-ATRACE-BINDER](../references.md#android-atrace-binder)

Legitimate generated proxies, in-process test stubs, and service process restarts can change visibility. Process identity, service descriptors and request correlation are more informative than a library name or a single transaction code. An IPC record does not show how a Java method was dispatched internally. [ART method interception](android-art-method.md)

For a lifecycle claim, the client can associate registration, notification and failed calls with the Binder it holds. Distinguish that app-side evidence from an independent process-exit observation. Here the fixture controls the worker's exit and compares the old and new proxies. Android documents that a `DeadObjectException` can also report other low-level Binder failures. A service crash or an authorized restart can produce lifecycle signals similar to this lab. Neither the notification nor a renewed successful call proves that a transaction was intercepted. [ANDROID-DEAD-OBJECT](../references.md#android-dead-object)

## Lifecycle and limits

Bind only the intended test interface, distinguish local and remote configuration before collecting evidence, and record disconnection and timeout separately. The control thread opens the gate, waits for the service completion observation, then releases both bindings. The runner verifies that it removes its test package. The lifecycle fixture releases its surviving service binding and the runner checks package removal. Death during a call with side effects, cancellation, receiver thread-pool saturation, ordering across multiple Binder nodes, native AIDL backends and latency remain open.
