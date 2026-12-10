# macOS overview {#macos-overview}

On macOS, separate the loader's choice of image and symbol from the runtime's choice of method implementation. Then distinguish process-local state from operating-system event and policy interfaces.

## Follow an image and a receiver

Start with [Objective-C implementation replacement](techniques/macos-objc-imp.md). The fixture observes a changed method implementation and confirms the result after restoration. [Objective-C forwarding](techniques/macos-objc-forwarding.md) examines a message that reaches the forwarding path. A caller holding an earlier implementation pointer has a different path from a fresh message send.

Read [dyld interposition](techniques/macos-dyld-interposition.md) for a loader-level replacement, and use [shared-cache provenance](techniques/macos-dyld-shared-cache.md) to establish which image the process actually uses. Compare that evidence with [library validation](techniques/macos-library-validation.md), where an owned host admitted or refused the same test library under two measured configurations. Identify the exact target architecture, loaded image, OS and signing state before transferring a conclusion to another build.

## Identify the system observer

A [debugger stop](techniques/macos-breakpoints.md) reveals where an authorized debugger observed execution. [Mach exception delivery](techniques/macos-mach-exception-delivery.md) observes the request and reply at a thread-level receiver. [Quartz and DTrace](techniques/macos-event-observation.md) have separate event and permission models. [Endpoint Security](techniques/macos-endpoint-security.md) deals in the documented events and authorization requests available to a client. [Network Extension](techniques/macos-network-extension.md) covers separate provider surfaces and deployment requirements.

[App signposts](techniques/macos-app-signposts.md) give a cooperative trace of application-defined boundaries. The fixture separates receipt of individual records from the interval view built by the collector.

Check [the experiment log](experiments.md) for the evidence behind each claim. An SDK declaration establishes the declaration's availability under the measured compiler and SDK. Runtime registration, event delivery, entitlement approval and a policy outcome each require their own observation. The [coverage matrix](coverage.md#research-gaps) records pending live collection, signed deployment and historical kernel research.
