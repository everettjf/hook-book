# Historical kernel dispatch modification and integrity evidence {#historical-kernel-dispatch}

Kernel interception has included changes to dispatcher tables, driver function tables, CPU dispatch state and executable code. Each targets a different point in an operating-system or processor path. Use historical case studies to understand what can be observed and how platform-supported mechanisms replaced some of these uses.

## Origin

**Documented history.** Mark Russinovich's December 2005 account of Sony XCP records a specific Windows cross-view investigation. Microsoft's 2007 advisory describes Kernel Patch Protection in selected XP, Server 2003 and Vista x64 releases. Apple's transition guide dates KAUTH deprecation in Catalina and its unsupported status in Big Sur. These sources anchor particular cases and release decisions. None establishes the earliest instance of kernel interception. [HIST-XCP](../references.md#hist-xcp) · [HIST-WIN-KPP](../references.md#hist-win-kpp) · [APPLE-KEXT-TRANSITION](../references.md#apple-kext-transition)

## Example

**Historical observation.** In the XCP case, a file and registry view from lower-level inspection differed from ordinary enumeration. That discrepancy was evidence for an investigation. Russinovich combined it with research on the installed driver. A cross-view mismatch in a new investigation is one signal and can also arise from timing, access, virtualization, or a flawed comparison.

**Planned contemporary test.** Compare approved offline artifacts and operation outcomes in a test image whose only extra behavior is a supported callback or filter. Record the driver and OS identity and establish which evidence would be available to a kernel observer or VM monitor. That exercise gives a baseline for authorized additions to a system.

## Mechanism

```text
Expected  operation ---> kernel dispatch state ---> authorized destination
Changed   operation ---> kernel dispatch state ---> different destination
Observe   baseline + actual state + independent execution evidence
```

| Historical comparison point | What its integrity observation describes |
| --- | --- |
| System-service dispatch table (SSDT) | Selection of a kernel service implementation on a particular Windows build |
| IRP and driver dispatch | Handling of a class of I/O request by an exact driver and device stack |
| Interrupt descriptor table (IDT) | x86 interrupt or exception dispatch information for the observed CPU |
| Model-specific registers (MSRs) | Architecture and CPU-specific state; relevant register semantics depend on the entry mechanism |
| Kernel code body | Instructions for an identified build and mapped image-relative location |

Microsoft's `CRITICAL_STRUCTURE_CORRUPTION` reference lists classes for code, IDT, MSR, service and I/O dispatcher changes. It describes the diagnostic categories. Use the exact build and debugger provenance when interpreting them. A documented filter participates in an OS-owned framework. Its presence and its approved order can change state while preserving the expected registration contract. [WIN-CRITICAL-109](../references.md#win-critical-109) · [Windows I/O filters](windows-io-filters.md)

macOS kexts were an approved extension mechanism under historical policy. Apple identifies Endpoint Security and other user-space extension alternatives for selected kernel interfaces. An iOS device with modified trust needs an independent record for that device and version. Android GKI vendor hooks are a separate supported source-built contract, and an Android kernel release can expose a different module interface from another image sharing the same user-space APIs. [APPLE-KEXT-TRANSITION](../references.md#apple-kext-transition) · [iOS device boundaries](../ios-device-boundaries.md) · [ANDROID-GKI-HOOKS](../references.md#android-gki-hooks)

## Detection

```text
[Trusted artifact and authorized policy] ---> [Offline or external observer]
                                                   |
                                           compare named surface
                                                   v
[Approved operating-system record] ----------> [State difference] ---> [Execution inquiry]
```

An offline or external capture may provide a different trust boundary from a potentially compromised kernel API. Use exact symbols, CPU and OS build, a validated source artifact, and expected policy. Exclude legitimate hotpatches, active debugger effects, approved vendor components and relocation differences before attributing a change. A changed pointer or a corruption stop can support a state finding. An independent controlled trace is needed for a specific route. Absence of a diagnostic does not prove no changed path exists.

## Lifecycle and limits

Treat historical findings as build-specific. Preserve original artifacts, timestamps, authorized configuration, and a validated clean baseline. Kernel Patch Protection and hypervisor-protected code integrity are separate controls with different applicability. Consult the device's actual policy and state when discussing mitigation. **Unverified runtime recreation.** This chapter uses historical sources and current platform documents. It has no historical live reproduction or detection-rate claim. [WIN-HVCI](../references.md#win-hvci) · [Virtual-machine observation](vm-introspection.md)
