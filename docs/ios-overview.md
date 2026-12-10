# iOS overview {#ios-overview}

Identify the execution environment before comparing any two iOS results. A simulator, a signed development app on a physical device, a distribution build and a device with changed trust conditions each have their own admission and debugging boundaries. Start with [iOS signing and device policy](ios-device-boundaries.md).

## Locate the dispatch point inside the app

Use [Mach-O import rebinding](techniques/ios-imported-binding.md) to follow a named symbol from one caller image to its bound slot. The simulator fixture changes and restores a classic binding and checks a separate importing image as a control. The offline device-target comparison identifies an arm64e authenticated slot and branch. Live physical-device binding remains open. [Shared-cache provenance](techniques/macos-dyld-shared-cache.md#example) explains why the loaded image matters when constructing a baseline.

For language dispatch, use [Swift dispatch](techniques/ios-swift-dispatch.md) to distinguish direct calls and eligible runtime paths. [Objective-C class and block dispatch](techniques/ios-object-dispatch.md) follows changes in receiver class and callable block state. Record the CPU architecture and compiler alongside the device and signing state. These are separate conditions. A simulator result establishes the observed simulator path even when the fixture uses the same source as an app built for a device.

## Follow supported boundaries and deployment

[Mach exception observation](techniques/ios-mach-exception-observation.md) separates exception-port inventory from an observed debugger stop. [App extensions](techniques/ios-app-extension-points.md) and [packet tunnels](techniques/ios-network-extension.md) enter through platform-defined request and routing boundaries. The eligible request, provider lifecycle and entitlement are part of the evidence.

The [deployment chapter](deployment-boundaries.md#ios-implementation-families) links historical and current implementation families to the mechanisms they expose. Packaging, runtime replacement and the trust state that admits code are separate claims. The [coverage matrix](coverage.md#research-gaps) tracks physical-device signing, exception delivery and authenticated pointer validation still to be measured.
