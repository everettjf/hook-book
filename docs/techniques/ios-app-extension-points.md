# iOS app extension requests and lifecycle {#ios-app-extension-points}

An iOS app extension extends a system-defined workflow. A host provides a request or selected input and the system invokes the extension that matches its extension point. The request's data and lifecycle define its boundary.

## Origin

**Documented.** Apple's archived App Extension Programming Guide explains the containing app, host app, extension point and request lifecycle. The current `NSExtensionContext` reference describes the request object and completion interface. The older guide gives the architecture. Verify individual extension-point availability and requirements against the current deployment platform. [APPLE-APP-EXT](../references.md#apple-app-ext) · [APPLE-EXT-CREATE](../references.md#apple-ext-create) · [APPLE-EXT-CONTEXT](../references.md#apple-ext-context)

The archived property list reference lists the general `NSExtension` dictionary and the Action and Share activation rule as available from iOS 8. This dates the documented interface availability. Apple's Action guide identifies the activity view controller as the iOS entry and states that the host explicitly provides the selected content. [APPLE-APP-EXTENSION-KEYS](../references.md#apple-app-extension-keys) · [APPLE-ACTION-EXTENSION](../references.md#apple-action-extension)

## Example

**Observed on an arm64 iOS 27.2 simulator.** A UIKit app packages a text Action extension under `PlugIns/Action.appex`. The fixture declares `com.apple.ui-services` and `NSExtensionActivationSupportsText`. The app creates an `NSItemProvider` with a new request token and presents the system activity sheet. Selecting **Book Fixture Action** lets the extension read and display that token. Its successful reply includes the token and its PID, which the host checks against its own PID. [Experiment record](../experiments.md#ios-app-extension)

The test first dismisses the sheet without selecting an action. It then completes one request, cancels a second, dismisses the sheet and completes a third. Cancellation closes the extension UI and returns to the activity sheet. The host still displays its pending state at that point. Dismissing the sheet then reaches the host's dismissal callback.

Run on a dedicated booted iPhone simulator with Xcode and XcodeGen. The recorded test uses the iPhone 18 Pro Max profile. The script builds and installs the fixture and the test runner, inspects the embedded bundle and removes both installed apps.

```sh
BOOK_SIMULATOR_ID=<booted-simulator-id> sh experiments/ios-app-extension/run.sh
```

## Mechanism

```text
Baseline    host --> activity sheet --> dismiss without selection
Action      host --> activity sheet --> eligible Action selected
                                            |
                                        request context --> extension
                                            ^
                                            |
                                      complete or cancel
```

The containing bundle supplies packaging and metadata. The host is the app or system entity invoking the extension's supported workflow. The request context gives the extension access to specific inputs. For many app extensions, the host and extension are separate execution contexts. Shared state or communication with a containing app needs a documented channel and any applicable authorization.

The point identifier selects the system contract. For an Action extension, the activation rule describes eligible item types, and the extension's principal view controller can read the request through its context. A provider can load an attachment asynchronously. Keep request state scoped to the current invocation and account for a failed load or a dismissed view before attempting completion. The app and extension each have a signing record, and entitlement requirements depend on the extension point and capabilities. A Share extension, a document workflow and a VPN packet tunnel each have separate event and data boundaries. [APPLE-APP-EXT](../references.md#apple-app-ext) · [APPLE-ACTION-EXTENSION](../references.md#apple-action-extension) · [iOS packet tunnel providers](ios-network-extension.md)

## Detection

```text
Offline observer --> packaged .appex + Info.plist + signature
                           deployment and eligibility boundary

Host observer --> outgoing item + activity callback
                          | system-mediated request boundary |
Extension observer --> delivered item + completion or cancellation
```

An offline observer with a copy of the app can compare the embedded bundle identifier, point identifier, activation rule and signature against the expected app build. Those fields establish packaging and declared eligibility. Evidence for invocation comes from the selected workflow and a correlated observation from the host, the extension, or an authorized system observer. A host controls its own callback log and an extension controls its own results, so the test trusts both fixture processes. In a production investigation, establish authorization through the deployment and workflow policy independently.

Legitimate extensions routinely have independent lifecycle events and entitlement claims. Activation conditions, user cancellation, launch failures and request type can explain missing activity. Logs for a containing app and logs for the extension do not necessarily cover identical execution.

## Lifecycle and limits

The fixture owns the host and containing app, provides a single text attachment and handles one sheet at a time. It keeps the original host flow available through sheet dismissal. A separate subsequent invocation with its own token verifies recovery after cancellation. The environment used ad hoc simulator signing, with a build deployment target of iOS 17. The test demonstrates iOS 27.2 simulator behavior. Physical-device provisioning, other extension points, third-party hosts, concurrent requests, persistence across process death and performance remain open. See the [separate device and simulator artifact controls](../ios-device-boundaries.md#offline-signing-controls) for the same fixture’s nested signature. Compare [iOS signing and device boundaries](../ios-device-boundaries.md) and [iOS packet tunnel providers](ios-network-extension.md).
