# macOS Quartz event taps and DTrace observation {#macos-event-observation}

Quartz event taps and DTrace both expose observations outside the observed application's ordinary call flow. A Quartz tap works on a routed event stream and can be a passive listener or an active filter. DTrace collects records from selected probes subject to system policy.

## Origin

**Documented.** The Core Graphics SDK marks the original tap and inventory interfaces as available on macOS 10.4 and the PID-scoped interface on macOS 10.11. Apple documents event masks, placement and passive listeners. For DTrace, the original USENIX 2004 paper describes the Solaris implementation and provider model. Apple's separate archived platform guide documents macOS restrictions on tracing protected processes. The papers and headers date specific artifacts and contracts. [APPLE-QUARTZ-TAP](../references.md#apple-quartz-tap) · [APPLE-QUARTZ-LIST](../references.md#apple-quartz-list) · [DTRACE-2004](../references.md#dtrace-2004) · [APPLE-SIP-RUNTIME](../references.md#apple-sip-runtime)

## Example

**Observed on macOS 27.2 ARM64.** An ordinary process successfully called the count-only form of `CGGetEventTapList`. The transcript records status and withholds local tap details. In the same environment the DTrace probe-listing command reported insufficient privileges and exited with status `1`. That initial run covers inventory and DTrace initialization. [Evidence and tool versions](../experiments.md#macos-event-observation)

```sh
sh experiments/macos-event-observation/run.sh
```

### PID-scoped tap and AppKit queue controls {#pid-and-appkit-controls}

A separate windowless AppKit fixture creates a tagged mouse-moved event at the current pointer location. In one route it posts the event to its own PID and checks for the tag at both a passive Quartz tap and its own AppKit event queue. In the control route it enqueues an event with the same type and marker scheme directly into its AppKit queue. For that control the fixture dequeues its tagged event and sends it through AppKit application dispatch. [APPLE-QUARTZ-PID](../references.md#apple-quartz-pid) · [APPLE-QUARTZ-POST-PID](../references.md#apple-quartz-post-pid) · [APPLE-APPKIT-MONITOR](../references.md#apple-appkit-monitor)

| Phase | Own-PID post seen by Quartz tap / app queue | Direct AppKit enqueue seen by app queue / local monitor |
| --- | --- | --- |
| Before registration | 0 / 0 | 1 / 0 |
| Both observers installed | 0 / 0 | 1 / 1 |
| Quartz tap disabled | 0 / 0 | — |
| Both observers removed | 0 / 0 | 1 / 0 |

**Observed on macOS 27.2 ARM64.** Both event-access preflight calls returned false. The fixture created the own-PID tap and confirmed its enabled and disabled states. A tagged own-PID event never appeared at either measured point during the observation windows. The AppKit control demonstrated that the app could dequeue and dispatch its own marked event and that the local monitor could see it while installed. The control enters at the AppKit queue, so it does not validate the earlier Quartz route. The trace does not establish why the own-PID post was absent. [Delivery and control transcript](../experiments.md#macos-pid-event-controls)

```sh
sh experiments/macos-event-observation/run-delivery.sh
```

Run in a macOS GUI session with Xcode tools. The experiment uses a passive mouse-move tap scoped to the fixture's PID. It requests no new permissions, logs only its synthetic markers and removes both observations before returning.

## Mechanism

```text
Quartz   [Selected routing point] -> [Further routing] -> [Receiver]
                     |
             passive event view
          or active filter decision

DTrace  [Selected provider probe] ---> [Authorized tracing session]
```

A Quartz callback sees the selected event types at its chosen position in the routing stream. A passive listener observes. An active filter can pass through, replace or suppress the event under the callback contract. Apple documents a run-loop source built from the returned Mach port. The SDK exposes status and enablement APIs and defines disable notifications for an unresponsive tap. Event routing outside the selected position, process or mask remains outside that callback's scope. [APPLE-QUARTZ-TAP](../references.md#apple-quartz-tap) · [APPLE-QUARTZ-OPTIONS](../references.md#apple-quartz-options)

An AppKit local event monitor operates when the application dispatches a matching event through `sendEvent:`. Apple documents that nested tracking loops can consume events outside this observation. The app control is queued after the Quartz observation point and is passed through unchanged by the local monitor. A successful AppKit observation therefore says something about the application dispatch path, independently of the WindowServer route. [APPLE-APPKIT-MONITOR](../references.md#apple-appkit-monitor)

A DTrace provider exposes probe locations and defines the data available when they fire. Probe selection and sampling determine coverage. A probe description or successful listing establishes only the visibility of a probe to the session. The list command exercised here did not get that far. [DTRACE-2004](../references.md#dtrace-2004) · [APPLE-SIP-RUNTIME](../references.md#apple-sip-runtime)

## Detection

```text
[OS-provided tap inventory] -> [Registered routing surface]
[Owned event + app outcome] -> [Observed delivery or change]
[Authorized probe record] ---> [One event at the chosen probe]
```

An inventory observer trusts Core Graphics to describe its visible registrations at query time. Compare to the approved environment's inventory and correlate with controlled event delivery to establish an effect. Assistive software and automation can produce legitimate entries and filters. An authorized tracing observer trusts the provider, policy, target identity and collector. Failed initialization, an unmatched probe, a path that did not execute and dropped records give different explanations for an absent record. An enabled tap and a missing callback can coexist when the target event never arrives, as in the PID-scoped run. A receiver observation for the same marker is needed before attributing the absence to filtering. The local AppKit control checks the application part of this chain. [Detection methodology](../detection.md)

## Permissions, lifetime and open results

Quartz placement and event masks affect what the OS allows. Passive listening and active control have different authorization boundaries. A real callback needs a live run loop and owned callback state until teardown. Callback latency can influence delivery. The fixture uses bounded wait windows and records counts without treating the duration as a latency measurement. The explicit disable and teardown occur before the last AppKit control. DTrace's privilege failure and SIP warning are separate lines in the transcript. They do not establish whether a particular provider is available under an authorized configuration. Observed delivery through the Quartz tap and an approved DTrace probe run remain open. [APPLE-QUARTZ-TAP](../references.md#apple-quartz-tap) · [APPLE-SIP-RUNTIME](../references.md#apple-sip-runtime)
