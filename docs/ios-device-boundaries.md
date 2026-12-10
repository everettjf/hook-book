# iOS signing, provisioning and observation boundaries {#ios-device-boundaries}

Device policy, CPU ABI, and the actual dispatch point are separate inputs to an iOS result. A simulator can show how code was built and what path it took under a simulated runtime. A physical device is needed to observe its own authorization and pointer-authentication behavior.

## Read the signature and provisioning separately

**Documented.** Apple's provisioning technote distinguishes the entitlements a profile authorizes from those claimed in the app's signature. A profile has its own validity and scope. The App Store can check authorization during distribution and re-sign the final artifact. Its delivered app generally has no embedded provisioning profile. Profile absence alone therefore gives little information about legitimacy. [APPLE-PROVISION](references.md#apple-provision) · [IOS-SIGNING](references.md#ios-signing)

A debugger authorization belongs to its supported deployment and entitlement path. For a test build, compare the final signed artifact and its matching authorization rather than a build setting or template file. Record signing identity and distribution channel separately from hardware and OS build. [APPLE-ENTITLEMENTS](references.md#apple-entitlements)

```text
Build artifacts ---> signed claims ---> distribution or provisioning checks
                                           |
                                      authorized launch
                                           v
                                 loader and runtime dispatch
```

## Match offline evidence to the device question {#offline-signing-controls}

**Observed offline.** Build the same owned host app and its embedded Action extension for the iPhoneOS and iPhoneSimulator SDKs. Both products contain arm64 code. The host and extension each identify the intended platform in their Mach-O build command. Within each platform build, compare an ad hoc signed baseline with a copy whose host signature claims `get-task-allow`. Neither copy has a development team identifier or embedded profile.

| Observation | iPhoneOS build | iPhoneSimulator build |
| --- | --- | --- |
| Host and extension platform | `IOS` | `IOSSIMULATOR` |
| Baseline offline signature check | Passed | Passed |
| Copy with signed debugger claim | Passed | Passed |
| Host `Info.plist` and `__TEXT,__text` versus baseline | Equal | Equal |
| Host code-directory hash versus baseline | Different | Different |
| Change only the nested extension's display name | Extension and host checks failed | Extension and host checks failed |
| Restore the original extension plist bytes | Both checks passed | Both checks passed |

Apple describes the code directory as a structure that seals executable pages and metadata, including entitlements. Its hash can change when the signed claims change even if the measured instructions are identical. In this experiment the claim is visible in the signature and the bundle passes macOS `codesign` verification. Provisioning and device authorization remain separate questions. The extension used for the metadata control has its own signature. [APPLE-SIGNING-HASHES](references.md#apple-signing-hashes) · [APPLE-PROVISION](references.md#apple-provision) · [Experiment record](experiments.md#ios-signing-artifacts)

Build and inspect the fixtures on macOS with Xcode, XcodeGen and both SDKs. The script signs only temporary copies of this project's app and extension. It checks the same platform after the claim change, checks the altered copy with both verifiers, and restores the original nested file before checking again.

```sh
sh experiments/ios-signing-artifacts/run.sh
```

## Compare environments

| Environment | Independently record | Valid observation |
| --- | --- | --- |
| Simulator | Target platform, SDK, host and simulator builds | Behavior within the named simulated environment |
| Physical development device | Signed app, entitlement claims, profile scope, device build and launch result | Behavior of the tested developer-signed deployment |
| Distribution build | Actual delivered artifact and channel, OS, app identity and declared capabilities | Behavior under that distribution channel |
| Re-signed test artifact | Source artifact, new identity, effective entitlements and resulting deployment | Changes specific to the authorized test artifact |
| Modified device trust state | Exact OS, device state and what parts of the measurement chain remain trustworthy | A bounded observation of that device |

Re-signing changes the evidence record for the artifact. Developer workflows, jailbreak-era environments and replacement trust chains need individual records. For a historical comparison, treat [rootless packaging and framework APIs](deployment-boundaries.md#ios-implementation-families) as separate evidence. This edition has no reproducible device-specific result for those environments.

## Separate detection claims

An offline artifact observer can assess visible signature claims and compare them with an approved artifact or authorization. It does not see runtime dispatch. An authorized runtime observer can correlate execution with a call surface such as an import slot. It depends on the scope and integrity of its observation channel. Server-side App Attest evaluates app-origin evidence under its own protocol and server baseline. It supplies no per-call trace of the app. [APPLE-ATTEST](references.md#apple-attest)

Pointer authentication concerns pointers under applicable ABI and signing schemes. An entitlement is a platform authorization input. Neither observation is interchangeable with evidence that a wrapper executed. Document which of the checks the reported observation actually covers. [APPLE-PAC](references.md#apple-pac)

**Observed evidence boundary.** The existing [iOS simulator fixture](experiments.md#ios) demonstrates a target-platform artifact, two binding formats and a restored classic import slot. The separate offline signing controls validate the presence of a claim in a copied signature. Device entitlement authorization, App Attest and physical-device execution remain open. The next defensible device test compares an owned development build with a matching baseline on the same authorized hardware.
