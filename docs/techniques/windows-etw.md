# Windows ETW provider and consumer observation {#windows-etw}

Event Tracing for Windows (ETW) carries events from a provider through a configured session to a consumer. An event record can corroborate activity on an instrumented path. The event's meaning depends on who emitted it and where that emission sits relative to the activity being investigated. [WIN-ETW](../references.md#win-etw)

## Origin {#origin}

Microsoft documents ETW as an operating-system tracing facility with providers, controllers and consumers. The interface studied here uses the documented provider registration and write APIs, session controls and event-record callback. The API references describe supported interfaces and their requirements. They do not date the original introduction of ETW. [WIN-ETW](../references.md#win-etw) · [WIN-ETW-ENABLE](../references.md#win-etw-enable) · [WIN-ETW-CONSUME](../references.md#win-etw-consume)

## Example {#example}

The owned x64 fixture uses one provider GUID and emits a private event with a numeric payload. It attempts marker 1 before starting a session, marker 2 after enabling the provider for that session and marker 3 after disabling it. It stops the session before opening the trace file. The consumer counts only matching provider GUIDs, event IDs and payloads. Both native runs on the recorded Windows Server 2025 x64 runner received `0,1,0`, with successful trace processing and no reported events lost. The provider’s enablement query returned `0,1,0`, and all three writes returned success. Markers 1 and 3 controlled for delivery outside the interval, and marker 2 confirmed receipt inside it. [Native transcript and environment](../experiments.md#windows-etw-native)

In the Wine 11.0 run, registration, start, enable, disable, stop, writes and unregistration returned status zero. The provider-side enablement query returned false in all three phases. The fixture found no ETL file, and `OpenTraceW` returned an invalid handle with diagnostic value 5. The consumer therefore never started. This run establishes a collection failure in the recorded environment. [Raw output and environment](../experiments.md#windows-etw)

Run the following command from PowerShell on a dedicated x64 Windows system with MSVC, a Windows SDK, trace-session control rights and write access to the temporary directory. The script compiles the fixture and runs it twice, deleting the first ETL before launching the second process. Microsoft lists membership in Performance Log Users as one way to obtain session-control access. File creation still depends on permissions for the destination. [WIN-ETW-START](../references.md#win-etw-start)

~~~powershell
./experiments/windows-etw-native/run.ps1
~~~

The measured Windows runner used an administrator token. A restricted token, concurrent sessions, real-time consumption and kernel providers remain outside the experiment. On other hosts, `sh experiments/windows-etw/run.sh` verifies the PE imports by default and can run the compatibility fixture when Wine and a dedicated prefix are supplied.

### Diagnose the compatibility result {#wine-etw-diagnostics}

**Observed in the Wine 11.0 macOS package.** The diagnostic mode verifies that an ordinary file in the trace directory can be created and read. It then calls `OpenTraceW` for both the missing session output and the readable non-ETL control. Both calls return an invalid trace handle and error 5. The fixture counts optional provider configuration notifications. It receives none for either enablement or disablement. Wine diagnostics also identify the provider, controller and consumer calls handled by stubs. [Experiment transcript](../experiments.md#windows-etw)

**Source explanation.** The pinned Wine provider registration and session creation routines return success with fixed handle values, which match the tested package. `EtwEventEnabled` returns false and `EtwEventWrite` reports success without delivering the record. The controller enable and stop calls report success without creating the output in this implementation. The pinned `OpenTraceW` returns the invalid handle and sets `ERROR_ACCESS_DENIED` directly. Its diagnostic message prints only on the first invocation. The readable file controls for ordinary filesystem access. Its deliberately invalid contents supply no evidence about a native reader opening a valid ETL. [WINE-ETW-FORWARDERS](../references.md#wine-etw-forwarders) · [WINE-ETW-PROVIDER](../references.md#wine-etw-provider) · [WINE-ETW-CONTROLLER](../references.md#wine-etw-controller) · [WIN-ETW-OPENTRACE](../references.md#win-etw-opentrace)

```sh
BOOK_WINE_ETW_DIAGNOSTIC=1 BOOK_WINE="$WINE_EXECUTABLE" WINEPREFIX="$TEST_PREFIX" \
    sh experiments/windows-etw/run.sh
```

The runner preserves the fixture's exit status. In the measured run, exit 7 means the reader did not open and the delivery assertions did not run.

## Mechanism {#mechanism}

The controller starts a session and selects a provider GUID, level and keyword. Provider registration gives the application a handle for event descriptors and payloads. An enablement query is a provider-side snapshot for the event descriptor. A provider configuration notification covers the aggregate state described by its callback contract, so multiple sessions can change what a single controller operation implies. The write result is a separate observation. [WIN-ETW-PROVIDER-CALLBACK](../references.md#win-etw-provider-callback) Microsoft specifies that a write can return success when no session records the event. A file consumer opens an ETL log, processes its records and receives callbacks for records the trace contains. [WIN-ETW-START](../references.md#win-etw-start) · [WIN-ETW-ENABLE](../references.md#win-etw-enable) · [WIN-ETW-WRITE](../references.md#win-etw-write) · [WIN-ETW-CONSUME](../references.md#win-etw-consume)

~~~text
Before enabling this provider
  owned work -> event write -> no matching session in the fixture

While the session is enabled
  owned work -> event write -> ETW session buffers -> ETL file
                                                       |
                                                       v
                                                consumer callback

After disabling the provider, ordinary application work can continue.
~~~

The session adds an observation path. The application owns its work and event calls throughout. Other work with no corresponding provider event lies outside the event surface. An emitted event can still be filtered out or missed under load. Collection cost depends on the event rate, filters, session buffers and consumer or disk throughput. The fixture enables a single provider, uses a bounded enable request, stops its own session, closes the reader when opened and unregisters the provider. It has no performance measurements. [WIN-ETW-START](../references.md#win-etw-start) · [WIN-ETW-ENABLE](../references.md#win-etw-enable) · [WIN-ETW-WRITE](../references.md#win-etw-write)

## Detection {#detection}

~~~text
[Provider process]        [OS session and collector]       [Offline analyst]
 execution and status  -> configured provider and loss  -> provenance + records
 program-side trust       controller/consumer rights       supplied artifact trust
~~~

The provider can report that its code attempted emission. An authorized controller can report what the session requested. A consumer can show which records it actually received. An offline analyst must establish which session produced the file and who could modify it. A controller needs the rights applicable to the session and provider, while a file consumer needs access to the resulting file. Provider-side status alone inherits the provider process's trust boundary. The fixture places all three roles in one process, so independent monitoring needs a separate collector or another observation of the activity. [WIN-ETW-START](../references.md#win-etw-start) · [WIN-ETW-ENABLE](../references.md#win-etw-enable) · [WIN-ETW-CONSUME](../references.md#win-etw-consume)

Use a known execution marker and verify receipt under the same session configuration. Record provider identity, filters, time window and loss counters. When an expected record is missing, check that the path ran, the provider emitted the matching event, the session captured the time window and the reader opened and processed it. A zero loss count cannot stand in for these controls. Diagnostics, profilers and normal application activity can legitimately emit records. Evidence of an altered dispatch path, authorizations and malicious intent require separate checks. [Detection methodology](../detection.md)

Compare ETW collection with [vectored exception dispatch](windows-vectored-exceptions.md), where a process can register a callback in the exception path, and with [Android app trace marks](android-app-trace.md), which require their own collector and platform policy. Use the [Windows filter chapter](windows-io-filters.md) for supported mechanisms that can participate in I/O decisions.
